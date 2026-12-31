-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2026 LZX Industries LLC
-- File: tb_video_sync_gen_ramp_origin.vhd - AVID (ramp origin) per format
-- License: GNU General Public License v3.0
--
-- Lars 2026-12-17: every ramp's H origin is the first active sample and its
-- V origin the first active line, of each field when interlaced. Programs
-- build their ramps from AVID, so this bench measures the standalone sync
-- generator's AVID over one whole frame per format, against the standards:
--
--   * each field's AVID lines are exactly [first, first + n - 1], counted in
--     the standard's line numbers from the field-1 V sync leading edge
--     (525i 21 / 283, 625i 23 / 336, 525p 43, 625p 45, 720p 26,
--     1080i 21 / 584, 1080p 42; n = active lines per field);
--   * every AVID run opens h_first clocks after its line's HSYNC leading
--     edge and lasts h_active clocks.
--
-- Measuring from the V sync edge, not the generator's line counter, keeps
-- the check independent of how the counter is numbered (576p's counter
-- runs 5 lines ahead of BT.1358's).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

library rtl_lib;
use rtl_lib.video_timing_pkg.all;
use rtl_lib.video_sync_pkg.all;

entity tb_video_sync_gen_ramp_origin is
  generic (runner_cfg : string);
end entity;

architecture tb of tb_video_sync_gen_ramp_origin is
  constant C_CLK_PERIOD : time := 10 ns;

  signal clk        : std_logic := '0';
  signal timing     : std_logic_vector(3 downto 0) := C_NTSC;
  signal half_rate  : std_logic_vector(1 downto 0) := C_HALF_RATE_60;
  signal hsync      : std_logic;
  signal vsync      : std_logic;
  signal avid       : std_logic;
  signal test_done  : std_logic := '0';

begin

  clk <= not clk after C_CLK_PERIOD / 2 when test_done = '0' else unaffected;

  -- As core_top's sync_out_gen in the standalone bitstreams.
  dut : entity rtl_lib.video_sync_generator
    generic map (
      G_LOCK_TO_REF      => false,
      G_PHASE_ADVANCE    => true,
      G_FIELD_FROM_HSYNC => true,
      G_HALF_WIDTH       => true
    )
    port map (
      clk                => clk,
      ref_hsync          => '1',
      ref_vsync          => '1',
      ref_field_n        => '1',
      timing             => timing,
      half_rate          => half_rate,
      phase_advance_clks => (others => '0'),
      trisync_p          => open,
      trisync_n          => open,
      hsync              => hsync,
      vsync              => vsync,
      avid               => avid
    );

  main : process

    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;

    -- Field 1's V sync starts at 0H, with the line's HSYNC; field 2's starts
    -- mid-line. Wait for a V sync leading edge that comes with an HSYNC one.
    procedure wait_field1_vsync(max_clks : integer) is
      variable v_vs_prev : std_logic := vsync;
      variable v_hs_prev : std_logic := hsync;
    begin
      for i in 1 to max_clks loop
        tick;
        if v_vs_prev = '0' and vsync = '1' and v_hs_prev = '0' and hsync = '1' then
          return;
        end if;
        v_vs_prev := vsync;
        v_hs_prev := hsync;
      end loop;
      check(false, "no field-1 vsync within " & integer'image(max_clks) & " clocks");
    end procedure;

    -- One frame from a field-1 V sync edge to the next.
    --   vs_line          : the standard's line number of the field-1 V sync start
    --   first1, first2   : the standard's first active line of each field (first2 = 0: progressive)
    --   n                : active lines per field
    --   h_first          : clocks from the HSYNC leading edge to the first active sample
    procedure check_origin(
      name     : string;
      h_total  : integer;
      v_total  : integer;
      h_active : integer;
      h_first  : integer;
      vs_line  : integer;
      first1   : integer;
      first2   : integer;
      n        : integer
    ) is
      variable v_clk       : integer := 0;
      variable v_line      : integer := vs_line;
      variable v_hs_clk    : integer := 0;
      variable v_hs_prev   : std_logic;
      variable v_vs_prev   : std_logic;
      variable v_av_prev   : std_logic;
      variable v_run       : integer := 0;
      variable v_f1_lines  : integer := 0;
      variable v_f2_lines  : integer := 0;
      variable v_f1_min    : integer := integer'high;
      variable v_f2_min    : integer := integer'high;
      variable v_outside   : integer := 0;
      variable v_first_bad : integer := 0;
      variable v_run_bad   : integer := 0;
      variable v_first_off : integer := -1;
    begin
      wait_field1_vsync(4 * h_total * v_total);
      v_hs_prev := hsync; v_vs_prev := vsync; v_av_prev := avid;
      loop
        tick;
        v_clk := v_clk + 1;
        if v_hs_prev = '0' and hsync = '1' then
          v_line   := v_line + 1;
          v_hs_clk := v_clk;
        end if;
        exit when v_vs_prev = '0' and vsync = '1' and v_hs_prev = '0' and hsync = '1';
        if avid = '1' then
          v_run := v_run + 1;
        end if;
        if v_av_prev = '0' and avid = '1' then
          -- the standard's number of this line (wrapping past v_total)
          if v_first_off < 0 then
            v_first_off := v_clk - v_hs_clk;
          end if;
          if v_clk - v_hs_clk /= h_first then
            v_first_bad := v_first_bad + 1;
          end if;
          if v_line >= first1 and v_line <= first1 + n - 1 then
            v_f1_lines := v_f1_lines + 1;
            if v_line < v_f1_min then v_f1_min := v_line; end if;
          elsif first2 > 0 and v_line >= first2 and v_line <= first2 + n - 1 then
            v_f2_lines := v_f2_lines + 1;
            if v_line < v_f2_min then v_f2_min := v_line; end if;
          else
            v_outside := v_outside + 1;
            if v_outside <= 3 then
              info(name & ": AVID on line " & integer'image(v_line) & ", outside the active window");
            end if;
          end if;
        end if;
        if v_av_prev = '1' and avid = '0' then
          if v_run /= h_active then
            v_run_bad := v_run_bad + 1;
          end if;
          v_run := 0;
        end if;
        v_hs_prev := hsync; v_vs_prev := vsync; v_av_prev := avid;
        if v_clk > 2 * h_total * v_total then
          check(false, name & ": frame did not end");
          exit;
        end if;
      end loop;
      info(name & ": " & integer'image(v_clk) & " clocks; field 1 AVID from line " & integer'image(v_f1_min) &
           " x " & integer'image(v_f1_lines) & ", field 2 from " & integer'image(v_f2_min) & " x " &
           integer'image(v_f2_lines) & "; first sample " & integer'image(v_first_off) & " clocks after HSYNC");
      check_equal(v_clk, h_total * v_total, name & ": clocks per frame");
      check_equal(v_outside, 0, name & ": AVID lines outside the active window");
      check_equal(v_f1_min, first1, name & ": first active line, field 1");
      check_equal(v_f1_lines, n, name & ": active lines, field 1");
      if first2 > 0 then
        check_equal(v_f2_min, first2, name & ": first active line, field 2");
        check_equal(v_f2_lines, n, name & ": active lines, field 2");
      end if;
      check_equal(v_first_bad, 0, name & ": lines whose first active sample is not " & integer'image(h_first) &
                  " clocks after HSYNC");
      check_equal(v_run_bad, 0, name & ": AVID runs not " & integer'image(h_active) & " clocks");
    end procedure;

  begin
    test_runner_setup(runner, runner_cfg);

    while test_suite loop
      -- 525i (SMPTE 170M / BT.656): first active lines 21 / 283, 240 per
      -- field. H: 122 clocks after HSYNC, BT.656 (h_front 16; Lars,
      -- video_active_window.yaml RO4). It was 119, CEA-861 480i.
      if run("ntsc_525i") then
        timing <= C_NTSC;
        check_origin("525i", 858, 525, 720, 122, 4, 21, 283, 240);

      elsif run("pal_625i") then        -- BT.656: 132 from 0H, lines 23 / 336
        timing <= C_PAL;
        check_origin("625i", 864, 625, 720, 132, 1, 23, 336, 288);

      elsif run("ed_480p") then         -- BT.1358 525p: 122, line 43
        timing <= C_480P;
        check_origin("480p", 858, 525, 720, 122, 7, 43, 0, 480);

      elsif run("ed_576p") then         -- BT.1358 625p: 132, line 45
        timing <= C_576P;
        check_origin("576p", 864, 625, 720, 132, 1, 45, 0, 576);

      elsif run("hd_720p60") then       -- ST 296: 260, line 26
        timing <= C_720P60;
        check_origin("720p60", 1650, 750, 1280, 260, 1, 26, 0, 720);

      elsif run("hd_720p50") then
        timing <= C_720P50;
        check_origin("720p50", 1980, 750, 1280, 260, 1, 26, 0, 720);

      elsif run("hd_1080i60") then      -- ST 274: 192, lines 21 / 584
        timing <= C_1080I60;
        check_origin("1080i60", 2200, 1125, 1920, 192, 1, 21, 584, 540);

      elsif run("hd_1080i50") then
        timing <= C_1080I50;
        check_origin("1080i50", 2640, 1125, 1920, 192, 1, 21, 584, 540);

      elsif run("hd_1080p30") then      -- ST 274: 192, line 42
        timing <= C_1080P30;
        check_origin("1080p30", 2200, 1125, 1920, 192, 1, 42, 0, 1080);

      elsif run("hd_1080p24") then
        timing <= C_1080P24;
        check_origin("1080p24", 2750, 1125, 1920, 192, 1, 42, 0, 1080);

      elsif run("half_width_1080p60") then  -- ST 274 in half-width clocks: 96, line 42
        timing <= C_1080P_HALF; half_rate <= C_HALF_RATE_60;
        check_origin("1080p60 half-width", 1100, 1125, 960, 96, 1, 42, 0, 1080);
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner);
  end process;

  test_runner_watchdog(runner, 400 ms);

end architecture;
