# Handoff

For whoever goes on with this from a fresh clone. [README.md](README.md) says what the library is and what is proved. This file
says where the work stands, what comes next and in which order, the design that it should follow, and what to watch out for.
Delete it when the work is done.

## Where it stands

`main` is green: `bazel build //...` checks every proof, and `tests/outside.sh` passes with Yosys 0.52, Verilator 5.032 and
Icarus Verilog 12.0, the versions Debian 13 has (see the tools table at the end). There is no other branch, since nothing was
left half written.

Done:

- The meaning of circuits, the builder, and the writer of SystemVerilog with its proof (`logic/`, `hdl/`).
- Counters, queues, delays, synchronisers, edges (`parts/`).
- The UART, proved on whole runs of the clock, not only step by step (`uart/`).
- Gates for words (`gates/`): a `Netlist` of nothing but one-bit gates, flops and ports, and on top of it constants, the bitwise
  operations, adding, subtracting, multiplying, shifting by a fixed or variable number of places, comparing, choosing, picking a
  word by its address, ports, and flops that hold a word.

- A whole source circuit as gates (`gates/src/lower.rt`), steps 1 to 4 of section 1: `value(g, source, places, e)` for an
  expression, one function for each kind of item, and `lower(source)`, which goes through the items and gives a netlist or
  nothing. `Lowers g source` in `logic/src/Gates.antt` is the theorem: there are rows `places` through which every settled
  moment, every clock edge and every reset of the gates is one of the source, and the gates hold a port of the same name and
  width for each port of the source, carrying the same value, and an output of the same name showing the same value. A circuit
  that does nothing cannot satisfy it. `examples/as_gates` writes the counter that way: 164 lines of ands, ors and flops.
  **What `lower` turns away:** a memory, a write, and anything on a second clock. Memories as flops are the one thing left of
  step 2 (2 ^ places rows of flops, a mux tree to read and a decoder to write); the rest of the gates is done.
- Easier writing, the first half of section 2: the operators (`hdl/src/ops.rt`) and the connectives (`hdl/src/connect.rt`). An
  expression now carries its width (`hdl/src/expr.rt`), which is what lets an operator make a literal as wide as the other side.
- Signed numbers (`hdl/src/signed.rt`, `logic/src/Signed.antt`), the third point of section 2.
- Several clocks, section 5's first point: a `clock` item, a clock on each register, memory, drive and write, and
  `Steps c ticks now next`, where `ticks` says which clocks have an edge. `Follows`, in which all of them tick, is what it was.
- A simulator, section 6 (`sim/`): `state.rt` works an expression out in a moment, `cycle.rt` settles the wires and takes the
  clock edge, `check.rt` makes sure at runtime that every register is driven once and that the widths fit a machine word,
  `start.rt` makes the first tables, and `run.rt` holds it all as a `Run`, whose `cycle` is **proved to follow the circuit's
  meaning** (`Follows`), with the invariants carried as ghost fields. `vcd.rt` writes the waves. `examples/run_counter` runs the
  decade counter and prints both. The logic it rests on is `logic/src/Values.antt` (settling) and `logic/src/Edges.antt` (the
  edge). What is not there: memories are not in the dump, nothing reads a dump back, and there is no test bench language.
- The rest of the library, section 7 (`parts/`): registers with enable and clear and a set/clear latch (`hold.rt`), shift
  registers, clock dividers and baud ticks, the skid buffer (`queue.rt`), ready/valid streams (`flow.rt`): `stage` and `feed`,
  which is where the handshake rules are proved once and for all, `forked`, `joined`, `ahead` (fixed priority) and `between`
  (taking turns, with `waits_one` for fairness), and AXI4-Lite on both sides (`axi.rt`): `subordinate` is a memory on the bus,
  `slots` and `drive` are the manager, and `specs.ObeysBus` with `bus_holds` puts the two sides' promises together as the bus
  rules over a whole run. `examples/bus` wires the two together, writes four words and reads them back in the simulator, and
  writes the whole thing out as SystemVerilog, which `tests/outside.sh` lints and synthesises.
  **What is not said:** nothing is promised about the manager's `ready` and `done` wires beyond their width, which a proof of
  progress through the bus would need; and a response is always OKAY, since nothing can go wrong in what is here.
- Memories that start with known words, section 4's third point: `memory_with`, an `initial` block in the written text, and
  `Made`, what the circuit says of the moment it is made, proved of that text by `made` in `logic/src/Faithful.antt`.

- A RISC-V core, most of section 8 (`riscv/`, `examples/machine`): RV32I without the fences, the counters and the system
  instructions, in one clock per instruction with a clock lost to each load. `logic/src/Risc.antt` is what the instructions
  mean, as a `State` of pc, registers and memory and a `step` of it. `core.rt` builds it: `state` makes the registers and the
  two memories, `fields` and `kinds` take the instruction apart, `works` computes the address, the result and where to go, and
  `wiring` drives it all. `specs.Runs` is the theorem, proved in `riscv/proofs/Cores.antt`: on every clock the core either
  steps the model exactly -- pc, every register and every word of memory -- or keeps everything, it is never stuck for more
  than the one clock a load waits, and a clock after a store it is running again. `machine.rt` puts a bus and the UART around
  it, and `examples/machine` prints "Hello, Rattle!" through the line.
  **What is assumed, and said in `specs.Inside`:** the pc and every address stay inside the memory, and a store never writes
  the word the next fetch reads. Misaligned loads and stores are defined, not trapped: the address is cut down to a word.
  All 41 of the official `riscv-tests` for rv32ui pass, in the simulator and in Icarus on the written SystemVerilog
  (`tests/riscv.sh`), riscv-formal agrees about every instruction on the SystemVerilog itself (`tests/formal.sh`), and
  `tests/fpga.sh` says what it costs on an ECP5. Its theorem holds over a whole run now, not only for one clock:
  `core` ensures `in_step` at the reset and `over_a_run` after it.

- A second, deeper core, the rest of section 8 (`riscv/src/pipeline.rt`): five stages, forwarding from the memory and
  writeback stages, a one-bubble load-use interlock, and branches settled in execute with the two instructions behind them
  thrown away. It runs the official riscv-tests and riscv-formal agrees about every instruction, and **it is proved**:
  `specs.DeepRuns`, through `deep_runs`, says that a clock of it moves the machine on by the instruction the memory stage
  was holding and leaves the core holding the next one; `deep` ensures that, the invariant at reset, and the two
  together over a whole run. See the deeper core's own part of section 8 below for what the theorem is made of.

In progress: nothing. Section 8 is done, both cores proved over whole runs from their reset, and the awkwardness list at
the end of this file is what the second core was for.

## What to build, in order

The owner asked for all of this: a library that people can use for real projects, and a RISC-V core that exercises it. The gates
came first, then modules, memories and easier writing, then clocks, the simulator and the rest of the library, and then the core.
The order may change where the work says so, and here it does: **settle the new core of the language before finishing the gates.**
Items and moments are about to change, and the proof about gates goes through every kind of item, so it would be written twice.
Turning expressions into gates hardly depends on that and can be done at any time.

Modules turned out not to change the items at all (section 3 says why), and memories and clocks are in, so the new core of the
language is settled but for the rest of section 2, which adds no items. **The order from here: section 8.** The gates are done but for memories as flops
(step 2), which only the UART as gates waits on, and the simulator is in. What is left of 2, 3 and 5 changes nothing that the proofs about items go through, so it can be slotted in
wherever: nothing waits on it.

### 1. Gates

1. ~~Expressions.~~ Done: `gates/src/lower.rt`. `value(g, source, places, e)` recurs over `Expr`, and `Covers g places source`
   says that each signal of the source has its bits among the gates and each memory 2 ^ places words of them. The operations
   it builds on are in `gates/src/words.rt`: `input`, `output`, `hold`, `feed`, `math`, `test`, `choose`, `shift`, `slide`,
   `pick`, `invert`.
