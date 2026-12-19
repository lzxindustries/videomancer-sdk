--------------------------------------------------------------------------------
-- Videomancer SDK - tb_yuv422_hsync_phase.vhd
-- Copyright (C) 2026 LZX Industries LLC. All Rights Reserved.
--
-- Checks yuv444_30b_to_yuv422_20b's chroma phase against HSYNC, the reference
-- the ADV7513 (DE from HSYNC) and the ADV7393 use. U is held at 300 and V at
-- 700 on every clock, so each C sample tells which lane it came from.
--
-- The "program input" stream is always well formed: hsync_n falls, avid
-- rises G_D clocks later. Its hsync-to-avid parity is measured as core_top
-- does. The converter input ("program output") is that stream delayed by 6
-- clocks and then broken according to G_MODE:
--   0 well formed      1 avid held high      2 avid held low
--   3 hsync one clock late (odd program)     4 avid two clocks early
-- Expected: in every mode, with G_HSYNC_PHASE true, the lane at each
-- position after the converter's output hsync falling edge equals the lane
-- that mode 0 gives with G_HSYNC_PHASE false (the reference). The testbench
-- writes "pos lane" for the last active line to phase_out.txt and reports
-- PHASE_MISMATCHES=<n> against its own model of the reference.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

library work;
use work.video_stream_pkg.all;

entity tb_yuv422_hsync_phase is
    generic (
        G_D           : integer := 192;  -- hsync fall to avid rise (program input)
        G_ACTIVE      : integer := 64;
        G_PERIOD      : integer := 300;
        G_LINES       : integer := 6;
        G_MODE        : integer := 0;
        G_HSYNC_PHASE : boolean := true
    );
end entity;

architecture tb of tb_yuv422_hsync_phase is
    constant C_PIPE : integer := 6;
    signal clk      : std_logic := '0';
    signal done     : boolean := false;
    signal pin      : t_video_stream_yuv444_30b;          -- program input
    signal pout     : t_video_stream_yuv444_30b;          -- program output
    signal o        : t_video_stream_yuv422_20b;
    signal s_hs_prev, s_av_prev : std_logic := '1';
    signal s_lsb, s_parity      : std_logic := '0';
    signal s_mism, s_checked    : integer := 0;

    type t_hist is array (0 to C_PIPE) of t_video_stream_yuv444_30b;
    signal hist : t_hist;
begin
    clk <= not clk after 5 ns when not done else '0';

    -- Parity measurement, as in core_top p_hsync_avid_parity.
    process (clk)
    begin
        if rising_edge(clk) then
            s_hs_prev <= pin.hsync_n;
            s_av_prev <= pin.avid;
            if pin.hsync_n = '0' and s_hs_prev = '1' then
                s_lsb <= '1';
            else
                s_lsb <= not s_lsb;
            end if;
            if pin.avid = '1' and s_av_prev = '0' then
                s_parity <= s_lsb;
            end if;
        end if;
    end process;

    -- "Program": a C_PIPE-clock delay, then broken per G_MODE.
    process (clk)
        variable v : t_video_stream_yuv444_30b;
    begin
        if rising_edge(clk) then
            hist(0) <= pin;
            for i in 1 to C_PIPE loop
                hist(i) <= hist(i - 1);
            end loop;
        end if;
    end process;

    process (all)
        variable v : t_video_stream_yuv444_30b;
    begin
        v := hist(C_PIPE - 1);
        case G_MODE is
            when 1 => v.avid := '1';
            when 2 => v.avid := '0';
            when 3 => v.hsync_n := hist(C_PIPE).hsync_n;      -- hsync 1 late
            when 4 => v.avid := hist(C_PIPE - 3).avid;        -- avid 2 early
            when others => null;
        end case;
        pout <= v;
    end process;

    dut : entity work.yuv444_30b_to_yuv422_20b
        generic map (G_HSYNC_PHASE => G_HSYNC_PHASE)
        port map (clk => clk, i_data => pout, o_data => o,
                  i_hsync_avid_parity => s_parity);

    p_stim : process
    begin
        pin.y <= std_logic_vector(to_unsigned(512, 10));
        pin.u <= std_logic_vector(to_unsigned(300, 10));
        pin.v <= std_logic_vector(to_unsigned(700, 10));
        pin.vsync_n <= '1';
        pin.field_n <= '1';
        pin.hsync_n <= '1';
        pin.avid <= '0';
        -- Start mid-line so the old converter's free phase is arbitrary.
        for i in 0 to 37 loop
            wait until rising_edge(clk);
        end loop;
        for l in 0 to G_LINES - 1 loop
            for t in 0 to G_PERIOD - 1 loop
                if t < 10 then pin.hsync_n <= '0'; else pin.hsync_n <= '1'; end if;
                if t >= G_D and t < G_D + G_ACTIVE then pin.avid <= '1'; else pin.avid <= '0'; end if;
                wait until rising_edge(clk);
            end loop;
        end loop;
        for i in 0 to 20 loop
            wait until rising_edge(clk);
        end loop;
        done <= true;
        wait;
    end process;

    -- Monitor: positions relative to the converter's output hsync falling
    -- edge. Data leaves one clock after sync, so the C sample of the pixel
    -- whose sync was at position p appears at p + 1.
    p_mon : process (clk)
        file f : text open write_mode is "phase_out.txt";
        variable ln : line;
        variable pos : integer := -100000;
        variable prev_hs : std_logic := '1';
        variable line_no : integer := 0;
        variable mism : integer := 0;
        variable lane, want : integer;
        variable d_out : integer;
    begin
        if rising_edge(clk) then
            if o.hsync_n = '0' and prev_hs = '1' then
                pos := 0;
                line_no := line_no + 1;
            else
                pos := pos + 1;
            end if;
            prev_hs := o.hsync_n;
            -- The receiver's DE window is fixed relative to the hsync it
            -- receives (G_D after it, plus the converter's one-clock data
            -- lag), whatever the program did to its data or avid.
            d_out := G_D;
            if line_no >= 3 and pos >= d_out + 1 and pos < d_out + 1 + G_ACTIVE then
                if unsigned(o.c) = 300 then lane := 0; elsif unsigned(o.c) = 700 then lane := 1; else lane := 9; end if;
                want := (pos - (d_out + 1)) mod 2;   -- receiver: Cb first at its DE start
                if lane /= want then
                    mism := mism + 1;
                end if;
                s_mism <= mism;
                s_checked <= s_checked + 1;
                if line_no = G_LINES - 1 then
                    write(ln, pos - (d_out + 1)); write(ln, ' '); write(ln, lane);
                    writeline(f, ln);
                end if;
            end if;
        end if;
    end process;

    process
    begin
        wait until done;
        wait for 20 ns;
        report "PHASE_MISMATCHES=" & integer'image(s_mism)
            & " CHECKED=" & integer'image(s_checked) severity note;
        std.env.stop(0);
    end process;
end architecture;
