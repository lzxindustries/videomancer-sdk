-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: video_sync_pkg.vhd - Video Sync Package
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

library work;
use work.video_timing_pkg.all;

package video_sync_pkg is

  constant C_VIDEO_SYNC_DATA_WIDTH        : integer := 12;
  constant C_VIDEO_SYNC_ACCUMULATOR_WIDTH : integer := 16;

  type t_video_sync_config is record
    clocks_per_line          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    lines_per_frame          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    frame_width              : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    frame_height             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- SMPTE H front porch (clocks between end of active video and
    -- start of HSYNC pulse). Used to right-align the active window
    -- correctly inside each line so downstream encoders/HDMI TX see
    -- active video at the SMPTE-correct sample position.
    h_front_porch            : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- havid_clks_1             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- havid_clks_0             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_a_clks_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_a_lines_1          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_a_clks_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_a_lines_0          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_b_clks_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_b_lines_1          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_b_clks_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- vavid_b_lines_0          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- field_clks_1             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- field_lines_1            : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- field_clks_0             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- field_lines_0            : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    fsync_clks               : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    fsync_lines              : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- `_1` / `_0` name the counter position that SETS the signal high /
    -- low, not a polarity. Every timing here follows one convention:
    -- hsync, hsync_2x and vsync are HIGH for the duration of their sync
    -- pulse (set at clk/line 1, cleared at 1 + width), so consumers that
    -- need active-low video sync invert once and work for all 15 formats.
    -- csync/serration/eq keep the composite active-low sense instead,
    -- because they drive the analog Sync Out summer directly.
    hsync_clks_0             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    hsync_clks_1             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    hsync_clks_b_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    hsync_clks_b_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_clks_0             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_clks_1             : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_2x_a_clks_1        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_2x_a_clks_0        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_2x_b_clks_1        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_2x_b_clks_0        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_a_clks_1       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_a_lines_1      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_a_clks_0       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_a_lines_0      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_b_clks_1       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_b_lines_1      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_b_clks_0       : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    eq_pulses_b_lines_0      : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_a_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_a_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_b_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_b_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_c_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_c_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_d_clks_1 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    csync_serration_d_clks_0 : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_a_clks_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_a_lines_1          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_a_clks_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_a_lines_0          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_b_clks_1           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_b_lines_1          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_b_clks_0           : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    vsync_b_lines_0          : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    trisync_en               : std_logic;
    hramp_increment          : unsigned(C_VIDEO_SYNC_ACCUMULATOR_WIDTH - 1 downto 0);
    vramp_increment          : unsigned(C_VIDEO_SYNC_ACCUMULATOR_WIDTH - 1 downto 0);
    top_field_first          : std_logic;
    is_interlaced            : std_logic;
    -- -- hsync_offset_hdmi_to_hdmi        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- hsync_offset_hdmi_to_encoder     : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- hsync_offset_composite_to_hdmi        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- hsync_offset_composite_to_encoder     : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- hsync_offset_component_to_hdmi        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- hsync_offset_component_to_encoder     : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    -- -- hsync_pulse_width        : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
  end record;

  type t_video_sync_config_array is array (0 to C_VIDEO_TIMING_ID_COUNT - 1) of t_video_sync_config;

  constant C_VIDEO_SYNC_CONFIG_ARRAY : t_video_sync_config_array := (
    -- BEGIN GENERATED video-timings:vhdl_sync_config_array yaml-sha256:f1d0f5c8bce0
    0                        => -- C_NTSC
    (clocks_per_line         => to_unsigned(858, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(525, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(720, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(480, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(16, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(329, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(12, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(32, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(461, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(430, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(10, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(430, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(263, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(430, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(272, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(367, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(796, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(430, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(7, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(430, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(266, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(430, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(269, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '0',
    hramp_increment          => to_unsigned(91, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(136, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '0',
    is_interlaced            => '1'
    ),
    8                        => -- C_PAL
    (clocks_per_line         => to_unsigned(864, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(625, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(720, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(576, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(12, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(331, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(25, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(32, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(464, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(433, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(433, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(623, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(311, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(433, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(318, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(370, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(802, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(433, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(433, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(3, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(433, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(313, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(316, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '0',
    hramp_increment          => to_unsigned(91, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(113, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '1'
    ),
    4                        => -- C_480P
    (clocks_per_line         => to_unsigned(858, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(525, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(720, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(480, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(16, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(13, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(796, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(7, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(13, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '0',
    hramp_increment          => to_unsigned(91, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(136, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    12                       => -- C_576P
    (clocks_per_line         => to_unsigned(864, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(625, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(720, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(576, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(12, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(11, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(64, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(802, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(11, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '0',
    hramp_increment          => to_unsigned(91, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(113, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    14                       => -- C_720P60
    (clocks_per_line         => to_unsigned(1650, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(750, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1280, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(720, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(110, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1607, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(41, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1611, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(261, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1541, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1611, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(51, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(91, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    6                        => -- C_720P5994
    (clocks_per_line         => to_unsigned(1650, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(750, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1280, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(720, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(110, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1607, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(41, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1611, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(261, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1541, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1611, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(51, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(91, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    5                        => -- C_720P50
    (clocks_per_line         => to_unsigned(1980, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(750, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1280, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(720, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(440, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1937, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(41, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1941, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(261, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1543, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1941, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(51, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(91, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    10                       => -- C_1080I60
    (clocks_per_line         => to_unsigned(2200, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(88, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2158, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(1145, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(1057, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(7, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(563, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(569, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1013, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1057, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(1233, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(2113, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(563, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(568, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '1'
    ),
    2                        => -- C_1080I5994
    (clocks_per_line         => to_unsigned(2200, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(88, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2158, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(1145, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(1057, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(7, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(563, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(569, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1013, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1057, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(1233, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(2113, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(563, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(1101, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(568, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '1'
    ),
    1                        => -- C_1080I50
    (clocks_per_line         => to_unsigned(2640, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(528, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2596, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(1365, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(1321, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2597, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(1277, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(1321, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(2597, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(7, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(563, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(569, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1013, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1277, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(1321, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(1453, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(2333, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(2597, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(1321, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(563, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(1321, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(568, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '1'
    ),
    7                        => -- C_1080P30
    (clocks_per_line         => to_unsigned(2200, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(88, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2158, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(2113, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    13                       => -- C_1080P2997
    (clocks_per_line         => to_unsigned(2200, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(88, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2158, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(2113, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(2157, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    11                       => -- C_1080P25
    (clocks_per_line         => to_unsigned(2640, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(528, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2598, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2597, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(2115, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(2597, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    3                        => -- C_1080P24
    (clocks_per_line         => to_unsigned(2750, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(638, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2708, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2707, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(2115, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(2707, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    9                        => -- C_1080P2398
    (clocks_per_line         => to_unsigned(2750, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(1920, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(638, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(2708, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(45, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(2707, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(133, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(2115, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(2707, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(34, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    others                   =>
    (clocks_per_line         => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '0',
    hramp_increment          => to_unsigned(0, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(0, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    )
    -- END GENERATED video-timings:vhdl_sync_config_array
  );

  -- Half-width 1080p (timing id C_1080P_HALF), one entry per t_half_rate.
  -- BEGIN GENERATED video-timings:vhdl_half_width_sync_configs yaml-sha256:302fd43878c0
  type t_video_sync_config_half_array is array (0 to 3) of t_video_sync_config;

  constant C_VIDEO_SYNC_CONFIG_HALF : t_video_sync_config_half_array := (
    0                        => -- C_HALF_RATE_60 (1080p60h)
    (clocks_per_line         => to_unsigned(1100, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(960, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(44, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1058, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(23, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1079, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(67, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1057, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1079, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(68, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    1                        => -- C_HALF_RATE_5994 (1080p59.94h)
    (clocks_per_line         => to_unsigned(1100, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(960, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(44, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1058, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(23, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1079, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(67, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1057, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1079, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(68, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    2                        => -- C_HALF_RATE_50 (1080p50h)
    (clocks_per_line         => to_unsigned(1320, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(960, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(264, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1278, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(23, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1299, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(67, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1058, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1299, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(68, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    ),
    others                   => -- unused rate code: the 60 Hz line
    (clocks_per_line         => to_unsigned(1100, C_VIDEO_SYNC_DATA_WIDTH),
    lines_per_frame          => to_unsigned(1125, C_VIDEO_SYNC_DATA_WIDTH),
    frame_width              => to_unsigned(960, C_VIDEO_SYNC_DATA_WIDTH),
    frame_height             => to_unsigned(1080, C_VIDEO_SYNC_DATA_WIDTH),
    h_front_porch            => to_unsigned(44, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_clks               => to_unsigned(1058, C_VIDEO_SYNC_DATA_WIDTH),
    fsync_lines              => to_unsigned(4, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_0             => to_unsigned(23, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    hsync_clks_b_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_0             => to_unsigned(1079, C_VIDEO_SYNC_DATA_WIDTH),
    csync_clks_1             => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_a_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_1        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_2x_b_clks_0        => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_a_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_1       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_1      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_clks_0       => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    eq_pulses_b_lines_0      => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_1 => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_a_clks_0 => to_unsigned(67, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_1 => to_unsigned(1057, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_b_clks_0 => to_unsigned(1079, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_c_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_1 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    csync_serration_d_clks_0 => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_1           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_1          => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_clks_0           => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_a_lines_0          => to_unsigned(6, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_1           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_1          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_clks_0           => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    vsync_b_lines_0          => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH),
    trisync_en               => '1',
    hramp_increment          => to_unsigned(68, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    vramp_increment          => to_unsigned(60, C_VIDEO_SYNC_ACCUMULATOR_WIDTH),
    top_field_first          => '1',
    is_interlaced            => '0'
    )
  );
  -- END GENERATED video-timings:vhdl_half_width_sync_configs

  -- Active-video window (ramp origin on active video, Lars 2026-12-17):
  -- AVID opens on each field's first active line per BT.656 / BT.1358 /
  -- ST 296 / ST 274 instead of after V blanking lumped at the top of the
  -- field. From config/video_active_window.yaml.
  -- BEGIN GENERATED video-timings:vhdl_avid_window yaml-sha256:8d1188fbb9e1
  -- AVID opens on f1_first..f1_last and f2_first..f2_last of the generator's
  -- line counter (f2 empty when progressive): each field's first active line.
  type t_video_avid_window is record
    f1_first : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    f1_last  : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    f2_first : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
    f2_last  : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);
  end record;
  type t_video_avid_window_array is array (0 to 15) of t_video_avid_window;

  constant C_VIDEO_AVID_WINDOW_ARRAY : t_video_avid_window_array := (
    0  => (f1_first => to_unsigned(21, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(260, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(283, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(522, C_VIDEO_SYNC_DATA_WIDTH)), -- C_NTSC: 525i SMPTE 170M / BT.656: first active line 21 / 283
    1  => (f1_first => to_unsigned(21, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(560, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(584, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(1123, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080I50: 1080i ST 274: first active line 21 / 584
    2  => (f1_first => to_unsigned(21, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(560, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(584, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(1123, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080I5994: 1080i ST 274: first active line 21 / 584
    3  => (f1_first => to_unsigned(42, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(1121, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080P24: 1080p ST 274: first active line 42
    4  => (f1_first => to_unsigned(43, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(522, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_480P: 525p BT.1358: first active line 43
    5  => (f1_first => to_unsigned(26, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(745, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_720P50: 720p ST 296: first active line 26
    6  => (f1_first => to_unsigned(26, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(745, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_720P5994: 720p ST 296: first active line 26
    7  => (f1_first => to_unsigned(42, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(1121, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080P30: 1080p ST 274: first active line 42
    8  => (f1_first => to_unsigned(23, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(310, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(336, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(623, C_VIDEO_SYNC_DATA_WIDTH)), -- C_PAL: 625i BT.656: first active line 23 / 336
    9  => (f1_first => to_unsigned(42, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(1121, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080P2398: 1080p ST 274: first active line 42
    10 => (f1_first => to_unsigned(21, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(560, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(584, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(1123, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080I60: 1080i ST 274: first active line 21 / 584
    11 => (f1_first => to_unsigned(42, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(1121, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080P25: 1080p ST 274: first active line 42
    12 => (f1_first => to_unsigned(50, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(625, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_576P: 625p BT.1358: first active line 45 (counter = line + 5)
    13 => (f1_first => to_unsigned(42, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(1121, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_1080P2997: 1080p ST 274: first active line 42
    14 => (f1_first => to_unsigned(26, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(745, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH)), -- C_720P60: 720p ST 296: first active line 26
    15 => (f1_first => to_unsigned(42, C_VIDEO_SYNC_DATA_WIDTH), f1_last => to_unsigned(1121, C_VIDEO_SYNC_DATA_WIDTH), f2_first => to_unsigned(1, C_VIDEO_SYNC_DATA_WIDTH), f2_last => to_unsigned(0, C_VIDEO_SYNC_DATA_WIDTH))  -- C_1080P_HALF: 1080p ST 274: first active line 42
  );
  -- END GENERATED video-timings:vhdl_avid_window

  -- The generator's config for a timing id. With half_width false this is
  -- C_VIDEO_SYNC_CONFIG_ARRAY(timing) and nothing else (the 15 timings and
  -- the bitstreams without C_ENABLE_HALF_WIDTH are unchanged); with it true,
  -- id C_1080P_HALF takes C_VIDEO_SYNC_CONFIG_HALF(half_rate).
  function sync_config(
    timing     : t_video_timing_id;
    half_rate  : t_half_rate;
    half_width : boolean
  ) return t_video_sync_config;

end package;

package body video_sync_pkg is

  function sync_config(
    timing     : t_video_timing_id;
    half_rate  : t_half_rate;
    half_width : boolean
  ) return t_video_sync_config is
  begin
    if half_width and timing = C_1080P_HALF then
      return C_VIDEO_SYNC_CONFIG_HALF(to_integer(unsigned(half_rate)));
    end if;
    return C_VIDEO_SYNC_CONFIG_ARRAY(to_integer(unsigned(timing)));
  end function;

end package body video_sync_pkg;
