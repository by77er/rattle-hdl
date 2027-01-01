#!/bin/bash
# Checks the SystemVerilog with tools that know nothing of Rattle: Verilator's lint, Icarus Verilog with test benches that
# were written apart from the circuits, and Yosys, which also compares a circuit with the same circuit as gates.
# Needs bazel, verilator, iverilog and yosys.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/counter //examples/serial //examples/as_gates //examples/bus //examples/crossing //examples/machine
bazel-bin/examples/counter/counter > "$out/decade.sv"
verilator --lint-only -Wall "$out/decade.sv"
iverilog -g2012 -o "$out/decade" "$out/decade.sv" tests/verilog/decade_tb.sv
vvp "$out/decade" | tee "$out/decade.log"
# The same counter as gates: the same test bench, and Yosys comparing the two, gate for gate, on every run there is.
# Lowering leaves gates that nothing reads, so that warning is off; the rest of the lint still has to pass.
bazel-bin/examples/as_gates/as_gates > "$out/decade_gates.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/decade_gates.sv"
sed 's/decade_gates/decade/g' "$out/decade_gates.sv" > "$out/decade2.sv"
iverilog -g2012 -o "$out/gates" "$out/decade2.sv" tests/verilog/decade_tb.sv
vvp "$out/gates" | tee "$out/decade_gates.log"
yosys -q -p "read_verilog -sv $out/decade.sv; prep -top decade; design -stash gold; \
  read_verilog -sv $out/decade_gates.sv; prep -top decade_gates; design -stash gate; \
  design -copy-from gold -as gold decade; design -copy-from gate -as gate decade_gates; \
  miter -equiv -flatten -make_assert gold gate miter; prep -top miter; \
  sat -tempinduct -set-init-zero -prove-asserts -verify miter"
echo "the counter and its gates hold the same values, by Yosys"

# A manager and a subordinate on one AXI4-Lite bus. Running it also writes four words and reads them back, in the
# simulator, which is what the exit code says; the SystemVerilog goes to stdout.
bazel-bin/examples/bus/bus > "$out/bus.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/bus.sv"
yosys -q -p "read_verilog -sv $out/bus.sv; synth -top bus; check -assert; tee -o $out/bus.stat stat"
grep -E "Number of cells" -A 14 "$out/bus.stat" | grep -E "cells|mem|DFF" | head -5
echo "the bus holds together, by Verilator and Yosys"

# Two clocks, with a flag sampled across them. Running it also checks that a gated read across the clocks is refused.
bazel-bin/examples/crossing/crossing > "$out/crossing.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/crossing.sv"
yosys -q -p "read_verilog -sv $out/crossing.sv; synth -top crossing; check -assert"
echo "the crossing holds together, by Verilator and Yosys"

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

# The core: its program is in its memory and the UART is its output, so the line has to carry what the program prints.
bazel-bin/examples/machine/machine > "$out/machine.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/machine.sv"
iverilog -g2012 -o "$out/machine" "$out/machine.sv" tests/verilog/machine_tb.sv
vvp "$out/machine" | tee "$out/machine.log"
grep -q "Hello, Rattle!" "$out/machine.log"
# A family flow, not the plain `synth`. Either way `opt_expr -full` folds this closed circuit down to a
# handful of cells, so the check says the text is synthesisable and little more; the handoff says the rest.
yosys -q -p "read_verilog -sv $out/machine.sv; synth_ecp5 -top machine; check -assert; tee -o $out/machine.stat stat"
