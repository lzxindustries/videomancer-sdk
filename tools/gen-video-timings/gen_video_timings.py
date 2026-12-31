#!/usr/bin/env python3
# Videomancer SDK - Video Timing Contract Generator
# Copyright (C) 2026 LZX Industries LLC
# SPDX-License-Identifier: GPL-3.0-only
#
# Renders every cross-layer copy of the video timing table from
# config/video_timings.yaml into marked regions of the eight consumer files
# (firmware C++, SDK ABI header, FPGA VHDL packages, ADV7513 driver table,
# vmtest harness table). Regions are delimited by
#   BEGIN GENERATED video-timings:<section> yaml-sha256:<12 hex>
#   END GENERATED video-timings:<section>
# in the file's comment syntax; everything outside the markers is hand-written.
#
#   gen_video_timings.py --write   regenerate all regions in place
#   gen_video_timings.py --check   exit 1 if any region or hash is stale (CI)
#   gen_video_timings.py --print SECTION   dump one rendered section
#
# Video-mode consolidation plan, Stage 0 (requirements/docs/video-mode-consolidation-plan.md).

"""Generate the Videomancer video timing tables from config/video_timings.yaml."""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from pathlib import Path

import yaml

SDK = Path(__file__).resolve().parents[2]
FIRMWARE = SDK.parent
RP2040 = FIRMWARE / "videomancer_rp2040" / "src"
MONOREPO = FIRMWARE.parents[3]
YAML_PATH = SDK / "config" / "video_timings.yaml"
# Half-width 1080p50 / 59.94 / 60 (ABI 1.1, 2026-12-17). A separate file so the
# 15 timings above, and every region rendered from them alone, keep their hash.
HALF_YAML_PATH = SDK / "config" / "video_timings_half_width.yaml"
# Active-video window (AVID) of the FPGA sync generator: each field's first
# active line (ramp origin, Lars 2026-12-17). Separate for the same reason.
AW_YAML_PATH = SDK / "config" / "video_active_window.yaml"

# (section, path, comment prefix)
TARGETS: dict[str, tuple[Path, str]] = {
    "cpp_timing_configs": (RP2040 / "common/lzx/core/hardware/video/video_timing.hpp", "//"),
    "cpp_timing_profiles": (RP2040 / "common/lzx/core/hardware/video/video_timing.hpp", "//"),
    "cpp_timing_id_enum": (RP2040 / "common/lzx/core/hardware/video/video_timing_id.hpp", "//"),
    "cpp_timing_id_to_string": (RP2040 / "common/lzx/core/hardware/video/video_timing_id.hpp", "//"),
    "cpp_dropframe_cases": (RP2040 / "common/lzx/core/hardware/video/video_timing_id.hpp", "//"),
    "cpp_timing_class_cases": (RP2040 / "common/lzx/core/hardware/video/video_timing_id.hpp", "//"),
    "cpp_field_params": (RP2040 / "common/lzx/services/video/video_coordinator.cpp", "//"),
    "cpp_adv7513_timings": (RP2040 / "common/lzx/board/drivers/adv7513/adv7513.cpp", "//"),
    "abi_timing_id_enum": (SDK / "src/lzx/videomancer/videomancer_abi.hpp", "//"),
    "abi_timing_id_to_string": (SDK / "src/lzx/videomancer/videomancer_abi.hpp", "//"),
    "abi_timing_configs": (SDK / "src/lzx/videomancer/videomancer_abi.hpp", "//"),
    "vhdl_timing_id_constants": (SDK / "fpga/common/rtl/video_timing/video_timing_pkg.vhd", "--"),
    "vhdl_dual_ext_sync_delay": (SDK / "fpga/common/rtl/video_timing/video_timing_pkg.vhd", "--"),
    "vhdl_sync_config_array": (SDK / "fpga/common/rtl/video_sync/video_sync_pkg.vhd", "--"),
    "py_timings": (MONOREPO / "platform/kernel/lzx_test/vmtest/timings.py", "#"),
}

# Regions rendered from HALF_YAML_PATH, stamped with that file's hash.
HALF_TARGETS: dict[str, tuple[Path, str]] = {
    "vhdl_half_width_constants": (SDK / "fpga/common/rtl/video_timing/video_timing_pkg.vhd", "--"),
    "vhdl_half_width_sync_configs": (SDK / "fpga/common/rtl/video_sync/video_sync_pkg.vhd", "--"),
    "abi_half_width": (SDK / "src/lzx/videomancer/videomancer_abi.hpp", "//"),
    "cpp_adv7513_half_width": (RP2040 / "common/lzx/board/drivers/adv7513/adv7513.cpp", "//"),
    "py_half_width_timings": (MONOREPO / "platform/kernel/lzx_test/vmtest/timings.py", "#"),
}