2. ~~Items.~~ Done, memories and all. Each kind of item has a `lowered_*` lemma in `logic/src/Gates.antt` that says what its row
   holds, and a small function in `gates/src/lower.rt` that builds it. `lower_item` dispatches; `lower_rows` recurs through the
   items, carrying `Covers`, `HaveFlops`, `Ports` and the three run facts for the part done so far, which `settled_more`,
   `steps_more`, `starts_more` and `ports_more` extend by one item. A memory is 2 ^ places words of flops, from `hold_words`,
   and a write is a mux on each of those words, from `feed_words`: the value where `matches(address, place)` and the enable
   both say so, and what the word held otherwise. `lower` takes a memory only on the circuit's own clock.
   A memory that starts with words in it is taken too: `hold_words` passes each place's word to `hold`, which starts the
   flop at that bit, and `Lowers` carries a `made` clause beside `starts` saying the netlist's start holds the words the
   source asked for. `lowered_memory_first` in `logic/src/Gates.antt` is `lowered_memory` with that clause, and
   `made_stays`, `made_more`, `made_nothing` extend it item by item as the other three are extended. One word of each
   place means a list longer than the memory has nowhere to go, so `fits_memory` checks that and `lower` refuses a longer
   one; `PlainItem` says that in place of the old `first ≡ none`. `examples/rom_as_gates` writes the ROM both ways and
   `tests/outside.sh` drives both with `tests/verilog/rom_tb.sv`, which holds the reset over a clock, since the items'
   memory starts at its `initial` and the gates' flops at the reset.
   Both are recursive functions, not loops: a `while` in a function that holds a `Vec` of `Vec`s asks for a loop
   invariant whose `given` takes a hidden reader that nothing here can pass, and the error is only `can't infer a level that is
   written as a blank`. A recursive function needs a `-size` in `proofs/Invariants.antt` and nothing else.
3. ~~A public `items()` on `Circuit`.~~ Done.
4. ~~The whole theorem.~~ Done: the record `Lowers` in `logic/src/Gates.antt`, which `lower` ensures. "Both circuits always have
   a next clock" was left out: the gates are sound and complete by `Netlist`'s own invariant, and the writer checks
   completeness, so nothing is added by saying it again.
5. ~~Done but for the UART.~~ Done. `examples/as_gates` writes the counter as gates, and
   `tests/outside.sh` lints it, runs the counter's own test bench against it, and has Yosys compare the two with a miter and
   `sat -tempinduct`, which proves them equal on every run there is, not only the first few clocks. Lowering leaves gates that
   nothing reads, so the lint of the gates has `-Wno-UNUSEDSIGNAL`; pruning them would mean taking items out of the netlist,
   which the row-by-row proof is not written for.
   `examples/uart_as_gates` writes a UART of queues of sixteen both ways, items and gates, 109 lines of SystemVerilog
   against 7573. `tests/outside.sh` drives both with the UART's own test bench and compares what they print, word for word,
   and has Yosys compare them over every input for the first sixteen clocks, which is one bit on the line. Temporal
   induction does not come back on a circuit that size: 3346 cells and 256 flops of queue. The bound is what costs: sixteen
   clocks are proved in a second, sixty-four in twelve minutes (1.3 million variables, which has been run once by hand and
   passed), and two hundred is a SAT problem of 4.2 million variables. Sixteen is what the script asks for. Two things to know if you take that further: the items side needs
   `memory_map` before the miter, or the SAT database refuses its `$mem_v2` cell, and what the flops of a memory hold is
   matched by the solver, not by name, so there is nothing to line up by hand.

### 2. Easier writing

Settle this early, since everything after it is written in it.

- ~~Operators on signals and expressions.~~ Done: `hdl/src/ops.rt`. Each of the eight takes an expression, a signal or a number
  on either side, and all 50 impls proved themselves. The demand that the widths agree stayed in `Fits`: `gives` only says which
  expression was built, which is what every other constructor's `ensures` says too. A macro writes the impls, so their `gives`
  names the operation through `hdl/specs/Lib.antt`, since a macro's AnTT text may name only a number, a boolean, or a public item
  of the crate's `specs/`.
- ~~A literal takes the width of the other operand.~~ Done, in those impls.
- Constants of any width. A literal and a register's first value hold a `u64` now. Plan: a `Number` of 64-bit limbs whose model is
  a natural number, and hexadecimal digits in the text, which need no long division.
  **Parked on purpose, and last of the section 2 work.** Nothing built on the library has wanted a constant wider than 64 bits:
  RV32I's widest immediate is 32, the UART's periods and depths are small, and a register's first value is one word. The cost is
  not the limbs, it is that every proof that reads a literal as a number would have to read it through `Number`'s model instead
  of `u64`'s, so the change is wide and shallow and buys nothing until something needs it. Do it when a circuit asks.
- ~~Signed numbers as another reading of the same bits, in two's complement, with theorems in `ℤ`.~~ Done: `hdl/src/signed.rt`
  and `logic/src/Signed.antt`. `native.Int` is mounted in every antt library, so the integers need not be written again, and its
  `omega linear` reads `diff a b` together with naturals, which is what makes the four sign cases go. `less_signed` adds half the
  range to both words, which turns the signed order into the plain one, and `less_signed_means` proves that is the order on the
  integers. `right_signed`'s meaning is now proved as well: `sign_bit` and `right_signed_word` in `logic/src/Signed.antt` split the
  word into quotient and remainder with `div-add-mod`, carry the sign in as `2 ^ bits - 2 ^ (bits - k)`, and `div-mod_unique`
  of `native.Int` turns that into a division on ℤ that rounds towards minus infinity; `right_signed_means` says it of the
  expression that `right_signed` builds. Widening was already there as `widened_signed`.
- ~~Bundles: named groups of signals, as Rattle structs, with a trait that gives the width and packs and unpacks them.~~ Done:
  `hdl/src/bundle.rt`. A bundle is an ordinary struct of expressions and the `Bundle` trait says how wide the word is and which
  word `pack` builds; that the fields come back out is shown where a bundle is used, not once for all bundles. Nothing outside
  `hdl` uses one yet, which is a gap the brief names: the core is meant to carry its decoded instruction as a bundle, and the
  pipelined core is where that should happen.
- Connectives, half done: `hdl/src/connect.rt` has `bit`, `zeros`, `ones`, `widened`, `widened_signed`, `any_bit`, `all_bits`
  and `first_of`, the priority selection, whose loop is carried by `chosen` and `chosen_last` in `logic/src/Expr.antt`. All-ones
  is `invert` of zero, so it needs no number and has no width to fit in, and a reduction is a comparison with zero or with all
  ones. Still to come: concat of many at once, repeat, one-hot selection. Repeat needs a word twice, and an expression is used up
  where it is put, so it takes a signal, as `widened_signed` does. `when` is `mux`.

### 3. Modules

A module is a run of items, and not a thing in the model. One item, `instance name title count`, says that the `count`
items before it are one use of the module `title`, built by a function whose names all begin with `name_`. It holds
nothing and moves nothing, so the model, the moments and every proof stay as they are. See the note below for why the
nesting that was planned here was dropped.

- Instances in the SystemVerilog: one definition and several uses, not a flat copy. The writer groups the items by
  their spans, writes each title once with the prefix stripped from its names and with every signal that it reads
  from outside as an input port, connects those at each use, and refuses two uses of one title whose text differs.
- ~~Prove it by showing that the text with the instances, inlined again, is the flat text that `Faithful.antt`
  already proves right.~~ **Parked on purpose, and not for want of reaching it: as specified, this section does not
  give one definition per title, and the proof plan does not hold as written. What it would take is below.** The body of a definition can be the span's statements just as they are, and then the pasting is
  exact: the items inside a span give nothing to the top body, so the two lists of statements really are equal,
  because `[] ++ x` is `x`. What breaks is the boundary. A name that the span declares and the outside reads has to
  be an output port, and SystemVerilog will not let the body declare a name that the header already declares, so the
  declaration has to move into the header; putting it back when inlining loses its place among the span's other
  statements, and `[declare A, assign A, declare B, assign B]` is not `[declare A, declare B, assign A, assign B]`.
  Giving the port another name and a plumbing assign makes the equality hold only if `inline` is written to drop
  exactly those statements, which is a theorem about a function written to make it true. The honest way is a
  semantic theorem instead: every run of the modular text is a run of the flat one, through a lemma that `AllSay`
  does not mind the order of its statements. That is days of work, with the writer's own grouping to prove as well.
