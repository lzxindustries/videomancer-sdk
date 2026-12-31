-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: video_sync_generator.vhd - Video Sync Generator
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
--   Generates bi-level and tri-level sync signals based on reference sync
--   inputs and timing configurations.
--
-- Timing Behavior:
--   Counter-based sync waveform generator with a 2-cycle timing config
--   pipeline (timing -> s_timing -> config registers). Sync outputs are
--   registered comparisons against clk/line counters.
--
--   When G_LOCK_TO_REF is true, counters snap to per-format fsync seed values
--   on ref_vsync (progressive) or ref_field_n (interlaced) edges so sync
--   output tracks the reference.
--
--   When G_LOCK_TO_REF is false, counters free-run from clk alone with no
--   external sync resets (standalone builds and testbenches).
--
--   When G_FIELD_FROM_HSYNC is true, interlaced formats seed from the
--   ref_vsync edge that lands on (or within a quarter line of) a ref_hsync
--   edge, i.e. field 1 per SMPTE 274M / ITU-R BT.470, instead of from
--   ref_field_n. HD bitstreams have no field detector and tie ref_field_n
--   high, which left 1080i free-running against the reference; SD
--   bitstreams keep the detector path (generic false) unchanged.
--
--   When G_HALF_WIDTH is true, timing C_1080P_HALF (0xF) takes its config
--   from C_VIDEO_SYNC_CONFIG_HALF(half_rate): half-width 1080p50 / 59.94 / 60
--   (ABI 1.1). When false, half_rate is ignored and the 15 timings elaborate
--   exactly as before.
--
--   When G_PHASE_ADVANCE is true, horizontal compares use v_eff_clks
--   (counter - phase_advance_clks modulo line length) and line-gated
--   compares use v_eff_lines (counter_lines - 1 on borrow) so every
--   constituent — hsync, hsync_2x, csync, csync_2x, eq_pulses,
--   csync_serration, vsync clk/line events, and AVID H/V gates — shifts
--   together across line boundaries. Register outputs hold between
--   set/clear edges as in the non-offset path.
--
--   Sync Out is intentionally DELAYED vs program *input* by
--   phase_advance_clks (firmware: processing_delay_clks + core_post) so
--   the external jack tracks the pipeline latency and coincides with
--   processed-video H at the encoder/HDMI pins under the calibrated
--   per-format fsync seeds. (The port keeps its historical name; the
--   original implementation ADVANCED the waveform, driving the jack
--   sync 2x the pipeline delay ahead of the jack video — VMT-F004.)
--   Program video ports keep H/V on the same delayed pipeline as their
--   pixels (not this generator).

--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.video_timing_pkg.all;
use work.video_sync_pkg.all;

entity video_sync_generator is
  generic (
    G_LOCK_TO_REF      : boolean := true;
    G_PHASE_ADVANCE    : boolean := false;
    G_FIELD_FROM_HSYNC : boolean := false;
    G_HALF_WIDTH       : boolean := false
  );
  port (
    clk                : in std_logic;
    ref_hsync          : in std_logic;
    ref_vsync          : in std_logic;
    ref_field_n        : in std_logic;
    timing             : in std_logic_vector(3 downto 0);
    half_rate          : in std_logic_vector(1 downto 0) := (others => '0');
    phase_advance_clks : in unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
    trisync_p          : out std_logic;
    trisync_n          : out std_logic;
    hsync              : out std_logic;
    vsync              : out std_logic;
    avid               : out std_logic
  );
end entity;