# Regions rendered from AW_YAML_PATH (with the two timing files), stamped with its hash.
AW_TARGETS: dict[str, tuple[Path, str]] = {
    "vhdl_avid_window": (SDK / "fpga/common/rtl/video_sync/video_sync_pkg.vhd", "--"),
}

SYNC_FIELDS_ORDER = [
    "clocks_per_line", "lines_per_frame", "frame_width", "frame_height", "h_front_porch",
    "fsync_clks", "fsync_lines",
    "hsync_clks_0", "hsync_clks_1", "hsync_clks_b_0", "hsync_clks_b_1",
    "csync_clks_0", "csync_clks_1",
    "csync_2x_a_clks_1", "csync_2x_a_clks_0", "csync_2x_b_clks_1", "csync_2x_b_clks_0",
    "eq_pulses_a_clks_1", "eq_pulses_a_lines_1", "eq_pulses_a_clks_0", "eq_pulses_a_lines_0",
    "eq_pulses_b_clks_1", "eq_pulses_b_lines_1", "eq_pulses_b_clks_0", "eq_pulses_b_lines_0",
    "csync_serration_a_clks_1", "csync_serration_a_clks_0", "csync_serration_b_clks_1", "csync_serration_b_clks_0",
    "csync_serration_c_clks_1", "csync_serration_c_clks_0", "csync_serration_d_clks_1", "csync_serration_d_clks_0",
    "vsync_a_clks_1", "vsync_a_lines_1", "vsync_a_clks_0", "vsync_a_lines_0",
    "vsync_b_clks_1", "vsync_b_lines_1", "vsync_b_clks_0", "vsync_b_lines_0",
    "trisync_en", "hramp_increment", "vramp_increment", "top_field_first", "is_interlaced",
]
ABI_CLASS = {"sd": 0, "ed": 1, "hd": 2}  # videomancer_abi.hpp video_timing_config::timing_class
ADV_STRUCT_KEYS = ["hsync_polarity", "vsync_polarity", "interlace_offset"]  # fields kept in adv7513_video_timing
ADV_KEYS = ["hsync_placement", "hsync_duration", "vsync_placement", "vsync_duration", "hsync_polarity",
            "vsync_polarity", "hsync_delay", "vsync_delay", "interlace_offset", "width", "height"]


# --------------------------------------------------------------------------- model
def load(path: Path = YAML_PATH) -> tuple[dict, str]:
    raw = path.read_bytes()
    digest = hashlib.sha256(raw.replace(b"\r\n", b"\n")).hexdigest()[:12]
    data = yaml.safe_load(raw.decode("utf-8"))
    assert data.get("schema") == 1, "unsupported video_timings.yaml schema"
    ids = [t["id"] for t in data["timings"]]
    assert len(ids) == 15 and sorted(ids) == list(range(15)), "expected timing ids 0..14"
    if HALF_YAML_PATH.exists():
        data["half_width"], _ = load_half()
    return data, digest


def load_half(path: Path = HALF_YAML_PATH) -> tuple[dict, str]:
    raw = path.read_bytes()
    digest = hashlib.sha256(raw.replace(b"\r\n", b"\n")).hexdigest()[:12]
    data = yaml.safe_load(raw.decode("utf-8"))
    assert data.get("schema") == 1, "unsupported video_timings_half_width.yaml schema"
    assert data["timing_id"] == 15, "half-width timings take the reserved id 0xF"
    rates = [t["half_rate"] for t in data["timings"]]
    assert sorted(rates) == [0, 1, 2], "expected half_rate 0, 1, 2"
    for t in data["timings"]:
        r = t["raster"]
        assert r["h_active"] == 960 and r["v_active"] == 1080 and r["v_total"] == 1125, t["name"]
        assert not t["interlaced"], t["name"]
        a = t["adv7513"]
        # The ADV7513 DE generator counts input pixels (74.25 MHz) with the
        # clock x2 repetition, so its H positions are the half-width line's.
        assert a["width"] == r["h_active"] and a["height"] == r["v_active"], t["name"]
        assert a["hsync_placement"] == r["h_front"] and a["hsync_duration"] == r["hs_width"], t["name"]
        assert a["hsync_delay"] == r["h_total"] - r["h_active"] - r["h_front"] - 1, t["name"]
        assert a["vic"] in (16, 31), t["name"]
    return data, digest


