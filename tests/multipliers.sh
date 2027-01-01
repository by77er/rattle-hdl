#!/bin/bash
# The two multipliers that `examples/multipliers` picks, put in front of tools that know nothing of Rattle:
# Verilator's lint, and what each costs in Yosys's own cells after Yosys's own mapping, which are Yosys's numbers
# and not this library's.
#
# No miter is run between the two. They are not meant to hold the same values clock for clock — one answers in one
# clock and the other in nine, which is the whole point of having both — so cycle-accurate equivalence is false of
# them by design. What they do share is the transaction-level specification, which is proved, and which no gate-level
# equivalence checker is in a position to state. Each is run against plain multiplication in the repository's own
# simulator by `bazel run //examples/multipliers`.
# Needs bazel, verilator and yosys.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/multipliers
mkdir -p "$out/parallel" "$out/iterative"
bazel-bin/examples/multipliers/multipliers parallel > "$out/parallel/multiplier.sv"
bazel-bin/examples/multipliers/multipliers iterative > "$out/iterative/multiplier.sv"
# A circuit always carries a clock and a reset; the parallel multiplier reads the reset and nothing else, so that
# warning is off. The rest of the lint still has to pass.
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/parallel/multiplier.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/iterative/multiplier.sv"
echo "both multipliers pass Verilator's lint"

# What each costs once Yosys has had its way with it. These are Yosys's cells and Yosys's levels, counted after its
# own mapping, and they are not the operator sites and held bits that the proofs are about.
for name in parallel iterative; do
    yosys -q -p "read_verilog -sv $out/$name/multiplier.sv; synth -top multiplier; \
      tee -o $out/$name/stat stat; tee -o $out/$name/path ltp -noff" > /dev/null
    echo "== $name"
    grep -E "Number of cells:" "$out/$name/stat" | head -1
    sed -n '/Number of cells:/,/^$/p' "$out/$name/stat" | tail -n +2
    grep -E "Longest topological path" "$out/$name/path" || true
done
