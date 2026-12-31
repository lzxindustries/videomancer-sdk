-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2025 LZX Industries LLC
-- File: sd_standalone_pkg.vhd - SD Standalone Core Configuration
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
--   Core configuration package for SD standalone video mode.
--   Standalone mode derives the pixel clock from the ADV7181C LLC pin
--   (i_vid_dec_clk). Firmware programs the decoder CP-PLL as master clock
--   and samples RGB 1V input; LLC = 27 MHz for all four SD bitstream
--   timings (NTSC, PAL, 480p, 576p). The FPGA divides LLC by 2 in fabric
--   for NTSC/PAL (13.5 MHz vid_clk) or passes 27 MHz PLL output for 480p/576p.
--
-- Authors:
--   Lars Larsen

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package core_config_pkg is
  constant C_ENABLE_ANALOG     : boolean := false;
  constant C_ENABLE_HDMI       : boolean := false;
  constant C_ENABLE_DUAL       : boolean := false;
  constant C_ENABLE_STANDALONE : boolean := true;
  constant C_ENABLE_SD         : boolean := true;
  constant C_ENABLE_HD         : boolean := false;
  -- Style-3 limited 422 Cb-first + Table 59 CSC (matches sd_dual HDMI pack;
  -- Style-1 standalone path classified cr_inverted on desk HIL 480p/NTSC).
  constant C_HDMI_STYLE1_CBCR_SWAP : boolean := true;
  constant C_HDMI_TX_422_STYLE3 : boolean := true;
  constant C_HDMI_STYLE3_CB_FIRST : boolean := true;
  constant C_HDMI_TX_LIMITED : boolean := true;
  -- Half-width 1080p50 / 59.94 / 60 (timing id 0xF, ABI 1.1): only the HD
  -- standalone bitstream elaborates it (Sync Out tri-level + RGB 1V).
  constant C_ENABLE_HALF_WIDTH : boolean := false;
end package core_config_pkg;