def load_aw(path: Path = AW_YAML_PATH) -> tuple[dict, str]:
    """The active-window file plus the timings it is resolved against."""
    raw = path.read_bytes()
    digest = hashlib.sha256(raw.replace(b"\r\n", b"\n")).hexdigest()[:12]
    aw = yaml.safe_load(raw.decode("utf-8"))
    assert aw.get("schema") == 1, "unsupported video_active_window.yaml schema"
    data, _ = load()
    ids = sorted(i for st in aw["standards"] for i in st["ids"])
    expect = list(range(15)) + ([15] if "half_width" in data else [])
    assert ids == expect, f"video_active_window.yaml must list every timing id once: {ids}"
    aw["timings"] = data["timings"]
    aw["half_width"] = data.get("half_width")
    return aw, digest


def avid_windows(aw: dict) -> dict[int, tuple[int, int, int, int, str]]:
    """Timing id -> (f1_first, f1_last, f2_first, f2_last, comment) in generator line-counter numbers."""
    timings = by_id(aw)
    out: dict[int, tuple[int, int, int, int, str]] = {}
    for st in aw["standards"]:
        for i in st["ids"]:
            if i == 15:
                t = aw["half_width"]["timings"][0]
                interlaced, v_active = t["interlaced"], t["raster"]["v_active"]
                vs = t["sync_gen"]["vsync_a_lines_1"]
            else:
                t = timings[i]
                interlaced, v_active = t["interlaced"], t["raster"]["v_active"]
                vs = t["sync_gen"]["vsync_a_lines_1"]
            first = st["first_active"]
            assert len(first) == (2 if interlaced else 1), (st["key"], i)
            n = v_active // 2 if interlaced else v_active
            off = vs - st["vsync_line"]
            f1 = first[0] + off
            f2 = first[1] + off if interlaced else 1
            f2_last = f2 + n - 1 if interlaced else 0
            std = " / ".join(str(x) for x in first)
            note = f"{st['key']} {st['ref']}: first active line {std}"
            if off:
                note += f" (counter = line + {off})"
            out[i] = (f1, f1 + n - 1, f2, f2_last, note)
    return out


def by_id(data: dict) -> dict[int, dict]:
    return {t["id"]: t for t in data["timings"]}


def cpp_bool(v: bool) -> str:
    return "true" if v else "false"


def clock_literal(t: dict) -> tuple[str, str]:
    num, den = t["pixel_clock"]["num"], t["pixel_clock"]["den"]
    num_s = f"{num}ULL" if num > 0xFFFFFFFF else str(num)
    return num_s, str(den)


# --------------------------------------------------------------------------- renderers
def r_cpp_timing_configs(d: dict) -> str:
    comments = {g["key"]: g["comment"] for g in d["groups"]}
    out, cur = [], None
    for t in d["timings"]:
        if t["group"] != cur:
            if cur is not None:
                out.append("")
            out.append(f"        // {comments[t['group']]}")
            cur = t["group"]
        num, den = clock_literal(t)
        r = t["raster"]
        out.append("        { video_timing_id::" + f"{t['cpp_enum']},".ljust(13) + "{ { " + f"{num},".ljust(16)
                   + f"{den} }},".ljust(11) + f"{r['h_total']},".ljust(8) + f"{r['v_total']},".ljust(8)
                   + f"{r['h_active']},".ljust(8) + f"{r['v_active']},".ljust(8) + cpp_bool(t["interlaced"]).ljust(5) + " } },")
    return "\n".join(out) + "\n"


def r_cpp_timing_profiles(d: dict) -> str:
    return "".join("        { video_timing_id::" + f"{t['cpp_enum']},".ljust(13)
                   + f"video_timing_profile::construct_from_timing_id(video_timing_id::{t['cpp_enum']}) }},\n"
                   for t in d["timings"])


def r_cpp_timing_id_enum(d: dict) -> str:
    out = [f"        {t['cpp_enum']}".ljust(20) + f"= 0b{t['id']:04b},   ///< {t['doc']}" for t in d["timings"]]
    out.append("        number_of_options = 15  ///< Total count of timing options")
    return "\n".join(out) + "\n"


def r_cpp_timing_id_to_string(d: dict) -> str:
    out = ["        case video_timing_id::" + f"{t['cpp_enum']}:".ljust(14) + f'return "{t["shell_name"]}";' for t in d["timings"]]
    out.append("        " + "default:".ljust(36) + 'return "unknown";')
    return "\n".join(out) + "\n"


