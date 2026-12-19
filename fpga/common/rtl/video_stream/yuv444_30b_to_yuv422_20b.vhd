-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: yuv444_30b_to_yuv422_20b.vhd - YUV444 24/30 to YUV422 16/20 Converter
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
--   Converts a YUV444 stream to a YUV422 stream with variable bit depth.
--
-- Pipeline Architecture:
--   Stage 0: Input register (Y, U, V, sync signals)         [1 cycle]
--   Stage 1: Sync delay + phase mux (U/V to C channel)      [1 cycle]
--   Stage 2: Output alignment register (Y, C data)           [1 cycle]
--
-- Latency:
--   Sync outputs:  2 clock cycles from sync inputs  (input reg + sync delay)
--   Y/C data out:  3 clock cycles from data inputs  (input reg + mux + output)
--   Note: Sync signals arrive 1 clock cycle before the corresponding
--   Y/C data. This is by design to match downstream pipeline alignment.
--
-- Chroma phase (G_HSYNC_PHASE):
--   false: the Cb/Cr phase restarts when avid falls and steps once per
--     avid pixel (the original behaviour).
--   true: the phase restarts at every falling edge of hsync_n and steps
--     every clock, loaded so that the first active pixel is Cb when the
--     hsync-to-avid distance has the parity given on i_hsync_avid_parity
--     (measured by the caller on a stream whose avid is trusted, e.g. the
--     program input). The ADV7513 (DE generated from HSYNC) and the ADV7393
--     count the 4:2:2 pairs from HSYNC, so this ties the phase to what the
--     receivers use. For a program whose avid leaves with its hsync the
--     output is identical; a program whose avid is held high, or leaves an
--     odd number of clocks off its hsync, no longer swaps Cb and Cr
--     (Discord 2026-12-16/19: blue tint at mix 0).

--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.video_stream_pkg.all;
use work.video_timing_pkg.all;
use work.core_pkg.all;

entity yuv444_30b_to_yuv422_20b is
    generic (
        -- false: phase-0 = U (Cr-first after ADV7181 cr_cb_swap, ADV7393 bus).
        -- true:  phase-0 = V (Cb-first for ADV7513 Style-3 + Table 59 CSC).
        G_CB_FIRST    : boolean := false;
        G_HSYNC_PHASE : boolean := false
    );
    port (
        clk : in std_logic;
        i_data : in t_video_stream_yuv444_30b;
        o_data : out t_video_stream_yuv422_20b;
        i_hsync_avid_parity : in std_logic := '0'
    );
end yuv444_30b_to_yuv422_20b;

architecture rtl of yuv444_30b_to_yuv422_20b is

    -- Constants
    constant C_BIT_DEPTH : integer := i_data.y'length;

    -- Input registers
    signal s_y_in : std_logic_vector(C_BIT_DEPTH - 1 downto 0) := (others => '0');
    signal s_u_in : std_logic_vector(C_BIT_DEPTH - 1 downto 0) := (others => '0');
    signal s_v_in : std_logic_vector(C_BIT_DEPTH - 1 downto 0) := (others => '0');
    signal s_hsync_n_in : std_logic := '1';
    signal s_vsync_n_in : std_logic := '1';
    signal s_avid_in : std_logic := '0';
    signal s_field_n_in : std_logic := '1';

    -- Sync signal delay chain (1 cycle after input register)
    signal s_hsync_n_d1 : std_logic := '1';
    signal s_vsync_n_d1 : std_logic := '1';
    signal s_avid_d1 : std_logic := '0';
    signal s_field_n_d1 : std_logic := '1';

    -- Phase control
    signal s_phase_reset : std_logic := '0';
    signal s_phase : std_logic := '0'; -- 0 = U/Cb, 1 = V/Cr

    -- YUV422 output registers
    signal s_yuv422_y : std_logic_vector(C_BIT_DEPTH - 1 downto 0) := (others => '0');
    signal s_yuv422_c : std_logic_vector(C_BIT_DEPTH - 1 downto 0) := (others => '0');
    signal s_yuv422_y_out : std_logic_vector(C_BIT_DEPTH - 1 downto 0) := (others => '0');
    signal s_yuv422_c_out : std_logic_vector(C_BIT_DEPTH - 1 downto 0) := (others => '0');

begin

    -- Phase reset detection (falling edge of AVID delay chain)
    s_phase_reset <= '1' when (s_avid_in = '0' and s_avid_d1 = '1') else
        '0';

    -- Main processing pipeline
    process (clk)
    begin
        if rising_edge(clk) then
            -- Input registers
            s_y_in <= i_data.y;
            s_u_in <= i_data.u;
            s_v_in <= i_data.v;
            s_hsync_n_in <= i_data.hsync_n;
            s_vsync_n_in <= i_data.vsync_n;
            s_avid_in <= i_data.avid;
            s_field_n_in <= i_data.field_n;

            -- Sync signal delay chain (1 cycle after input register)
            s_hsync_n_d1 <= s_hsync_n_in;
            s_vsync_n_d1 <= s_vsync_n_in;
            s_avid_d1 <= s_avid_in;
            s_field_n_d1 <= s_field_n_in;

            -- Phase control logic
            if G_HSYNC_PHASE then
                -- s_phase is the phase of the pixel in the input registers.
                -- At the first hsync_n low pixel (distance 0) load the phase
                -- of distance 1 so that distance D (the first active pixel)
                -- gets phase 0 (U/Cb): (D - 1) mod 2 = not parity(D).
                if s_hsync_n_in = '0' and s_hsync_n_d1 = '1' then
                    s_phase <= not i_hsync_avid_parity;
                else
                    s_phase <= not s_phase;
                end if;
            elsif s_phase_reset = '1' then
                s_phase <= '0'; -- Start with U/Cb phase
            elsif s_avid_in = '1' then
                s_phase <= not s_phase; -- Toggle phase each valid pixel
            end if;

            -- YUV444 to YUV422 conversion
            -- Y always passes through, U/V alternate on C
            s_yuv422_y <= s_y_in;
            case s_phase is
                when '0' =>
                    if G_CB_FIRST then
                        s_yuv422_c <= s_v_in;
                    else
                        s_yuv422_c <= s_u_in;
                    end if;
                when '1' =>
                    if G_CB_FIRST then
                        s_yuv422_c <= s_u_in;
                    else
                        s_yuv422_c <= s_v_in;
                    end if;
                when others =>
                    null;
            end case;

            -- Second delay stage to align with sync delay (2 cycles total)
            s_yuv422_y_out <= s_yuv422_y;
            s_yuv422_c_out <= s_yuv422_c;

        end if;
    end process;

    -- Output assignments with 2-cycle delay
    o_data.y <= s_yuv422_y_out;
    o_data.c <= s_yuv422_c_out;

    -- Sync outputs with 2-cycle delay
    o_data.hsync_n <= s_hsync_n_d1;
    o_data.vsync_n <= s_vsync_n_d1;
    o_data.avid <= s_avid_d1;
    o_data.field_n <= s_field_n_d1;

end architecture rtl;