architecture rtl of video_sync_generator is
  signal s_ref_vsync_d              : std_logic := '0';
  signal s_ref_vsync_event          : std_logic := '0';
  signal s_ref_field_n_d            : std_logic := '0';
  signal s_ref_field_event          : std_logic := '0';
  signal s_ref_hsync_d              : std_logic := '0';
  signal s_ref_hsync_event          : std_logic := '0';
  signal s_since_hsync              : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '1');
  signal s_quarter_line             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_threeq_line              : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_field1             : std_logic := '0';
  signal s_ref_fsync                : std_logic := '0';
  signal s_trisync_en               : std_logic := '0';
  signal s_timing                   : t_video_timing_id := (others => '0');
  signal s_half_rate                : t_half_rate := (others => '0');
  signal s_half_rate_d              : t_half_rate := (others => '0');
  signal s_is_interlaced            : std_logic := '0';
  signal s_fsync_clks               : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_fsync_lines              : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_hsync_clks_1             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_hsync_clks_0             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_hsync_clks_b_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_hsync_clks_b_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_clks_1             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_clks_0             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_2x_a_clks_1        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_2x_a_clks_0        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_2x_b_clks_1        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_2x_b_clks_0        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_a_clks_1       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_a_lines_1      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_a_clks_0       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_a_lines_0      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_b_clks_1       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_b_lines_1      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_b_clks_0       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_eq_pulses_b_lines_0      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_a_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_a_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_b_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_b_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_c_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_c_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_d_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_csync_serration_d_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_a_clks_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_a_lines_1          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_a_clks_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_a_lines_0          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_b_clks_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_b_lines_1          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_b_clks_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_vsync_b_lines_0          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_clocks_per_line          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_lines_per_frame          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_frame_width              : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_frame_height             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_h_active_start           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_h_active_end             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  -- Active lines of each field in line-counter terms, [first, last]
  -- (C_VIDEO_AVID_WINDOW_ARRAY; field 2 empty when progressive).
  signal s_v_f1_first               : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_v_f1_last                : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_v_f2_first               : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_v_f2_last                : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_counter_clks             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_counter_lines            : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_trisync_p                : std_logic := '0';
  signal s_trisync_n                : std_logic := '0';
  signal s_hsync                    : std_logic := '0';
  signal s_csync                    : std_logic := '0';
  signal s_csync_2x                 : std_logic := '0';
  signal s_hsync_2x                 : std_logic := '0';
  signal s_eq_pulses                : std_logic := '0';
  signal s_csync_serration          : std_logic := '0';
  signal s_vsync                    : std_logic := '0';
  signal s_avid_v                   : std_logic := '0';
  signal s_avid                     : std_logic := '0';
  -- Timing-id change detector. When firmware switches the video standard
  -- (e.g. NTSC -> 720p60), the per-format sync-pulse register signals
  -- (s_csync, s_csync_2x, s_csync_serration, s_eq_pulses, s_vsync,
  -- s_hsync, s_hsync_2x) need to be reinitialised. Their set/clear
  -- events are configured per-format and may simply never fire in the
  -- new format, causing the registers to latch at whatever value the
  -- previous format left them at. Symptom: in 720p60 (which has all
  -- eq_pulses and csync_2x events at clk/line = 0, a position the
  -- free-running counter never revisits in steady state) s_eq_pulses
  -- and s_csync_2x would stay HIGH if NTSC left them HIGH at the
  -- moment of timing change, driving both trisync_p and trisync_n
  -- from the same stuck signal and producing zero analog output.
  signal s_timing_d                 : t_video_timing_id := (others => '0');
  signal s_timing_change            : std_logic := '0';
  signal s_phase_advance_r          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_v_eff_clks_r             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal s_v_eff_lines_r            : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0) := (others => '0');