def r_cpp_dropframe_cases(d: dict) -> str:
    return "".join(f"        case video_timing_id::{t['cpp_enum']}:\n" for t in d["timings"] if t["drop_frame"])


def r_cpp_timing_class_cases(d: dict) -> str:
    out = []
    for cls in ("sd", "ed"):
        out += [f"        case video_timing_id::{t['cpp_enum']}:" for t in d["timings"] if t["class"] == cls]
        out.append(f"            return video_timing_class::{cls};")
    return "\n".join(out) + "\n"


def r_cpp_field_params(d: dict) -> str:
    out = ["        case video_timing_id::" + f"{t['cpp_enum']}:".ljust(12)
           + f"rate_x100 = {t['field']['rate_x100']}; field_height = {t['field']['height']}; break;" for t in d["timings"]]
    t0 = by_id(d)[0]
    out.append("        " + "default:".ljust(34) + f"rate_x100 = {t0['field']['rate_x100']}; field_height = {t0['field']['height']}; break;")
    return "\n".join(out) + "\n"


def adv_bytes(a: dict) -> tuple[list[int], list[int]]:
    hdelay, vdelay, w, h = a["hsync_delay"], a["vsync_delay"], a["width"], a["height"]
    hp, hd, vp, vd = a["hsync_placement"], a["hsync_duration"], a["vsync_placement"], a["vsync_duration"]
    de = [hdelay >> 2, ((hdelay & 3) << 6) | vdelay, w >> 7, (w & 0x7F) << 1, h >> 4, (h & 0xF) << 4]
    # Five sync placement/duration bytes; the driver writes them to both the
    # sync-adjust (0xD7..0xDB) and the embedded-sync (0x30..0x34) groups.
    # Register 0x17 (polarity, aspect, DE enable) is written by the driver
    # through its fields, not from this table.
    sync = [hp >> 2, ((hp & 3) << 6) | (hd >> 4), ((hd & 0xF) << 4) | (vp >> 6), ((vp & 0x3F) << 2) | (vd >> 8), vd & 0xFF]
    return de, sync


def r_cpp_adv7513_timings(d: dict) -> str:
    blocks = []
    for t in d["timings"]:
        a = t["adv7513"]
        de, sync = adv_bytes(a)
        scalars = ", ".join(cpp_bool(a[k]) if isinstance(a[k], bool) else str(a[k]) for k in ADV_STRUCT_KEYS)
        de_s = ", ".join(f"{{0x{addr:02X}, 0x{v:02X}}}" for addr, v in zip(range(0x35, 0x3B), de))
        sync_s = ", ".join(f"0x{v:02X}" for v in sync)
        blocks.append(
            f"            (void)m.insert(video_timing_id::{t['cpp_enum']}, adv7513_video_timing{{\n"
            f"                {scalars},\n"
            f"                {{{{{de_s}}},\n"
            f"                 {{{sync_s}}}}}\n"
            f"            }});\n"
        )
    return "\n".join(blocks)


def r_abi_timing_id_enum(d: dict) -> str:
    out = [f"        {t['abi_enum']}".ljust(21) + f"= 0x{t['id']:X},  // {t['abi_comment']}" for t in sorted(d["timings"], key=lambda t: t["id"])]
    h = d.get("half_width")
    if h:
        out.append(f"        {h['abi_enum']}".ljust(21) + f"= 0x{h['timing_id']:X},  // {h['abi_comment']}")
        out.append("        reserved".ljust(21) + f"= 0x{h['timing_id']:X}   // ABI 1.0 name of 0xF, kept for source compatibility")
    else:
        out.append("        reserved     = 0xF   // Reserved")
    return "\n".join(out) + "\n"


def r_abi_timing_id_to_string(d: dict) -> str:
    out = ["            case video_timing_id::" + f"{t['abi_enum']}:".ljust(13) + f'return "{t["abi_string"]}";'
           for t in sorted(d["timings"], key=lambda t: t["id"])]
    h = d.get("half_width")
    if h:
        out.append("            case video_timing_id::" + f"{h['abi_enum']}:".ljust(13) + f'return "{h["abi_string"]}";')
    out.append("            " + "default:".ljust(35) + 'return "reserved";')
    return "\n".join(out) + "\n"


