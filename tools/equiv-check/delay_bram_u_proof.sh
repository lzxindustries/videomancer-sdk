#!/bin/bash
# Videomancer SDK - module-level equivalence of delay_bram_u against the delay_u flip-flop chain
# Copyright (C) 2026 LZX Industries LLC
# SPDX-License-Identifier: GPL-3.0-only
#
# delay_bram_u replaces a G_NUM_STAGES-deep flip-flop chain with a block RAM.
# The whole-design equiv flow cannot pair the chain's registers with a RAM, so
# the replacement is proven here on the module itself: both are synthesised
# with generic yosys cells (the RAM becomes a register file), then
# equiv_simple over more steps than the delay is deep proves every output bit
# from the common zero reset state.
# usage: delay_bram_u_proof.sh <delay_u.vhd> [width=10] [stages=20] [out_dir] [gate_stages=stages]
#   (a different gate_stages is the negative control: it must fail)
set -u
CHAIN="$1"; W="${2:-10}"; N="${3:-20}"
HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="$(cd "$HERE/../.." && pwd)"
OUT="${4:-${EQUIV_OUT:-/tmp/equiv-check}}"; mkdir -p "$OUT"
N_GATE="${5:-$N}"
SEQ=$((N + 4))
for side in gold gate; do
  if [ $side = gold ]; then F="$CHAIN"; TOP=delay_u; NS=$N; else F="$SDK/fpga/common/rtl/dsp/delay_bram_u.vhd"; TOP=delay_bram_u; NS=$N_GATE; fi
  yosys -q -m ghdl -p "ghdl --std=08 -gG_WIDTH=$W -gG_NUM_STAGES=$NS $F -e $TOP; synth -top $TOP -flatten; memory_map; opt -purge; rename $TOP delay_dut; write_json $OUT/$side-delay.json" \
    > "$OUT/$side-delay.synth.log" 2>&1 || { echo "$side synth FAILED"; tail -5 "$OUT/$side-delay.synth.log"; exit 2; }
done
yosys -p "
read_json $OUT/gold-delay.json; prep -top delay_dut; design -stash gold
read_json $OUT/gate-delay.json; prep -top delay_dut; design -stash gate
design -copy-from gold -as gold delay_dut
design -copy-from gate -as gate delay_dut
equiv_make gold gate equiv
hierarchy -top equiv
equiv_simple -seq $SEQ
equiv_induct -seq $SEQ
equiv_status -assert
" > "$OUT/equiv-delay.log" 2>&1
rc=$?
grep -E "Of those cells|Equivalence successfully proven|Unproven \\\$equiv" "$OUT/equiv-delay.log" | head -4
echo "equiv delay_bram_u(N=$N_GATE) vs delay_u(N=$N) W=$W seq=$SEQ exit $rc"
exit $rc
