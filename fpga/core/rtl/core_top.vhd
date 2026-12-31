-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: core_top.vhd - Top level architecture for every core program (YUV and GBR)
-- License: GNU General Public License v3.0
-- https://github.com/lzxindustries/videomancer-sdk
--
-- This file is free software: you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation, either version 3 of the License, or
-- (at your option) any later version.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
-- GNU General Public License for more details.
--
-- You should have received a copy of the GNU General Public License
-- along with this program. If not, see <https://www.gnu.org/licenses/>.
--
--------------------------------------------------------------------------------
-- One core for both colourspaces (2026-09-26, plan Stage 5 item 1). The
-- selected core directory supplies core_select_pkg: C_CORE_GBR picks the
-- colourspace branches below, t_program_stream is that core's program record,
-- and to_program / to_yuv444 / to_gbr444 carry the stream across the program
-- boundary. The 20-bit bus (s_video_in, s_video_out) is one type for both.
-- Everything else, the SPI peripheral, the shadow RAM, the sync output, the
-- program instance and the encoder drive, is written once.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.video_stream_pkg.all;
use work.video_timing_pkg.all;
use work.video_sync_pkg.all;
use work.core_config_pkg.all;
use work.core_pkg.all;
use work.core_select_pkg.all;
use work.all;

entity core_top is
  port(
    -- host communication
    i_spi_sck               : in    std_logic;
    i_spi_sdo               : inout std_logic;
    i_spi_sdi               : in    std_logic;
    i_spi_cs_n              : in    std_logic;
    -- Pin 128 (RP2040_GPOUT_CLK) is driven by the FPGA in all bitstream
    -- variants as a debug AVID heartbeat to the MCU. Standalone bitstreams
    -- derive their pixel clock reference from the ADV7181C LLC clock
    -- (i_vid_dec_clk), which the decoder generates even when its analog
    -- video frontend is otherwise disabled; the MCU reference clock input
    -- that predated this is gone (2026-09-25, plan Stage 5 item 2).
    o_mcu_gpout_clk         : out   std_logic;

    -- sd/hd sync output
    o_vid_sync_out_p        : out   std_logic;
    o_vid_sync_out_n        : out   std_logic;

    -- analog video input
    i_vid_dec_clk           : in    std_logic;
    i_vid_dec_d             : in    std_logic_vector(19 downto 0);
    i_vid_dec_hsync         : in    std_logic;
    i_vid_dec_vsync         : in    std_logic;
    i_vid_dec_field_de      : in    std_logic;
    o_vid_dec_hsync_in      : out   std_logic;
    o_vid_dec_vsync_in      : out   std_logic;

    -- hdmi video input
    i_hdmi_rx_clk           : in    std_logic;
    i_hdmi_rx_d             : in    std_logic_vector(23 downto 0);
    i_hdmi_rx_hsync         : in    std_logic;
    i_hdmi_rx_vsync         : in    std_logic;
    i_hdmi_rx_de            : in    std_logic;

    -- analog/hdmi video output
    o_hdmi_tx_clk   : out   std_logic;
    o_hdmi_tx_d     : out   std_logic_vector(23 downto 0);
    o_hdmi_tx_hsync : out   std_logic;
    o_hdmi_tx_vsync : out   std_logic;
    o_vid_enc_clk   : out   std_logic;
    o_vid_enc_d     : out   std_logic_vector(15 downto 0);
    o_vid_enc_hsync : out   std_logic;
    o_vid_enc_vsync : out   std_logic

  );
end entity core_top;

architecture rtl of core_top is

  -- Remap BT.601 full-range 8-bit Y/U/V to limited range for ADV7513 Table 59
  -- CSC (YUV core, SD HDMI transmit). Same integers as
  -- (x * scale + 127) / 255 + 16, stored as ROMs so GHDL/yosys does not emit
  -- a 8x8 multiply+divide (that overflowed Howler, Lumarian, and Pinwheel on
  -- SD after Style-1).
  type t_u8_rom256 is array (0 to 255) of unsigned(7 downto 0);

  function y_to_limited_rom return t_u8_rom256 is
    variable rom : t_u8_rom256;
  begin
    for i in 0 to 255 loop
      rom(i) := to_unsigned((i * 219 + 127) / 255 + 16, 8);
    end loop;
    return rom;
  end function;

  function c_to_limited_rom return t_u8_rom256 is
    variable rom : t_u8_rom256;
  begin
    for i in 0 to 255 loop
      rom(i) := to_unsigned((i * 224 + 127) / 255 + 16, 8);
    end loop;
    return rom;
  end function;

  constant C_Y_TO_LIMITED : t_u8_rom256 := y_to_limited_rom;
  constant C_C_TO_LIMITED : t_u8_rom256 := c_to_limited_rom;

  function yuv_y_to_limited(y : unsigned(7 downto 0)) return unsigned is
  begin
    return C_Y_TO_LIMITED(to_integer(y));
  end function;

  function yuv_c_to_limited(c : unsigned(7 downto 0)) return unsigned is
  begin
    return C_C_TO_LIMITED(to_integer(c));
  end function;

  signal vid_clk : std_logic := '0';
  signal s_spi_dout : std_logic_vector(C_SPI_TRANSFER_DATA_BITS - 1 downto 0) := (others => '0');
  signal s_spi_wr_en : std_logic := '0';
  signal s_spi_addr : unsigned(C_SPI_TRANSFER_ADDR_WIDTH - 1 downto 0) := (others => '0');
  signal s_spi_ram : t_spi_ram := (others => (others => '0'));
  signal s_spi_ram_d : t_spi_ram := (others => (others => '0'));
  signal s_dual_ext_sync_delay : unsigned(6 downto 0) := C_DUAL_EXT_SYNC_DELAY_DEFAULT;
  signal s_hsync_n_d : std_logic := '0';
  signal s_hsync_n_event : std_logic := '0';
  signal s_video_timing_id : t_video_timing_id := (others => '0');

  -- The 20-bit bus, one type for both cores (.y carries Y or G, .c the
  -- chroma or B/R pair).
  signal s_video_in : t_video_stream_yuv422_20b;
  signal s_video_out : t_video_stream_yuv422_20b;

  -- The program stream in the selected core's record type.
  signal s_program_in : t_program_stream;
  signal s_program_out : t_program_stream;

  -- The colourspace-specific stages before and after the program, in their
  -- concrete record types. Only the selected colourspace's set is driven.
  signal s_program_in_yuv  : t_video_stream_yuv444_30b;
  signal s_program_out_yuv : t_video_stream_yuv444_30b;
  signal s_blanking_out_yuv : t_video_stream_yuv444_30b;
  -- hsync-to-avid distance parity of the program input (4:2:2 phase anchor)
  signal s_in_hs_prev        : std_logic := '1';
  signal s_in_av_prev        : std_logic := '0';
  signal s_in_hs_dist_lsb    : std_logic := '0';
  signal s_hsync_avid_parity : std_logic := '0';
  signal s_video_out_hdmi : t_video_stream_yuv422_20b;
  signal s_program_in_gbr  : t_video_stream_gbr444_30b;
  signal s_program_out_gbr : t_video_stream_gbr444_30b;
  signal s_blanking_out_gbr : t_video_stream_gbr444_30b;

  signal s_o_trisync_out_p : std_logic := '0';
  signal s_o_trisync_out_n : std_logic := '0';
  signal s_o_hsync : std_logic := '0';
  signal s_o_vsync : std_logic := '0';
  signal s_o_avid : std_logic := '0';

  -- Sync output: program-input reference on vid_clk with SPI reg 0x09 phase advance.
  -- The core's post-program delay is added here (0 in dual, where firmware
  -- writes 0x09 as 0 and the H Phase trims carry the alignment).
  constant C_SYNC_POST_CLKS : integer := C_CORE_SYNC_POST_DELAY * boolean'pos(not C_ENABLE_DUAL);
  signal s_sync_clk            : std_logic := '0';
  signal s_sync_timing_id      : t_video_timing_id := (others => '0');
  -- Half-width 1080p rate (0x08[5:4], ABI 1.1); read only with C_ENABLE_HALF_WIDTH.
  signal s_sync_half_rate      : t_half_rate := (others => '0');
  signal s_sync_ref_hsync_n    : std_logic := '1';
  signal s_sync_ref_vsync_n    : std_logic := '1';
  signal s_sync_phase_advance  : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  -- Dual EXT-sync delay configuration (timing id and H Phase In) crossing from
  -- vid_clk to i_hdmi_rx_clk: the value is held in vid_clk and a toggle
  -- announces each change; the toggle is two-flop synchronised and the held
  -- value, stable for at least a video line by then, is captured on the
  -- toggle edge (plan R7, 2026-09-26).
  signal s_dual_cfg_vid     : std_logic_vector(10 downto 0) := (others => '0');
  signal s_dual_cfg_tgl_vid : std_logic := '0';
  signal s_dual_cfg_tgl_s1  : std_logic := '0';
  signal s_dual_cfg_tgl_s2  : std_logic := '0';
  signal s_dual_cfg_tgl_s3  : std_logic := '0';
  signal s_dual_cfg_rx      : std_logic_vector(10 downto 0) := (others => '0');
  signal s_sync_field_n        : std_logic := '0';

  -- SD standalone clean PLL clock. Derived inside GEN_SD_STANDALONE_IN by
  -- feeding the ADV7181C LLC pad through a fabric ÷2 register and into
  -- sd_video_clk_pll_2x (which puts a clean 27 MHz on a global clock net).
  -- vid_clk is then the ÷2 of this PLL output, so vid_clk and
  -- s_sd_standalone_clk_27_pll are deterministically phased and the
  -- ADV7393 / ADV7513 receive a clean 27 MHz CLK with a fixed phase
  -- relationship to the data registers.
  signal s_sd_standalone_clk_27_pll : std_logic := '0';
  signal s_ed_progressive          : std_logic := '0';

  -- YUV core, ED HDMI 444 path: blanking YUV444 delayed to co-time H/V with
  -- pixels (GBR-style), bypassing the 422 packer that blanks 480p/576p on HIL.
  signal s_hdmi_444_d1 : t_video_stream_yuv444_30b;
  signal s_hdmi_444_d2 : t_video_stream_yuv444_30b;
  signal s_hdmi_444    : t_video_stream_yuv444_30b;

  -- GBR core: HDMI RGB888 input demux phase, and the RGB888 output aligned
  -- with the encoder GBR422 *data* (444→422 data is 3 clocks after blanking;
  -- sync tips lead data by 1 at the ADV7393 by design).
  signal s_hdmi_br_phase : std_logic := '0';
  signal s_hdmi_rx_de_d  : std_logic := '0';
  signal s_hdmi_gbr_d1 : t_video_stream_gbr444_30b;
  signal s_hdmi_gbr_d2 : t_video_stream_gbr444_30b;
  signal s_hdmi_gbr    : t_video_stream_gbr444_30b;

  -- Program clock (the video clock in every configuration)
  signal prog_clk : std_logic := '0';
  signal s_prog_data_in : t_program_stream;
  signal s_prog_data_out : t_program_stream;
  signal s_prog_registers : t_spi_ram := (others => (others => '0'));

