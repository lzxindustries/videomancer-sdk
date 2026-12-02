-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2026 LZX Industries LLC
-- File: delay_bram_u.vhd - Fixed pipeline delay in block RAM (drop-in for a flip-flop chain)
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
--   Delays `a` and `enable` by exactly G_NUM_STAGES clocks, cycle for cycle
--   the same as the flip-flop chain
--
--     s(0) <= a; s(i) <= s(i-1); result <= s(G_NUM_STAGES)
--
--   (the `delay_u` pattern several programs carry), but in one iCE40 block
--   RAM instead of G_NUM_STAGES x (G_WIDTH + 1) logic cells. The shift never
--   stops: `enable` is delayed alongside the data as an extra RAM bit, so
--   `valid` is `enable` G_NUM_STAGES clocks ago and `result` is `a`
--   G_NUM_STAGES clocks ago whether or not `enable` was high. From a zeroed
--   RAM the first G_NUM_STAGES outputs are zero, as the chain's are.
--
--   Proven equivalent to delay_u (G_WIDTH 10, G_NUM_STAGES 20) with yosys
--   equiv_simple over 24 steps (tools/equiv-check/delay_bram_u_proof.ys),
--   plan Stage 5, 2026-09-26.
--
-- Timing Behavior:
--   Latency: G_NUM_STAGES clocks (minimum 2). The RAM depth is the power of
--   two above G_NUM_STAGES so the read address never meets the write address.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity delay_bram_u is
  generic (
    G_WIDTH      : integer := 10;
    G_NUM_STAGES : integer := 20
  );
  port (
    clk    : in  std_logic;
    enable : in  std_logic;
    a      : in  unsigned(G_WIDTH - 1 downto 0);
    result : out unsigned(G_WIDTH - 1 downto 0);
    valid  : out std_logic
  );
end entity delay_bram_u;

architecture rtl of delay_bram_u is

  function addr_bits(n : integer) return integer is
    variable b : integer := 1;
  begin
    while 2 ** b <= n loop
      b := b + 1;
    end loop;
    return b;
  end function;

  constant C_ADDR_BITS : integer := addr_bits(G_NUM_STAGES);

  type t_ram is array (0 to 2 ** C_ADDR_BITS - 1) of std_logic_vector(G_WIDTH downto 0);
  signal s_ram : t_ram := (others => (others => '0'));
  signal s_wr  : unsigned(C_ADDR_BITS - 1 downto 0) := (others => '0');
  signal s_q   : std_logic_vector(G_WIDTH downto 0) := (others => '0');

begin

  assert G_NUM_STAGES >= 2
    report "delay_bram_u: G_NUM_STAGES must be at least 2"
    severity failure;

  p_write : process (clk)
  begin
    if rising_edge(clk) then
      s_ram(to_integer(s_wr)) <= enable & std_logic_vector(a);
      s_wr <= s_wr + 1;
    end if;
  end process;

  -- At the edge that writes sample n at s_wr, the sample written
  -- G_NUM_STAGES edges ago sits at s_wr - G_NUM_STAGES; the synchronous
  -- read presents it after this same edge, exactly when the flip-flop
  -- chain would present s(G_NUM_STAGES).
  p_read : process (clk)
  begin
    if rising_edge(clk) then
      s_q <= s_ram(to_integer(s_wr - to_unsigned(G_NUM_STAGES, C_ADDR_BITS)));
    end if;
  end process;

  result <= unsigned(s_q(G_WIDTH - 1 downto 0));
  valid  <= s_q(G_WIDTH);

end architecture rtl;
