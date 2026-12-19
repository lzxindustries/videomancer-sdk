--------------------------------------------------------------------------------
-- Videomancer SDK - tb_program_top_latency.vhd
-- Copyright (C) 2026 LZX Industries LLC. All Rights Reserved.
--
-- Measures a program_top's output timing against its input:
--   * every input/output hsync_n falling edge  (IH / OH)
--   * every input/output avid rising and falling edge (IA / OA / IAF / OAF)
-- and writes them, one per line with the cycle number, to latency_events.txt.
-- run_program_latency.py turns these into per-signal latencies modulo the
-- line period and checks that avid and hsync leave the program with the
-- same latency.
--
-- Why it matters: on HD HDMI and on the ADV7393 the chroma phase of the 4:2:2
-- bus is counted from HSYNC (the core sends no DE pin), while the core's
-- 4:4:4 -> 4:2:2 converter starts its Cb/Cr phase from avid. A program whose
-- avid leaves one clock earlier or later than its hsync swaps Cb and Cr on
-- every pixel (hue turned towards its complement), whatever the mix setting.
--
-- The stream record fields are templated by run_program_latency.py:
--   @C0@ @C1@ @C2@ = y u v (YUV cores) or g b r (GBR cores).
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

library work;
use work.all;
use work.video_stream_pkg.all;
use work.core_pkg.all;
use work.core_select_pkg.all;

entity tb_program_top_latency is
    generic (
        G_N_COLS    : integer := 92;   -- active pixels per line
        G_H_BLANK   : integer := 64;   -- blanking pixels per line (period 156)
        G_HSYNC_W   : integer := 8;    -- hsync_n low width
        G_N_ROWS    : integer := 24;
        G_V_BLANK   : integer := 6;
        G_FRAMES    : integer := 4;
        G_REG_VALUE : integer := 0     -- value written to registers 0..7
    );
end entity tb_program_top_latency;

architecture tb of tb_program_top_latency is
    constant C_CLK_PERIOD : time := 10 ns;
    signal clk      : std_logic := '0';
    signal data_in  : t_program_stream;
    signal data_out : t_program_stream;
    signal regs_in  : t_spi_ram := (others => (others => '0'));
    signal sim_done : boolean   := false;
    signal cycle    : integer   := 0;
begin
    clk <= not clk after C_CLK_PERIOD / 2 when not sim_done else '0';

    dut_inst : entity work.program_top
        port map (
            clk          => clk,
            registers_in => regs_in,
            data_in      => data_in,
            data_out     => data_out
        );

    p_regs : process
    begin
        for i in 0 to 7 loop
            regs_in(i) <= std_logic_vector(to_unsigned(G_REG_VALUE, 10));
        end loop;
        wait;
    end process;

    -- Event logger: one line per edge, "<tag> <cycle>".
    p_log : process (clk)
        file     f_out  : text open write_mode is "latency_events.txt";
        variable v_line : line;
        variable v_prev_ih, v_prev_oh : std_logic := '1';
        variable v_prev_ia, v_prev_oa : std_logic := '0';
        procedure ev(tag : string; t : integer) is
        begin
            write(v_line, tag);
            write(v_line, ' ');
            write(v_line, t);
            writeline(f_out, v_line);
        end procedure;
    begin
        if rising_edge(clk) then
            cycle <= cycle + 1;
            -- Sample what the DUT sees / drives at this edge.
            if data_in.hsync_n = '0' and v_prev_ih = '1' then ev("IH", cycle); end if;
            if data_in.avid = '1' and v_prev_ia = '0' then ev("IA", cycle); end if;
            if data_in.avid = '0' and v_prev_ia = '1' then ev("IAF", cycle); end if;
            if data_out.hsync_n = '0' and v_prev_oh = '1' then ev("OH", cycle); end if;
            if data_out.avid = '1' and v_prev_oa = '0' then ev("OA", cycle); end if;
            if data_out.avid = '0' and v_prev_oa = '1' then ev("OAF", cycle); end if;
            v_prev_ih := data_in.hsync_n;
            v_prev_ia := data_in.avid;
            v_prev_oh := data_out.hsync_n;
            v_prev_oa := data_out.avid;
        end if;
    end process;

    p_main : process
        procedure line_out(active : boolean; first_vs : boolean; row : integer) is
            variable v : integer;
        begin
            for c in 0 to G_H_BLANK + G_N_COLS - 1 loop
                if c < G_HSYNC_W then
                    data_in.hsync_n <= '0';
                else
                    data_in.hsync_n <= '1';
                end if;
                if first_vs then
                    data_in.vsync_n <= '0';
                else
                    data_in.vsync_n <= '1';
                end if;
                if active and c >= G_H_BLANK then
                    v := 64 + ((c - G_H_BLANK) * 9 + row * 5) mod 896;
                    data_in.@C0@   <= std_logic_vector(to_unsigned(v, 10));
                    data_in.@C1@   <= std_logic_vector(to_unsigned(300 + (c mod 7) * 50, 10));
                    data_in.@C2@   <= std_logic_vector(to_unsigned(700 - (c mod 5) * 60, 10));
                    data_in.avid <= '1';
                else
                    data_in.@C0@   <= std_logic_vector(to_unsigned(64, 10));
                    data_in.@C1@   <= std_logic_vector(to_unsigned(512, 10));
                    data_in.@C2@   <= std_logic_vector(to_unsigned(512, 10));
                    data_in.avid <= '0';
                end if;
                wait until rising_edge(clk);
            end loop;
        end procedure;
    begin
        data_in.@C0@    <= std_logic_vector(to_unsigned(64, 10));
        data_in.@C1@    <= std_logic_vector(to_unsigned(512, 10));
        data_in.@C2@    <= std_logic_vector(to_unsigned(512, 10));
        data_in.avid    <= '0';
        data_in.hsync_n <= '1';
        data_in.vsync_n <= '1';
        data_in.field_n <= '1';
        for i in 0 to 15 loop
            wait until rising_edge(clk);
        end loop;
        for fr in 0 to G_FRAMES - 1 loop
            for vb in 0 to G_V_BLANK - 1 loop
                line_out(false, vb < 3, 0);
            end loop;
            for row in 0 to G_N_ROWS - 1 loop
                line_out(true, false, row);
            end loop;
        end loop;
        -- Flush: blank lines so deep pipelines drain.
        for vb in 0 to 3 loop
            line_out(false, false, 0);
        end loop;
        report "OUT_AVID_END=" & std_logic'image(data_out.avid) severity note;
        report "LATENCY_TB_DONE" severity note;
        sim_done <= true;
        wait for C_CLK_PERIOD;
        std.env.stop(0);
        wait;
    end process;
end architecture tb;