def r_abi_timing_configs(d: dict) -> str:
    out = []
    for t in sorted(d["timings"], key=lambda t: t["id"]):
        r = t["raster"]
        out.append(f"        // Index {t['id']}: {t['vhdl']} — {t['abi_table_desc']}")
        out.append(f"        {{ {r['h_active']}, {r['v_active']}, {r['h_total']}, {r['v_total']}, "
                   f"{cpp_bool(t['interlaced'])}, {ABI_CLASS[t['class']]} }},")
    h = d.get("half_width")
    if h:
        t = min(h["timings"], key=lambda t: t["half_rate"])
        r = t["raster"]
        out.append(f"        // Index {h['timing_id']}: {h['vhdl']} — {h['abi_table_desc']}")
        out.append(f"        // (clocks_per_line is the 60 / 59.94 Hz line; see half_width_timing_configs)")
        out.append(f"        {{ {r['h_active']}, {r['v_active']}, {r['h_total']}, {r['v_total']}, "
                   f"{cpp_bool(t['interlaced'])}, {ABI_CLASS[t['class']]} }},")
    else:
        out.append("        // Index 15: Reserved")
        out.append("        { 0, 0, 0, 0, false, 0 },")
    return "\n".join(out) + "\n"


def r_vhdl_timing_id_constants(d: dict) -> str:
    return "".join(f"  constant {t['vhdl']}".ljust(23) + f": t_video_timing_id := \"{t['id']:04b}\"; -- {t['id']}\n" for t in d["timings"])


def r_vhdl_dual_ext_sync_delay(d: dict) -> str:
    pal = [t["vhdl"] for t in d["timings"] if t["dual_ext_sync_delay"] == "pal"]
    hd = [t["vhdl"] for t in d["timings"] if t["dual_ext_sync_delay"] == "hd"]
    out = ["  begin"]
    out.append("    if " + " or ".join(f"timing = {c}" for c in pal) + " then")
    out.append("      return C_DUAL_EXT_SYNC_DELAY_PAL;")
    terms = [f"timing = {c}" for c in hd]
    lines, cur = [], "    elsif "
    for i, term in enumerate(terms):
        piece = term if i == 0 else f" or {term}"
        if len(cur) + len(piece) > 76:
            lines.append(cur.rstrip())
            cur = "       or " + term
        else:
            cur += piece
    lines.append(cur + " then")
    out.extend(lines)
    out.append("      return C_DUAL_EXT_SYNC_DELAY_HD;")
    out.append("    else")
    out.append("      return C_DUAL_EXT_SYNC_DELAY_DEFAULT;")
    out.append("    end if;")
    return "\n".join(out) + "\n"


def sync_fields(t: dict, acc_w: int) -> dict[str, int]:
    r = t["raster"]
    f = {
        "clocks_per_line": r["h_total"], "lines_per_frame": r["v_total"], "frame_width": r["h_active"],
        "frame_height": r["v_active"], "h_front_porch": r["h_front"],
        "hramp_increment": (2 ** acc_w) // r["h_active"], "vramp_increment": (2 ** acc_w) // r["v_active"],
        "top_field_first": int(t["top_field_first"]), "is_interlaced": int(t["interlaced"]),
    }
    f.update(t["sync_gen"])
    missing = [k for k in SYNC_FIELDS_ORDER if k not in f]
    assert not missing, (t["name"], missing)
    return f


def r_vhdl_sync_config_array(d: dict) -> str:
    acc_w = d["sync_accumulator_width"]
    out = []

    def entry(head: str, fields: dict[str, int], last: bool) -> None:
        out.append(head)
        for i, k in enumerate(SYNC_FIELDS_ORDER):
            v = fields[k]
            if k in ("trisync_en", "top_field_first", "is_interlaced"):
                expr = f"'{v}'"
            elif k in ("hramp_increment", "vramp_increment"):
                expr = f"to_unsigned({v}, C_VIDEO_SYNC_ACCUMULATOR_WIDTH)"
            else:
                expr = f"to_unsigned({v}, C_VIDEO_SYNC_DATA_WIDTH)"
            lead = "    (" if i == 0 else "    "
            name = (k if i == 0 else k).ljust(25 if i else 24)
            sep = "" if i == len(SYNC_FIELDS_ORDER) - 1 else ","
            out.append(f"{lead}{name}=> {expr}{sep}")
        out.append("    )" if last else "    ),")

    for t in d["timings"]:
        entry(f"    {t['id']}".ljust(29) + f"=> -- {t['vhdl']}", sync_fields(t, acc_w), False)
    # The unused slot keeps top_field_first = '1' (the historical value; the field is not read by the RTL).
    entry("    others                   =>", {k: (1 if k == "top_field_first" else 0) for k in SYNC_FIELDS_ORDER}, True)
    return "\n".join(out) + "\n"