begin

  -- ========================================================================
  -- PROGRAM BOUNDARY: the selected colourspace's stream becomes the
  -- program's record type and back (identity for that colourspace, never
  -- elaborated for the other).
  -- ========================================================================
  GEN_YUV_PROGRAM_BOUNDARY : if not C_CORE_GBR generate
    s_program_in <= to_program(s_program_in_yuv);
    s_program_out_yuv <= to_yuv444(s_program_out);
  end generate;

  GEN_GBR_PROGRAM_BOUNDARY : if C_CORE_GBR generate
    s_program_in <= to_program(s_program_in_gbr);
    s_program_out_gbr <= to_gbr444(s_program_out);
  end generate;

  GEN_GBR_HDMI_PHASE : if C_CORE_GBR generate
    p_hdmi_br_phase : process(i_hdmi_rx_clk)
    begin
      if rising_edge(i_hdmi_rx_clk) then
        -- Phase tracks the pair grid of the downstream 422 phase logic,
        -- which drops the first sample after AVID rise and pairs from the
        -- second (B) onward: delay the alternation by one clock via a
        -- registered DE so the B slot lands on the sample the converter
        -- treats as first-of-pair. Without this the mux led the converter
        -- grid by one sample and every HDMI-input GBR pair decoded R/B
        -- swapped (vmtest finding VMT-F001), independent of the chip's
        -- DE-to-data phase.
        s_hdmi_rx_de_d <= i_hdmi_rx_de;
        if s_hdmi_rx_de_d = '0' then
          s_hdmi_br_phase <= '0';
        else
          s_hdmi_br_phase <= not s_hdmi_br_phase;
        end if;
      end if;
    end process;
  end generate;

  -- ========================================================================
  -- INPUT GENERATES
  -- ========================================================================
  GEN_SD_HDMI_IN : if C_ENABLE_SD and C_ENABLE_HDMI generate

    vid_clk <= i_hdmi_rx_clk;
    GEN_YUV : if not C_CORE_GBR generate
      s_video_in.y(9 downto 2) <= i_hdmi_rx_d(15 downto 8);
      s_video_in.c(9 downto 2) <= i_hdmi_rx_d(7 downto 0);
      s_video_in.y(1 downto 0) <= i_hdmi_rx_d(23 downto 22);
      s_video_in.c(1 downto 0) <= i_hdmi_rx_d(19 downto 18);
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- RGB444 SDR: R=D[23:16], G=D[15:8], B=D[7:0] → GBR422 (G + B/R on C)
      s_video_in.y(9 downto 2) <= i_hdmi_rx_d(15 downto 8);
      s_video_in.y(1 downto 0) <= "00";
      s_video_in.c(9 downto 2) <= i_hdmi_rx_d(7 downto 0) when s_hdmi_br_phase = '0'
                             else i_hdmi_rx_d(23 downto 16);
      s_video_in.c(1 downto 0) <= "00";
    end generate;
    s_video_in.hsync_n <= i_hdmi_rx_hsync;
    s_video_in.vsync_n <= i_hdmi_rx_vsync;
    s_video_in.avid    <= i_hdmi_rx_de;
    s_video_in.field_n <= '1';
    o_mcu_gpout_clk <= i_hdmi_rx_de;
    i_spi_sdo <= i_hdmi_rx_vsync;

  end generate;

  GEN_HD_HDMI_IN : if C_ENABLE_HD and C_ENABLE_HDMI generate

    vid_clk <= i_hdmi_rx_clk;
    GEN_YUV : if not C_CORE_GBR generate
      s_video_in.y(9 downto 2) <= i_hdmi_rx_d(15 downto 8);
      s_video_in.c(9 downto 2) <= i_hdmi_rx_d(7 downto 0);
      s_video_in.y(1 downto 0) <= i_hdmi_rx_d(23 downto 22);
      s_video_in.c(1 downto 0) <= i_hdmi_rx_d(19 downto 18);
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- RGB444 SDR: R=D[23:16], G=D[15:8], B=D[7:0] → GBR422 (G + B/R on C)
      s_video_in.y(9 downto 2) <= i_hdmi_rx_d(15 downto 8);
      s_video_in.y(1 downto 0) <= "00";
      s_video_in.c(9 downto 2) <= i_hdmi_rx_d(7 downto 0) when s_hdmi_br_phase = '0'
                             else i_hdmi_rx_d(23 downto 16);
      s_video_in.c(1 downto 0) <= "00";
    end generate;
    s_video_in.hsync_n <= i_hdmi_rx_hsync;
    s_video_in.vsync_n <= i_hdmi_rx_vsync;
    s_video_in.avid    <= i_hdmi_rx_de;
    s_video_in.field_n <= '1';
    o_mcu_gpout_clk <= i_hdmi_rx_de;
    i_spi_sdo <= i_hdmi_rx_vsync;

  end generate;

  GEN_SD_ANALOG_IN : if C_ENABLE_SD and C_ENABLE_ANALOG generate

    vid_clk <= i_vid_dec_clk;
    GEN_YUV : if not C_CORE_GBR generate
      s_video_in.y(9 downto 0) <= i_vid_dec_d(9 downto 0);
      s_video_in.c(9 downto 0) <= i_vid_dec_d(19 downto 10);
      s_video_in.hsync_n <= i_vid_dec_hsync;
      s_video_in.vsync_n <= i_vid_dec_vsync;
      s_video_in.avid    <= i_vid_dec_field_de;
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= i_vid_dec_field_de;
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- ADV7181C 12-bit DDR RGB → GBR444 program interface (no 422 round-trip)
      adv7181c_rgb_ddr_to_gbr444_inst : entity work.adv7181c_rgb_ddr_to_gbr444
        port map(
          llc       => i_vid_dec_clk,
          i_p19_8   => i_vid_dec_d(19 downto 8),
          i_hsync_n => i_vid_dec_hsync,
          i_vsync_n => i_vid_dec_vsync,
          i_avid    => i_vid_dec_field_de,
          i_field_n => '1',
          o_data    => s_program_in_gbr
        );
      -- Keep s_video_in tied for unused HDMI-shaped nets in Dual encoder path
      s_video_in.y <= (others => '0');
      s_video_in.c <= (others => '0');
      s_video_in.hsync_n <= '1';
      s_video_in.vsync_n <= '1';
      s_video_in.avid <= '0';
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= s_program_in.avid;  -- DE via DDR unpack (line-rate AVID)
    end generate;
    i_spi_sdo <= i_vid_dec_vsync;

  end generate;

  GEN_HD_ANALOG_IN : if C_ENABLE_HD and C_ENABLE_ANALOG generate

    vid_clk <= i_vid_dec_clk;
    GEN_YUV : if not C_CORE_GBR generate
      s_video_in.y(9 downto 0) <= i_vid_dec_d(9 downto 0);
      s_video_in.c(9 downto 0) <= i_vid_dec_d(19 downto 10);
      s_video_in.hsync_n <= i_vid_dec_hsync;
      s_video_in.vsync_n <= i_vid_dec_vsync;
      s_video_in.avid    <= i_vid_dec_field_de;
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= i_vid_dec_field_de;
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- ADV7181C 12-bit DDR RGB → GBR444 program interface (no 422 round-trip)
      adv7181c_rgb_ddr_to_gbr444_inst : entity work.adv7181c_rgb_ddr_to_gbr444
        port map(
          llc       => i_vid_dec_clk,
          i_p19_8   => i_vid_dec_d(19 downto 8),
          i_hsync_n => i_vid_dec_hsync,
          i_vsync_n => i_vid_dec_vsync,
          i_avid    => i_vid_dec_field_de,
          i_field_n => '1',
          o_data    => s_program_in_gbr
        );
      -- Keep s_video_in tied for unused HDMI-shaped nets in Dual encoder path
      s_video_in.y <= (others => '0');
      s_video_in.c <= (others => '0');
      s_video_in.hsync_n <= '1';
      s_video_in.vsync_n <= '1';
      s_video_in.avid <= '0';
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= s_program_in.avid;  -- DE via DDR unpack (line-rate AVID)
    end generate;
    i_spi_sdo <= i_vid_dec_vsync;

  end generate;

  GEN_SD_DUAL_IN : if C_ENABLE_SD and C_ENABLE_DUAL generate

    pll_inst : entity work.sd_video_clk_pll_2x
    port map(
      i_clk    => i_hdmi_rx_clk,
      o_clk    => o_vid_enc_clk,
      i_resetb => '1',
      i_bypass => '0'
    );

    -- Dual mode passthrough: HDMI RX -> Analog Encoder.
    -- This is the only path in the bitstream that may reference the HDMI
    -- receiver's blanking signals (HSYNC/VSYNC). YUV: DE remains unused.
    -- GBR: DE clocks the B/R phase for the GBR422 C bus.
    GEN_YUV : if not C_CORE_GBR generate
      o_vid_enc_d(15 downto 8) <= i_hdmi_rx_d(15 downto 8);
      o_vid_enc_d(7 downto 0) <= i_hdmi_rx_d(7 downto 0);
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- Dual: HDMI RGB888 → encoder GBR422 (G on Y; B/R alternate on C)
      o_vid_enc_d(15 downto 8) <= i_hdmi_rx_d(15 downto 8);  -- G
      o_vid_enc_d(7 downto 0)  <= i_hdmi_rx_d(7 downto 0) when s_hdmi_br_phase = '0'
                              else i_hdmi_rx_d(23 downto 16);  -- B then R
    end generate;
    o_vid_enc_hsync <= not i_hdmi_rx_hsync;
    o_vid_enc_vsync <= not i_hdmi_rx_vsync;

    vid_clk <= i_vid_dec_clk;
    GEN_YUV_IN : if not C_CORE_GBR generate
      s_video_in.y(9 downto 0) <= i_vid_dec_d(9 downto 0);
      s_video_in.c(9 downto 0) <= i_vid_dec_d(19 downto 10);
      s_video_in.hsync_n <= i_vid_dec_hsync;
      s_video_in.vsync_n <= i_vid_dec_vsync;
      s_video_in.avid    <= i_vid_dec_field_de;
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= i_vid_dec_field_de;
    end generate;
    GEN_GBR_IN : if C_CORE_GBR generate
      -- ADV7181C 12-bit DDR RGB → GBR444 program interface (no 422 round-trip)
      adv7181c_rgb_ddr_to_gbr444_inst : entity work.adv7181c_rgb_ddr_to_gbr444
        port map(
          llc       => i_vid_dec_clk,
          i_p19_8   => i_vid_dec_d(19 downto 8),
          i_hsync_n => i_vid_dec_hsync,
          i_vsync_n => i_vid_dec_vsync,
          i_avid    => i_vid_dec_field_de,
          i_field_n => '1',
          o_data    => s_program_in_gbr
        );
      -- Keep s_video_in tied for unused HDMI-shaped nets in Dual encoder path
      s_video_in.y <= (others => '0');
      s_video_in.c <= (others => '0');
      s_video_in.hsync_n <= '1';
      s_video_in.vsync_n <= '1';
      s_video_in.avid <= '0';
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= s_program_in.avid;  -- DE via DDR unpack (line-rate AVID)
    end generate;
    i_spi_sdo <= i_vid_dec_vsync;

  end generate;

  GEN_HD_DUAL_IN : if C_ENABLE_HD and C_ENABLE_DUAL generate

    o_vid_enc_clk <= i_hdmi_rx_clk;
    GEN_YUV : if not C_CORE_GBR generate
      o_vid_enc_d(15 downto 8) <= i_hdmi_rx_d(15 downto 8);
      o_vid_enc_d(7 downto 0) <= i_hdmi_rx_d(7 downto 0);
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- Dual: HDMI RGB888 → encoder GBR422 (G on Y; B/R alternate on C)
      o_vid_enc_d(15 downto 8) <= i_hdmi_rx_d(15 downto 8);  -- G
      o_vid_enc_d(7 downto 0)  <= i_hdmi_rx_d(7 downto 0) when s_hdmi_br_phase = '0'
                              else i_hdmi_rx_d(23 downto 16);  -- B then R
    end generate;
    o_vid_enc_hsync <= not i_hdmi_rx_hsync;
    o_vid_enc_vsync <= not i_hdmi_rx_vsync;

    vid_clk <= i_vid_dec_clk;
    GEN_YUV_IN : if not C_CORE_GBR generate
      s_video_in.y(9 downto 0) <= i_vid_dec_d(9 downto 0);
      s_video_in.c(9 downto 0) <= i_vid_dec_d(19 downto 10);
      s_video_in.hsync_n <= i_vid_dec_hsync;
      s_video_in.vsync_n <= i_vid_dec_vsync;
      s_video_in.avid    <= i_vid_dec_field_de;
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= i_vid_dec_field_de;
    end generate;
    GEN_GBR_IN : if C_CORE_GBR generate
      -- ADV7181C 12-bit DDR RGB → GBR444 program interface (no 422 round-trip)
      adv7181c_rgb_ddr_to_gbr444_inst : entity work.adv7181c_rgb_ddr_to_gbr444
        port map(
          llc       => i_vid_dec_clk,
          i_p19_8   => i_vid_dec_d(19 downto 8),
          i_hsync_n => i_vid_dec_hsync,
          i_vsync_n => i_vid_dec_vsync,
          i_avid    => i_vid_dec_field_de,
          i_field_n => '1',
          o_data    => s_program_in_gbr
        );
      -- Keep s_video_in tied for unused HDMI-shaped nets in Dual encoder path
      s_video_in.y <= (others => '0');
      s_video_in.c <= (others => '0');
      s_video_in.hsync_n <= '1';
      s_video_in.vsync_n <= '1';
      s_video_in.avid <= '0';
      s_video_in.field_n <= '1';
      o_mcu_gpout_clk <= s_program_in.avid;  -- DE via DDR unpack (line-rate AVID)
    end generate;
    i_spi_sdo <= i_vid_dec_vsync;

  end generate;

  -- ========================================================================
  -- STANDALONE INPUT GENERATES
  -- ========================================================================
  -- Standalone bitstreams take only the pixel *clock* from the ADV7181C: the
  -- decoder runs as master PLL with no input, so the FPGA owns frame timing.
  --
  -- Sync comes from video_sync_generator free-running on vid_clk, never from
  -- i_vid_dec_hsync/vsync/field_de.  The decoder's shared FIELD/DE pin is
  -- programmed as FIELD (see adv7181c cp_configure), which is a field-rate
  -- square wave when interlaced and a constant for every progressive
  -- standard.  Wiring that to AVID leaves progressive standalone with no
  -- active-video gate at all, and since AVID gates the program output and
  -- the blanking stage, the ADV7513 receives blanking level for the whole
  -- frame: the 480p/576p/720p/1080p "standalone is black" family of bugs.
  -- The GBR core still takes its pixels through the DDR RGB unpack (LLC
  -- rising/falling halves carry R and GB); the YUV core feeds the program
  -- black with the free-running sync.
  --
  -- video_sync_generator drives hsync/vsync HIGH for the duration of the
  -- sync pulse in all 15 formats (see video_sync_pkg), so invert here for
  -- the active-low stream nets.  AVID is already active-high and is derived
  -- from per-format geometry rather than the pulse tables.

  GEN_SD_STANDALONE_IN : if C_ENABLE_SD and C_ENABLE_STANDALONE generate
    -- vid_clk is always the ADV7181C LLC pin (no fabric clock mux). Firmware
    -- programs LLC = pixel rate (13.5 MHz interlaced, 27 MHz ED). Encoder
    -- 27 MHz comes from LLC directly on ED, or from a 2x PLL on interlaced.
    -- HIL: any mux on vid_clk blanked YUV 480p/576p even when the selected
    -- source was LLC.
    signal s_clk_2x : std_logic;
    signal s_ddr_unpacked : t_video_stream_gbr444_30b;
  begin
    s_ed_progressive <= '1' when (s_video_timing_id = C_480P
                               or s_video_timing_id = C_576P)
                        else '0';

    pll_inst : entity work.sd_video_clk_pll_2x
    port map(
      i_clk    => i_vid_dec_clk,
      o_clk    => s_clk_2x,
      i_resetb => '1',
      i_bypass => '0'
    );

    vid_clk <= i_vid_dec_clk;
    -- Glitch-free 2:1 mux between the 2x PLL output (interlaced SD, 13.5 MHz
    -- LLC) and LLC itself (ED progressive, 27 MHz). The two sources are
    -- asynchronous and the select (reg 8) changes on HSYNC; a plain when/else
    -- can emit runt pulses on the encoder clock (plan defect L3).
    enc_clk_mux : entity work.glitch_free_clock_mux
      port map(
        i_clk_a => s_clk_2x,
        i_clk_b => i_vid_dec_clk,
        i_sel   => s_ed_progressive,
        o_clk   => s_sd_standalone_clk_27_pll
      );

    GEN_GBR : if C_CORE_GBR generate
      -- ADV7181C 12-bit DDR RGB → GBR444 program interface (no 422 round-trip)
      adv7181c_rgb_ddr_to_gbr444_inst : entity work.adv7181c_rgb_ddr_to_gbr444
        port map(
          llc       => i_vid_dec_clk,
          i_p19_8   => i_vid_dec_d(19 downto 8),
          i_hsync_n => i_vid_dec_hsync,
          i_vsync_n => i_vid_dec_vsync,
          i_avid    => i_vid_dec_field_de,
          i_field_n => '1',
          o_data    => s_ddr_unpacked
        );
      s_program_in_gbr.g <= s_ddr_unpacked.g;
      s_program_in_gbr.b <= s_ddr_unpacked.b;
      s_program_in_gbr.r <= s_ddr_unpacked.r;
      s_program_in_gbr.hsync_n <= not s_o_hsync;
      s_program_in_gbr.vsync_n <= not s_o_vsync;
      s_program_in_gbr.avid    <= s_o_avid;
      s_program_in_gbr.field_n <= '1';
      o_mcu_gpout_clk <= s_program_in.avid;
    end generate;
    GEN_YUV : if not C_CORE_GBR generate
      o_mcu_gpout_clk <= s_o_avid;
    end generate;

    -- Decoder pads unused for program pixels in standalone (freerun owns
    -- timing). Keep s_video_in tied off.
    s_video_in.y <= (others => '0');
    s_video_in.c <= (others => '0');
    s_video_in.hsync_n <= '1';
    s_video_in.vsync_n <= '1';
    s_video_in.avid <= '0';
    s_video_in.field_n <= '1';
    i_spi_sdo <= i_vid_dec_vsync;
  end generate;

  GEN_HD_STANDALONE_IN : if C_ENABLE_HD and C_ENABLE_STANDALONE generate
    signal s_ddr_unpacked : t_video_stream_gbr444_30b;
  begin
    vid_clk <= i_vid_dec_clk;

    GEN_GBR : if C_CORE_GBR generate
      -- ADV7181C 12-bit DDR RGB → GBR444 program interface (no 422 round-trip)
      adv7181c_rgb_ddr_to_gbr444_inst : entity work.adv7181c_rgb_ddr_to_gbr444
        port map(
          llc       => i_vid_dec_clk,
          i_p19_8   => i_vid_dec_d(19 downto 8),
          i_hsync_n => i_vid_dec_hsync,
          i_vsync_n => i_vid_dec_vsync,
          i_avid    => i_vid_dec_field_de,
          i_field_n => '1',
          o_data    => s_ddr_unpacked
        );
      s_program_in_gbr.g <= s_ddr_unpacked.g;
      s_program_in_gbr.b <= s_ddr_unpacked.b;
      s_program_in_gbr.r <= s_ddr_unpacked.r;
      s_program_in_gbr.hsync_n <= not s_o_hsync;
      s_program_in_gbr.vsync_n <= not s_o_vsync;
      s_program_in_gbr.avid    <= s_o_avid;
      s_program_in_gbr.field_n <= '1';
      o_mcu_gpout_clk <= s_program_in.avid;
    end generate;
    GEN_YUV : if not C_CORE_GBR generate
      o_mcu_gpout_clk <= s_o_avid;
    end generate;

    s_video_in.y <= (others => '0');
    s_video_in.c <= (others => '0');
    s_video_in.hsync_n <= '1';
    s_video_in.vsync_n <= '1';
    s_video_in.avid <= '0';
    s_video_in.field_n <= '1';
    i_spi_sdo <= i_vid_dec_vsync;
  end generate;

  -- ========================================================================
  -- SYNC ROUTING: HDMI RX -> DECODER EXT SYNC INPUTS
  -- ========================================================================
  -- Forward HDMI receiver sync to the decoder EXT sync inputs.  Firmware
  -- configures the decoder to use these pins only in dual routing mode;
  -- analog, HDMI, and standalone modes ignore them. Dual delays the
  -- forwarded sync by timing-dependent LLC so DE tracks the pipeline lag.
  GEN_DUAL_EXT_SYNC : if C_ENABLE_DUAL generate
    -- vid_clk side: hold the shadowed timing id (0x08) and H Phase In (0x0B)
    -- and toggle on every change. Both come from the HSYNC shadow latch, so
    -- two changes are at least a line apart and the held value is stable
    -- for the whole crossing.
    p_dual_cfg_vid : process (vid_clk)
      variable v_cfg : std_logic_vector(10 downto 0);
    begin
      if rising_edge(vid_clk) then
        v_cfg := s_spi_ram_d(8)(3 downto 0) & s_spi_ram_d(11)(6 downto 0);
        if v_cfg /= s_dual_cfg_vid then
          s_dual_cfg_vid     <= v_cfg;
          s_dual_cfg_tgl_vid <= not s_dual_cfg_tgl_vid;
        end if;
      end if;
    end process;

    -- i_hdmi_rx_clk side: two-flop synchroniser on the toggle, capture the
    -- held value on its edge.
    p_dual_cfg_rx : process (i_hdmi_rx_clk)
    begin
      if rising_edge(i_hdmi_rx_clk) then
        s_dual_cfg_tgl_s1 <= s_dual_cfg_tgl_vid;
        s_dual_cfg_tgl_s2 <= s_dual_cfg_tgl_s1;
        s_dual_cfg_tgl_s3 <= s_dual_cfg_tgl_s2;
        if s_dual_cfg_tgl_s2 /= s_dual_cfg_tgl_s3 then
          s_dual_cfg_rx <= s_dual_cfg_vid;
        end if;
      end if;
    end process;

    s_dual_ext_sync_delay <= dual_ext_sync_delay_total(
      s_dual_cfg_rx(10 downto 7),
      "000" & s_dual_cfg_rx(6 downto 0)
    );
    dual_sync_delay_inst : entity work.dual_sync_delay
      port map(
        clk          => i_hdmi_rx_clk,
        i_delay_clks => s_dual_ext_sync_delay,
        i_hsync      => i_hdmi_rx_hsync,
        i_vsync      => i_hdmi_rx_vsync,
        o_hsync      => o_vid_dec_hsync_in,
        o_vsync      => o_vid_dec_vsync_in
      );
  end generate;
  GEN_NO_DUAL_EXT_SYNC : if (not C_ENABLE_DUAL) and (not C_ENABLE_STANDALONE) generate
    o_vid_dec_hsync_in <= i_hdmi_rx_hsync;
    o_vid_dec_vsync_in <= i_hdmi_rx_vsync;
  end generate;
  -- Standalone: the decoder is a clock generator only and firmware points
  -- its sync detector at these pins; hold them idle so the CP PLL has no
  -- sync to lock to and free-runs on the crystal divisor whatever is
  -- plugged into the analog or HDMI inputs (plan L5, 2026-09-27).
  GEN_STANDALONE_EXT_SYNC : if C_ENABLE_STANDALONE generate
    o_vid_dec_hsync_in <= '1';
    o_vid_dec_vsync_in <= '1';
  end generate;

  -- ========================================================================
  -- PROGRAM INPUT (the part of the input path that depends on the colourspace)
  -- ========================================================================
  -- YUV, standalone: freerun sync drives program_in directly (no 422→444
  -- round-trip). HIL: YUV ED stayed DE-unlocked (flat black, not
  -- blanking-teal) with Style-1 matching RGB while interlaced passed; the
  -- converter path is the YUV-only difference vs working GBR ED.
  GEN_YUV_STANDALONE_PROG_IN : if (not C_CORE_GBR) and C_ENABLE_STANDALONE generate
  begin
    s_program_in_yuv.y <= (others => '0');
    s_program_in_yuv.u <= std_logic_vector(to_unsigned(512, 10));
    s_program_in_yuv.v <= std_logic_vector(to_unsigned(512, 10));
    s_program_in_yuv.hsync_n <= not s_o_hsync;
    s_program_in_yuv.vsync_n <= not s_o_vsync;
    s_program_in_yuv.avid    <= s_o_avid;
    s_program_in_yuv.field_n <= '1';
  end generate;

  -- YUV, every input routing: the 20-bit bus unpacked to the program record.
  GEN_YUV_EXTERNAL_PROG_IN : if (not C_CORE_GBR) and (not C_ENABLE_STANDALONE) generate
    yuv422_20b_to_yuv444_30b_inst : entity work.yuv422_20b_to_yuv444_30b
      port map(
        clk => vid_clk,
        i_data => s_video_in,
        o_data => s_program_in_yuv
      );
  end generate;

  -- GBR, HDMI in: the demuxed GBR422 bus unpacked to the program record
  -- (analog, dual and standalone take the DDR unpack in their generates).
  GEN_GBR_HDMI_TO_PROGRAM : if C_CORE_GBR and C_ENABLE_HDMI generate
    gbr422_20b_to_gbr444_30b_inst : entity work.gbr422_20b_to_gbr444_30b
      port map(
        clk => vid_clk,
        i_data => s_video_in,
        o_data => s_program_in_gbr
      );
  end generate;

  -- SPI register RAM: written by the MCU over SPI, read by the HSYNC shadow
  -- latch below (write-only from the host side since OD8, 2026-09-26).
  process (vid_clk)
  begin
    if rising_edge(vid_clk) then
      -- Write has priority
      if s_spi_wr_en = '1' then
        s_spi_ram(to_integer(s_spi_addr)) <= s_spi_dout;
      end if;
    end if;
  end process;

  spi_peripheral_inst : entity work.spi_peripheral
    generic map(
      G_DATA_WIDTH => C_SPI_TRANSFER_DATA_BITS,
      G_ADDR_WIDTH => C_SPI_TRANSFER_ADDR_WIDTH,
      G_CPOL => '0',
      G_CPHA => '0'
    )
    port map(
      clk => vid_clk,
      sck => i_spi_sck,
      sdi => i_spi_sdi,
      cs_n => i_spi_cs_n,
      dout => s_spi_dout,
      wr_en => s_spi_wr_en,
      addr => s_spi_addr
    );

  process (vid_clk)
  begin
    if rising_edge(vid_clk) then
      s_hsync_n_d <= s_program_in.hsync_n;
    end if;
  end process;

  s_hsync_n_event <= s_hsync_n_d and not s_program_in.hsync_n;

  -- Latch MCU SPI writes into shadow RAM once per line.
  -- 0x00-0x08: program-visible (per-line modulation + timing_id).
  -- 0x09 phase_advance: latched on the same HSYNC edge into a core-only
  -- register so Sync Out never pairs a new advance with a stale format.
  --
  -- Shadowing timing_id stays safe in standalone even though the HSYNC that
  -- clocks the shadow is now generated *from* timing_id: the generator keeps
  -- pulsing on the previous format, so a new id lands on the next line edge
  -- and the format switches one line later rather than deadlocking.
  GEN_SHADOW_RAM_HSYNC : process (vid_clk)
  begin
    if rising_edge(vid_clk) then
      if s_hsync_n_event = '1' then
        for i in 0 to 11 loop
          s_spi_ram_d(i) <= s_spi_ram(i);
        end loop;
      end if;
    end if;
  end process;

  s_video_timing_id <= s_spi_ram_d(8)(3 downto 0);

  -- ========================================================================
  -- PROGRAM CLOCK
  -- ========================================================================
  -- The program runs on the video clock in every configuration. (An HD
  -- decimated program clock with PLL dividers existed as a never-taken
  -- generate until 2026-09-25; the divisor constant was 1 in all eight
  -- packages. Plan Stage 5 item 2.)
  prog_clk <= vid_clk;
  s_prog_data_in <= s_program_in;
  s_program_out <= s_prog_data_out;
  s_prog_registers <= s_spi_ram_d;

  program_top_inst : entity work.program_top
    port map(
      clk => prog_clk,
      registers_in => s_prog_registers,
      data_in => s_prog_data_in,
      data_out => s_prog_data_out
    );

  -- ========================================================================
  -- 4:2:2 PHASE ANCHOR
  -- ========================================================================
  -- The ADV7513 (DE from HSYNC) and the ADV7393 count Cb/Cr pairs from HSYNC.
  -- The packers below take their phase from the program's output hsync and
  -- this parity: the distance from hsync_n falling to avid rising on the
  -- program INPUT, which the core owns. A program whose avid is held high,
  -- or leaves an odd number of clocks off its hsync, used to swap Cb and Cr
  -- (a 180-degree hue turn on camera video, also at mix 0; Discord
  -- 2026-12-16/19, Combing, Flock and ~260 library programs in simulation).
  p_hsync_avid_parity : process (vid_clk)
  begin
    if rising_edge(vid_clk) then
      s_in_hs_prev <= s_program_in.hsync_n;
      s_in_av_prev <= s_program_in.avid;
      if s_program_in.hsync_n = '0' and s_in_hs_prev = '1' then
        s_in_hs_dist_lsb <= '1';  -- distance of the next pixel
      else
        s_in_hs_dist_lsb <= not s_in_hs_dist_lsb;
      end if;
      if s_program_in.avid = '1' and s_in_av_prev = '0' then
        s_hsync_avid_parity <= s_in_hs_dist_lsb;
      end if;
    end if;
  end process;

  -- ========================================================================
  -- PROGRAM OUTPUT: blanking, then the 4:4:4 to 4:2:2 packer onto the bus
  -- ========================================================================
  GEN_YUV_OUT : if not C_CORE_GBR generate
    yuv444_30b_blanking_inst : entity work.yuv444_30b_blanking
      port map(
        clk => vid_clk,
        data_in => s_program_out_yuv,
        data_out => s_blanking_out_yuv
      );

    yuv444_30b_to_yuv422_20b_inst : entity work.yuv444_30b_to_yuv422_20b
      generic map(
        G_HSYNC_PHASE => true
      )
      port map(
        clk => vid_clk,
        i_data => s_blanking_out_yuv,
        o_data => s_video_out,
        i_hsync_avid_parity => s_hsync_avid_parity
      );

    GEN_HDMI_CB_FIRST_422 : if C_ENABLE_SD and C_HDMI_TX_422_STYLE3
      and C_HDMI_STYLE3_CB_FIRST generate
      yuv444_30b_to_yuv422_hdmi_inst : entity work.yuv444_30b_to_yuv422_20b
        generic map(
          G_CB_FIRST    => true,
          G_HSYNC_PHASE => true
        )
        port map(
          clk => vid_clk,
          i_data => s_blanking_out_yuv,
          o_data => s_video_out_hdmi,
          i_hsync_avid_parity => s_hsync_avid_parity
        );
    end generate;

    -- GBR-style 2-cycle align of blanking YUV444 for ED HDMI (co-timed H/V).
    p_hdmi_444_align : process (vid_clk)
    begin
      if rising_edge(vid_clk) then
        s_hdmi_444_d1 <= s_blanking_out_yuv;
        s_hdmi_444_d2 <= s_hdmi_444_d1;
        s_hdmi_444    <= s_hdmi_444_d2;
      end if;
    end process;
  end generate;

  GEN_GBR_OUT : if C_CORE_GBR generate
    gbr444_30b_blanking_inst : entity work.gbr444_30b_blanking
      port map(
        clk => vid_clk,
        data_in => s_program_out_gbr,
        data_out => s_blanking_out_gbr
      );

    gbr444_30b_to_gbr422_20b_inst : entity work.gbr444_30b_to_gbr422_20b
      generic map(
        G_HSYNC_PHASE => true
      )
      port map(
        clk => vid_clk,
        i_data => s_blanking_out_gbr,
        o_data => s_video_out,
        i_hsync_avid_parity => s_hsync_avid_parity
      );

    p_hdmi_align : process(vid_clk)
    begin
      if rising_edge(vid_clk) then
        s_hdmi_gbr_d1 <= s_blanking_out_gbr;
        s_hdmi_gbr_d2 <= s_hdmi_gbr_d1;
        s_hdmi_gbr    <= s_hdmi_gbr_d2;
      end if;
    end process;
  end generate;

  -- ========================================================================
  -- SYNC OUTPUT — program-input reference on vid_clk (dual + non-dual)
  -- ========================================================================
  s_sync_clk           <= vid_clk;
  s_sync_ref_hsync_n   <= s_program_in.hsync_n;
  s_sync_ref_vsync_n   <= s_program_in.vsync_n;

  p_sync_out_regs : process (vid_clk)
  begin
    if rising_edge(vid_clk) then
      s_sync_timing_id <= s_video_timing_id;
      s_sync_half_rate <= s_spi_ram_d(8)(5 downto 4);
      s_sync_phase_advance <= resize(
        sync_out_phase_advance_clks(s_spi_ram_d(9), C_SYNC_POST_CLKS, s_spi_ram_d(10)),
        C_VIDEO_SYNC_DATA_WIDTH
      );
    end if;
  end process;

  -- Field for the Sync Out seed (R8, 2026-09-28): every configuration uses
  -- the generator's own quarter-line classifier on the reference VS START
  -- (G_FIELD_FROM_HSYNC). The SD configurations used video_field_detector on
  -- the active-low reference, i.e. on the VS END edge; the ADV7181C ends its
  -- VS with the opposite H-position convention to the start, so the field
  -- label was inverted and Sync Out carried the other field's vertical sync,
  -- half a line late, on every locked SD field (bench, PAL composite through
  -- a T: V +52 us against H +20 us). ref_field_n is tied high: unused when
  -- G_FIELD_FROM_HSYNC is true.
  s_sync_field_n <= '1';

  -- Half-width 1080p runs on the free-running standalone generator only.
  -- Adopting an analog-in (or HDMI-in) reference at 1080p50 / 59.94 / 60
  -- stays off until it has passed on the bench (Lars, 2026-12-17): the
  -- half-width fsync seeds are not calibrated and the ADV7181C cannot make a
  -- 960-wide DE. Only hd_standalone sets C_ENABLE_HALF_WIDTH; this refuses a
  -- core config that would lock the half-width generator to a reference.
  assert not (C_ENABLE_HALF_WIDTH and not C_ENABLE_STANDALONE)
    report "core_top: C_ENABLE_HALF_WIDTH needs a standalone config (half-width reference adoption is gated off)"
    severity failure;

  sync_out_gen : entity work.video_sync_generator
    generic map(
      G_LOCK_TO_REF   => not C_ENABLE_STANDALONE,
      G_PHASE_ADVANCE => true,
      G_FIELD_FROM_HSYNC => true,
      G_HALF_WIDTH    => C_ENABLE_HALF_WIDTH
    )
    port map(
      clk                => s_sync_clk,
      ref_hsync          => s_sync_ref_hsync_n,
      ref_vsync          => s_sync_ref_vsync_n,
      ref_field_n        => s_sync_field_n,
      timing             => s_sync_timing_id,
      half_rate          => s_sync_half_rate,
      phase_advance_clks => s_sync_phase_advance,
      trisync_p          => s_o_trisync_out_p,
      trisync_n          => s_o_trisync_out_n,
      hsync              => s_o_hsync,
      vsync              => s_o_vsync,
      avid               => s_o_avid
    );

  o_vid_sync_out_p <= s_o_trisync_out_p;
  o_vid_sync_out_n <= s_o_trisync_out_n;

  -- ========================================================================
  -- SD YUV HDMI TX (YUV core only; the GBR core drives RGB888 per routing below)
  -- ========================================================================
  -- Default: Style-1 8-bit limited Y|Cb|Cr + 2-cycle H/V align (standalone,
  -- HDMI-in). Analog-in/dual: Style-3 10-bit Y|C 422 from s_video_out — same
  -- digital bus as ADV7393 (C_HDMI_TX_422_STYLE3). Firmware matches Style-1
  -- or Style-3 + Table 59 CSC → RGB per variant.
  GEN_SD_HDMI_TX_STYLE1 : if (not C_CORE_GBR) and C_ENABLE_SD generate
    signal s_hdmi_y8 : unsigned(7 downto 0);
    signal s_hdmi_u8 : unsigned(7 downto 0);
    signal s_hdmi_v8 : unsigned(7 downto 0);
  begin
    GEN_HDMI_TX_422 : if C_HDMI_TX_422_STYLE3 generate
      -- sd_analog: Cr-first s_video_out (encoder-identical), full-range optional.
      -- sd_dual: Cb-first s_video_out_hdmi + limited for Table 59 CSC.
      -- 422 packer sync leads Y/C by 1 clk — register Y/C only; H/V stay
      -- combinatorial from the packer (co-register breaks Cb/Cr DE phase).
      signal s_hdmi422_src : t_video_stream_yuv422_20b;
      signal s_hdmi422_y8 : unsigned(7 downto 0);
      signal s_hdmi422_c8 : unsigned(7 downto 0);
      -- 50-stage FF shift exploded Yosys opt / Howler SD LC. BRAM delay
      -- (variable_delay_u: programmed + 2 pipeline) keeps the same 50 clks.
      signal s_pal_hdmi_yc : unsigned(15 downto 0);
      signal s_pal_hdmi_yc_dly : unsigned(15 downto 0);
      signal s_hdmi422_y8_tx : unsigned(7 downto 0);
      signal s_hdmi422_c8_tx : unsigned(7 downto 0);
      type t_pal_hdmi_hv_dly is array (0 to C_PAL_HDMI_STYLE3_DE_LEAD_CLKS - 1)
        of std_logic;
      signal s_pal_hdmi_hs_dly : t_pal_hdmi_hv_dly := (others => '0');
      signal s_pal_hdmi_vs_dly : t_pal_hdmi_hv_dly := (others => '0');
    begin
      s_hdmi422_src <= s_video_out_hdmi when C_HDMI_STYLE3_CB_FIRST else
        s_video_out;

      p_hdmi422_style3 : process (vid_clk)
        variable v_y8 : unsigned(7 downto 0);
        variable v_c8 : unsigned(7 downto 0);
      begin
        if rising_edge(vid_clk) then
          v_y8 := unsigned(s_hdmi422_src.y(9 downto 2));
          v_c8 := unsigned(s_hdmi422_src.c(9 downto 2));
          if C_HDMI_TX_LIMITED then
            s_hdmi422_y8 <= yuv_y_to_limited(v_y8);
            s_hdmi422_c8 <= yuv_c_to_limited(v_c8);
          else
            s_hdmi422_y8 <= v_y8;
            s_hdmi422_c8 <= v_c8;
          end if;
          s_pal_hdmi_hs_dly(0) <= s_o_hsync;
          s_pal_hdmi_vs_dly(0) <= s_o_vsync;
          for i in 1 to C_PAL_HDMI_STYLE3_DE_LEAD_CLKS - 1 loop
            s_pal_hdmi_hs_dly(i) <= s_pal_hdmi_hs_dly(i - 1);
            s_pal_hdmi_vs_dly(i) <= s_pal_hdmi_vs_dly(i - 1);
          end loop;
        end if;
      end process;

      s_pal_hdmi_yc <= s_hdmi422_y8 & s_hdmi422_c8;
      u_pal_hdmi_align : entity work.variable_delay_u
        generic map (
          G_WIDTH => 16,
          G_DEPTH => 6
        )
        port map (
          clk    => vid_clk,
          enable => '1',
          delay  => to_unsigned(C_PAL_HDMI_PIXEL_ALIGN_CLKS - 2, 6),
          a      => s_pal_hdmi_yc,
          result => s_pal_hdmi_yc_dly,
          valid  => open
        );

      -- PAL: delay pixels 50 clks so they meet generator H/V (fsync 38
      -- + front porch 12). NTSC stays on the 1-clk Style-3 register.
      s_hdmi422_y8_tx <= s_pal_hdmi_yc_dly(15 downto 8)
        when s_sync_timing_id = C_PAL else s_hdmi422_y8;
      s_hdmi422_c8_tx <= s_pal_hdmi_yc_dly(7 downto 0)
        when s_sync_timing_id = C_PAL else s_hdmi422_c8;

      o_hdmi_tx_d(23 downto 16) <= std_logic_vector(s_hdmi422_y8_tx);
      o_hdmi_tx_d(15 downto 8) <= std_logic_vector(s_hdmi422_c8_tx);
      o_hdmi_tx_d(7 downto 0) <= x"00";
      -- Analog In PAL: decoder HS/VS have no CEA 576i half-line. ADV7513
      -- can report 576i (0x3F) while sinks still say no signal. Use the
      -- genlocked sync generator (timing id 8, 864/625 + field offset)
      -- for HDMI H/V only. NTSC keeps stream sync. Encoder stays on
      -- decoder HS/VS (PAL CVBS is good).
      -- PAL H/V delayed 12 clks (NTSC 0x35+2 = 8 px was not enough on
      -- 576i). Encoder stays on decoder sync.
      o_hdmi_tx_hsync <=
        s_pal_hdmi_hs_dly(C_PAL_HDMI_STYLE3_DE_LEAD_CLKS - 1)
        when s_sync_timing_id = C_PAL else s_hdmi422_src.hsync_n;
      o_hdmi_tx_vsync <=
        s_pal_hdmi_vs_dly(C_PAL_HDMI_STYLE3_DE_LEAD_CLKS - 1)
        when s_sync_timing_id = C_PAL else s_hdmi422_src.vsync_n;
      o_hdmi_tx_clk <= not vid_clk;
    end generate;

    GEN_HDMI_TX_STYLE1 : if not C_HDMI_TX_422_STYLE3 generate
      s_hdmi_y8 <= yuv_y_to_limited(unsigned(s_hdmi_444.y(9 downto 2)));
      s_hdmi_u8 <= yuv_c_to_limited(unsigned(s_hdmi_444.u(9 downto 2)));
      s_hdmi_v8 <= yuv_c_to_limited(unsigned(s_hdmi_444.v(9 downto 2)));

      GEN_HDMI_CBCR_SWAP : if C_HDMI_STYLE1_CBCR_SWAP generate
        o_hdmi_tx_d <= std_logic_vector(s_hdmi_y8)
          & std_logic_vector(s_hdmi_v8)
          & std_logic_vector(s_hdmi_u8);
      end generate;

      GEN_HDMI_CBCR_NORMAL : if not C_HDMI_STYLE1_CBCR_SWAP generate
        o_hdmi_tx_d <= std_logic_vector(s_hdmi_y8)
          & std_logic_vector(s_hdmi_u8)
          & std_logic_vector(s_hdmi_v8);
      end generate;

      o_hdmi_tx_hsync <= s_hdmi_444.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_444.vsync_n;
      o_hdmi_tx_clk <= not vid_clk;
    end generate;
  end generate;

  -- ========================================================================
  -- OUTPUT GENERATES
  -- ========================================================================
  -- The encoder takes the 20-bit bus in both cores. The HDMI transmitter
  -- takes Style-3 4:2:2 from the bus in the YUV core at HD (SD is the
  -- generate above) and aligned RGB888 from the GBR core everywhere.

  GEN_SD_HDMI_OUT : if C_ENABLE_SD and C_ENABLE_HDMI generate

    o_vid_enc_d(15 downto 8) <= s_video_out.y(9 downto 2);
    o_vid_enc_d(7 downto 0) <= s_video_out.c(9 downto 2);
    o_vid_enc_hsync <= not s_video_out.hsync_n;
    o_vid_enc_vsync <= not s_video_out.vsync_n;

    pll_inst : entity work.sd_video_clk_pll_2x
    port map(
      i_clk    => vid_clk,
      o_clk    => o_vid_enc_clk,
      i_resetb => '1',
      i_bypass => '0'
    );

    GEN_GBR : if C_CORE_GBR generate
      -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
      o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
      o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
      o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
      o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
      o_hdmi_tx_clk <= not vid_clk;
    end generate;

  end generate;

  GEN_HD_HDMI_OUT : if C_ENABLE_HD and C_ENABLE_HDMI generate

    o_vid_enc_d(15 downto 8) <= s_video_out.y(9 downto 2);
    o_vid_enc_d(7 downto 0) <= s_video_out.c(9 downto 2);
    o_vid_enc_hsync <= not s_video_out.hsync_n;
    o_vid_enc_vsync <= not s_video_out.vsync_n;
    o_vid_enc_clk <= not vid_clk;

    GEN_YUV : if not C_CORE_GBR generate
      o_hdmi_tx_d(23 downto 14) <= s_video_out.y(9 downto 0);
      o_hdmi_tx_d(13 downto 4) <= s_video_out.c(9 downto 0);
      o_hdmi_tx_d(3 downto 0) <= "0000";
      o_hdmi_tx_hsync <= s_video_out.hsync_n;
      o_hdmi_tx_vsync <= s_video_out.vsync_n;
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
      o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
      o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
      o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
      o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
    end generate;
    o_hdmi_tx_clk <= not vid_clk;

  end generate;

  GEN_SD_ANALOG_OUT : if C_ENABLE_SD and C_ENABLE_ANALOG generate

    o_vid_enc_d(15 downto 8) <= s_video_out.y(9 downto 2);
    o_vid_enc_d(7 downto 0) <= s_video_out.c(9 downto 2);
    o_vid_enc_hsync <= not s_video_out.hsync_n;
    o_vid_enc_vsync <= not s_video_out.vsync_n;

    pll_inst : entity work.sd_video_clk_pll_2x
    port map(
      i_clk    => vid_clk,
      o_clk    => o_vid_enc_clk,
      i_resetb => '1',
      i_bypass => '0'
    );

    GEN_GBR : if C_CORE_GBR generate
      -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
      o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
      o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
      o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
      o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
      o_hdmi_tx_clk <= not vid_clk;
    end generate;

  end generate;

  GEN_HD_ANALOG_OUT : if C_ENABLE_HD and C_ENABLE_ANALOG generate

    o_vid_enc_d(15 downto 8) <= s_video_out.y(9 downto 2);
    o_vid_enc_d(7 downto 0) <= s_video_out.c(9 downto 2);
    o_vid_enc_hsync <= not s_video_out.hsync_n;
    o_vid_enc_vsync <= not s_video_out.vsync_n;
    o_vid_enc_clk <= not vid_clk;

    GEN_YUV : if not C_CORE_GBR generate
      o_hdmi_tx_d(23 downto 14) <= s_video_out.y(9 downto 0);
      o_hdmi_tx_d(13 downto 4) <= s_video_out.c(9 downto 0);
      o_hdmi_tx_d(3 downto 0) <= "0000";
      o_hdmi_tx_hsync <= s_video_out.hsync_n;
      o_hdmi_tx_vsync <= s_video_out.vsync_n;
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
      o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
      o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
      o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
      o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
    end generate;
    o_hdmi_tx_clk <= not vid_clk;

  end generate;

  -- SD dual HDMI transmit: the YUV core takes it from GEN_SD_HDMI_TX_STYLE1
  -- (Style-3 from the Cb-first packer); the GBR core drives RGB888 here.
  GEN_SD_DUAL_OUT : if C_CORE_GBR and C_ENABLE_SD and C_ENABLE_DUAL generate

    -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
    o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
    o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
    o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
    o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
    o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
    o_hdmi_tx_clk <= not vid_clk;

  end generate;

  GEN_HD_DUAL_OUT : if C_ENABLE_HD and C_ENABLE_DUAL generate

    GEN_YUV : if not C_CORE_GBR generate
      o_hdmi_tx_d(23 downto 14) <= s_video_out.y(9 downto 0);
      o_hdmi_tx_d(13 downto 4) <= s_video_out.c(9 downto 0);
      o_hdmi_tx_d(3 downto 0) <= "0000";
      o_hdmi_tx_hsync <= s_video_out.hsync_n;
      o_hdmi_tx_vsync <= s_video_out.vsync_n;
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
      o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
      o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
      o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
      o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
    end generate;
    o_hdmi_tx_clk <= not vid_clk;

  end generate;

  -- ========================================================================
  -- STANDALONE OUTPUT GENERATES
  -- ========================================================================
  -- ADV7393 analog encoder requires its CLK input at 2x the SD pixel
  -- rate (27 MHz). For SD standalone, instantiate sd_video_clk_pll_2x
  -- driven from the 13.5 MHz LLC÷2 reference to produce a 27 MHz
  -- encoder clock that is PLL-phase-locked to vid_clk. This mirrors
  -- the working SD HDMI/Analog OUT paths and gives the ADV7393 a
  -- guaranteed setup/hold relationship with the data registers.
  -- HDMI TX for SD standalone: YUV core GEN_SD_HDMI_TX_STYLE1; GBR core
  -- RGB888 on vid_clk (13.5 MHz; the ADV7513 makes the 27 MHz TMDS rate
  -- with pixel repetition, required for CEA VIC 6/21). HD standalone uses
  -- vid_clk directly (74.25 MHz); the YUV core keeps Style-3 422.

  GEN_SD_STANDALONE_OUT : if C_ENABLE_SD and C_ENABLE_STANDALONE generate
  begin
    -- Encoder CLK = 27 MHz from the standalone PLL (rising edge falls
    -- in the middle of vid_clk's data hold time, deterministic Y/C
    -- interleave for ADV7393 sd_input_format=_16bit_ycbcr).
    o_vid_enc_d(15 downto 8) <= s_video_out.y(9 downto 2);
    o_vid_enc_d(7 downto 0) <= s_video_out.c(9 downto 2);
    o_vid_enc_hsync <= not s_video_out.hsync_n;
    o_vid_enc_vsync <= not s_video_out.vsync_n;
    o_vid_enc_clk <= not s_sd_standalone_clk_27_pll;

    GEN_GBR : if C_CORE_GBR generate
      -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
      o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
      o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
      o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
      o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
      o_hdmi_tx_clk <= not vid_clk;
    end generate;

  end generate;

  GEN_HD_STANDALONE_OUT : if C_ENABLE_HD and C_ENABLE_STANDALONE generate

    o_vid_enc_d(15 downto 8) <= s_video_out.y(9 downto 2);
    o_vid_enc_d(7 downto 0) <= s_video_out.c(9 downto 2);
    o_vid_enc_vsync <= not s_video_out.vsync_n;
    o_vid_enc_clk <= not vid_clk;

    GEN_ENC_HSYNC : if not C_ENABLE_HALF_WIDTH generate
      o_vid_enc_hsync <= not s_video_out.hsync_n;
    end generate;

    -- Half-width 1080p (timing C_1080P_HALF): the ADV7393 runs its 1080p30
    -- standard with free-running counters reset by this HSYNC / VSYNC
    -- (0x34[7] = 1). Its active window opens 192 clocks after HSYNC; the
    -- half-width line's AVID opens 96 clocks after its own HSYNC
    -- (clocks_per_line - frame_width - h_front_porch). Sending the encoder an
    -- HSYNC frame_width + h_front_porch clocks after the stream's (96 clocks
    -- ahead of the next line's) puts its window on AVID, so all 960 columns
    -- show. Pixels and VSYNC are not moved: the encoder's data path does not
    -- depend on HSYNC, and in RGB 1V the jack sync is the Sync Out tri-level.
    -- Every other timing keeps the stream's HSYNC.
    GEN_ENC_HSYNC_HALF : if C_ENABLE_HALF_WIDTH generate
      signal s_enc_hs_n_d   : std_logic := '1';
      signal s_enc_hs_count : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '1');
      signal s_enc_hs_at    : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
      signal s_enc_hs_half  : std_logic := '0';
      signal s_enc_hs_pulse : std_logic := '0';
    begin
      p_enc_hsync_half : process (vid_clk)
        variable v_cfg : t_video_sync_config;
      begin
        if rising_edge(vid_clk) then
          v_cfg := sync_config(s_sync_timing_id, s_sync_half_rate, true);
          s_enc_hs_at <= v_cfg.frame_width + v_cfg.h_front_porch;
          if s_sync_timing_id = C_1080P_HALF then
            s_enc_hs_half <= '1';
          else
            s_enc_hs_half <= '0';
          end if;
          s_enc_hs_n_d <= s_video_out.hsync_n;
          if s_enc_hs_n_d = '1' and s_video_out.hsync_n = '0' then
            s_enc_hs_count <= to_unsigned(1, s_enc_hs_count'length);
          elsif s_enc_hs_count /= (s_enc_hs_count'range => '1') then
            s_enc_hs_count <= s_enc_hs_count + 1;
          end if;
          if s_enc_hs_count = s_enc_hs_at then
            s_enc_hs_pulse <= '1';
          elsif s_enc_hs_count = s_enc_hs_at + v_cfg.hsync_clks_0 - v_cfg.hsync_clks_1 then
            s_enc_hs_pulse <= '0';
          end if;
        end if;
      end process;

      o_vid_enc_hsync <= s_enc_hs_pulse when s_enc_hs_half = '1'
                         else not s_video_out.hsync_n;
    end generate;

    GEN_YUV : if not C_CORE_GBR generate
      o_hdmi_tx_d(23 downto 14) <= s_video_out.y(9 downto 0);
      o_hdmi_tx_d(13 downto 4) <= s_video_out.c(9 downto 0);
      o_hdmi_tx_d(3 downto 0) <= "0000";
      o_hdmi_tx_hsync <= s_video_out.hsync_n;
      o_hdmi_tx_vsync <= s_video_out.vsync_n;
    end generate;
    GEN_GBR : if C_CORE_GBR generate
      -- GBR444 → RGB888 for ADV7513 (aligned with encoder 422 *data* latency)
      o_hdmi_tx_d(23 downto 16) <= s_hdmi_gbr.r(9 downto 2);  -- R
      o_hdmi_tx_d(15 downto 8)  <= s_hdmi_gbr.g(9 downto 2);  -- G
      o_hdmi_tx_d(7 downto 0)   <= s_hdmi_gbr.b(9 downto 2);  -- B
      o_hdmi_tx_hsync <= s_hdmi_gbr.hsync_n;
      o_hdmi_tx_vsync <= s_hdmi_gbr.vsync_n;
    end generate;
    o_hdmi_tx_clk <= not vid_clk;

  end generate;

end architecture;
