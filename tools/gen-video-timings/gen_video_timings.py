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
    return data, digest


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
    out.append("        reserved     = 0xF   // Reserved")
    return "\n".join(out) + "\n"


def r_abi_timing_id_to_string(d: dict) -> str:
    out = ["            case video_timing_id::" + f"{t['abi_enum']}:".ljust(13) + f'return "{t["abi_string"]}";'
           for t in sorted(d["timings"], key=lambda t: t["id"])]
    out.append("            " + "default:".ljust(35) + 'return "reserved";')
    return "\n".join(out) + "\n"


def r_abi_timing_configs(d: dict) -> str:
    out = []
    for t in sorted(d["timings"], key=lambda t: t["id"]):
        r = t["raster"]
        out.append(f"        // Index {t['id']}: {t['vhdl']} — {t['abi_table_desc']}")
        out.append(f"        {{ {r['h_active']}, {r['v_active']}, {r['h_total']}, {r['v_total']}, "
                   f"{cpp_bool(t['interlaced'])}, {ABI_CLASS[t['class']]} }},")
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


RENDERERS = {name[2:]: fn for name, fn in globals().items() if name.startswith("r_")}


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
    return begin, RENDERERS[section](data), end


def process(write: bool) -> int:
    data, digest = load()
    stale: list[str] = []
    for section, (path, prefix) in TARGETS.items():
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
    print(f"video-timings: {len(TARGETS)} regions match yaml-sha256:{digest}")
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--write", action="store_true", help="regenerate every marked region in place")
    g.add_argument("--check", action="store_true", help="fail if any region is missing, stale or hand-edited")
    g.add_argument("--print", metavar="SECTION", choices=sorted(RENDERERS), help="print one rendered section")
    args = ap.parse_args(argv)
    if args.print:
        data, _ = load()
        sys.stdout.write(RENDERERS[args.print](data))
        return 0
    return process(write=args.write)


if __name__ == "__main__":
    raise SystemExit(main())
