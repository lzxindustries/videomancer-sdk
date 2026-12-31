-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: video_timing_pkg.vhd - Video Timing Package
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
-- Description:
--   Constant data and types for video timing configurations.

--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package video_timing_pkg is

  constant C_VIDEO_TIMING_ID_WIDTH          : integer := 4;
  constant C_VIDEO_TIMING_ID_COUNT          : integer := (2 ** C_VIDEO_TIMING_ID_WIDTH);

  subtype t_video_timing_id is std_logic_vector(C_VIDEO_TIMING_ID_WIDTH - 1 downto 0);

  -- BEGIN GENERATED video-timings:vhdl_timing_id_constants yaml-sha256:f1d0f5c8bce0
  constant C_NTSC      : t_video_timing_id := "0000"; -- 0
  constant C_PAL       : t_video_timing_id := "1000"; -- 8
  constant C_480P      : t_video_timing_id := "0100"; -- 4
  constant C_576P      : t_video_timing_id := "1100"; -- 12
  constant C_720P60    : t_video_timing_id := "1110"; -- 14
  constant C_720P5994  : t_video_timing_id := "0110"; -- 6
  constant C_720P50    : t_video_timing_id := "0101"; -- 5
  constant C_1080I60   : t_video_timing_id := "1010"; -- 10
  constant C_1080I5994 : t_video_timing_id := "0010"; -- 2
  constant C_1080I50   : t_video_timing_id := "0001"; -- 1
  constant C_1080P30   : t_video_timing_id := "0111"; -- 7
  constant C_1080P2997 : t_video_timing_id := "1101"; -- 13
  constant C_1080P25   : t_video_timing_id := "1011"; -- 11
  constant C_1080P24   : t_video_timing_id := "0011"; -- 3
  constant C_1080P2398 : t_video_timing_id := "1001"; -- 9
  -- END GENERATED video-timings:vhdl_timing_id_constants

  -- Half-width 1080p50 / 59.94 / 60 (ABI 1.1, 2026-12-17): the reserved id
  -- 0xF is one raster for programs, 960 x 1080 progressive, 1125 lines.
  -- The rate is in registers_in(8)(5 downto 4) (t_half_rate); only the
  -- core reads it. Bitstreams elaborate it only where core_config_pkg sets
  -- C_ENABLE_HALF_WIDTH (hd_standalone).
  -- BEGIN GENERATED video-timings:vhdl_half_width_constants yaml-sha256:302fd43878c0
  constant C_1080P_HALF    : t_video_timing_id := "1111"; -- 15
  subtype t_half_rate is std_logic_vector(1 downto 0);
  constant C_HALF_RATE_60  : t_half_rate := "00"; -- 1080p60h
  constant C_HALF_RATE_5994: t_half_rate := "01"; -- 1080p59.94h
  constant C_HALF_RATE_50  : t_half_rate := "10"; -- 1080p50h
  -- END GENERATED video-timings:vhdl_half_width_constants

  type t_video_timing_port is record
    avid          : std_logic;
    hsync_n       : std_logic;
    vsync_n       : std_logic;
    field_n       : std_logic;
    vavid         : std_logic;
    hsync_start   : std_logic;
    vsync_start   : std_logic;
    avid_start    : std_logic;
    avid_end      : std_logic;
    is_interlaced : std_logic;
  end record;

  subtype t_video_timing_range is std_logic_vector(1 downto 0);

  constant C_ANIMATION  : t_video_timing_range := "00";
  constant C_VERTICAL   : t_video_timing_range := "01";
  constant C_HORIZONTAL : t_video_timing_range := "10";

  -- Dual EXT sync delay (HDMI RX → ADV7181C HS/VS): ~50 LLC for NTSC-class
  -- pipelines; +6 for PAL 576i (864 vs 858 CPL on the same LLC clock).
  -- HD progressive dual HIL measured ~33px geometry residual at 50 clks
  -- (2026-08-02 desk); trim delay until RTL phase is characterized.
  constant C_DUAL_EXT_SYNC_DELAY_DEFAULT : unsigned(6 downto 0) := to_unsigned(50, 7);
  constant C_DUAL_EXT_SYNC_DELAY_PAL     : unsigned(6 downto 0) := to_unsigned(56, 7);
  constant C_DUAL_EXT_SYNC_DELAY_HD      : unsigned(6 downto 0) := to_unsigned(17, 7);

  -- Analog In PAL HDMI: pixels stay decoder-timed; H/V come from the
  -- genlocked sync generator (CEA 576i half-line). Generator snaps on
  -- field to fsync_clks = clocks_per_line-38, so HS sits 38 clks later
  -- than a decoder-HS-coincident field edge. CEA 576i AVID is then
  -- right-aligned by h_front_porch=12. 38+12=50 — picture sits 50 px
  -- left. Delay Y/C only; keep generator H/V so the sink stays locked.
  constant C_PAL_HDMI_PIXEL_ALIGN_CLKS : natural := 38 + 12;
  -- NTSC MCU "DE+2" adds 2 to ADV7513 0x35 (HS-delay[9:2]) = +8 px and
  -- clears most of the sliver. PAL Analog In still showed a residual
  -- pair after 8; 12 is the next 422-aligned step.
  constant C_PAL_HDMI_STYLE3_DE_LEAD_CLKS : natural := 12;

  function dual_ext_sync_delay_clks(timing : t_video_timing_id) return unsigned;

  -- Menu H Phase In (reg 0x0B): 7-bit value centered at 64 = 0 px offset.
  function dual_ext_sync_delay_total(
    timing   : t_video_timing_id;
    h_phase  : std_logic_vector(9 downto 0)
  ) return unsigned;

  -- Sync Out phase = program pipeline (reg 0x09) + the core's own post-program
  -- delay (blanking + 444-to-422 sync, C_CORE_SYNC_POST_DELAY; 0 in dual) +
  -- centered H Phase Out (reg 0x0A), clamped to 0..1023.
  function sync_out_phase_advance_clks(
    pipeline_clks : std_logic_vector(9 downto 0);
    post_clks     : integer;
    h_phase_out   : std_logic_vector(9 downto 0)
  ) return unsigned;

