-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: video_field_detector.vhd - Video Field Detector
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
--   Detects field parity (odd/even) and interlace status from raw hsync and
--   vsync signals. Counts hsync edges between vsync events and compares
--   consecutive field lengths to determine interlace vs progressive.
--
-- Timing Behavior:
--   This is an event-driven detector, not a fixed-depth pipeline.
--   field_n and is_interlaced update on vsync rising edges from that V
--   sync's own position in its line against the measured line length
--   (R8: previously from the two preceding V syncs). Valid from the
--   first vsync edge after a full line has been measured.
--   Internally uses 1-cycle edge detection on hsync and vsync.
--
-- Authors:
--   Lars Larsen

--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity video_field_detector is
    generic (
        G_LINE_COUNTER_WIDTH : positive := 12
    );
    port (
        clk : in std_logic;
        hsync : in std_logic;
        vsync : in std_logic;
        field_n : out std_logic;
        is_interlaced : out std_logic
    );
end entity;

architecture rtl of video_field_detector is
    signal s_hsync_prev : std_logic := '1';
    signal s_vsync_prev : std_logic := '1';
    signal s_pixel_counter : unsigned(G_LINE_COUNTER_WIDTH -1 downto 0) := (others => '0');
    -- Clocks between the last two HSYNC edges: the measured line length.
    signal s_line_length : unsigned(G_LINE_COUNTER_WIDTH -1 downto 0) := (others => '0');
    signal s_last_vsync_pixel_pos : unsigned(G_LINE_COUNTER_WIDTH -1 downto 0) := (others => '0');
    signal s_field_parity : std_logic := '0';
    signal s_interlaced : std_logic := '0';
begin
    process (clk)
        variable v_quarter : unsigned(G_LINE_COUNTER_WIDTH -1 downto 0);
        variable v_threeq  : unsigned(G_LINE_COUNTER_WIDTH -1 downto 0);
        variable v_delta   : unsigned(G_LINE_COUNTER_WIDTH -1 downto 0);
    begin
        if rising_edge(clk) then
            s_hsync_prev <= hsync;
            s_vsync_prev <= vsync;
            s_pixel_counter <= s_pixel_counter + 1;
            -- HSYNC rising edge: latch the line length, reset the position counter
            if s_hsync_prev = '0' and hsync = '1' then
                s_line_length <= s_pixel_counter + 1;
                s_pixel_counter <= (others => '0');
            end if;
            -- VSYNC rising edge: classify THIS field from THIS V sync's position
            -- in its line (R8, 2026-09-27). Before, the decision for field N
            -- compared the positions of V syncs N-1 and N-2 (the assignment to
            -- the position register was not visible to the compare in the same
            -- cycle), a relative test that one line of jitter on the input's V
            -- position flipped for one field; the bench showed Sync Out carrying
            -- the other field's sync pattern on about 1 vertical interval in 40.
            -- The mapping is kept: parity '1' (field_n '0') is the V sync that
            -- sits mid-line, '0' the one that coincides with an H sync, so the
            -- sync generator's per-format fsync seeds keep their meaning.
            if s_vsync_prev = '0' and vsync = '1' then
                v_quarter := shift_right(s_line_length, 2);
                v_threeq  := s_line_length - v_quarter;
                if s_pixel_counter < v_quarter or s_pixel_counter > v_threeq then
                    s_field_parity <= '0';  -- V sync on an H sync
                else
                    s_field_parity <= '1';  -- V sync half a line later
                end if;
                -- Interlaced when consecutive V syncs sit at different positions
                -- in the line by more than a quarter line (progressive: same
                -- position every frame, within jitter).
                if s_pixel_counter > s_last_vsync_pixel_pos then
                    v_delta := s_pixel_counter - s_last_vsync_pixel_pos;
                else
                    v_delta := s_last_vsync_pixel_pos - s_pixel_counter;
                end if;
                if v_delta > v_quarter and v_delta < v_threeq then
                    s_interlaced <= '1';
                else
                    s_interlaced <= '0';
                end if;
                s_last_vsync_pixel_pos <= s_pixel_counter;
            end if;
        end if;
    end process;

    field_n <= not s_field_parity;
    is_interlaced <= s_interlaced;
end architecture;