def r_py_timings(d: dict) -> str:
    out = ["TIMINGS: tuple[VideoTiming, ...] = (",
           "    #           name          firmware       id  h_tot  v_tot  h_act  v_act  h_fp  hs  v_fp  vs  intl   pclk                        sd"]
    # Harness sweep order: SD/ED rows in enum order, then HD rows by name.
    rows = [t for t in d["timings"] if t["class"] != "hd"] + sorted((t for t in d["timings"] if t["class"] == "hd"), key=lambda t: (t["raster"]["h_active"], t["name"]))
    for t in rows:
        r = t["raster"]
        num, den = t["pixel_clock"]["num"], t["pixel_clock"]["den"]
        mhz = num / 1e6 if den == 1 else num / 1000 / 1e6  # den 1001: literal carries the 1000/1001 factor
        mhz_s = f'_mhz("{mhz:g}")' + (" * _F1001" if den != 1 else "")
        out.append("    VideoTiming(" + f'"{t["name"]}",'.ljust(14) + f'"{t["shell_name"]}",'.ljust(13) + f"{t['id']:>2}, "
                   + f"{r['h_total']:>5}, {r['v_total']:>5}, {r['h_active']:>5}, {r['v_active']:>5}, {r['h_front']:>4}, {r['hs_width']:>3}, "
                   + f"{r['v_front']:>3}, {r['vs_lines']:>3}, " + f"{t['interlaced']},".ljust(7) + f"{mhz_s},".ljust(28)
                   + f"{t['class'] != 'hd'}),")
    out.append(")")
    return "\n".join(out) + "\n"


# --------------------------------------------------------------------------- half-width renderers
def r_vhdl_half_width_constants(h: dict) -> str:
    out = [f"  constant {h['vhdl']}".ljust(27) + f": t_video_timing_id := \"{h['timing_id']:04b}\"; -- {h['timing_id']}"]
    out.append("  subtype t_half_rate is std_logic_vector(1 downto 0);")
    for t in sorted(h["timings"], key=lambda t: t["half_rate"]):
        out.append(f"  constant {t['vhdl_rate']}".ljust(27) + f": t_half_rate := \"{t['half_rate']:02b}\"; -- {t['name']}")
    return "\n".join(out) + "\n"


def r_vhdl_half_width_sync_configs(h: dict) -> str:
    acc_w = 16
    out = ["  type t_video_sync_config_half_array is array (0 to 3) of t_video_sync_config;", "",
           "  constant C_VIDEO_SYNC_CONFIG_HALF : t_video_sync_config_half_array := ("]
    rows = sorted(h["timings"], key=lambda t: t["half_rate"])

    def entry(head: str, fields: dict[str, int], last: bool) -> None:
        out.append(head)
        for i, k in enumerate(SYNC_FIELDS_ORDER):
            v = fields[k]
            if k in ("trisync_en", "top_field_first", "is_interlaced"):
                expr = f"'{v}'"
            elif k in ("hramp_increment", "vramp_increment"):
                expr = f"to_unsigned({v}, C_VIDEO_SYNC_ACCUMULATOR_WIDTH)"
            else:
                expr = f"to_unsigned({v}, C_VIDEO_SYNC_DATA_WIDTH)"
            lead = "    (" if i == 0 else "    "
            name = k.ljust(25 if i else 24)
            sep = "" if i == len(SYNC_FIELDS_ORDER) - 1 else ","
            out.append(f"{lead}{name}=> {expr}{sep}")
        out.append("    )" if last else "    ),")

    for t in rows:
        entry(f"    {t['half_rate']}".ljust(29) + f"=> -- {t['vhdl_rate']} ({t['name']})", sync_fields(t, acc_w), False)
    # The unused rate code runs the 60 Hz line rather than an all-zero config.
    entry("    others                   => -- unused rate code: the 60 Hz line", sync_fields(rows[0], acc_w), True)
    out.append("  );")
    return "\n".join(out) + "\n"


