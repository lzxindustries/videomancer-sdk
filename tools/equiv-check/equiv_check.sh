#!/bin/bash
# Videomancer SDK - formal equivalence of two RTL trees for one core x core_config
# Copyright (C) 2026 LZX Industries LLC
# SPDX-License-Identifier: GPL-3.0-only
#
# The proof tool for RTL refactors that change the synthesised netlist (a
# removed port, a merged core): both trees are elaborated by GHDL and
# synthesised with generic yosys cells (no iCE40 mapping), then equiv_make /
# equiv_simple / equiv_induct / equiv_status -assert must prove every register
# and output of hardware_top equal. Dead logic (a generate the configuration
# does not elaborate) proves trivially; a change on any path that reaches an
# output fails and names the first differing wires. About 15 s per pair.
#
# usage: equiv_check.sh <gold_sdk_dir> <gate_sdk_dir> <config> [core] [program_dir] [out_dir]
#   gold/gate: SDK roots holding fpga/ and third_party/SiliconBlue/
#   config:    sd_analog | sd_hdmi | sd_dual | sd_standalone | hd_analog | hd_hdmi | hd_dual | hd_standalone
#   core:      yuv444_30b (default) | gbr444_30b
#   program:   a program directory whose *.vhd are elaborated with the core (default: passthru next to the SDK)
#   EQUIV_RENAME=<tsv> (environment, optional): gate-side name map, one
#              <gate substring><TAB><gold substring> per line, applied to every net
#              and cell name of the gate netlist before equiv_make. Needed when a
#              refactor moves logic into or out of generate blocks (the labels are
#              part of the hierarchical names equiv_make pairs). A map is only a
#              matching hint: a wrong pairing fails the proof, it cannot pass one.
set -u
GOLD="$1"; GATE="$2"; CFG="$3"; CORE="${4:-yuv444_30b}"
HERE="$(cd "$(dirname "$0")" && pwd)"
SDK_DEFAULT="$(cd "$HERE/../.." && pwd)"
PROG="${5:-$SDK_DEFAULT/../videomancer_passthru_vmprog}"
OUT="${6:-${EQUIV_OUT:-/tmp/equiv-check}}"; mkdir -p "$OUT"

files() {
  local S="$1"
  echo $(ls $S/fpga/core/rtl/*.vhd 2>/dev/null) $S/fpga/core/$CORE/rtl/*.vhd $S/fpga/common/rtl/core_config/${CFG}_pkg.vhd \
       $S/fpga/common/rtl/serial/*.vhd $S/fpga/common/rtl/dsp/*.vhd $S/fpga/common/rtl/utils/*.vhd \
       $S/fpga/common/rtl/video_stream/*.vhd $S/fpga/common/rtl/video_timing/*.vhd $S/fpga/common/rtl/video_sync/*.vhd \
       $S/fpga/platform/ice40/rtl/*.vhd $S/fpga/hardware/rev_b/rtl/*.vhd $S/third_party/SiliconBlue/rtl/sb_*.vhd $PROG/*.vhd
}

for side in gold gate; do
  if [ $side = gold ]; then S="$GOLD"; else S="$GATE"; fi
  yosys -q -m ghdl -p "ghdl --std=08 $(files "$S") -e hardware_top; synth -top hardware_top -flatten; opt -purge; write_json $OUT/$side-$CORE-$CFG.json" \
    > "$OUT/$side-$CORE-$CFG.synth.log" 2>&1 || { echo "$side synth FAILED"; tail -5 "$OUT/$side-$CORE-$CFG.synth.log"; exit 2; }
  # The SD configurations instantiate the SB_PLL40_CORE simulation model; its
  # generics survive as cell parameters that the re-read JSON module does not
  # declare, which trips the hierarchy check. Both sides carry the same
  # synthesised model, so the parameters are dropped before the comparison.
  python3 - "$OUT/$side-$CORE-$CFG.json" <<'PYEOF'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
for m in d["modules"].values():
    for c in m.get("cells", {}).values():
        if c["type"].startswith("SB_PLL"):
            c["parameters"] = {}
json.dump(d, open(p, "w"))
PYEOF
  if [ $side = gate ] && [ -n "${EQUIV_RENAME:-}" ]; then
    python3 - "$OUT/$side-$CORE-$CFG.json" "$EQUIV_RENAME" <<'PYEOF'
import json, sys
p, mp = sys.argv[1], sys.argv[2]
pairs = []
for line in open(mp, encoding="utf-8"):
    line = line.rstrip("\n")
    if not line or line.startswith("#"):
        continue
    a, b = line.split("\t")
    pairs.append((a, b))
def ren(name):
    if name.startswith("$"):
        return name
    for a, b in pairs:
        name = name.replace(a, b)
    return name
d = json.load(open(p))
n = 0
for m in d["modules"].values():
    for key in ("netnames", "cells"):
        out = {}
        for k, v in m.get(key, {}).items():
            k2 = ren(k)
            if k2 != k:
                n += 1
            if k2 in out:
                print(f"rename collision, kept both: {k} -> {k2}", file=sys.stderr)
                k2 = k
            out[k2] = v
        m[key] = out
json.dump(d, open(p, "w"))
print(f"renamed {n} gate names")
PYEOF
  fi
done

yosys -p "
read_json $OUT/gold-$CORE-$CFG.json; prep -top hardware_top; design -stash gold
read_json $OUT/gate-$CORE-$CFG.json; prep -top hardware_top; design -stash gate
design -copy-from gold -as gold hardware_top
design -copy-from gate -as gate hardware_top
equiv_make gold gate equiv
hierarchy -top equiv
equiv_simple -seq 5
equiv_induct -seq 5
equiv_status -assert
" > "$OUT/equiv-$CORE-$CFG.log" 2>&1
rc=$?
grep -E "Of those cells|Equivalence successfully proven|Unproven \\\$equiv" "$OUT/equiv-$CORE-$CFG.log" | head -4
echo "equiv $CORE $CFG exit $rc"
exit $rc