end package;

package body video_timing_pkg is

  function dual_ext_sync_delay_clks(timing : t_video_timing_id) return unsigned is
  -- BEGIN GENERATED video-timings:vhdl_dual_ext_sync_delay yaml-sha256:f1d0f5c8bce0
  begin
    if timing = C_PAL then
      return C_DUAL_EXT_SYNC_DELAY_PAL;
    elsif timing = C_720P60 or timing = C_720P5994 or timing = C_720P50
       or timing = C_1080P30 or timing = C_1080P2997 or timing = C_1080P25
       or timing = C_1080P24 or timing = C_1080P2398 then
      return C_DUAL_EXT_SYNC_DELAY_HD;
    else
      return C_DUAL_EXT_SYNC_DELAY_DEFAULT;
    end if;
  -- END GENERATED video-timings:vhdl_dual_ext_sync_delay
  end function;

  function dual_ext_sync_delay_total(
    timing   : t_video_timing_id;
    h_phase  : std_logic_vector(9 downto 0)
  ) return unsigned is
    constant C_MAX : integer := 127;
    variable v_base : integer := to_integer(dual_ext_sync_delay_clks(timing));
    variable v_off  : integer := to_integer(unsigned(h_phase(6 downto 0))) - 64;
    variable v_tot  : integer;
  begin
    v_tot := v_base + v_off;
    if v_tot > 0 then
      v_tot := v_tot - 1; -- dual_sync_delay registered BRAM read
    end if;
    if v_tot < 0 then
      return to_unsigned(0, 7);
    elsif v_tot > C_MAX then
      return to_unsigned(C_MAX, 7);
    else
      return to_unsigned(v_tot, 7);
    end if;
  end function;

  function sync_out_phase_advance_clks(
    pipeline_clks : std_logic_vector(9 downto 0);
    post_clks     : integer;
    h_phase_out   : std_logic_vector(9 downto 0)
  ) return unsigned is
    variable v_pipe : signed(11 downto 0) := signed(resize(unsigned(pipeline_clks), 12));
    variable v_post : signed(11 downto 0) := to_signed(post_clks, 12);
    variable v_hp   : signed(11 downto 0) := to_signed(to_integer(unsigned(h_phase_out(6 downto 0))) - 64, 12);
    variable v_sum  : signed(11 downto 0) := v_pipe + v_post + v_hp;
  begin
    if v_sum < 0 then
      return to_unsigned(0, 10);
    elsif v_sum > 1023 then
      return to_unsigned(1023, 10);
    else
      return unsigned(v_sum(9 downto 0));
    end if;
  end function;

end package body video_timing_pkg;