begin

  event_detectors : process (clk)
  begin
    if rising_edge(clk) then
      s_ref_vsync_d   <= ref_vsync;
      s_ref_field_n_d <= ref_field_n;
      s_ref_hsync_d   <= ref_hsync;
    end if;
  end process;

  s_ref_field_event <= '1' when ref_field_n = '0' and s_ref_field_n_d = '1' else
    '0';

  s_ref_vsync_event <= '1' when ref_vsync = '0' and s_ref_vsync_d = '1' else
    '0';

  s_ref_hsync_event <= '1' when ref_hsync = '0' and s_ref_hsync_d = '1' else
    '0';

  -- Clocks since the last reference H sync leading edge, saturating.
  -- Used only when G_FIELD_FROM_HSYNC: field 1 V sync coincides with an
  -- H sync, field 2 V sync starts half a line later. With no H reference
  -- at all the counter saturates and every V sync is treated as field 1,
  -- so the generator still locks (one seed per V sync).
  since_hsync_counter : process (clk)
  begin
    if rising_edge(clk) then
      if s_ref_hsync_event = '1' then
        s_since_hsync <= (others => '0');
      elsif s_since_hsync /= (s_since_hsync'range => '1') then
        s_since_hsync <= s_since_hsync + to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH);
      end if;
    end if;
  end process;

  -- Registered parity decision: the thresholds depend only on the timing
  -- config and the flag is one clock stale relative to s_since_hsync,
  -- which is harmless against a quarter-line window. Keeping this out of
  -- the combinational path into the counter reset preserves 74.25 MHz
  -- closure on the HD packs (a combinational version cost ~10 MHz).
  field_parity_regs : process (clk)
  begin
    if rising_edge(clk) then
      s_quarter_line <= shift_right(s_clocks_per_line, 2);
      s_threeq_line  <= s_clocks_per_line - shift_right(s_clocks_per_line, 2);
      if s_since_hsync < s_quarter_line or s_since_hsync > s_threeq_line then
        s_vsync_field1 <= '1';
      else
        s_vsync_field1 <= '0';
      end if;
    end if;
  end process;

  s_ref_fsync <= s_ref_vsync_event when s_is_interlaced = '0' else
    (s_ref_vsync_event and s_vsync_field1) when G_FIELD_FROM_HSYNC else
    s_ref_field_event;

  timing_config_regs : process (clk)
  begin
    if rising_edge(clk) then
      s_timing                   <= t_video_timing_id(timing);
      if G_HALF_WIDTH then
        s_half_rate              <= t_half_rate(half_rate);
      end if;
      s_is_interlaced            <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).is_interlaced;
      s_clocks_per_line          <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).clocks_per_line;
      s_lines_per_frame          <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).lines_per_frame;
      s_frame_width              <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).frame_width;
      s_frame_height             <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).frame_height;
      -- Right-align the active window inside each line at the SMPTE-
      -- correct sample position: subtract the per-format H front porch
      -- so the active region ends front_porch clocks before the next
      -- HSYNC pulse, leaving (clocks_per_line - frame_width -
      -- front_porch) = (sync_width + back_porch) of blanking before
      -- active. Without this the active window slid right by
      -- exactly front_porch clocks, varying per video standard.
      s_h_active_start           <=
        sync_config(s_timing, s_half_rate, G_HALF_WIDTH).clocks_per_line
        - sync_config(s_timing, s_half_rate, G_HALF_WIDTH).frame_width
        - sync_config(s_timing, s_half_rate, G_HALF_WIDTH).h_front_porch;
      -- Active window ends front_porch clocks before line wrap, giving
      -- AVID a width of exactly frame_width clocks.  Without this upper
      -- bound AVID would stay high until the line wraps, widening the
      -- active region by front_porch clocks (e.g. 1280 -> 1390 for
      -- 720p60), which downstream auto-measuring programs would treat
      -- as a wider resolution and stretch their content off-screen.
      s_h_active_end             <=
        sync_config(s_timing, s_half_rate, G_HALF_WIDTH).clocks_per_line
        - sync_config(s_timing, s_half_rate, G_HALF_WIDTH).h_front_porch;
      -- Vertical active window: each field's first active line from the
      -- standard (BT.656 / BT.1358 / ST 296 / ST 274), so a V ramp built
      -- from AVID starts at the first active line (Lars 2026-12-17). Until
      -- then all V blanking was lumped at the top of each field (lines
      -- above (lines_per_frame - frame_height) / 2 of the field), which
      -- opened AVID 1-5 lines late. The line count is unchanged.
      s_v_f1_first               <= C_VIDEO_AVID_WINDOW_ARRAY(to_integer(unsigned(s_timing))).f1_first;
      s_v_f1_last                <= C_VIDEO_AVID_WINDOW_ARRAY(to_integer(unsigned(s_timing))).f1_last;
      s_v_f2_first               <= C_VIDEO_AVID_WINDOW_ARRAY(to_integer(unsigned(s_timing))).f2_first;
      s_v_f2_last                <= C_VIDEO_AVID_WINDOW_ARRAY(to_integer(unsigned(s_timing))).f2_last;
      s_fsync_clks               <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).fsync_clks;
      s_fsync_lines              <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).fsync_lines;
      s_hsync_clks_0             <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).hsync_clks_0;
      s_hsync_clks_1             <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).hsync_clks_1;
      s_hsync_clks_b_1           <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).hsync_clks_b_1;
      s_hsync_clks_b_0           <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).hsync_clks_b_0;
      s_csync_clks_1             <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_clks_1;
      s_csync_clks_0             <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_clks_0;
      s_csync_2x_a_clks_1        <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_2x_a_clks_1;
      s_csync_2x_a_clks_0        <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_2x_a_clks_0;
      s_csync_2x_b_clks_1        <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_2x_b_clks_1;
      s_csync_2x_b_clks_0        <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_2x_b_clks_0;
      s_eq_pulses_a_clks_1       <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_a_clks_1;
      s_eq_pulses_a_lines_1      <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_a_lines_1;
      s_eq_pulses_a_clks_0       <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_a_clks_0;
      s_eq_pulses_a_lines_0      <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_a_lines_0;
      s_eq_pulses_b_clks_1       <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_b_clks_1;
      s_eq_pulses_b_lines_1      <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_b_lines_1;
      s_eq_pulses_b_clks_0       <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_b_clks_0;
      s_eq_pulses_b_lines_0      <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).eq_pulses_b_lines_0;
      s_csync_serration_a_clks_1 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_a_clks_1;
      s_csync_serration_a_clks_0 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_a_clks_0;
      s_csync_serration_b_clks_1 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_b_clks_1;
      s_csync_serration_b_clks_0 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_b_clks_0;
      s_csync_serration_c_clks_1 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_c_clks_1;
      s_csync_serration_c_clks_0 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_c_clks_0;
      s_csync_serration_d_clks_1 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_d_clks_1;
      s_csync_serration_d_clks_0 <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).csync_serration_d_clks_0;
      s_vsync_a_clks_1           <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_a_clks_1;
      s_vsync_a_lines_1          <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_a_lines_1;
      s_vsync_a_clks_0           <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_a_clks_0;
      s_vsync_a_lines_0          <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_a_lines_0;
      s_vsync_b_clks_1           <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_b_clks_1;
      s_vsync_b_lines_1          <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_b_lines_1;
      s_vsync_b_clks_0           <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_b_clks_0;
      s_vsync_b_lines_0          <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).vsync_b_lines_0;
      s_trisync_en               <= sync_config(s_timing, s_half_rate, G_HALF_WIDTH).trisync_en;
    end if;
  end process;

  -- Counter behavior:
  --   * G_LOCK_TO_REF true: snap to fsync seed on ref_vsync/field edge,
  --     then wrap at s_clocks_per_line / s_lines_per_frame.
  --   * G_LOCK_TO_REF false: pure free-run (standalone only).
  -- Use >= so a timing-id shrink (e.g. 1080p 2200 → 480p 858) cannot
  -- leave the counter stranded above the new line length forever.
  counters : process (clk)
  begin
    if rising_edge(clk) then
      if G_LOCK_TO_REF and s_ref_fsync = '1' then
        s_counter_clks <= s_fsync_clks;
        s_counter_lines <= s_fsync_lines;
      elsif s_clocks_per_line /= 0 and s_counter_clks >= s_clocks_per_line then
        s_counter_clks <= to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH);
        if s_lines_per_frame /= 0 and s_counter_lines >= s_lines_per_frame then
          s_counter_lines <= to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH);
        else
          s_counter_lines <= s_counter_lines + to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH);
        end if;
      else
        s_counter_clks <= s_counter_clks + to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH);
      end if;
    end if;
  end process;

  p_phase_advance_reg : process (clk)
  begin
    if rising_edge(clk) then
      s_phase_advance_r <= phase_advance_clks;
    end if;
  end process;

  eff_counters : process (clk)
    variable v_eff_clks  : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    variable v_eff_lines : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
  begin
    if rising_edge(clk) then
      v_eff_clks  := s_counter_clks;
      v_eff_lines := s_counter_lines;
      if G_PHASE_ADVANCE then
        if s_counter_clks <= s_phase_advance_r then
          v_eff_clks := s_counter_clks + s_clocks_per_line - s_phase_advance_r;
          if s_counter_lines = to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH) then
            v_eff_lines := s_lines_per_frame;
          else
            v_eff_lines := s_counter_lines - to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH);
          end if;
        else
          v_eff_clks := s_counter_clks - s_phase_advance_r;
        end if;
      end if;
      s_v_eff_clks_r  <= v_eff_clks;
      s_v_eff_lines_r <= v_eff_lines;
    end if;
  end process;

  sync_gen : process (clk)
  begin
    if rising_edge(clk) then
      s_timing_d <= s_timing;
      s_half_rate_d <= s_half_rate;
      if s_timing /= s_timing_d or (G_HALF_WIDTH and s_half_rate /= s_half_rate_d) then
        s_timing_change <= '1';
      else
        s_timing_change <= '0';
      end if;

      -- On any timing-id change, force all derived sync-pulse signals
      -- to a known LOW state. The per-format set events resume
      -- driving them on subsequent cycles.
      if s_timing_change = '1' then
        s_hsync           <= '0';
        s_hsync_2x        <= '0';
        s_csync           <= '0';
        s_csync_2x        <= '0';
        s_eq_pulses       <= '0';
        s_csync_serration <= '0';
        s_vsync           <= '0';
      else
        if s_v_eff_clks_r = s_hsync_clks_0 then
          s_hsync    <= '0';
          s_hsync_2x <= '0';
        elsif s_v_eff_clks_r = s_hsync_clks_1 then
          s_hsync    <= '1';
          s_hsync_2x <= '1';
        end if;

        if s_v_eff_clks_r = s_csync_clks_0 then
          s_csync <= '0';
        elsif s_v_eff_clks_r = s_csync_clks_1 then
          s_csync <= '1';
        end if;

        if s_v_eff_clks_r = s_hsync_clks_b_0 then
          s_hsync_2x <= '0';
        elsif s_v_eff_clks_r = s_hsync_clks_b_1 then
          s_hsync_2x <= '1';
        end if;

        if s_v_eff_clks_r = s_csync_2x_a_clks_0 or s_v_eff_clks_r = s_csync_2x_b_clks_0 then
          s_csync_2x <= '0';
        elsif s_v_eff_clks_r = s_csync_2x_a_clks_1 or s_v_eff_clks_r = s_csync_2x_b_clks_1 then
          s_csync_2x <= '1';
        end if;

        if (s_v_eff_lines_r = s_eq_pulses_a_lines_0 and s_v_eff_clks_r = s_eq_pulses_a_clks_0) or
           (s_v_eff_lines_r = s_eq_pulses_b_lines_0 and s_v_eff_clks_r = s_eq_pulses_b_clks_0) then
          s_eq_pulses <= '0';
        elsif (s_v_eff_lines_r = s_eq_pulses_a_lines_1 and s_v_eff_clks_r = s_eq_pulses_a_clks_1) or
              (s_v_eff_lines_r = s_eq_pulses_b_lines_1 and s_v_eff_clks_r = s_eq_pulses_b_clks_1) then
          s_eq_pulses <= '1';
        end if;

        if s_v_eff_clks_r = s_csync_serration_a_clks_0 or s_v_eff_clks_r = s_csync_serration_b_clks_0 or
           s_v_eff_clks_r = s_csync_serration_c_clks_0 or s_v_eff_clks_r = s_csync_serration_d_clks_0 then
          s_csync_serration <= '0';
        elsif s_v_eff_clks_r = s_csync_serration_a_clks_1 or s_v_eff_clks_r = s_csync_serration_b_clks_1 or
              s_v_eff_clks_r = s_csync_serration_c_clks_1 or s_v_eff_clks_r = s_csync_serration_d_clks_1 then
          s_csync_serration <= '1';
        end if;

        if (s_v_eff_lines_r = s_vsync_a_lines_0 and s_v_eff_clks_r = s_vsync_a_clks_0) or
           (s_v_eff_lines_r = s_vsync_b_lines_0 and s_v_eff_clks_r = s_vsync_b_clks_0) then
          s_vsync <= '0';
        elsif (s_v_eff_lines_r = s_vsync_a_lines_1 and s_v_eff_clks_r = s_vsync_a_clks_1) or
              (s_v_eff_lines_r = s_vsync_b_lines_1 and s_v_eff_clks_r = s_vsync_b_clks_1) then
          s_vsync <= '1';
        end if;
      end if;

      -- AVID (active video) gate. The H compare is registered once, like
      -- HSYNC, so the first active sample is exactly (clocks_per_line -
      -- frame_width - h_front_porch) clocks after the HSYNC leading edge
      -- (0H). The V window term is registered on its own a clock earlier
      -- (it lags the line counter by one clock, which only matters at the
      -- line wrap, never inside the H window) so the compare stays shallow
      -- for timing (Chromagnon Rev K closes 75 MHz by a hair). Until
      -- 2026-12-17 the H term was registered too and ANDed in a second
      -- stage, which opened AVID one clock late in every format (ramp
      -- origin on active video, Lars 2026-12-17).
      if (s_v_eff_lines_r >= s_v_f1_first and s_v_eff_lines_r <= s_v_f1_last) or
         (s_v_eff_lines_r >= s_v_f2_first and s_v_eff_lines_r <= s_v_f2_last) then
        s_avid_v <= '1';
      else
        s_avid_v <= '0';
      end if;
      if s_v_eff_clks_r > s_h_active_start and s_v_eff_clks_r <= s_h_active_end and s_avid_v = '1' then
        s_avid <= '1';
      else
        s_avid <= '0';
      end if;

    end if;
  end process;

  -- Tri-level sync output mapping.
  --
  -- Analog summing convention (confirmed by staircase truth-table test):
  --   analog ~= trisync_n - trisync_p
  --   (n HIGH -> positive analog excursion;
  --    p HIGH -> negative analog excursion).
  --
  -- IMPORTANT: the Rev B analog summing network is not a pure
  -- differential amplifier. It contains DC-blocking / RC elements that
  -- attenuate narrow pulses heavily. Driving narrow active-HIGH pulses
  -- on both pins (e.g. p HIGH for 40 clks at end of line, n HIGH for
  -- 40 clks at start of next line, both LOW the rest of the time)
  -- produces a near-zero analog output in progressive HD modes, even
  -- though it is differentially equivalent to the SMPTE waveform.
  --
  -- The robust approach is to keep BOTH pins HIGH for the majority of
  -- each line and drop them LOW only inside the sync-tip windows. This
  -- gives the summer a stable common-mode level and ensures the brief
  -- LOW excursions translate cleanly into bipolar analog tips:
  --
  --   p = NOT s_hsync  -> LOW  for clks 1..40   (start-of-line window)
  --                       HIGH for clks 41..end (rest of line)
  --   n = s_csync      -> HIGH for clks 1..1610 (most of line)
  --                       LOW  for clks 1611..end (end-of-line window)
  --
  -- analog = n - p:
  --   clks 1..40        : HIGH - LOW  = +1  (positive tip, start of line)
  --   clks 41..1610     : HIGH - HIGH =  0  (mid-line bias)
  --   clks 1611..end    : LOW  - HIGH = -1  (negative tip, end of line)
  --
  -- That is the SMPTE bipolar tri-level shape (negative excursion at
  -- end of line followed by positive excursion at start of next),
  -- correctly straddling the line wrap.
  --
  -- During VSYNC and equalization regions the broader serration / 2x
  -- patterns dominate; those branches are unchanged.
  --
  -- SD modes (trisync_en = 0) gate trisync_p to '0' so the analog sync
  -- output reduces to plain active-low CSYNC on trisync_n.
  s_trisync_p <= ((not s_hsync_2x) and s_trisync_en) when s_eq_pulses = '1' else
    ((not s_hsync) and s_trisync_en);

  s_trisync_n <= s_csync_serration when s_vsync = '1' else
    s_csync_2x when s_eq_pulses = '1' else
    s_csync;

  trisync_p <= s_trisync_p;
  trisync_n <= s_trisync_n;

  hsync <= s_hsync;
  vsync <= s_vsync;
  avid  <= s_avid;

end architecture;
