# rattle-hdl

Hardware as a library for [Rattle](https://github.com/anthropics/rattle), in the way that [Chisel](https://www.chisel-lang.org)
is one for Scala. An ordinary function builds a circuit as a value, and its contract says what the circuit does, clock by clock.
The proofs are checked when the library is built. Circuits are written out as SystemVerilog.

This is a research project at an early stage. Nothing it makes has run on a chip or a board yet, and every interface may change.

```rust
let mut circuit = Circuit::new();
let enable = circuit.input("enable", 1);
let count = counter(&mut circuit, "count", 4, 9, enable.get());
circuit.output("value", count.get());
verilog::write(&circuit, "decade")
```

`counter`'s contract says that on each clock the count goes up by one, or from 9 back to 0, if `enable` is 1, and else stays.
Whoever calls it reasons from that and not from the registers inside.

## What is here

| Folder | |
|---|---|
| [`logic/`](logic/src) | What a circuit is and means, in AnTT: [expressions](logic/src/Expr.antt), [circuits](logic/src/Circuit.antt), the [SystemVerilog subset](logic/src/Verilog.antt) |
| [`hdl/`](hdl/src) | Circuits and expressions as Rattle values, the connectives and bundles they are written with, and the writer of SystemVerilog |
| [`parts/`](parts/src) | Counters, queues, delays, synchronisers, edge detectors, registers that wait, shift registers, clock dividers, ready/valid streams and an AXI4-Lite bus |
| [`uart/`](uart/src) | A UART with a queue each way, proved against the [serial protocol](uart/logic/src/Line.antt) |
| [`gates/`](gates/src) | Single gates, words built from them, and a whole circuit turned into gates |
| [`budget/`](budget/src) | Two adders with one arithmetic specification and two prices, and two multipliers with one transaction-level specification and two prices, each with a selector that builds only what a budget can pay for |
| [`sim/`](sim/src) | Running a circuit cycle by cycle, with a value change dump for a wave viewer |
| [`riscv/`](riscv/src) | An RV32I core, proved against what the instructions mean, with a bus and the UART around it |
| [`examples/`](examples) | A decade counter, the UART, a small memory, the counter, that memory and the UART as gates and a flag sampled between two clocks, written out as SystemVerilog, two adders and two multipliers picked to fit a budget, and the counter and a bus run in the simulator |
| [`tests/`](tests) | Test benches written apart from the circuits, and the checks with outside tools |

A circuit is a list of items that only grows: ports, wires, clocks, registers, memories, and what drives them. It has a clock
and a synchronous reset of its own, and may take more clocks in; each register and memory says which one it waits on, and what
waits on another keeps what it holds. A memory is read as it stands, in the same clock, so a read of the address being written
gives the old word; a read on a clock is that read driven into a register. A memory has one write port, and may start with
known words. An expression can read only what is there already, so a loop that no register breaks can't be built. A mismatch of
widths is refused when the program is compiled.

## Building

It needs x86-64 Linux with AVX2, 16 GB of memory, and [Bazel](https://bazel.build) 9.3.1.

```
tools/setup.sh         # Rattle at commit 3237c1496 in ../ext/rattle, with a ready compiler
bazel build //...      # everything, with every proof
tests/outside.sh       # lint, simulation and synthesis: needs verilator, iverilog and yosys
tests/riscv.sh         # the official riscv-tests on the core: needs a RISC-V gcc
tests/formal.sh        # riscv-formal on the core's SystemVerilog: needs sby and z3
tests/fpga.sh          # what the core costs on an ECP5: needs nextpnr-ecp5
tests/deep.sh          # the same riscv-tests on the deeper, pipelined core
tests/deep_formal.sh   # riscv-formal on the deeper core's SystemVerilog
tests/deep_fpga.sh     # what the deeper core costs on the same ECP5
tests/adders.sh        # the two budgeted adders: lint, Yosys's equivalence check and its cell counts
tests/multipliers.sh   # the two budgeted multipliers: lint and Yosys's cell and flop counts
bazel-bin/examples/serial/serial 434 > uart.sv
bazel-bin/examples/run_counter/run_counter > counter.vcd
bazel run //examples/adders > adder.sv      # the table of budgets and prices on standard error
bazel run //examples/multipliers > mul.sv   # the same for the two multipliers
```

`tools/setup.sh` downloads an unofficial build of the compiler and checks its hash. To build it from source instead, run
Rattle's own `bootstrap.sh`, which takes hours. Rattle at another place can be given with
`--override_module=rattle=/path/to/rattle/rattle`.

There are no Bazel tests: building a library checks its proofs.

## What is proved, tested and assumed

| Claim | |
|---|---|
| Each part does on every clock what its contract says, for every width and depth that it allows. | Proved |
| The queue gives its words in the order in which they came and loses none. It holds as many as it has room for. | Proved |
| The UART's line carries exactly the words that it was given, in order, each by a stated time. | Proved against the [protocol](uart/logic/src/Line.antt), for any word size, bit length and queue size that [`Possible`](uart/specs/Lib.antt) allows |
| It has room again within the time that one word takes. | Proved |
| It hears every word that the line in carries and no others, from a sender whose clock may be a bit off. | Proved. [`Near`](uart/logic/src/Receive.antt) says how far off |
| With its two lines joined, it receives exactly what it was given. | Proved, as long as no word is lost for want of room, which it shows |
| A circuit whose registers are all driven always has a next clock, for any inputs. So no theorem holds only because nothing can happen. | Proved, in [`Runs.antt`](logic/src/Runs.antt) |
| The writer gives exactly the text of one module, and refuses names that clash or are reserved, and registers that nothing drives. | Proved |
| That module does on each clock what the circuit does. | Proved in [`Faithful.antt`](logic/src/Faithful.antt), for the meaning of SystemVerilog in [`Verilog.antt`](logic/src/Verilog.antt) |
| That meaning is the standard's, and a tool reads the text as that module. | Assumed. It was written from IEEE 1800-2017 and has two values for a bit, without x and z. Nothing proves that the text can be read only one way |
| Tools agree on the SystemVerilog. | Tested with Verilator's lint, Icarus Verilog and Yosys, by `tests/outside.sh` |
| A cycle of the simulator is a settled moment of the circuit followed by a clock edge, as the circuit means them. | Proved in [`Values.antt`](logic/src/Values.antt) and [`Edges.antt`](logic/src/Edges.antt), and carried by `Run` in [`run.rt`](sim/src/run.rt) |
| The simulator refuses a circuit it would run wrongly: one with a register that nothing or more than one thing drives, or a value too wide for a machine word. | Proved, in [`check.rt`](sim/src/check.rt) |
| The value change dump says what the run holds. | Neither proved nor tested. It is plain text written from the same tables |
| A circuit and the same circuit as gates hold the same values on every run. | Proved for any circuit in [`Gates.antt`](logic/src/Gates.antt). Checked outside as well, by `tests/outside.sh`: Yosys proves the counter and its gates equal on every run there is, with a miter and `sat -tempinduct`, and for the UART, which is far larger, it proves them equal over every input for the first sixteen clocks, while the same test bench drives both through four hundred words and they print the same. Sixty-four clocks have been proved the same way, once, by hand |
| A word made of gates is the sum, difference, product, shift, comparison or choice that it stands for. | Proved |
| What a circuit of gates costs: how many ands, ors, xors, nots and flops a builder added, and how many levels of gate stand under each wire. | Proved in [`Cost.antt`](logic/src/Cost.antt), for any circuit. A gate there is an item of a netlist, and a level a step along a path through those items, where a constant, a port and a flop are roots and wiring is free. Neither is a cell and neither is a nanosecond |
| Each gate builder says exactly what it cost and how deep it left its wire, and so does each word built from them. | Proved, for any width. The counts are equalities, not bounds; the depths are bounds |
| Two adders that add the same thing for different prices: a ripple at 5n gates and 2n+1 levels, and a carry-select one cut at `low` at 5·low + 13·(n−low) + 5 gates and 2·max(low, n−low) + 4 levels. The cut is a family, not one circuit: eight gates fewer for each bit moved to the bottom half, and two levels more. | Proved, both against the one arithmetic specification [`Adds`](budget/specs/Lib.antt), for any width and any cut point |
| A selector hands a circuit back only with its certificate: it adds, its word and its carry stand within the levels allowed above the inputs, and it added no more gates than were allowed and no flops. Where no candidate passes, nothing is added at all. | Proved, as [`Chosen`](budget/specs/Lib.antt). A refusal says that no candidate of this portfolio passed the certified test, not that no such circuit exists |
| The proved counts and depths are the ones the circuit has. | Tested by `examples/adders`, which counts them off the items: at width 16 it buys 80 gates at 33 levels, 101 at 32, 125 at 26 and 149 at 20 as the budget tightens, each exactly the proved number, and refuses 16 levels, which no cut of sixteen bits reaches. The adders it buys are run against plain addition, every pair of four-bit words and a seeded sample at eight and sixteen |
| What a word-level circuit allocates: how many product, sum and other operator sites a builder named, and how many bits it holds from one clock to the next. | Proved in [`Sites.antt`](logic/src/Sites.antt), for any circuit. A site there is a place in the design where an operator is named, not a cell and not a count of anything in a netlist; wiring, choosing, slicing and joining cost nothing |
| One 8×8 multiplier specification, met two ways: a parallel one with a product one clock after an accepted request, and an iterative one with a product nine clocks after, eight shift-and-add steps and a counter. | Proved in [`Multiply.antt`](logic/src/Multiply.antt) as two state machines over numbers, each with its own product, stability, latency and initiation-interval theorems, and in [`times.rt`](budget/src/times.rt) and [`direct.rt`](budget/src/direct.rt) as the theorem that every clock of the circuit is a clock of its machine |
| Both meet one shared transaction-level specification: a request accepted in a moment has its product so many clocks later, and a held product does not move until it is taken. | Proved as [`Promised`](budget/specs/Lib.antt), over a whole run of the circuit. Availability latency only: transfer latency cannot be bounded without an assumption about the consumer, and none is made |
| A selector hands back whichever multiplier the budget allows, with the counts it actually spent and the clocks it actually takes: the parallel one is 1 product site, 0 sums, 0 others and 17 held bits at 1 clock; the iterative one is 0 products, 2 sums, 9 others and 45 held bits at 9 clocks. | Proved, as [`Bought`](budget/specs/Lib.antt). "One adder" there means one `a_sum` site in the list of items — the counter's own decrement is the second — and a refusal says no candidate of this portfolio passed the certified test |
| The proved counts are the ones the circuit has. | Tested by `examples/multipliers`, which counts all four off the items for each budget and finds them equal, and runs each multiplier it buys against plain multiplication over two hundred seeded operand pairs, reading the product exactly where the proof says it will be |
| Both adders are one function, and what each costs a synthesis tool. | Tested by `tests/adders.sh`: Yosys proves them equal over every pair of eight-bit words with a miter, and reports 37 cells and a topological path of 15 for the ripple against 51 and 8 for the carry-select one. Those are Yosys's cells and Yosys's path, after its own mapping, and nothing here proves anything about them |
| What each multiplier costs a synthesis tool. | Tested by `tests/multipliers.sh`: Yosys reports 527 cells, 17 flops and a topological path of 24 for the parallel one against 189 cells, 45 flops and 14 for the iterative one. The flop counts are exactly the proved held bits; the cell counts run the other way from the site counts, which is what a site count being silent about cells looks like. No miter is run between the two — they answer in one clock and nine by design, so cycle-accurate equivalence is false of them, and what they share is the proved specification instead |
| A circuit turned into gates runs as the circuit does, and keeps its ports by name, width and value. | Proved in [`Gates.antt`](logic/src/Gates.antt), for a circuit on one clock, which is all that `lower` accepts. A memory becomes a word of flops for each of its places, and a write a mux on each of those words; a memory that starts with words in it starts those flops at its bits, so `lower` takes one as long as the list of words fits in the memory |
| The words a memory starts with are the words the written `initial` block puts there. | Proved in [`Faithful.antt`](logic/src/Faithful.antt) |
| A comparison of two words read as signed numbers is the order on antt's own integers. | Proved in [`Signed.antt`](logic/src/Signed.antt) |
| A stream holds its word until the other side takes it, on both sides of the AXI4-Lite bus, at every clock of a run. | Proved, as [`ObeysBus`](parts/specs/Lib.antt) over a run, from what each side promises one clock at a time |
| Two streams taking turns at one consumer: neither waits longer than one word of the other's. | Proved |
| A write over the bus leaves the word the strobes ask for, and a read gives what the memory holds. | Proved of the subordinate's own signals, one clock at a time |
| Words written over the bus come back when they are read. | Tested, by `examples/bus` in the simulator |
| An arithmetic right shift keeps the sign. | Proved: what `right_signed` builds, read as a signed number, is the signed number divided by two to the shift, rounded towards minus infinity |
| A register on a clock that comes in from outside moves only on that clock's edge. | Proved, for any pattern of edges |
| A signal of one clock read in another settles. | Assumed, as metastability is. The writer refuses such a circuit unless what is read is a bare register or memory, the sample into a synchroniser |
| What was written out reads no signal of another clock, except such a sample. | Proved: `Writable` asks for it, and `verilog::write` works the marks out and checks them |
| The first flop of a synchroniser settles within a clock. | Assumed. The circuit's meaning has no metastability in it |
| The core does to the pc, to every register and to every word of memory exactly what the instruction means, on each clock, or leaves all three as they were. | Proved in [`Cores.antt`](riscv/proofs/Cores.antt), for the instructions it has: RV32I without the fences, the counters and the system instructions. Two stages, fetch overlapped with execute: one clock an instruction, and one more for a load or a store |
| It goes on: a load waits one clock, anything else takes one, and the clock after a store it is running again. | Proved, as the same theorem's `waited`, `running` and `soon` |
| The pc and every address stay inside the memory, and a store does not write the word the next fetch reads. | Assumed of the moment, as [`Inside`](riscv/specs/Lib.antt) asks |
| Nothing traps. RV32I raises an exception where a branch or a jump lands off a multiple of four, or a load or a store is not aligned to what it carries; the core takes all of those as they come, reading or writing the word the address falls in. | Known, and said here rather than hidden: the core has no exceptions, no CSRs and no privileged state. `tests/formal.sh` tells riscv-formal as much, and checks the rest |
| A program the core runs prints through the bus and the UART onto the line. | Tested by `examples/machine`, in the simulator and by Icarus Verilog on the SystemVerilog it writes out. Not after Yosys has read and written that text back: the core still runs but the write to the UART is lost, so nothing comes out. The bug is in the reading, not the circuit, and `HANDOFF.md` says what is known about it |
| The core runs the official riscv-tests. | Tested: all 41 of rv32ui pass by `tests/riscv.sh`, in the simulator and in Icarus Verilog on the written SystemVerilog. `fence_i` and `ma_data` are left out, since the core has neither Zifencei nor misaligned accesses |
| Every instruction of RV32I does what the instruction set says, on the SystemVerilog itself. | Tested, independently of the proofs: all 43 of riscv-formal's checks pass through `tests/formal.sh`, each instruction against its own model, with the register file, the pc both ways, that each instruction finished is its own, that what the core does follows from what it was given, and that it goes on |
| A second, deeper core: five stages, with forwarding, a one-bubble load-use interlock and branches settled in execute. | Tested, not proved. All 41 of rv32ui pass by `tests/deep.sh`, in the simulator and in Icarus Verilog on the written SystemVerilog, and all 43 of riscv-formal's checks pass through `tests/deep_formal.sh`. What it does clock by clock is not proved against the instruction set: the handoff says what that theorem runs into. It was built to find out what the library cannot yet say comfortably, and the last section of the handoff is that list |
| What the two cores cost, side by side. | Told by the tools, through `tests/fpga.sh` and `tests/deep_fpga.sh` on the same ECP5: the deeper core is 2125 logic cells against 2098, 439 flops against 145, the same 16 block RAMs, and nextpnr times it at 47 MHz against 29. A third the clock period for a per cent more logic and three times the flops, which is what pipelining is meant to buy; its long way is the memory stage's instruction to the store's write enable |
| What the core costs and how fast it runs. | Told by the tools, through `tests/fpga.sh`: 2098 logic cells, 145 flops, 16 block RAMs and 32 slices of distributed RAM on a Lattice ECP5 (LFE5U-25F, speed grade 6), and nextpnr times it at about 29 MHz, the long way being the instruction to the register file. Nothing has run on a board |
| Timing, power, and the synthesis tool itself. | Neither proved nor tested. A closed circuit, with its program inside it and no input but the clock and the reset, folds away in Yosys's synthesis flows while running in every simulator; see the handoff |

Proofs are only as good as Rattle and AnTT, which check them. Both are research projects too.

## Credits

The idea of a circuit as a value that a program builds comes from [Chisel](https://www.chisel-lang.org) and its
[FIRRTL](https://github.com/chipsalliance/firrtl-spec), and the idea of giving hardware a small exact meaning to prove things
about from [Kôika](https://github.com/mit-plv/koika) and its relatives. No code is copied from them.

## Versioning

Versions will follow [semantic versioning](https://semver.org) once there is a release. Until then anything may change.

## Licence

[Apache 2.0](LICENSE).
