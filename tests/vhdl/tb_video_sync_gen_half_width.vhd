-- Videomancer SDK - Open source FPGA-based video effects development kit
-- Copyright (C) 2026 LZX Industries LLC
-- File: tb_video_sync_gen_half_width.vhd - Half-width 1080p50 / 59.94 / 60
-- License: GNU General Public License v3.0
--
-- The sync generator as the HD standalone core runs it (free-running, phase
-- advance, G_HALF_WIDTH = true) measured over whole frames for timing id
-- C_1080P_HALF at each half_rate, against the ST 274 1080p50 / 60 raster in
-- half-width clocks (Lars 2026-12-17): 1100 / 1320 clocks a line, 960 active,
-- 1125 lines, 1080 active lines, a 5-line V sync, tri-level halves of 22
-- clocks (0.296 us at 74.25 MHz). Also: 1080p30 is unchanged through the
-- half-width build, and with G_HALF_WIDTH = false id 0xF stays the empty
-- slot it was (no sync at all), so bitstreams without the option cannot
-- start a half-width raster.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

library rtl_lib;
use rtl_lib.video_timing_pkg.all;
use rtl_lib.video_sync_pkg.all;

entity tb_video_sync_gen_half_width is
  generic (runner_cfg : string);
end entity;

architecture tb of tb_video_sync_gen_half_width is
  constant C_CLK_PERIOD : time := 10 ns;

  signal clk        : std_logic := '0';
  signal timing     : std_logic_vector(3 downto 0) := C_1080P30;
  signal half_rate  : std_logic_vector(1 downto 0) := C_HALF_RATE_60;
  signal trisync_p  : std_logic;
  signal trisync_n  : std_logic;
  signal hsync      : std_logic;
  signal vsync      : std_logic;
  signal avid       : std_logic;
  signal hsync_off  : std_logic;
  signal test_done  : std_logic := '0';

