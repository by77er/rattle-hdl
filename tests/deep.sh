#!/bin/bash
# Runs the official riscv-tests on the deeper core, one test at a time, in the Rattle simulator. The tests are fetched, not
# kept here: it takes the clone at ../ext/riscv-tests, or the one RISCV_TESTS names, or makes one in /tmp
# (https://github.com/riscv-software-src/riscv-tests, BSD 3-clause, the Regents of the University of California).
# Needs bazel and a RISC-V gcc (Debian's gcc-riscv64-unknown-elf).
#
# Each test is built against tests/riscv/riscv_test.h, which stands in for riscv-tests' own environment, since this
# core has no CSRs and no traps to answer in. fence_i and ma_data are left out: one needs Zifencei, the other
# misaligned loads and stores, and the core has neither.
set -euo pipefail
cd "$(dirname "$0")/.."
here=$(pwd)
src=${RISCV_TESTS:-}
if [ -z "$src" ] && [ -d ../ext/riscv-tests/isa/rv32ui ]; then
  src=$(cd ../ext/riscv-tests && pwd)
fi
src=${src:-/tmp/riscv-tests}
if [ ! -d "$src/isa/rv32ui" ]; then
  git clone --depth 1 -q https://github.com/riscv-software-src/riscv-tests.git "$src"
fi
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/deep
out=$(mktemp -d)
passed=0
failed=0
for test in "$src"/isa/rv32ui/*.S; do
  name=$(basename "$test" .S)
  case "$name" in
    fence_i | ma_data) continue ;;
  esac
  riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -fno-pic -Wl,--no-warn-rwx-segments \
    -I "$here/tests/riscv" -I "$src/isa/macros/scalar" -T "$here/tests/riscv/link.ld" \
    -o "$out/$name.elf" "$test"
  riscv64-unknown-elf-objcopy -O binary "$out/$name.elf" "$out/$name.bin"
  python3 -I "$here/tests/riscv/words.py" "$out/$name.bin" > "$out/$name.hex"
  printf "%-10s " "$name"
  if "$here/bazel-bin/examples/deep/deep" "$out/$name.hex" "$out/$name.sv"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
  fi
  # The same test again, on the SystemVerilog the example writes out, with a test bench that knows nothing of
  # Rattle. Icarus Verilog is the independent check.
  if [ "${ICARUS:-yes}" = yes ]; then
    printf "  in Icarus: "
    iverilog -g2012 -o "$out/$name.vvp" "$out/$name.sv" "$here/tests/verilog/deep_tb.sv"
    answer=$(vvp "$out/$name.vvp" | head -1)
    echo "$answer"
    case "$answer" in
      passed*) ;;
      *) failed=$((failed + 1)) ;;
    esac
  fi
done
echo "$passed passed, $failed failed"
test "$failed" -eq 0
