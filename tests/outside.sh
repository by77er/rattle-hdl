#!/bin/bash
# Checks the SystemVerilog with tools that know nothing of Rattle: Verilator's lint, Icarus Verilog with test benches that
# were written apart from the circuits, and Yosys, which also compares a circuit with the same circuit as gates.
# Needs bazel, verilator, iverilog and yosys.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/counter //examples/serial //examples/as_gates //examples/rom //examples/rom_as_gates //examples/uart_as_gates //examples/bus //examples/crossing //examples/machine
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

# A memory that starts with known words, as items and as gates. The items write the words with an `initial`, the
# gates load them at the reset, so the same bench drives both: it holds the reset over one clock, reads the four
# words, writes one over and reads the rest again.
bazel-bin/examples/rom/rom > "$out/rom.sv"
bazel-bin/examples/rom_as_gates/rom_as_gates > "$out/rom_gates.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/rom.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/rom_gates.sv"
iverilog -g2012 -o "$out/rom" "$out/rom.sv" tests/verilog/rom_tb.sv
vvp "$out/rom" | tee "$out/rom.log"
sed 's/rom_gates/rom/g' "$out/rom_gates.sv" > "$out/rom2.sv"
iverilog -g2012 -o "$out/rom_flops" "$out/rom2.sv" tests/verilog/rom_tb.sv
vvp "$out/rom_flops" | tee "$out/rom_gates.log"
diff "$out/rom.log" "$out/rom_gates.log"
yosys -q -p "read_verilog -sv $out/rom_gates.sv; synth -top rom_gates; check -assert; tee -o $out/rom.stat stat"
grep -E "SDFF_PP1" "$out/rom.stat"
echo "the memory's gates start with its words, eleven flops set among them"

# The UART as gates, which needs memories as flops: the same test bench drives both, word for word, and Yosys compares
# them over every input for the first sixteen clocks, which is one bit on the line. Temporal induction, which settles
# the counter for every run there is, does not come back on a circuit this size: 3346 cells and 256 flops of queue.
bazel-bin/examples/uart_as_gates/uart_as_gates > "$out/uart_small.sv"
bazel-bin/examples/uart_as_gates/uart_as_gates gates > "$out/uart_small_gates.sv"
verilator --lint-only -Wall -Wno-UNUSEDSIGNAL "$out/uart_small_gates.sv"
sed 's/uart_small/uart/g' "$out/uart_small.sv" > "$out/uart_items.sv"
sed 's/uart_small_gates/uart/g' "$out/uart_small_gates.sv" > "$out/uart_gates.sv"
iverilog -g2012 -o "$out/uart_items" "$out/uart_items.sv" tests/verilog/uart_tb.sv
vvp "$out/uart_items" | tee "$out/uart_items.log"
iverilog -g2012 -o "$out/uart_gates" "$out/uart_gates.sv" tests/verilog/uart_tb.sv
vvp "$out/uart_gates" | tee "$out/uart_gates.log"
diff "$out/uart_items.log" "$out/uart_gates.log"
sed 's/uart_small_gates/uart_small/g' "$out/uart_small_gates.sv" > "$out/uart_gates_same.sv"
yosys -q -p "read_verilog -sv $out/uart_small.sv; prep -top uart_small; memory_map; opt -fast; design -stash gold; \
  read_verilog -sv $out/uart_gates_same.sv; prep -top uart_small; design -stash gate; \
  design -copy-from gold -as gold uart_small; design -copy-from gate -as gate uart_small; \
  miter -equiv -flatten -make_assert gold gate miter; prep -top miter; \
  sat -seq 16 -set-init-zero -prove-asserts -verify miter"
echo "the UART and its gates say the same, on the same bench and by Yosys for sixteen clocks"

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
