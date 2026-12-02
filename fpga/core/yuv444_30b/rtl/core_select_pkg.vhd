-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: core_select_pkg.vhd - What the YUV 4:4:4 core selects in the shared core_top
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
-- The build selects a core by compiling this directory (Makefile CORE). The
-- shared core_top elaborates its colourspace branches on C_CORE_GBR and hands
-- the program its stream through to_program / to_yuv444 / to_gbr444. VHDL
-- checks field names and port types at analysis even in a generate that is
-- never elaborated, so both cores declare every overload: the one for this
-- core's colourspace is the identity, the other is never elaborated.

library ieee;
use ieee.std_logic_1164.all;

library work;
use work.video_stream_pkg.all;

package core_select_pkg is

  constant C_CORE_GBR : boolean := false;

  subtype t_program_stream is t_video_stream_yuv444_30b;

  function to_program(x : t_video_stream_yuv444_30b) return t_program_stream;
  function to_program(x : t_video_stream_gbr444_30b) return t_program_stream;
  function to_yuv444(x : t_program_stream) return t_video_stream_yuv444_30b;
  function to_gbr444(x : t_program_stream) return t_video_stream_gbr444_30b;

end package core_select_pkg;

package body core_select_pkg is

  function to_program(x : t_video_stream_yuv444_30b) return t_program_stream is
  begin
    return x;
  end function;

  -- GBR branch: never elaborated in the YUV core.
  function to_program(x : t_video_stream_gbr444_30b) return t_program_stream is
    variable r : t_program_stream;
  begin
    r.y := (others => '0');
    r.u := (others => '0');
    r.v := (others => '0');
    r.avid := '0';
    r.hsync_n := '1';
    r.vsync_n := '1';
    r.field_n := '1';
    return r;
  end function;

  function to_yuv444(x : t_program_stream) return t_video_stream_yuv444_30b is
  begin
    return x;
  end function;

  -- GBR branch: never elaborated in the YUV core.
  function to_gbr444(x : t_program_stream) return t_video_stream_gbr444_30b is
    variable r : t_video_stream_gbr444_30b;
  begin
    r.g := (others => '0');
    r.b := (others => '0');
    r.r := (others => '0');
    r.avid := '0';
    r.hsync_n := '1';
    r.vsync_n := '1';
    r.field_n := '1';
    return r;
  end function;

end package body core_select_pkg;
