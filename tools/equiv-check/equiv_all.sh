#!/bin/bash
# Videomancer SDK - formal equivalence of two SDK trees for every core x core_config
# Copyright (C) 2026 LZX Industries LLC
# SPDX-License-Identifier: GPL-3.0-only
#
# Runs equiv_check.sh for the two cores and eight configurations (16 proofs)
# and prints one PROVEN / FAILED line per pair plus a summary.
# usage: equiv_all.sh <gold_sdk_dir> <gate_sdk_dir> [out_dir]
set -u
GOLD="$1"; GATE="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${3:-${EQUIV_OUT:-/tmp/equiv-check}}"; mkdir -p "$OUT"
PROGS="$(cd "$HERE/../../.." && pwd)"
{
for core in yuv444_30b gbr444_30b; do
  case $core in
    yuv444_30b) prog=$PROGS/videomancer_passthru_vmprog ;;
    gbr444_30b) prog=$PROGS/videomancer_passthru_rgb_vmprog ;;
  esac
  for cfg in sd_analog sd_hdmi sd_dual sd_standalone hd_analog hd_hdmi hd_dual hd_standalone; do
    if bash "$HERE/equiv_check.sh" "$GOLD" "$GATE" $cfg $core "$prog" "$OUT" > "$OUT/$core-$cfg.txt" 2>&1; then
      echo "PROVEN $core $cfg $(grep -o 'Of those cells [0-9]* are proven' "$OUT/equiv-$core-$cfg.log" | head -1)"
    else
      echo "FAILED $core $cfg: $(tail -2 "$OUT/$core-$cfg.txt" | tr '\n' ' ')"
    fi
  done
done
} | tee "$OUT/summary.txt"
echo "proven $(grep -c ^PROVEN "$OUT/summary.txt") failed $(grep -c ^FAILED "$OUT/summary.txt")" | tee -a "$OUT/summary.txt"
grep -q ^FAILED "$OUT/summary.txt" && exit 1 || exit 0
