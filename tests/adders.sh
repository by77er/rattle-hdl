#!/bin/bash
# The two adders that `examples/adders` picks, checked with tools that know nothing of Rattle: Verilator's lint,
# Yosys proving the ripple and the carry-select adder equal on every input there is, and what each costs in Yosys's
# own cells, which is Yosys's number and not this library's.
# Needs bazel, verilator and yosys.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/adders
mkdir -p "$out/ripple" "$out/guessed"
bazel-bin/examples/adders/adders ripple > "$out/ripple/adder.sv"
bazel-bin/examples/adders/adders guessed > "$out/guessed/adder.sv"
# A netlist always carries a clock, a reset and its two constants; an adder reads none of them, so that warning is
# off. The rest of the lint still has to pass.
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/ripple/adder.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/guessed/adder.sv"
echo "both adders pass Verilator's lint"

# The same nine-bit answer for every pair of eight-bit words. Both are combinational, so one step of the miter is
# the whole claim; there is no state for temporal induction to settle.
yosys -q -p "read_verilog -sv $out/ripple/adder.sv; prep -top adder; design -stash gold; \
  read_verilog -sv $out/guessed/adder.sv; prep -top adder; design -stash gate; \
  design -copy-from gold -as gold adder; design -copy-from gate -as gate adder; \
  miter -equiv -flatten -make_assert gold gate miter; prep -top miter; \
  sat -set-init-zero -prove-asserts -verify miter"
echo "the ripple and the carry-select adder hold the same values, by Yosys"

# What each costs once Yosys has had its way with it. These are Yosys's cells and Yosys's levels, counted after its
# own mapping, and they are not the gates and levels that the proofs are about.
for name in ripple guessed; do
    yosys -q -p "read_verilog -sv $out/$name/adder.sv; synth -top adder; tee -o $out/$name/stat stat; \
      tee -o $out/$name/path ltp -noff" > /dev/null
    echo "== $name"
    grep -E "Number of cells" "$out/$name/stat"
    grep -E "Longest topological path" "$out/$name/path" || true
done