- The part that decides it. Names are numbered by their place in the whole circuit, so two uses of one title never
  have the same text, and the writer would emit one definition per use. That is not a proof difficulty, it is the
  feature not working: a module per use is flat text with extra ceremony. Sharing a definition needs the numbering
  inside a module to be relative to it, which `name_at` is not, and that change touches every name the writer emits
  and every proof that speaks of one. So what this section asks for costs a semantic theorem to prove and, until the
  numbering changes, is not worth having even once proved. Hierarchical reads (`use.name_7`), which would make the
  inlining a plain prefix strip, are not what Yosys will synthesise either.
- What to keep, for whoever picks this up. The `instance` item stays: it is free, it is green, and it records the
  structure. The builder's `begin`/`end_module` stay with it. And whatever is done for the writer has to be done
  again for the gates, which is the same work a second time, so count it twice when deciding.
- A module's contract carries over to each use because a use is an ordinary call of a Rattle function, as `counter`
  and `sender` are today. Its items show in the circuit's length, and in nothing that a contract says.
- Outside modules, like an FPGA's clock generator: a run of `input` items for what it gives, whose values nothing
  constrains, and an `instance` item with its title. What it does is then a stated assumption, as for any input.
- The gates have to follow: turn each title into gates once, and keep the instances.
- ~~`begin(name)` and `end_module(title)` on `Circuit` are all the builder needs: any function at all becomes a
  module between them.~~ Done, with the item: a `Start` cannot be dropped, so a module that is begun is ended.
  Nothing writes an instance out yet, and nothing in the library uses one.

### 4. Memories

- ~~A read that takes a clock.~~ It needs no item of its own: it is a register driven by a plain `read`, whose value is the word
  as it was at the edge. That is the shape Yosys maps to a block RAM. **Counting the cells is still to do**, and needs Yosys.
- ~~State what happens when one address is read and written in the same clock.~~ The read gives the old word: a `read` is
  combinational and a `write` only shows in the next moment. Say it in the README.
- ~~Starting contents, which a core needs for its program.~~ Done: `memory_with`.
- More than one write port was **dropped**: two ports want an order between them in the meaning and a true dual-port cell in the
  text, and a mux on the address and value does the same work for a core. Byte enables are one memory for each byte.

### 5. Clocks

- ~~A meaning for several clocks with no known relation.~~ Done: `Steps c ticks now next`, where `ticks` says which clocks have
  an edge, and what waits on any other keeps what it holds. Nothing is said about when the edges fall, which is what "no known
  relation" means. `circuit.clock`, `register_on`, `memory_on`, `drive_on` and `write_on` build them.
- Crossings with proofs: a handshake, and an asynchronous queue with Gray-coded pointers. Metastability is a stated assumption.
  **Parked on purpose, after the pipelined core.** Not "not yet reached": it was looked at, and what it needs is not here. Both
  parts are easy to build and the contracts are the problem. A handshake between two clocks is only correct over a trace — some
  tick set `Steps c ticks now next`, then another, with the flags sampled in between — and nothing in `logic/` reasons about a
  run of several steps with arbitrary tick sets. `parts/src/sync.rt`'s own contracts (`delayed`, `synchronised`, `edges`) speak
  only of `Follows`, which is every clock ticking, so they say nothing about the case the crossing is for. `feed` in section 7
  already proves the handshake rules for one clock, so the single-clock half is done and the crossing half is the whole of what
  is left. Doing it honestly means a theory of runs first, which is larger than both parts put together.
- ~~A circuit that reads a signal of another clock without a crossing has to be refused before anything is written out.~~ Done,
  to the plan below and with no new item. `logic/src/Crossing.antt` marks every signal with the clock it belongs to: 0 for one
  that reads no register and no memory, 1 for the circuit's own clock, 2 for more than one, and 3 + i for the clock that comes
  in at place i. `hdl/src/crossing.rt` works the marks out and checks them, `verilog::write` refuses a circuit with
  `Fault::Crossing(place)`, `examples/crossing` shows both sides of it, and `Writable` now asks for `Crossings c` as well, so the theorem says the circuit that was written
  has no crossing in it. A `drive` or a `write` on one clock may read a signal of mark 0, or of that clock, or a bare register
  or memory of any clock, which is the sample into the first flop of a synchroniser; anything else is refused. That a second
  flop follows the sample is the writer's part, like metastability.

### 6. Simulator

~~Done~~, see above. Both points were met: a `Run` in `sim/` with a value change dump, and `cycle` proved to follow the
circuit's meaning. Left for later, if it is ever wanted: memories in the dump, reading a dump back, and a way of writing
test benches in Rattle instead of SystemVerilog.

### 7. The rest of the library

Done; see "Where it stands". Memories as a part of their own were not needed: `circuit.memory` with `queue.rt` and `axi.rt`
covers what the core wants.

### 8. A RISC-V core

Done: the core, its proof, a program printing through the UART, the official `riscv-tests`, `riscv-formal` on the
SystemVerilog and the numbers from an FPGA flow. It is two stages, fetch overlapped with execute: one clock an
instruction, and one more for a load or a store. That is narrower than "pipelined" usually means — no separate decode,
memory and writeback stages, and so no hazards, no forwarding and no flush, because the register read, the arithmetic
and the writeback all land in one clock.

**The owner's decision, 1 January 2027: build a deeper pipelined core beside this one**, in their words "if only to test
the limits of the library". The point is not a faster core. The point is to find out what the library cannot yet say
comfortably, so the list of what fought you is a deliverable equal to the core itself — see the last section of this
file, which is kept as the work goes, not written up at the end.

- **The two-stage core stays.** Do not restructure `core.rt`, do not widen `Runs`, do not touch `Cores.antt`. It is the
  one fully verified result here, and it is not to be risked to make room for something harder. The new core is its own
  module with its own proofs, and every script goes on building and checking the old one. Two cores is a feature: it
  gives a like-for-like comparison of cells and clock speed, which is itself evidence about the library.
- Five stages, and the classic hazards and no more: forwarding from execute and from memory back into execute, a
  load-use interlock of one bubble, and branch resolution with the wrongly-fetched instructions flushed. No speculation
  beyond not-taken, no predictor, nothing out of order.
- The theorem is the part to think about before writing a line of it. `Runs` says "this clock is one instruction, or
  none", which works only because nothing is in flight, and that shape cannot survive. The plan: an abstraction from the
  pipeline's state to an architectural state taken at the retirement point; an invariant that the entries in flight are
  exactly the next instructions the model would run from the committed state; and a retirement theorem saying that when
  an instruction retires the architectural state steps the model by that one instruction. Progress becomes "every
  instruction fetched retires within a bounded number of clocks", bounded by the interlock depth. Forwarding should then
  fall out as a lemma that what execute reads is what the model's register file holds at that instruction's point, which
  is the statement that makes forwarding correct rather than merely present.
- Use `riscv-formal` and `riscv-tests` early and throughout, not at the end. riscv-formal was built for pipelined cores
  and handles multi-cycle retirement through `rvfi_valid`, so it catches a hazard bug in minutes that would cost a day in
  the proof. A pipelined core that passes both with the proof half written is worth more than a finished proof of
  something never run. If the theorem starts to look like it will eat everything else, say so early.
- Report when it runs a program, when riscv-formal passes on it, and when it is known whether the retirement theorem is
  days or weeks. All three were reported: it runs, riscv-formal agrees, and the theorem was a day once the invariant's
  shape was settled, against the weeks guessed below.

