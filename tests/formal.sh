#!/bin/bash
# Checks the core against the instruction set with riscv-formal, on the SystemVerilog it writes out. The checks are
# fetched, not kept here: set RISCV_FORMAL to a clone of https://github.com/YosysHQ/riscv-formal (ISC, Claire Xenia
# Wolf), or let this script make one in /tmp. Needs bazel, yosys, sby and a solver (boolector or z3).
#
# Set JOBS to how many checks to solve at once, four by default; each wants a core and a gigabyte or two.
#
# `formal.sh` runs every check the configuration names; `formal.sh insn_add insn_lw reg` runs only those. The core
# keeps its memory inside it, so the line that fills the memory with zeros is taken out of the text, which leaves
# the contents free and the solver may put any program there. The register file keeps its zeros, since the core
# reads x0 from it.
set -euo pipefail
cd "$(dirname "$0")/.."
here=$(pwd)
src=${RISCV_FORMAL:-/tmp/riscv-formal}
if [ ! -d "$src/checks" ]; then
  git clone --depth 1 -q https://github.com/YosysHQ/riscv-formal.git "$src"
fi
bazel build --ui_event_filters=-info,-debug --noshow_progress //examples/formal
core="$src/cores/rattle"
mkdir -p "$core"
"$here/bazel-bin/examples/formal/formal" "$core/core.sv"
sed -i '/for (int place = 0; place < 256; place = place + 1) ram_0\[place\] = 0;/d' "$core/core.sv"
cp "$here/tests/formal/wrapper.sv" "$here/tests/formal/checks.cfg" "$core/"
cd "$core"
rm -rf checks
python3 ../../checks/genchecks.py
if [ "$#" -eq 0 ]; then
  make -C checks -j "${JOBS:-4}"
else
  for check in "$@"; do
    make -C checks "$check"
  done
fi
ran=$(ls -d checks/*/ 2>/dev/null | wc -l)
bad=$(grep -L "^PASS" checks/*/status 2>/dev/null || true)
if [ -n "$bad" ]; then
  echo "$ran checks ran, and these did not pass:"
  echo "$bad"
  exit 1
fi
echo "$ran checks ran, all of them passed"
