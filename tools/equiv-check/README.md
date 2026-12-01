# equiv-check

Formal equivalence for RTL refactors that change the synthesised netlist.

The Stage 0 method (build every configuration, compare bitstream hashes)
proves refactors that leave the netlist untouched: deleting a never-taken
generate, a comment, an unread file. It cannot vouch for anything that
changes the netlist, such as removing an unused port or merging the four
cores into one, because yosys emits a different JSON and nextpnr then
places the design differently even when nothing observable changed.

`equiv_check.sh` elaborates both trees with GHDL, synthesises them with
generic yosys cells (`synth -flatten`, no iCE40 mapping), and runs
`equiv_make` / `equiv_simple -seq 5` / `equiv_induct -seq 5` /
`equiv_status -assert` on `hardware_top`. Every register and output pair
must be proven equal; dead logic proves trivially, and a change on any path
that reaches an output fails and names the first differing wires.
`equiv_all.sh` runs it for the two cores and eight configurations.

```bash
# gold = a snapshot of the tree before the change, gate = the tree after.
# Keep the snapshot and the output somewhere that outlives the shell (under
# WSL, /tmp is cleared whenever the VM idles out).
G=../../.build/videomancer/stage5/gold_sdk
mkdir -p $G/third_party && cp -r videomancer-sdk/fpga $G/ && cp -r videomancer-sdk/third_party/SiliconBlue $G/third_party/
tools/equiv-check/equiv_all.sh $G videomancer-sdk ../../.build/videomancer/stage5/equiv-out
```

Two details the scripts handle: the SD configurations instantiate the
`SB_PLL40_CORE` simulation model, whose generics survive as cell parameters
the re-read JSON module does not declare, so `equiv_check.sh` drops them
from both sides before the comparison (the synthesised model itself is
compared).

Validation (2026-09-25, plan Stage 5): the tree with the unused
`i_mcu_ref_clk` port removed proves all 1289 equivalence cells against the
tree with it, for `hd_analog`; a mutation inside a generate the
configuration does not elaborate still proves; inverting the ADV7181C luma
on the live path fails with 733 unproven cells named down to the 4:2:2
unpacker. Requires yosys with the ghdl plugin (the SDK's OSS CAD Suite).

## Name maps (refactors that move logic across generate blocks)

`equiv_make` pairs gold and gate registers by hierarchical name, and a
generate label is part of that name. A refactor that moves an instance into
a generate block (the Stage 5 core merge put every colourspace-specific
instance under `GEN_YUV_*` / `GEN_GBR_*`) leaves those registers unpaired,
and induction then cannot prove anything downstream of them even though
the logic is unchanged. `EQUIV_RENAME=<tsv>` applies a substring map to
every net and cell name of the gate netlist before `equiv_make`, one
`<gate substring><TAB><gold substring>` per line
(`rename-stage5-core-merge.tsv` is the map for the core merge). A map is a
matching hint only: a wrong pairing fails the proof, it cannot pass one.

```bash
EQUIV_RENAME=tools/equiv-check/rename-stage5-core-merge.tsv \
  tools/equiv-check/equiv_all.sh $G videomancer-sdk ../../.build/videomancer/stage5/equiv-out
```

## Module-level proofs (`delay_bram_u_proof.sh`)

A refactor that replaces a flip-flop chain with a block RAM cannot be paired
register by register at design level. `delay_bram_u_proof.sh <delay_u.vhd>
[width] [stages] [out] [gate_stages]` proves `delay_bram_u` against the chain
on the module itself: generic synthesis with the RAM mapped to registers, then
`equiv_simple` over more steps than the delay is deep from the common zero
reset state. Pass a different `gate_stages` as the negative control; it must
fail. Used for Lumarian's chroma delay (2026-09-26): 11 of 11 output cells
proven at width 10, 20 stages.
