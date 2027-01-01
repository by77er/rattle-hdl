#!/bin/bash
# What the deeper, pipelined core costs and how fast it runs, said by the tools themselves: Yosys maps it to a Lattice ECP5 and
# nextpnr places, routes and times it. Needs bazel, yosys and nextpnr-ecp5. The numbers are estimates, and the
# board is the owner's to try.
#
# The program does not matter to the size, so a word that jumps to itself is enough. What does matter is that the
# core's state is an output: a top with nothing outside to see is folded away by Yosys, as examples/machine is. The two cores are measured the same way, so
# tests/fpga.sh and this one can be read side by side.
set -euo pipefail
cd "$(dirname "$0")/.."
here=$(pwd)
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/deep
out=$(mktemp -d)
printf '0000006f\n' > "$out/spin.hex"
"$here/bazel-bin/examples/deep/deep" "$out/spin.hex" "$out/deep.sv" > /dev/null 2>&1 || true
yosys -q -p "read_verilog -sv $out/deep.sv; synth_ecp5 -top deep; tee -o $out/stat.txt stat; write_json $out/deep.json"
echo "== what Yosys made of it"
grep -E "Number of cells|LUT4|DP16KD|TRELLIS_FF|TRELLIS_DPR16X4" "$out/stat.txt"
nextpnr-ecp5 --json "$out/deep.json" --25k --package CABGA381 --speed 6 --freq 100 --timing-allow-fail \
  --textcfg /dev/null > "$out/pnr.log" 2>&1
echo "== what nextpnr made of it, on an LFE5U-25F of speed grade 6"
grep -E "Device utilisation|TRELLIS_COMB|TRELLIS_FF|DP16KD|TRELLIS_RAMW|Max frequency" "$out/pnr.log" | head -12