begin

  clk <= not clk after C_CLK_PERIOD / 2 when test_done = '0' else unaffected;

  -- As core_top's sync_out_gen in the hd_standalone bitstream.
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
      trisync_p          => trisync_p,
      trisync_n          => trisync_n,
      hsync              => hsync,
      vsync              => vsync,
      avid               => avid
    );

  -- Every other bitstream: the option off.
  dut_off : entity rtl_lib.video_sync_generator
    generic map (
      G_LOCK_TO_REF      => false,
      G_PHASE_ADVANCE    => true,
      G_FIELD_FROM_HSYNC => true
    )
    port map (
      clk                => clk,
      ref_hsync          => '1',
      ref_vsync          => '1',
      ref_field_n        => '1',
      timing             => timing,
      half_rate          => half_rate,
      trisync_p          => open,
      trisync_n          => open,
      hsync              => hsync_off,
      vsync              => open,
      avid               => open
    );

  main : process

    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;

    -- Wait for the next rising edge of vsync (frame start).
    procedure wait_vsync_rise(max_clks : integer) is
      variable v_prev : std_logic := vsync;
    begin
      for i in 1 to max_clks loop
        tick;
        if v_prev = '0' and vsync = '1' then
          return;
        end if;
        v_prev := vsync;
      end loop;
      check(false, "no vsync rising edge within " & integer'image(max_clks) & " clocks");
    end procedure;

    -- Measure one whole frame from a vsync rising edge to the next and check
    -- it against the expected raster.
    procedure check_frame(
      name        : string;
      h_total     : integer;
      h_active    : integer;
      v_total     : integer;
      v_active    : integer;
      sync_half   : integer;
      vsync_lines : integer
    ) is
      variable v_clks         : integer := 0;
      variable v_lines        : integer := 0;
      variable v_hs_prev      : std_logic := hsync;
      variable v_vs_prev      : std_logic := vsync;
      variable v_av_prev      : std_logic := avid;
      variable v_tp_prev      : std_logic := trisync_p;
      variable v_tn_prev      : std_logic := trisync_n;
      variable v_last_hs_rise : integer := -1;
      variable v_hs_high      : integer := 0;
      variable v_av_run       : integer := 0;
      variable v_av_lines     : integer := 0;
      variable v_vs_hs        : integer := 0;
      variable v_tp_low       : integer := 0;
      variable v_tn_low       : integer := 0;
      variable v_period_bad   : integer := 0;
      variable v_width_bad    : integer := 0;
      variable v_av_bad       : integer := 0;
      variable v_tp_bad       : integer := 0;
      variable v_tn_bad       : integer := 0;
      variable v_tp_ok        : boolean := false;
      variable v_tn_ok        : boolean := false;
      variable v_tp_n         : integer := 0;
      variable v_tn_n         : integer := 0;
    begin
      wait_vsync_rise(4 * h_total * v_total);
      v_hs_prev := hsync; v_vs_prev := vsync; v_av_prev := avid;
      v_tp_prev := trisync_p; v_tn_prev := trisync_n;
      -- V sync rises with a line's hsync: that first clock of the pulse is
      -- the sample wait_vsync_rise stopped on, so count it here.
      if hsync = '1' then
        v_hs_high := 1;
      end if;
      loop
        tick;
        v_clks := v_clks + 1;
        -- hsync: period and width
        if hsync = '1' then
          v_hs_high := v_hs_high + 1;
        end if;
        if v_hs_prev = '0' and hsync = '1' then
          if v_last_hs_rise >= 0 and v_clks - v_last_hs_rise /= h_total then
            v_period_bad := v_period_bad + 1;
          end if;
          v_last_hs_rise := v_clks;
          v_lines := v_lines + 1;
          if vsync = '1' then
            v_vs_hs := v_vs_hs + 1;
          end if;
        end if;
        if v_hs_prev = '1' and hsync = '0' then
          if v_hs_high /= sync_half then
            v_width_bad := v_width_bad + 1;
          end if;
          v_hs_high := 0;
        end if;
        -- avid: width of every active run, and the number of runs
        if avid = '1' then
          v_av_run := v_av_run + 1;
        end if;
        if v_av_prev = '1' and avid = '0' then
          if v_av_run /= h_active then
            v_av_bad := v_av_bad + 1;
          end if;
          v_av_run := 0;
          v_av_lines := v_av_lines + 1;
        end if;
        -- tri-level halves outside V sync: p low (positive tip after 0H),
        -- n low (negative tip before 0H), each sync_half clocks. A tip is
        -- judged only if it starts and ends with vsync low (a tip that
        -- straddles a V-sync edge, or the window start, is skipped).
        if trisync_p = '0' then
          v_tp_low := v_tp_low + 1;
        end if;
        if v_tp_prev = '1' and trisync_p = '0' then
          v_tp_ok  := vsync = '0';
          v_tp_low := 1;
        end if;
        if v_tp_prev = '0' and trisync_p = '1' then
          if v_tp_ok and vsync = '0' then
            v_tp_n := v_tp_n + 1;
            if v_tp_low /= sync_half then
              v_tp_bad := v_tp_bad + 1;
            end if;
          end if;
          v_tp_low := 0;
        end if;
        if trisync_n = '0' then
          v_tn_low := v_tn_low + 1;
        end if;
        if v_tn_prev = '1' and trisync_n = '0' then
          v_tn_ok  := vsync = '0';
          v_tn_low := 1;
        end if;
        if v_tn_prev = '0' and trisync_n = '1' then
          if v_tn_ok and vsync = '0' then
            v_tn_n := v_tn_n + 1;
            if v_tn_low /= sync_half then
              v_tn_bad := v_tn_bad + 1;
            end if;
          end if;
          v_tn_low := 0;
        end if;
        exit when v_vs_prev = '0' and vsync = '1';
        v_hs_prev := hsync; v_vs_prev := vsync; v_av_prev := avid;
        v_tp_prev := trisync_p; v_tn_prev := trisync_n;
        if v_clks > 2 * h_total * v_total then
          check(false, name & ": frame did not end");
          exit;
        end if;
      end loop;
      info(name & ": " & integer'image(v_clks) & " clocks, " & integer'image(v_lines) & " lines, " &
           integer'image(v_av_lines) & " active lines, " & integer'image(v_vs_hs) & " V-sync lines");
      check_equal(v_clks, h_total * v_total, name & ": clocks per frame");
      check_equal(v_lines, v_total, name & ": lines per frame");
      check_equal(v_period_bad, 0, name & ": lines not " & integer'image(h_total) & " clocks");
      check_equal(v_width_bad, 0, name & ": hsync pulses not " & integer'image(sync_half) & " clocks");
      check_equal(v_av_lines, v_active, name & ": active lines");
      check_equal(v_av_bad, 0, name & ": active runs not " & integer'image(h_active) & " clocks");
      check_equal(v_vs_hs, vsync_lines, name & ": V-sync lines");
      check_equal(v_tp_bad, 0, name & ": tri-level positive halves not " & integer'image(sync_half) & " clocks");
      check_equal(v_tn_bad, 0, name & ": tri-level negative halves not " & integer'image(sync_half) & " clocks");
      -- and nearly every line outside V sync had both tips judged
      check(v_tp_n >= v_total - vsync_lines - 3, name & ": tri-level positive tips judged " & integer'image(v_tp_n));
      check(v_tn_n >= v_total - vsync_lines - 3, name & ": tri-level negative tips judged " & integer'image(v_tn_n));
    end procedure;

    variable v_edges : integer;
    variable v_prev  : std_logic;

  begin
    test_runner_setup(runner, runner_cfg);

    while test_suite loop
      if run("half_width_1080p60") then
        timing <= C_1080P_HALF; half_rate <= C_HALF_RATE_60;
        check_frame("1080p60 half-width", 1100, 960, 1125, 1080, 22, 5);

      elsif run("half_width_1080p5994") then
        timing <= C_1080P_HALF; half_rate <= C_HALF_RATE_5994;
        check_frame("1080p59.94 half-width", 1100, 960, 1125, 1080, 22, 5);

      elsif run("half_width_1080p50") then
        timing <= C_1080P_HALF; half_rate <= C_HALF_RATE_50;
        check_frame("1080p50 half-width", 1320, 960, 1125, 1080, 22, 5);

      elsif run("half_rate_switch_50_to_60") then
        timing <= C_1080P_HALF; half_rate <= C_HALF_RATE_50;
        check_frame("1080p50 half-width", 1320, 960, 1125, 1080, 22, 5);
        half_rate <= C_HALF_RATE_60;
        check_frame("1080p60 half-width after 50", 1100, 960, 1125, 1080, 22, 5);

      elsif run("full_width_1080p30_unchanged") then
        -- The 15 timings take the same table through sync_config().
        timing <= C_1080P30; half_rate <= C_HALF_RATE_50;
        check_frame("1080p30 in the half-width build", 2200, 1920, 1125, 1080, 44, 5);

      elsif run("option_off_ignores_0xF") then
        timing <= C_1080P_HALF; half_rate <= C_HALF_RATE_60;
        for i in 1 to 8 loop
          tick;
        end loop;
        v_edges := 0;
        v_prev := hsync_off;
        for i in 1 to 5000 loop
          tick;
          if v_prev = '0' and hsync_off = '1' then
            v_edges := v_edges + 1;
          end if;
          v_prev := hsync_off;
        end loop;
        check_equal(v_edges, 0, "G_HALF_WIDTH false: id 0xF makes no sync");
      end if;
    end loop;

    test_done <= '1';
    test_runner_cleanup(runner);
  end process;

  test_runner_watchdog(runner, 400 ms);

end architecture;