**Where the deeper core stands.** `riscv/src/pipeline.rt` holds it: the state, what each stage works out, and what the
clock's edge does to it, ending in `deep`, which hands back a circuit. `examples/deep` runs one of the official
riscv-tests on it and `tests/deep.sh` runs the suite: all 41 of rv32ui pass, in the simulator and again in Icarus on
the SystemVerilog it writes out. `examples/deep_formal` and `tests/deep_formal.sh` are the same for riscv-formal, and all 43 of its checks pass on
it, the same set the two-stage core passes: every instruction of RV32I, the register file, the pc both ways, that
each instruction finished is its own, that what it does follows from what it was given, and that it goes on. What
riscv-formal asks about one instruction is spread over three stages here, so `tests/deep_formal/wrapper.sv` shifts
what execute said two clocks and what the memory stage said one. That lines them up exactly, because the three
boundaries behind the front move every clock whatever the core is doing — a stall holds the pc and the two front
boundaries only. Nothing in the wrapper repeats the core's stalling or flushing; if it had to, it could not be
trusted.
Against the two-stage core, clock for clock, it is slower where branches are thick (312 against 257 on `beq`, since a
taken branch throws two instructions away) and faster where the memory is (403 against 498 on `st_ld`, since a load or
a store costs no extra clock). That is the shape you would expect, and it is the first like-for-like number the two
cores give. The second is what they cost: `tests/deep_fpga.sh` measures the deeper core the way `tests/fpga.sh`
measures the other, on the same ECP5 with the same tools, and it comes out at 2125 logic cells against 2098, 439
flops against 145, the same 16 block RAMs, and 47 MHz against 29. A third off the clock period for a per cent more
logic and three times the flops is what pipelining is supposed to buy, and this is the first time the library has
been asked to show it. Its long way is from the memory stage's instruction register to the store's write enable,
which is the path the strobe is worked out along; the two-stage core's is the instruction to the register file.

The core is written as a chain of small functions, not one that reads top to bottom: `deep_wiring` works out the
fields, then `wiring_reads` the words, then `wiring_values` what execute settles, then `wiring_controls` where the
core goes, and `wiring_edges` drives every register. Each hands the whole of the state to the next, because no
function may hold more than about six items and a `Next` cannot be dropped. `fields_of` and `both` are there only to
say a width once behind a contract.

What riscv-formal found, and it is worth knowing before writing any more of this core: **a pipelined core's
invariants are about the states it reaches, and a solver begins anywhere.** A stage that writes never names x0,
because `writes_one` says so of the instruction — but in this core `rd` and `writes` are two registers, and from a
start where one holds 0 and the other 1, the core wrote x0 and forwarded it, which is wrong from the first clock. The
two-stage core cannot have that bug: there both come off the one instruction word in the same clock, so the fact is
structural. The fix is to take the bit again at the forward and at the write. Expect more of these: every fact that
was structural in one clock becomes an invariant over registers in five, and riscv-formal will find the ones that are
false at an arbitrary start long before a proof would.

**What the retirement theorem runs into, and it is not the library.** In the classic five-stage arrangement a store
lands in the memory at the memory stage and a register write lands at writeback, so on any one edge the architectural
effects of *two adjacent instructions* land together: the store of the instruction in memory and the register write of
the one behind it. There is no single point in the state where "everything up to instruction n has happened and
nothing after it has" — which is exactly what an abstraction to an architectural state needs, and what makes the
two-stage core's `before now b = machine regs ram pc` a one-liner. Three ways out, none free:
  - Move the store to writeback, so one instruction's whole effect lands on one edge. Then a load behind a store in
    flight must be answered from the store rather than the memory: either store-to-load forwarding (a fourth forward)
    or a second interlock. Cleanest theorem, and a deviation from the hazards the owner asked for.
  - Keep the hardware and carry the pending register write in the abstraction, as a one-entry overlay on the register
    file. The state stays a `State`, but every lemma about reading a register now goes through the overlay.
  - Abstract at the edge rather than at a moment: say what the pair of edges does, which is two instructions at a
    time. Honest, but the statement stops looking like the instruction set's own `step`.
  Whichever is chosen, it is weeks and not days: the two-stage core's theorem is 499 lines of `Cores.antt` over a state
  with nothing in flight, and here the invariant has to pin four stage registers to consecutive instructions of the
  model and survive a stall, a flush and a bubble in every combination. Start from the invariant's statement, not from
  the proof, and write it in `riscv/specs/Lib.antt` beside `Runs` so that the two cores' theorems can be read side by
  side.
  That last sentence was the useful half and the estimate was wrong: with the invariant stated first, and split into
  what the core has right of the words and what it has right of the place, the whole theorem took a day. The advice
  stands, the arithmetic does not, and the reason it was wrong is worth more than the number was -- nearly all of the
  work is in the invariant's shape, and once the shape is right the clauses fall out of the same few lemmas.

**Where the retirement theorem stands: it is proved, for one clock, from reset.** The second way out was taken -- the
hardware is untouched and the pending register write is carried in the abstraction. `riscv/specs/Lib.antt` holds the
whole of it, beside `Runs`:

- `seen now d` is the machine as everything that has retired left it -- the register file and the memory as they stand,
  at the place the front is fetching from. `after_m now d` is that machine stepped by the instruction the memory stage
  is holding, and `after_x now d` is *that* stepped by the instruction execute is holding. The overlay is these two
  `step_on`s and nothing else: a read of a register goes through `value_of (after_m now d)`, which is the register file
  as the instruction in execute should see it.
- `DeepStep` says what one clock does to the state alone, field by field, with no wire named; `wiring_edges` and `deep`
  ensure it. `WiresShow` does the same for the combinational wires of a clock. Both are records, so a clock can be read
  in one piece.
- `DeepValues` is what the core has right of the words it is working with, and `DeepFront` what it has right of where
  it is in the program; `DeepHolds` is the two together. The split is what made the front provable: the forwarding
  lemma needs only the first, so the first can be carried across the edge whole and then used to reason about the
  second. `DeepFits` is what the memory's size asks of it, and is assumed of each moment, as `Inside` is for the other
  core.
- `deep_runs` is the theorem for one clock: with the invariant and `DeepStep`, the machine moves on by the instruction
  the memory stage was holding, and the core is left holding the next one. `deep` ensures it as `runs`.
- `deep_holds_start` shows the invariant holds the moment the core is let go, from `DeepStarts`, what the registers
  reset to; `deep` ensures it as `holds`. So nothing is assumed of the core's own state any more: the invariant is
  there on the first clock and every clock leaves it for the next.
- `deep_reads` is the forwarding lemma -- what execute works from is what the machine would read -- and it came out of
  the invariant rather than being assumed, which is what the handoff hoped for.
- Progress: `waits_once` says a stall never lasts two clocks running, since the edge puts a bubble behind the load that
  caused it and a bubble asks for nothing; `waits_moves` says a flush cannot follow a stall and the front holds the
  same instruction across it; and `deep_soon` says that once the front lets an instruction go, the memory stage is
  holding it two clocks later, whatever else is on. Three clocks from fetched to worked out, and no more.

The front was the hard half, and three clocks in one. A stall holds the fetched place and the decoded one where they
are, and leans on a load being no jump, so `waits_stays` shows a stall and a flush never fall together. A flush throws
the front away and the place read next is the one execute worked out. Otherwise the front moves on by four. A bubble in
execute is the quiet case, where `after_x` is `after_m` and nothing is claimed of what the stage carries.

- That it is the program in the memory being run, and not merely the instructions the core once fetched:
  `DeepValues` ties each instruction in flight to the word the memory held where it was fetched from, and
  `deep_by_the_program` turns `after_m` into `step` of the machine itself. `deep` ensures it as `program`. This is
  what made `DeepFits.apart` too narrow: it excluded the one word the pc is about to read, which in the two-stage
  core is everything in flight, since the fetch and the store fall on the same clock. Three instructions are in
  flight here, so `apart_fetched` and `apart_issued` exclude the other two places. The depth of the pipeline is now
  written into the assumption, which is honest -- a program that writes itself must wait for the writes to be seen,
  and that is what RV32I leaves to FENCE.I.
- Progress with a number, not "eventually": `deep_busy` says that within three clocks of any moment the memory stage
  holds a real instruction, with no hypothesis at all, so a core whose front went empty and stayed empty cannot
  satisfy it -- and that was the last place a do-nothing core could have hidden, since every other theorem here is
  happy with a bubble. `deep_ahead` and `deep_after_flush` say the same thing of the front rather than of the memory
  stage: it carries an instruction on every clock but the one after a flush, and is never empty twice running.
  `deep_retires` puts the two together as one count -- an instruction the front holds reaches the memory stage within
  four clocks of the fetch, two where the edge lets the front go and three where a load ahead of it stalls -- so the
  bound is a theorem and not a sentence a reader has to assemble. Note what is not said: `deep_soon` still takes the
  front's validity as a hypothesis, which is the honest statement of what that lemma needs, and `deep_ahead`
  discharges it. Nothing was weakened to make the count come out. `deep` ensures it as `moves`. Three is small because a stall and a flush both ask for an instruction in
  execute, and an instruction in execute is already about to retire; the only way to be idle is to have nothing in
  flight, and `deep_quiet` says a bubble in execute lets the front through untouched.
