#!/bin/bash
# Checks the SystemVerilog with tools that know nothing of Rattle: Verilator's lint, Icarus Verilog with test benches that
# were written apart from the circuits, and Yosys. Needs bazel, verilator, iverilog and yosys.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/counter //examples/serial
bazel-bin/examples/counter/counter > "$out/decade.sv"
verilator --lint-only -Wall "$out/decade.sv"
iverilog -g2012 -o "$out/decade" "$out/decade.sv" tests/verilog/decade_tb.sv
vvp "$out/decade" | tee "$out/decade.log"
for pair in 16/16 64/64 64/62 64/66; do
  period=${pair%/*} other=${pair#*/}
  bazel-bin/examples/serial/serial "$period" > "$out/uart.sv"
  verilator --lint-only -Wall "$out/uart.sv"
  iverilog -g2012 -P uart_tb.PERIOD="$period" -P uart_tb.OTHER="$other" -o "$out/uart" "$out/uart.sv" tests/verilog/uart_tb.sv
  echo "bits of $period clocks, the other side's of $other:"
  vvp "$out/uart" | tee "$out/uart.log"
done
yosys -q -p "read_verilog -sv $out/uart.sv; synth -top uart; check -assert; tee -o $out/uart.stat stat"
yosys -q -p "read_verilog -sv $out/uart.sv; synth_ice40 -top uart; check -assert; tee -a $out/uart.stat stat"
grep -E "Number of cells|SB_LUT4|SB_RAM40" "$out/uart.stat"