def r_abi_half_width(h: dict) -> str:
    rows = sorted(h["timings"], key=lambda t: t["half_rate"])
    out = [f"    constexpr uint8_t timing_id_1080p_half = 0x{h['timing_id']:X};",
           "    constexpr uint8_t half_rate_shift = 4;   ///< registers_in(8)(5 downto 4)",
           "    constexpr uint16_t half_rate_mask = 0x0030;",
           "    enum class half_rate : uint8_t",
           "    {"]
    for t in rows:
        out.append(f"        _{t['shell_name'].replace('1080p', '').rstrip('h')}".ljust(16) + f"= {t['half_rate']},  // {t['ui_name']}")
    out.append("    };")
    out.append(f"    constexpr video_timing_config half_width_timing_configs[{len(rows)}] = {{")
    for t in rows:
        r = t["raster"]
        out.append(f"        {{ {r['h_active']}, {r['v_active']}, {r['h_total']}, {r['v_total']}, "
                   f"{cpp_bool(t['interlaced'])}, {ABI_CLASS[t['class']]} }},  // {t['ui_name']}")
    out.append("    };")
    return "\n".join(out) + "\n"


# --------------------------------------------------------------------------- active-window renderer
def r_vhdl_avid_window(aw: dict) -> str:
    w = avid_windows(aw)
    names = {t["id"]: t["vhdl"] for t in aw["timings"]}
    if aw.get("half_width"):
        names[15] = aw["half_width"]["vhdl"]
    out = ["  -- AVID opens on f1_first..f1_last and f2_first..f2_last of the generator's",
           "  -- line counter (f2 empty when progressive): each field's first active line.",
           "  type t_video_avid_window is record",
           "    f1_first : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);",
           "    f1_last  : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);",
           "    f2_first : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);",
           "    f2_last  : unsigned(C_VIDEO_SYNC_DATA_WIDTH - 1 downto 0);",
           "  end record;",
           "  type t_video_avid_window_array is array (0 to 15) of t_video_avid_window;",
           "",
           "  constant C_VIDEO_AVID_WINDOW_ARRAY : t_video_avid_window_array := ("]

    def u(v: int) -> str:
        return f"to_unsigned({v}, C_VIDEO_SYNC_DATA_WIDTH)"

    for i in sorted(w):
        f1, f1l, f2, f2l, note = w[i]
        out.append(f"    {i:<2} => (f1_first => {u(f1)}, f1_last => {u(f1l)},"
                   f" f2_first => {u(f2)}, f2_last => {u(f2l)}), -- {names[i]}: {note}")
    if len(w) < 16:
        out.append(f"    others => (f1_first => {u(1)}, f1_last => {u(0)}, f2_first => {u(1)}, f2_last => {u(0)})")
    else:
        out[-1] = out[-1].replace("), --", ")  --", 1)
    out.append("  );")
    return "\n".join(out) + "\n"


AW_RENDERERS = {"vhdl_avid_window": r_vhdl_avid_window}

def r_cpp_adv7513_half_width(h: dict) -> str:
    rows = sorted(h["timings"], key=lambda t: t["half_rate"])
    out = [f"    static constexpr adv7513_half_width_timing k_adv7513_half_width_timings[{len(rows)}] = {{"]
    for t in rows:
        a = t["adv7513"]
        de, sync = adv_bytes(a)
        de_s = ", ".join(f"{{0x{addr:02X}, 0x{v:02X}}}" for addr, v in zip(range(0x35, 0x3B), de))
        sync_s = ", ".join(f"0x{v:02X}" for v in sync)
        out.append(f"        // half_rate {t['half_rate']}: {t['ui_name']}, sent as VIC {a['vic']}")
        out.append(f"        {{{a['vic']}, {{{{{de_s}}},")
        out.append(f"             {{{sync_s}}}}}}},")
    out.append("    };")
    return "\n".join(out) + "\n"


def r_py_half_width_timings(h: dict) -> str:
    """vmtest: the three half-width rasters, apart from TIMINGS (they share timing id 0xF, and the firmware
    reports their clock timing, so the 15-timing sweeps must not iterate them)."""
    out = ["HALF_WIDTH_TIMINGS: tuple[HalfWidthTiming, ...] = (",
           "    #               name           firmware      rate  setting  clock timing  h_tot  v_tot  h_act  v_act  h_fp  hs  v_fp  vs  pclk"]
    for t in sorted(h["timings"], key=lambda t: t["half_rate"]):
        r = t["raster"]
        num, den = t["pixel_clock"]["num"], t["pixel_clock"]["den"]
        mhz = num / 1e6 if den == 1 else num / 1000 / 1e6
        mhz_s = f'_mhz("{mhz:g}")' + (" * _F1001" if den != 1 else "")
        clock = {0: "1080p30", 1: "1080p29.97", 2: "1080p25"}[t["half_rate"]]
        out.append("    HalfWidthTiming(" + f'"{t["name"]}",'.ljust(15) + f'"{t["shell_name"]}",'.ljust(14)
                   + f"{t['half_rate']}, {15 + t['half_rate']:>2}, " + f'"{clock}",'.ljust(14)
                   + f"{r['h_total']:>5}, {r['v_total']:>5}, {r['h_active']:>5}, {r['v_active']:>5}, {r['h_front']:>4}, "
                   + f"{r['hs_width']:>3}, {r['v_front']:>3}, {r['vs_lines']:>3}, {mhz_s}),")
    out.append(")")
    return "\n".join(out) + "\n"