- Over a whole run: `deep_always` carries the invariant along a `Circuits.Time` run from the start, and `deep_run`
  hands back the retirement theorem at every clock of it. `deep` ensures that as `over_a_run`. `Run` and `always` were
  already there -- they are what the UART's proofs over runs are built on, and this file said they were not, which is
  now an entry in the awkwardness list -- so the induction cost four lines once the one-clock theorem was in. The two-stage core has had the same
  treatment, since `Runs` and `InStep` have the same shape: `core_in_step_start` takes the invariant from the reset --
  the register file is made zeroed and nothing is fetched or waiting, so the clauses about an instruction in the air
  have nothing to say -- `core_always` carries it, and `core` ensures `in_step` and `over_a_run`. Twenty lines and no
  new lemma about the core itself, which is the measure of how much of this was the shape and not the hardware.

One wart in saying it: the library's `Run` speaks of `moments (suc t)` and a contract is written with `t + 1`, which are
not the same term to AnTT. `one_more` in `riscv/specs/Lib.antt` is the one-line path between them, and every clause over
a run needs it somewhere.

What is left around the old core:

- Instances of modules, once section 3 is in, and a second clock, once the crossing parts are. Neither makes sense yet: every
  memory and register is on the one clock, and the UART's own divider is what slows the line.
- **What riscv-formal says, and what it is told.** `tests/formal.sh` lays `examples/formal`'s core, `tests/formal/wrapper.sv`
  and `tests/formal/checks.cfg` in a clone of riscv-formal and runs its checks: every instruction of RV32I, the register file,
  the pc forwards and backwards, that each instruction it finishes is its own, that what it does follows from what it was
  given, and that it goes on. All 43 pass. Two things it is told, both written in the wrapper: the core keeps its memory
  inside it, so the line that fills the memory with zeros is taken out of the text, which leaves the contents free and any
  program may be there; and the core has no exceptions at all, so the checks are scoped to the instructions RV32I asks no trap
  of, with a branch or a jump to an address that is not a multiple of four, and a load or a store that is not aligned to what
  it carries, assumed away. Set JOBS to how many to solve at once; four z3s want about ten gigabytes between them.
- **Watch out, about Yosys 0.52.** Two things it does that Verilator and Icarus do not, both found by riscv-formal failing on
  a core that was right:
  - It reads the width of `n'(…)` inside `a ? b : c` as the whole machine word, so a part of a `{…}` came out 32 bits wide and
    pushed the rest of the concatenation away. Every store of a byte or a half word was wrong in Yosys and right everywhere
    else. The writer now puts the width around a choice as well, which Yosys reads right; never take it out.
    What that means for what came before: every Yosys number and every Yosys equivalence result from before `b02897d` was
    for a netlist that was not the circuit, the gate-level comparison in `tests/outside.sh` and the earlier cell counts
    included. Discard them rather than compare against them. Verilator, Icarus and the simulator all had it right, which is
    how it was found at all.
  - **`examples/machine` does not survive Yosys at all, and the fold is a symptom, not the illness.** It comes out of
    `synth` as 42 cells and of `synth_ecp5` as 97, against 3580 after `prep; memory_map`. That much was recorded before as a
    mystery in `opt_expr -full`; that was wrong, and here is what it actually is.
    Take the written text through the plainest round trip there is — `read_verilog -sv; prep; write_verilog` — with no
    optimisation whatever, and run the result under the machine's own test bench: it prints nothing where the text prints
    `Hello, Rattle!`. Probing both clock by clock, the core is identical: pc and `ir` agree for the first 24 clocks, so it
    fetches and decodes exactly as it should. What is lost is the bus write to the UART. In the text `writing_96` goes high
    and `value_107` holds the byte on clock 5; in the round trip both stay at 0 for ever, so the line never leaves idle.
    After that the design has nothing to do, and since it is closed — no inputs, and only the UART's three wires out —
    `opt -full`'s x-optimisations fold the rest away. That last step is Yosys being reasonable about a netlist that really
    does nothing: plain `opt` leaves 179 cells where `opt -full` leaves 17.
    What is ruled out, so nobody pays for it twice: the program is not lost. All 512 words are in the memory's `INIT`
    parameter after `prep` (925 ones, word 0 right) and are written back out as an `initial` block. `setundef -zero -init`
    does not stop the fold, nor does mapping the memory to flops first. The concat of width casts that `value_107` is built
    from round-trips correctly on its own, in a file of ten lines. And the UART alone round-trips perfectly: the same test
    bench, 400 words, 377 received, identical to the text. So the break is between the core and the UART, in the bus, and it
    is a reading bug of the same family as the one above rather than anything the optimiser does.
    Until it is found, treat every Yosys result about a closed design as suspect. The counter and the UART as gates are not
    affected — both have inputs, both are checked against their own test benches after the round trip — and `tests/fpga.sh`
    measures `examples/tests`, whose pc and `go` are ports, so its numbers stand. riscv-formal drives the bare core and
    never sees the bus, which is why it passes; that is a reason to look at the bus, not a guarantee about it.
- No formal RV32I model was found in AnTT or Rattle, so `logic/src/Risc.antt` is written here, in the style of `x86-model`.

If parts are done side by side, keep sections 2 to 5 in one pair of hands until their interfaces are settled.

Worth telling the owner about: when modules, memories and the new way of writing are in, when the core runs a program, and when
it is proved.

## A design for the new core of the language

Thought through but not written. None of it is tried, so check the doubtful points first, marked with a question mark.

**Nested modules, tried and dropped.** The plan was an item `instance name module` holding the module's own circuit, with
a moment that reaches into it by path (`deep_value`, `deep_word`, `inside i now`), so that a module's `Settled` and
`Follows` hold one step down and its theorems apply to each use unchanged. The paths were written and checked, and they
work. What stopped it is the price: `Holds`, `Moves`, `Starts`, `Allows` and `Complete` all become mutual with a partner
over the nesting, `Settled` and `Follows` hold only up to a lemma, and every recursion over a circuit in `Runs.antt`,
`Bounds.antt`, `Declared.antt`, `Faithful.antt` and `Gates.antt` has to be rewritten to go into the nesting as well,
since `listed inner` is no smaller than the list it came from. That is most of the 6700 lines of proof here.

Against that, the flat design above gives the same SystemVerilog and the same carrying over of contracts, at the cost of
one item that says nothing. The items of a module do show in the circuit's length, which the nesting would have hidden,
and nothing else was found that the nesting buys. Should that turn out to matter, the note below says how the nesting
is written in AnTT.

- **Answered, and it works, but it is not being used.** AnTT does not take a datatype nested through a list: `Item` with a `List Item` in it is refused,
  "nested recursion is not supported". What it does take is better than the alternative below: declare `Item` and a copy of the
  list of items, say `Inner` with `none_more` and `one_more`, together in one `mutual` block, and add `listed : Inner → List Item`
  so that `Circuit = List Item` stays at the top and every list lemma keeps working. Tried in a scratch project, 14 declarations
  admitted under `--no-cache`:
  - A function into the nesting needs an `abbrev mutual` pair, one member for `Item` and one for `Inner`.
  - A predicate into the nesting needs a mutual partner with its own clause for each constructor. Handing the predicate to a
    generic fold is refused as not structural, and a member with no constructor to match has to be declared after the block.
  - The place-wise form, `(i : ℕ) (item : Item) → get_elem? items i ≡ some item → p item i`, and the fold form over `Inner` are
    interconvertible, and both ways were proved once and for all in `p`. So `Settled` and `Follows` can keep the form they have.
  - A proof can recur into the nesting as well, by mutual recursion.
- The alternative, a list of modules in which each uses only earlier ones, is not needed.
- Inputs are connected by items of their own, `connect instance input expression`, each input exactly once, checked like `drive`.
  An output is read through an item `tap instance output`, which is a signal like any other, so expressions don't change. An output
  item gets a value, that of its expression.

