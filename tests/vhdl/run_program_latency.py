#!/usr/bin/env python3
# Videomancer SDK - run_program_latency.py
# Copyright (C) 2026 LZX Industries LLC. All Rights Reserved.
"""
Measure every program's output sync/avid latency in GHDL and flag programs
whose avid does not leave with the same latency as hsync.

The core sends HD HDMI (ADV7513) and the SD encoder (ADV7393) only HSYNC and
VSYNC with a 4:2:2 bus; the chroma phase is counted from HSYNC. The core's
4:4:4 -> 4:2:2 converter starts its Cb/Cr phase from avid. If a program's
avid and hsync leave with latencies that differ by an odd number of clocks,
Cb and Cr swap on every pixel (Discord 2026-12-16/19: Teletect Enhancer,
Combing, Flock tinted blue on HDMI 1080i/1080p, also at mix 0). An even
non-zero difference shifts the picture against its blanking window.

Usage (in WSL or Linux with GHDL):
    run_program_latency.py <program_dir> [<program_dir> ...] [--jobs N] [--json out.json]

Each program dir holds the program's .vhd files (architecture of program_top)
and its .toml. Exit code 1 if any program fails the check.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_program_alignment as rpa  # noqa: E402

_SELF_DIR = Path(__file__).resolve().parent
_TB_TEMPLATE = _SELF_DIR / "tb_program_top_latency.vhd"
_TOP = "tb_program_top_latency"
_STD = "--std=08"

N_COLS, H_BLANK = 92, 64
PERIOD = N_COLS + H_BLANK  # 156, divisible by 4


def _core_of(program_dir: Path) -> str:
    for toml in program_dir.glob("*.toml"):
        txt = toml.read_text(encoding="utf-8", errors="replace")
        m = re.search(r'^\s*core\s*=\s*"([^"]+)"', txt, re.MULTILINE)
        if m:
            return m.group(1)
    return "yuv444_30b"


def _declared_delay(program_dir: Path) -> int | None:
    for toml in program_dir.glob("*.toml"):
        m = re.search(r"^\s*processing_delay_clks\s*=\s*(\d+)",
                      toml.read_text(encoding="utf-8", errors="replace"), re.MULTILINE)
        if m:
            return int(m.group(1))
    for vhd in program_dir.glob("*.vhd"):
        m = re.search(r"C_PROCESSING_DELAY_CLKS\s*:\s*integer\s*:=\s*(\d+)",
                      vhd.read_text(encoding="utf-8", errors="replace"), re.IGNORECASE)
        if m:
            return int(m.group(1))
    return None


CONFIG = "sd_analog"


def _sdk_sources(core: str) -> list[Path]:
    srcs = rpa._ordered_sdk_sources(CONFIG)
    if core.startswith("gbr"):
        gbr_sel = rpa._SDK_FPGA / "core" / "gbr444_30b" / "rtl" / "core_select_pkg.vhd"
        srcs = [gbr_sel if p.name == "core_select_pkg.vhd" else p for p in srcs]
    return srcs


def _run(cmd: list[str], cwd: Path, timeout: int = 600) -> tuple[bool, str]:
    r = subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True, timeout=timeout)
    return r.returncode == 0, (r.stdout or "") + (r.stderr or "")


def _prepare_base(ghdl: str, core: str, root: Path) -> Path:
    base = root / f"base_{core}"
    base.mkdir(parents=True, exist_ok=True)
    for src in _sdk_sources(core):
        ok, out = _run([ghdl, "-a", _STD, f"--workdir={base}", str(src)], base)
        if not ok:
            raise RuntimeError(f"SDK analysis failed ({src.name}):\n{out}")
    return base


def _tb_for(core: str, dest: Path) -> Path:
    fields = ("g", "b", "r") if core.startswith("gbr") else ("y", "u", "v")
    txt = _TB_TEMPLATE.read_text(encoding="utf-8")
    for i, f in enumerate(fields):
        txt = txt.replace(f"@C{i}@", f)
    out = dest / "tb_program_top_latency.vhd"
    out.write_text(txt, encoding="utf-8")
    return out


def _mod_values(times: list[int], ref: int) -> set[int]:
    return {(t - ref) % PERIOD for t in times}


def analyse(events_file: Path) -> dict:
    ev: dict[str, list[int]] = {}
    for line in events_file.read_text().splitlines():
        parts = line.split()
        if len(parts) == 2:
            ev.setdefault(parts[0], []).append(int(parts[1]))
    ih, ia = ev.get("IH", []), ev.get("IA", [])
    oh, oa, oaf = ev.get("OH", []), ev.get("OA", []), ev.get("OAF", [])
    res: dict = {"n_oh": len(oh), "n_oa": len(oa)}
    if not ih or not ia:
        res["error"] = "no input events"
        return res
    # Skip the first frame of output (pipelines settling).
    settle = ia[len(ia) // 4] if len(ia) > 4 else 0
    oh_s = [t for t in oh if t > settle]
    oa_s = [t for t in oa if t > settle]
    oaf_s = [t for t in oaf if t > settle]
    if not oh_s:
        res["error"] = "no output hsync"
        return res
    if not oa_s and not oaf_s:
        res["avid_stuck"] = "?"
        return res
    lat_h = _mod_values(oh_s, ih[0])
    lat_a = _mod_values(oa_s, ia[0])
    res["lat_h"] = sorted(lat_h)
    res["lat_a"] = sorted(lat_a)
    if oaf_s:
        widths = []
        for t in oa_s:
            nxt = [f for f in oaf_s if f > t]
            if nxt:
                widths.append(nxt[0] - t)
        res["avid_widths"] = sorted(set(widths))
    if len(lat_h) == 1 and len(lat_a) == 1:
        d = (next(iter(lat_a)) - next(iter(lat_h))) % PERIOD
        if d > PERIOD // 2:
            d -= PERIOD
        res["delta"] = d
    return res


def run_one(ghdl: str, program_dir: Path, bases: dict[str, Path], root: Path,
            reg_value: int) -> dict:
    core = _core_of(program_dir)
    name = program_dir.name
    out: dict = {"program": name, "dir": str(program_dir), "core": core,
                 "declared": _declared_delay(program_dir), "reg_value": reg_value}
    work = Path(tempfile.mkdtemp(prefix=f"{name}_", dir=root))
    try:
        for f in bases[core].iterdir():
            if f.is_file():
                shutil.copy2(f, work / f.name)
        srcs = rpa._ordered_program_sources(program_dir) + [_tb_for(core, work)]
        for src in srcs:
            ok, log = _run([ghdl, "-a", _STD, "-frelaxed", f"--workdir={work}", str(src)], work)
            if not ok:
                out["error"] = f"analyse {src.name}: " + log.strip().splitlines()[-1][:300]
                return out
        ok, log = _run([ghdl, "-e", _STD, "-frelaxed", f"--workdir={work}", _TOP], work)
        if not ok:
            out["error"] = "elaborate: " + log.strip()[-300:]
            return out
        ok, log = _run([ghdl, "-r", _STD, "-frelaxed", f"--workdir={work}", _TOP,
                        f"-gG_N_COLS={N_COLS}", f"-gG_H_BLANK={H_BLANK}",
                        f"-gG_REG_VALUE={reg_value}", "--ieee-asserts=disable"], work, timeout=900)
        ev = work / "latency_events.txt"
        if not ev.exists():
            out["error"] = "run: " + log.strip()[-300:]
            return out
        out.update(analyse(ev))
        if "avid_stuck" in out:
            m = re.search(r"OUT_AVID_END='(.)'", log)
            out["avid_stuck"] = {"1": "high", "0": "low"}.get(m.group(1), m.group(1)) if m else "?"
        return out
    except subprocess.TimeoutExpired:
        out["error"] = "timeout"
        return out
    finally:
        shutil.rmtree(work, ignore_errors=True)


def verdict(r: dict) -> str:
    if "error" in r:
        return "ERROR"
    if "avid_stuck" in r:
        return "FAIL_AVID"
    if "delta" not in r:
        return "UNSTABLE"
    if r["delta"] % 2:
        return "FAIL_ODD"
    if r["delta"] != 0:
        return "WARN_EVEN"
    return "PASS"


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("programs", nargs="+", type=Path)
    ap.add_argument("--jobs", type=int, default=8)
    ap.add_argument("--json", type=Path)
    ap.add_argument("--reg-value", type=int, default=0,
                    help="value for registers 0..7 (0 = every knob down, mix dry)")
    ap.add_argument("--config", default="sd_analog",
                    help="core_config package (sd_analog, hd_hdmi, ...)")
    ap.add_argument("--build-root", type=Path, default=Path("/tmp/lzx_latency"))
    args = ap.parse_args()

    global CONFIG
    CONFIG = args.config
    args.build_root = args.build_root / args.config
    ghdl = rpa._find_ghdl()
    args.build_root.mkdir(parents=True, exist_ok=True)
    dirs = [p.resolve() for p in args.programs if p.is_dir()]
    cores = {_core_of(d) for d in dirs}
    bases = {c: _prepare_base(ghdl, c, args.build_root) for c in cores}

    with ThreadPoolExecutor(max_workers=args.jobs) as ex:
        results = list(ex.map(lambda d: run_one(ghdl, d, bases, args.build_root, args.reg_value), dirs))

    bad = 0
    for r in sorted(results, key=lambda r: (verdict(r), r["program"])):
        v = verdict(r)
        bad += v in ("FAIL_ODD", "FAIL_AVID")
        detail = r.get("error") or (f"output avid stuck {r['avid_stuck']}" if "avid_stuck" in r else None) or (f"hsync {r.get('lat_h')} avid {r.get('lat_a')} "
                                    f"delta {r.get('delta')} declared {r.get('declared')} "
                                    f"widths {r.get('avid_widths')}")
        print(f"{v:9s} {r['program']:48s} {detail}")
    if args.json:
        args.json.write_text(json.dumps(results, indent=1))
    print(f"\n{len(results)} programs ({args.config}), {bad} fail: odd avid/hsync offset or stuck avid")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
