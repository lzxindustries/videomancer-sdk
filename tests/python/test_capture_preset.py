#!/usr/bin/env python3
# Copyright (C) 2026 LZX Industries LLC
# SPDX-License-Identifier: GPL-3.0-only
"""Tests for scripts/capture_preset.py. No device required."""

import sys
import unittest
from pathlib import Path

SDK_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(SDK_ROOT / "scripts"))

import capture_preset as cap  # noqa: E402


FIXTURE = """\
# Copyright (C) 2026 LZX Industries LLC
# SPDX-License-Identifier: GPL-3.0-only

[program]
program_id = "com.example.demo"
program_name = "Demo"
description = "keep me"

[[parameter]]
parameter_id = "rotary_potentiometer_1"
name_label = "Gain"
initial_value = 512  # center

[[parameter]]
parameter_id = "rotary_potentiometer_2"
name_label = "Bias"

[[parameter]]
parameter_id = "toggle_switch_7"
name_label = "Mode"
value_labels = ["Off", "On"]
initial_value_label = "Off"

[[preset]]
name = "Basic"
rotary_potentiometer_1 = 100

[[preset]]
name = "Alt"
toggle_switch_7 = 1
"""


def manual_with(slots: dict[int, int] | None = None) -> list[int]:
    values = [0] * cap.NUM_CHANNELS
    for index, value in (slots or {}).items():
        values[index] = value
    return values


class ParseTests(unittest.TestCase):
    def test_shell_line_ignores_logs(self):
        log = "\x1b[32m[   12.003] I: fpga loaded\x1b[0m"
        self.assertIsNone(cap.parse_shell_line(log))
        parsed = cap.parse_shell_line(
            '@program:{"name":"Demo","id":"com.example.demo","parameters":[]}'
        )
        self.assertEqual(parsed[0], "ok")
        self.assertEqual(parsed[1], "program")

    def test_shell_error(self):
        kind, code, message = cap.parse_shell_line("!5:no program loaded")
        self.assertEqual((kind, code, message), ("err", "5", "no program loaded"))

    def test_transact_skips_log_noise(self):
        class FakePort:
            def __init__(self):
                self.pending = b""

            def reset_input_buffer(self):
                self.pending = b""

            def write(self, data):
                self.pending = (
                    b"\x1b[32m[    1.000] I: noise\x1b[0m\r\n"
                    b'@program:{"name":"Demo","id":"com.example.demo","parameters":[]}\n'
                )

            def flush(self):
                pass

            def read(self, _n):
                chunk = self.pending
                self.pending = b""
                return chunk

        payload = cap.transact(FakePort(), "program info", timeout=1.0)
        program_id, name = cap.decode_program_info(payload)
        self.assertEqual(program_id, "com.example.demo")
        self.assertEqual(name, "Demo")

    def test_manual_values_reject_short_arrays(self):
        with self.assertRaises(cap.CaptureError):
            cap.decode_manual_values('{"m":[1,2,3]}')


class RewriteTests(unittest.TestCase):
    def test_replace_preset_keeps_name_and_neighbor(self):
        manual = manual_with({0: 800, 1: 20, 6: 1023})
        updated = cap.rewrite_preset(FIXTURE, 0, manual, None)
        self.assertIn('program_id = "com.example.demo"', updated)
        self.assertIn('description = "keep me"', updated)
        self.assertIn('name = "Basic"', updated)
        self.assertIn("rotary_potentiometer_1 = 800", updated)
        self.assertIn("rotary_potentiometer_2 = 20", updated)
        self.assertIn("toggle_switch_7 = 1", updated)
        self.assertIn('name = "Alt"', updated)
        self.assertNotIn("rotary_potentiometer_1 = 100", updated)
        config = cap.load_config(updated)
        self.assertEqual(config["preset"][1]["name"], "Alt")
        self.assertEqual(config["preset"][1]["toggle_switch_7"], 1)

    def test_append_preset(self):
        manual = manual_with({0: 10, 6: 0})
        updated = cap.rewrite_preset(FIXTURE, 2, manual, "Tight")
        config = cap.load_config(updated)
        self.assertEqual(len(config["preset"]), 3)
        self.assertEqual(config["preset"][2]["name"], "Tight")
        self.assertEqual(config["preset"][2]["toggle_switch_7"], 0)
        self.assertEqual(config["preset"][0]["rotary_potentiometer_1"], 100)

    def test_reject_gap_and_long_name(self):
        manual = manual_with()
        with self.assertRaises(cap.CaptureError):
            cap.rewrite_preset(FIXTURE, 3, manual, "Nope")
        with self.assertRaises(cap.CaptureError):
            cap.rewrite_preset(FIXTURE, 2, manual, "this name is too long")

    def test_toggle_threshold(self):
        low = cap.preset_assignments(
            cap.defined_parameters(cap.load_config(FIXTURE)),
            manual_with({6: 511}),
        )
        high = cap.preset_assignments(
            cap.defined_parameters(cap.load_config(FIXTURE)),
            manual_with({6: 512}),
        )
        self.assertEqual(low["toggle_switch_7"], 0)
        self.assertEqual(high["toggle_switch_7"], 1)

    def test_defaults_update_initials_and_keep_comment(self):
        manual = manual_with({0: 800, 1: 200, 6: 1023})
        updated = cap.rewrite_defaults(FIXTURE, manual)
        self.assertIn("initial_value = 800  # center", updated)
        self.assertIn('name_label = "Bias"\ninitial_value = 200', updated)
        self.assertIn('initial_value_label = "On"', updated)
        self.assertIn('name = "Basic"', updated)
        config = cap.load_config(updated)
        by_id = {item["parameter_id"]: item for item in config["parameter"]}
        self.assertEqual(by_id["rotary_potentiometer_1"]["initial_value"], 800)
        self.assertEqual(by_id["rotary_potentiometer_2"]["initial_value"], 200)
        self.assertEqual(by_id["toggle_switch_7"]["initial_value_label"], "On")


class LocateTests(unittest.TestCase):
    def test_finds_program_id(self):
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            programs = Path(tmp)
            match = programs / "demo"
            other = programs / "other"
            match.mkdir()
            other.mkdir()
            (match / "demo.toml").write_text(FIXTURE, encoding="utf-8")
            (other / "other.toml").write_text(
                'program_id = "com.example.other"\nprogram_name = "Other"\n',
                encoding="utf-8",
            )
            found = cap.find_program_sources("com.example.demo", "Demo", [programs])
            self.assertEqual(found, [match / "demo.toml"])

    def test_cwd_picks_the_tree_you_are_in(self):
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            sdk = root / "sdk" / "demo"
            library = root / "library"
            sdk.mkdir(parents=True)
            library.mkdir()
            (sdk / "demo.toml").write_text(FIXTURE, encoding="utf-8")
            (library / "demo.toml").write_text(FIXTURE, encoding="utf-8")
            both = [sdk / "demo.toml", library / "demo.toml"]
            self.assertEqual(cap.narrow_by_cwd(both, sdk), [sdk / "demo.toml"])
            self.assertEqual(cap.narrow_by_cwd(both, root), both)

    def test_capture_summary_reports_preset_delta(self):
        manual = manual_with({0: 800, 1: 20, 6: 1023})
        _updated, notes = cap.capture_into_source(
            FIXTURE,
            manual,
            preset_index=0,
            defaults=False,
            name=None,
        )
        self.assertTrue(any("rotary_potentiometer_1: 100 -> 800" in line for line in notes))
        self.assertTrue(any("toggle_switch_7: 0 -> 1" in line for line in notes))


if __name__ == "__main__":
    unittest.main()