**Loops through modules** need no rule now. The circuit is flat, so `Sound` already forbids a loop that no register
breaks, and two modules with handshakes are joined the way two parts of one circuit are: whichever wire is needed first
is made first. This was the hardest part of the nesting, and the flat design is free of it.

**Outside modules** can be circuits too, made only of inputs and of outputs whose value is unknown, with a title and parameters. So
instances need only one meaning. A theorem that needs more of such a module takes it as a hypothesis.

**Clocks.** Each register and memory names its clock, by default the first. Each step has a set of clocks that tick:
`Steps c ticks now next`, in which a register of a clock that doesn't tick keeps its value. `Follows c` is then `Steps c` with all
clocks ticking, and that computes to what it is now, so existing proofs stay. Show that a circuit of one clock, looked at only
when that clock ticks, makes a `Run`. Each signal has a clock, worked out from what it reads, and the writer refuses a register that reads
another clock's signal. Instances map the module's clocks to the outer ones. An outside module's output may be a clock.

**Crossings.** A register of a kind of its own samples a signal of another clock: when its clock ticks, each of its bits becomes that
bit of the source either now or in the next moment. So a change that comes at the same time may or may not be seen, for each bit by
itself, which is why Gray code is needed. The assumptions behind it, to be stated where users see them: edges that are closer than a
flop's setup and hold times count as one step, and the flop has settled by its clock's next edge. The source has to be a register.

**Memories.** A memory has one clock for writing. A read in the same clock is for that clock only. A clocked read is an item like a
register, `fetch memory clock enable address`, and gives the old word if its own clock writes there at the same time. If another clock
does, the result is unknown. Writes have an order, and the later one wins.

**SystemVerilog.** An instance connects its ports by name. The nets it connects them to are the circuit's own, since the
items are there, so no new names are needed and the check that names differ is unchanged.

## Design rules that hold now

- A circuit only grows. Every contract says `Extends old new`, and facts about the old circuit carry over by the lemmas in
  `logic/src/Growth.antt` (`still_…`).
- `Extends`, `Follows`, `Settled`, `Starts`, `IsRegister`, `IsBit`, `IsGates` and the like are `unfoldable`, so they stay closed
  unless a proof opens them. The default tactic matches on them by name. That is what makes simple parts prove themselves.
- Contracts speak of behaviour: what the next moment is, or what a whole run does. Not of which items were added.
- A register's `Next` can't be dropped or copied, so a register can't be driven twice and is hard to forget.
- What may go wrong while building a circuit is a `requires`. What needs the whole circuit, like names and completeness, is checked when it is
  written out, and the contract of `write` says that it was.
- Theorems must not hold of a circuit that does nothing. Say that something happens in bounded time, and not only that
  nothing wrong happens. The UART's `sends`, `opens` and `shows` are examples.
- Parts that need much proof get a theory of their own, with no circuit in it, as `uart/logic` has for serial lines. The crate then
  only shows that its circuit follows the theory's rules.
- Theorems over whole runs go through `Circuits.Time` (`Run`, `always`, `before`) and `Circuits.Fifo` (`first_in_first_out`).
- Words made of gates are lists of places, the lowest bit first. Loops that build them keep a `Part`: the bits so far, then what
  is left, is the whole. See `part_first`, `part_more` and `part_last`.
- Keep the names plain and the comments short. Credit what is built on, and mind its licence. Keep private details out.

## Tools

| | Version used | From |
|---|---|---|
| Bazel | 9.3.1 | its GitHub releases; `.bazelversion` names it |
| Rattle, AnTT | 3237c1496bb7566637d2bacf51c67d8c984d4e56 | `tools/setup.sh` |
| Yosys, Verilator, Icarus Verilog | 0.52, 5.032, 12.0 | Debian 13: `apt install yosys verilator iverilog` |
| Python 3, for the scripts | 3.13 | any recent one |

**The outside tools are installed on this machine.** Yosys 0.52, Verilator 5.032 and Icarus Verilog 12.0, all from Debian 13's
packages, so `tests/outside.sh` and the Yosys equivalence check need nothing installed first. Two of them are newer than the
versions this was written against, which matters twice: `tests/outside.sh` lints with `-Wall` under `set -euo pipefail`, so a
warning that 5.032 adds over 5.020 fails the whole script, and its closing `grep` for `SB_LUT4` and `SB_RAM40` may not match the
names Yosys 0.52 gives cells, which the cell counting for block RAM reads too. Alongside them: `riscv64-unknown-elf-gcc` 14.2.0
with rv32 multilibs, `nextpnr-ice40`, `nextpnr-ecp5`, `fpga-icestorm`, `z3`, `boolector`, and SymbiYosys at `/usr/local/bin/sby`.
Checkouts of `riscv-tests` (with its submodules), `riscv-formal` and `sby` are in `../ext/`, beside the one of Rattle.

**Rattle's compiler.** `tools/setup.sh` downloads a build of exactly that commit from `rattle.bitcru.sh` and checks its hash. From source:
`../ext/rattle/rattle/bootstrap.sh`, four to six hours on 12 cores with 32 GB. Put the result at `../ext/rattle/rattle/build/rattle`.

**AnTT by itself**, for the quickest checks of `logic/` and `uart/logic/`: `tools/setup.sh --antt`. It needs rustup, takes the Rust version that AnTT's
`rust-toolchain.toml` names, and links AnTT's folder as `antt/`, where both `antt-project.json` files look for the libraries.

**Running the proofs:**

```
bazel build //...                          # the verdict: every proof, every crate
tools/trial gates                          # one crate's own proofs in seconds, as errors and goals left
tools/facts gates words-pick               # what is known at each goal of one function, after a trial
tools/glance logic/src/Gates.antt          # one file of the logic, in a second or two
antt/target/release/antt check --no-cache logic/src     # the logic with nothing taken from a cache
tests/outside.sh                           # the SystemVerilog, with outside tools
```

`tools/trial` runs the target `//crate:crate.dev`. It is not a verdict, since only the build checks the rest.

**Long proofs about long circuits.** When a function adds many items, the default tactic drowns. `tools/proofs/steps.py TRIAL_OUTPUT
FUNCTION MODE` reads the output of a trial and prints the `let` chains that say what each step gives; `fill.py` puts them into a template.
`Sends.template` and `Hears.template` made most of `uart/proofs/Sends.antt` and `Hears.antt`, and `netlists.py` made `gates/proofs/Netlists.antt`.

## Bazel

- `MODULE.bazel` expects Rattle at `../ext/rattle/rattle`. `git_override` doesn't work for it, since Rattle's rules read AnTT's sources
  from the folder beside them, and the compiler isn't in the repository.
- The `rules_rust` settings there and the flags in `.bazelrc` are Rattle's own. Bazel takes them only from the root module, so they
  have to be repeated. Without them AnTT's checker isn't built right.
- If Bazel's registry can't be reached, clone `bazelbuild/bazel-central-registry` and write a `user.bazelrc`, which git ignores, with
  `common --registry=file:///path/to/it` and `common --lockfile_mode=off`. A `build --disk_cache=` line there is worth having too.
- The first build takes some minutes, for AnTT and the libraries, and proves Rattle's own core library too. That one step needs much of the
  16 GB, so build nothing else beside it: here the system killed it once when Cargo ran at the same time. After that, a build
  checks only what changed.
- **Making the checker actually run again, without dropping the cache.** A build whose inputs have not changed is served
  from Bazel's action cache, so `bazel build //...` on an unchanged tree reports success without the proofs being
  checked at all -- `//logic` repeated is one action, and nothing of AnTT runs. That is sound (the contents were
  checked when they last changed) but it is not the same claim, and for a verdict worth quoting you want the checker to
  execute. `--action_env` does not reach these actions' keys, and `--modify_execution_info=...=+no-cache`, held
  constant, is served from the cache like anything else: `no-cache` is not honoured for the local action cache here.
  What does work is changing the execution info, since that is part of the key:

      bazel build --modify_execution_info='Rattle.*|Antt.*=+no-remote' //...        # then, next time,
      bazel build --modify_execution_info='Rattle.*|Antt.*=+no-remote-cache' //...  # and alternate

  Each run re-executes every Rattle and AnTT action and leaves the rest of the cache alone: 179 sandboxed executions
  against 351 hits, three and a half minutes for the whole repository. Alternate the two keys; the same one twice is
  a no-op, and neither means anything in a local-only build. Take the mnemonics from `bazel aquery //... --output=text`
  and not from a guess -- the step that checks a crate's proofs is `RattleTheorem`, and a first attempt here named
  `AnttCheck|RattleLogic`, which re-executed the `.antt` logic, reported 25 sandboxed actions, and served every
  theorem in the repository out of the cache. A verdict forced over the wrong mnemonics looks exactly like one forced
  over the right ones. This is a trick and not a feature, which is the next entry's point.