HALF_RENDERERS = {"vhdl_half_width_constants": r_vhdl_half_width_constants,
                  "vhdl_half_width_sync_configs": r_vhdl_half_width_sync_configs,
                  "abi_half_width": r_abi_half_width,
                  "cpp_adv7513_half_width": r_cpp_adv7513_half_width,
                  "py_half_width_timings": r_py_half_width_timings}

RENDERERS = {name[2:]: fn for name, fn in globals().items()
             if name.startswith("r_") and name[2:] not in HALF_RENDERERS and name[2:] not in AW_RENDERERS}


# --------------------------------------------------------------------------- region I/O
def marker_re(prefix: str, section: str) -> re.Pattern:
    p = re.escape(prefix)
    return re.compile(
        rf"^(?P<indent>[ \t]*){p} BEGIN GENERATED video-timings:{re.escape(section)} yaml-sha256:(?P<hash>[0-9a-f]{{12}})[ \t]*\n"
        rf"(?P<body>.*?)"
        rf"^(?P=indent){p} END GENERATED video-timings:{re.escape(section)}[ \t]*$",
        re.S | re.M,
    )


def render_region(section: str, data: dict, digest: str, prefix: str, indent: str) -> tuple[str, str, str]:
    begin = f"{indent}{prefix} BEGIN GENERATED video-timings:{section} yaml-sha256:{digest}\n"
    end = f"{indent}{prefix} END GENERATED video-timings:{section}"
    fn = HALF_RENDERERS.get(section) or AW_RENDERERS.get(section) or RENDERERS[section]
    return begin, fn(data), end


def process(write: bool) -> int:
    data, digest = load()
    jobs = [(section, path, prefix, data, digest) for section, (path, prefix) in TARGETS.items()]
    if HALF_YAML_PATH.exists():
        half, half_digest = load_half()
        jobs += [(section, path, prefix, half, half_digest) for section, (path, prefix) in HALF_TARGETS.items()]
    if AW_YAML_PATH.exists():
        aw, aw_digest = load_aw()
        jobs += [(section, path, prefix, aw, aw_digest) for section, (path, prefix) in AW_TARGETS.items()]
    stale: list[str] = []
    for section, path, prefix, data, digest in jobs:
        text = path.read_text(encoding="utf-8")
        crlf = "\r\n" in text
        text_lf = text.replace("\r\n", "\n")
        m = marker_re(prefix, section).search(text_lf)
        if not m:
            stale.append(f"{path.name}: missing region markers for {section}")
            continue
        begin, body, end = render_region(section, data, digest, prefix, m.group("indent"))
        if m.group("hash") != digest or m.group("body") != body:
            stale.append(f"{path.name}: {section} " + ("hash stale" if m.group("hash") != digest else "content differs"))
            if write:
                new = text_lf[: m.start()] + begin + body + end + text_lf[m.end():]
                path.write_text(new.replace("\n", "\r\n") if crlf else new, encoding="utf-8", newline="")
    if stale:
        for s in stale:
            print(("regenerated " if write else "STALE ") + s)
        return 0 if write else 1
    print(f"video-timings: {len(jobs)} regions match their yaml-sha256")
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--write", action="store_true", help="regenerate every marked region in place")
    g.add_argument("--check", action="store_true", help="fail if any region is missing, stale or hand-edited")
    g.add_argument("--print", metavar="SECTION", choices=sorted([*RENDERERS, *HALF_RENDERERS, *AW_RENDERERS]),
                   help="print one rendered section")
    args = ap.parse_args(argv)
    if args.print:
        if args.print in HALF_RENDERERS:
            sys.stdout.write(HALF_RENDERERS[args.print](load_half()[0]))
        elif args.print in AW_RENDERERS:
            sys.stdout.write(AW_RENDERERS[args.print](load_aw()[0]))
        else:
            sys.stdout.write(RENDERERS[args.print](load()[0]))
        return 0
    return process(write=args.write)


if __name__ == "__main__":
    raise SystemExit(main())