- A binary can't have the name of a library that it depends on. That is why the example is `serial` and not `uart`.
- There is no `rat.toml` and no CI yet. `by77er/rattle-ci` is a GitHub action that checks Rattle projects, and
  `by77er/rattle-derive-args` shows its use.

## Pitfalls in AnTT and Rattle

- The names of constructors can't be pattern variables: `some`, `none`, `zero`, `suc` and every other. Nor can keywords like
  `data`, `module`, `pub` and `as`.
- `_` and the implicit arguments of `ap` and `omega` are often not found. Give the fact by itself, with its type, in a `let` or a `where`.
  `ap f {x = a} …` fails if the braces aren't where the type has them.
- `x + 1` and `suc x` are equal but don't compute to each other, and `0 + n` doesn't compute to `n` in every place. Use a `let e : … = omega in rw e …`.
- `rw (e) at h` needs the left side to occur. With `known.end-g`, rewrite the hypothesis that speaks of the new value, not of the old.
- The facts at a goal are named after variables and functions. A name that would clash becomes `f-x` or `x-2`. `tools/facts` shows them.
  In loops, `known.loop-i.invariant.3` counts from 0.
- A goal's theorem is called after the goal: `words-pick-pick-low-requires-clause-address` is clause `address` of the
  `requires` of the call to `pick` that gives `low`, in `words.rt`'s `pick`. `tools/trial` lists them.
- A goal that won't go may be false. Check the contract and the invariant before the proof.
- `deref` of a `Vec` into a slice gives a new value. Rewrite it with `known.deref.ensures.value`.
- A recursive function needs a size in `proofs/Invariants.antt`, and a loop an invariant and a measure. See `words-pick-size` and its neighbours.
- `grind` with everything in scope is slow on long circuits. `grind only (…)` with the few facts that matter is quick.
- Shared caches are trusted. Use `--no-cache` for a last word on the logic.
- Verilator 5.020 didn't take `$urandom_range` inside a delay. 5.032, which Debian 13 has, does.
- A `while` loop carries its own values, and a call inside it sees no contract about them: a function whose `requires` speaks of the
  list the loop is filling cannot be called there. Either give the loop an invariant, as `words-pick` does, or build the list with no
  contract at all and walk it afterwards with a small recursion whose contract carries the fact, as `examples/tests` does.
- `Run::new` asks for `Sound`, which comes of the last thing built: every builder call promises it, but a function of one's own, like
  `core` or `machine`, does not pass it on. Put an `output` after it, or write the circuit out first and go on inside the `Ok`.
- A tactic loses a fact a few items back, outputs included. Five or six to a function, each saying in `ensures keeps` what the next
  one needs, is the way through; `base_stays` and `works_stay` in `riscv/specs` are what carry the core's facts.
- An operator renames the call in a proved body: `plus(a, b)` is `known.plus-3` and `a + b` is `known.add-3`, and the `get-N`
  after it shift, since `.get()` is gone too. The counter had no proofs and was rewritten; the queue and the UART were left as
  they were. Write new code with the operators, or be ready to renumber.

## Where the library was awkward

Kept as the pipelined core is built, and written down as each one bites rather than remembered afterwards. This section is
why the owner said yes to a second core: every place where something was reached for and not there, every contract that had
to be said more clumsily than it should be, every proof that went through a case analysis that better primitives would have
avoided. Nothing here is a complaint; each entry is a candidate for the library's next piece.

- **What one crate proves over runs is invisible from the next, and I got this wrong in this file.** I wrote here
  that a statement over a whole run would need something the library does not have, an n-fold `Follows`, and that the
  gap was the library's. It was not: `Circuits.Time` has `Run` and `always`, which is what the UART's proofs over
  runs are built on, and once the one-clock theorem was in, the run took four lines. The entry is worth more than the
  prediction would have been, because the mistake is the finding: nothing in the riscv crate pointed at `Time`, the
  two-stage core's theorem stopped at one clock and so gave no hint that runs were sayable, and a file of notes written
  while working is exactly where such a claim goes unchecked. What is missing is not a facility but a way to find
  one -- a library of proofs wants an index of what can be said, not only of what is defined. The riscv crate now
  imports `Circuits.Time`, so the next person to look will at least find it from here.
  Read the rest of this list and most of it is this same complaint in other clothes, which is worth saying once here
  rather than leaving as separate items: nothing tells you how many items a function may make before its facts go
  (the entry below), which of a contract's clauses were true by construction and have quietly become claims (the x0
  entry), which of two forms of the same clause the tactic can use (the entry on stating a clause against the
  specification), or whether a bare name inside a record body is the field or the import (the shadowing entry). In
  each the system knows the answer and does not say it, and in each the cost was days of writing something twice. If
  one piece of work comes out of this list, it is that.
- **The verdict is cached on content, so "the proofs check" cannot be asked on demand -- only "they checked when they
  last changed".** Every green build either of us quoted this month was an action cache hit, this core's included: the
  proofs were checked when their files were last touched, and after that the answer is looked up. For a day's work
  that is exactly right and is why the build is fast. For the verdict on a month's work it is the wrong question
  answered, and there is no supported way to ask the other one -- `--action_env` misses these actions, `+no-cache`
  held constant is itself cached, and what works is perturbing the execution info so the key changes (above). A year
  from now, after the cache has been evicted, nobody can tell whether these proofs still check without rebuilding
  AnTT, Rattle's core library and everything here. What is missing is a target that means "check this again and tell
  me" -- a test, in Bazel's sense, which `--nocache_test_results` already exists for, rather than a build whose answer
  is a lookup. Until then the honest form of a report is which it was: executed, or served.
- **A verdict is about a working tree, and everybody quotes it with a commit.** Two of us worked from this one
  checkout, one writing and one checking, and a build of `//riscv:riscv` taken while an edit of mine was half applied
  reported that `deep_retires` used `deep_ahead` from above it. True of the file on disk for about four minutes;
  untrue of the commit it was reported against, where `deep_retires` does not exist at all. Nothing was wrong with the
  tree, the build or the reading of the error -- what was wrong is that a sha names a commit and Bazel reads a
  directory, and nothing in the report says which it saw. Quote a verdict with the tree it read, which means `git
  status` beside the sha, and let a shared checkout have one builder as well as one writer. The proximate cause is
  worth its own sentence, because it is a thing the library could fix: declaration order is significant, `mutual` is
  never inferred, and the checker knows the dependency graph it is complaining about -- it could sort the file itself,
  or at least say "move this above that". Behind both is the same gap as the entry above on cached verdicts, from the
  other end: a proof library's verdict is expensive enough that nobody reruns it and cheap enough to claim that
  everyone does, and between those two facts a build that was run and a build that is being cited come apart without
  anyone lying.
- **A core written to be checked says only how wide its wires are; a core written to be proved must say what each one
  means.** The deeper core passed all 43 of riscv-formal's checks while every one of its combinational functions
  promised nothing but a width, and that is not an oversight: a solver supplies the meaning itself, from the
  instruction set, and needs only enough of a contract to connect the wires. A proof has nothing else to read, so every
  wire has to say what it is. The two kinds of checking ask different things of the same hardware, and the gap between
  them is most of what writing this core cost -- twenty-seven clauses that riscv-formal never needed. Anyone choosing
  between a solver and a proof for a piece of hardware should know that before starting, and nothing in this library
  says it. It is no longer true of this core, which now says what every wire means; the entry below on stating a
  clause against the specification is how those twenty-seven were got, and between them the two entries are the cost
  of the change and the way to pay it.
- **A fact that one clock makes structural becomes an invariant over registers in five, and nothing warns you which
  facts those are.** In the two-stage core `rd` and `writes` come off the one instruction word in the same clock, so
  "a stage that writes never names x0" is true by construction and needs no saying. In the deeper core they are two
  registers, and from a state where one holds 0 and the other 1 the core writes x0 and forwards it. riscv-formal found
  it by starting the core where it liked; the proof met the same thing from the other side, where `no_load_use` -- the
  interlock's own promise -- has to be re-established across each edge from the stall's condition, because carrying it
  would assume exactly what the clock is supposed to establish. Both halves are the same lesson: deepening a pipeline
  turns facts that were structural into obligations, and the list of which facts those are is not written anywhere. A
  library that knew which of a contract's clauses were true by construction could say when a change had made them
  claims instead.
- **This library says what a circuit does from its own reset; every tool around it has an opinion about what is true
  before that, and they do not agree.** Four times in this work the cost was a disagreement about the starting state,
  never about the circuit:
  - A memory's `initial` block leaves the words outside the program as `x`, which Verilator and Icarus read as unknown
    and Yosys reads as don't-care and optimises against.
  - `examples/machine` is closed -- no inputs but the clock and the reset -- so once a reading bug loses the bus write,
    Yosys's x-optimisations fold the whole design away, and the fold is reported as a cell count rather than as a bug.
  - riscv-formal starts the core in an arbitrary state, which is how it found a write to x0 that cannot happen from
    reset but can from a state where `rd` and `writes` disagree. That was a real bug in the core and the best thing the
    solver gave us.
  - The library's own two back ends disagree at time zero: a written-out item puts its starting words in with an
    `initial` block, while the same item as gates loads them at the reset. So the same circuit through two of this
    library's own back ends is not equivalent at time zero, and no miter with `-set-init-zero` will ever say it is. That
    is not the ROM example being awkward; it is two back ends with two ideas of the start.
  What is missing is one statement of the starting state that every back end and every outside tool is held to. `Starts`
  and `Made` say it inside the library, and nothing carries them out.
- **A function that makes more than about six items loses its facts, and nothing says where the edge is.** The eleven
  registers of a stage boundary in one function left every goal unproved, including `grows`, which is only a chain of
  `extends_trans`; the same registers in two records of six and five went through at once. A function of seven wires
  failed on the sixth wire's `Fits`; four went through. You find the edge by the goals failing, which means writing the
  function twice. A note in the contract's own language — how many items a clause is expected to reach over — would turn
  this from a guess into a rule.
- **The two-stage core's helpers could not be reused, because they take its state record.** `addressed`, `aligned`,
  `stores`, `merged`, `valued`, `jumped` and `writing` are all private and all take `Base`, so the pipeline, whose state
  is a different shape, had to write each of them again over plain signals. Nothing about the load alignment or the
  store strobe is two-stage. A library of parts wants functions over the signals they read, and the state record only at
  the top; the rule "pass the signals, not the state" would have cost nothing to follow and saved all of it.
- **A crate has one tactic, so a new core cannot extend it without risking the old one.** Adding five `*_stays` lemmas
  to `riscv/proofs/Lib.antt`'s `default_tactic` was enough to make `core-control`, which had been green for days, stop
  going — more lemmas in reach, a different search, a goal that no longer closes. The pipeline therefore keeps its own
  ruleset in `Pipelines.antt` and names it in each proof, which is safe but means the automation cannot be shared. A
  tactic scoped to a module, or to a function, would let two cores live in one crate without one of them being hostage
  to the other's search.
- **Every record in a contract costs a lemma and a clause.** `HasCarried`, `HasAccess`, `HasFetched`, `HasIssued` and
  `HasDeep` each needed a `*_stays` lemma written out field by field, and every function that takes one needs a `keeps`
  clause and a proof that chains `extends_trans` through its own items by hand, and none of it says anything about a
  RISC-V core. When this entry was written it was most of the proof text; it is now 265 of `Pipelines.antt`'s 909
  lines, and 23 of its 54 proofs, because the meaning has since overtaken the plumbing -- but the plumbing did not
  shrink, and it is still the first thing anyone adding a stage would have to write again. A derived `stays` for a
  record of `Has`es, and a `keeps` that defaults to "everything this function was given", would remove nearly all of
  it.
- **A `Next` cannot be dropped, so a function takes the registers it drives one at a time.** `step_issued` was written
  to take the whole `IssuedEnds` and drive three of its five registers, which the compiler refuses: "a value that can't
  be dropped is lost here". So it takes `pc_end`, `ir_end` and `valid_end` as three arguments, and `step_issued_words`
  takes the other two. That pulls straight against the six-item ceiling above — the ceiling wants small functions, and
  this wants long argument lists — and the deeper core's wiring ends up as `wiring_edges`, which takes every end of
  every register at once because it may take neither a record it would split nor more items than it can hold. It is
  thirteen arguments today, five of them records of ends that it passes on whole; it was twenty-five before those
  records existed, and making them was the only way to get it under the ceiling. Something like "drive these three and
  hand the rest back" is what is missing.
- **A contract cannot say a width the caller can use, unless a function says it.** `decode::fields` ends in twenty-two
  equalities in a row, so every caller that wants the `HasFields` record has to build it from `at.0` to `at.21`; and a
  wire made from `and(a.get(), b.get())` has width `width (math both a b)`, which the caller has to rewrite back to 1
  through the `ensures` of `and` and of both `get`s. Both were fixed the same way, by a one-line function whose
  contract says the thing once — `fields_of` and `both` in `pipeline.rt` exist for nothing else. A width that a
  contract could state directly, or a `Has` that follows from `wire`'s own clauses, would make both unnecessary.
- **A clause said of the wires needs a proof; the same clause said of the machine proves itself.** Every `shows` clause
  of the deeper core's combinational functions was first written over the wires it reads — "this wire is that wire
  picked apart thus" — and each wanted a hand proof that was a case analysis over the opcode. Restated against
  `Circuits.Risc` with `FieldsShow` and `KindsShow` as hypotheses — "this wire is what the instruction set says of the
  word" — the default tactic discharged twenty-two of twenty-seven at once. The rule is worth having in the library's
  own words: state a contract against the specification, not against the circuit, and the automation has something to
  work with. What is missing is anything that says so; the first form type-checks just as well and only costs a week.
- **A record field's name hides an import inside the record's own body.** A `WiresShow` with a field `writes` could not
  mention `Risc.writes` in any later field: the field won, silently, and the error was about the wrong arity three
  clauses further down. Renaming the field to `writing` fixed it. A record body is the one place where the names in
  scope are not the file's, and nothing says which of the two a bare name is.
- **`rw` is a sequence, and a later rewrite can put back what an earlier one took away.** Rewriting the address before
  the strobe left a stale wire inside `store_strobe`, because the strobe's own clause mentions the address; rewriting
  `empty` before `holds.place` undid the place. There is no way to say "rewrite these together", so the order is found
  by reading the failure and shuffling. Worse, rewriting a sub-term of a hypothesis unfolds whatever it sits inside:
  rewriting the opcode test inside `deep_waits` unfolded `writes`, because `writes` is a case analysis over the opcode,
  and the result no longer matched the clause it came from. The way out is `ap (λ x. f x) e`, which substitutes only
  where the hole is written — used throughout the retirement proof, and it should be the first thing reached for rather
  than the last.
- **A big term printed is a proof that cannot be read.** Rewriting inside `seen` or `after_m` — the overlay — made AnTT
  print a type of more than 65536 steps and then refuse to compute it, which is neither a proof nor an error anyone can
  act on. The whole of the front's proof is written as `∙`-chains of small `ap`s for this reason: each step is a path
  between two terms that fit on a line. A printer that named the definitions it unfolded, or a `rw` that did not unfold
  at all, would have saved most of the time this proof took.
- **An `if` in the middle of a chain doubles every proof after it.** Putting the core's trace ports behind a `trace`
  flag turned each of the five chain proofs into two cases, `inl` and `inr`, each rewriting the circuit through
  `way.circuit-is`, because the circuit after the `if` is only equal to one of two things. For five ports that is not
  worth it, so the ports are always there and a bench leaves them unconnected. The cost is real though: any
  configuration flag in a builder costs an `elim` in every proof downstream of it, which is why a library of parts
  would want its options at the edges and not in the middle.
