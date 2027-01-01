# Resource-bounded synthesis

A report on the prototype asked for in [`resource-bounded-synthesis.md`](resource-bounded-synthesis.md). Both
milestones are done and green: the combinational one of section 8, two adders over one arithmetic specification, and
the optional one of section 5, two 8×8 multipliers over one transaction-level specification.

Branch `research/resource-bounded-costs`, on top of `research/resource-bounded-synthesis`, which sits on `main` at
`46912e8`. The three commits `main` had gained since the brief's baseline `9d17c7e` touch `riscv/src/pipeline.rt`,
`riscv/proofs/Pipelines.antt`, `riscv/specs/Lib.antt` and add `both_bit` to `logic/src/Plain.antt`; all of them are
additions, and none of them bears on anything here.

The two experiments are deliberately different in kind, and the second is not a retelling of the first:

| | Adders (section 8) | Multipliers (section 5) |
|---|---|---|
| Level | Gates — `gates::netlist::Netlist` | Words — `hdl::circuit::Circuit` |
| Shared specification | `Adds`: the sum, in every settled moment | `Promised`: the product so many clocks after an accepted request, and stable until taken |
| Resource | Gates and levels of gate, `Circuits.Cost` | Operator sites and held bits, `Circuits.Sites` |
| What the budget buys | A point on one depth/gate curve | One of two architectures, one clock against nine |
| Where the proof lives | One settled moment | A whole run of the clock |

## Trying it

```
tools/setup.sh                      # Rattle at 3237c1496 in ../ext/rattle
bazel build //...                   # everything, with every proof: this is the verdict
bazel run //examples/adders         # the adder table, then the chosen adder as SystemVerilog
bazel run //examples/multipliers    # the multiplier table, then the chosen multiplier as SystemVerilog
tests/adders.sh                     # Verilator's lint, Yosys's equivalence check and Yosys's own cell counts
tests/multipliers.sh                # Verilator's lint and Yosys's cell and flop counts for both multipliers
tests/outside.sh                    # the library's existing outside checks, unchanged
```

Both examples print their table to standard error and write SystemVerilog to standard output.
`bazel-bin/examples/adders/adders ripple` and `... guessed`, and `bazel-bin/examples/multipliers/multipliers
parallel` and `... iterative`, each write one circuit on its own, which is what the two test scripts hand to the
tools.

To play with the adders, change the three numbers in a `trial(...)` line of `examples/adders/src/main.rt` — the
width, the gates allowed and the levels allowed — and run it again. A looser depth buys the ripple, a tighter one the
carry-select adder, and too little of either buys nothing.

To play with the multipliers, change the five numbers in a `trial(...)` line of
`examples/multipliers/src/main.rt` — product sites, sum sites, other sites, held bits and clocks allowed. Take the
product site away and the same specification is met by the iterative multiplier instead, at nine clocks and two and a
half times the registers; take the clocks away as well and nothing is built.

## Using it

```rust
use budget::pick::{Plan, make_adder};
use gates::netlist::Netlist;
use gates::words::input;

let mut g = Netlist::new();
let a = input(&mut g, "a", 8);
let b = input(&mut g, "b", 8);
let carry = g.root(false);

// Both words come straight off a port, so they stand at depth 0 and `ready` is 0. At this width 128 gates and 12
// levels is enough for the carry-select adder and not for the ripple, so that is what comes back.
match make_adder(&mut g, &a, &b, carry, 0, 128, 12) {
    None => { /* no candidate fits: `g` holds exactly the items it held before */ }
    Some(adder) => { /* adder.sum, adder.carry_out, and adder.plan and adder.split to say which */ }
}
```

And the multiplier, at word level:

```rust
use budget::choose::{Shape, make_multiplier};
use hdl::circuit::Circuit;

let mut circuit = Circuit::new();
let offer = circuit.input("offer", 1);
let taken = circuit.input("taken", 1);
let a = circuit.input("a", 16);
let b = circuit.input("b", 8);

// A budget with no product site in it: the iterative multiplier comes back, at nine clocks.
match make_multiplier(&mut circuit, 16, 8, 4, 8, 0, 2, 9, 64, 16, offer, taken, a, b) {
    None => { /* no candidate fits: `circuit` holds exactly the items it held before */ }
    Some(bus) => {
        // bus.ready and bus.offer are the handshake in, bus.full and bus.product the one out;
        // bus.wait is the proved availability latency, and bus.products / .sums / .others / .bits
        // are the four counts the proof carries.
    }
}
```

The numbers after the widths are the step count and then the budget: product sites, sum sites, other sites, held bits
and clocks. `wide` is the width of the product and of the multiplicand, `narrow` the width of the multiplier, `count`
the width of the step counter, and `steps` how many steps an iterative multiply takes — at least `narrow`, which is
what makes the product finished.

What the call promises is one clause, `specs.Bought`, which at `None` says the circuit is unchanged and at `Some`
carries the shared specification `Promised`, the exact four counts as `Circuits.Sites.Uses`, each count and the
latency inside its budget, and the widths of the three signals it hands back.

The arguments after the two words are the carry in, `ready`, `gates_allowed` and `levels_allowed`. `ready` is how
deep the operands already stand — 0 for a port, and for anything else whatever the builder that made them said. The
budget's levels are counted above that, so a caller that feeds an adder from another adder says where the first one
left off and gets a bound about the whole path.

What the call asks of its caller is `requires`: both words are words of the netlist, they are the same length, the
carry is a bit of it, the two words stand within `ready` and the carry within `ready + 1`, and the width is small
enough that the prices fit a machine word. What it promises is one clause, `specs.Chosen`, which at `None` says the
netlist is unchanged and at `Some` carries the arithmetic, both depth bounds and the gate count. There is no second
path: the only way to get a circuit out is to get its certificate with it.

## Key files to review

| | |
|---|---|
| [`logic/src/Cost.antt`](../logic/src/Cost.antt) | The cost model: what is charged, what a level is, and how both compose |
| [`logic/src/Adders.antt`](../logic/src/Adders.antt) | Splitting an addition in two, which is all the carry-select adder's correctness needs |
| [`budget/specs/Lib.antt`](../budget/specs/Lib.antt) | `Adds`, the arithmetic both architectures answer to, and `Chosen`, what the selector promises |
| [`budget/src/adder.rt`](../budget/src/adder.rt) | The carry-select adder, built out of the existing ripple one |
| [`budget/src/pick.rt`](../budget/src/pick.rt) | The selector |
| [`gates/src/netlist.rt`](../gates/src/netlist.rt) | Every gate now says what it cost and how deep it left its wire |
| [`examples/adders/src/main.rt`](../examples/adders/src/main.rt) | The example, and the measurement it checks the proofs against |
| [`logic/src/Multiply.antt`](../logic/src/Multiply.antt) | Both multipliers as state machines over numbers, with no circuit in sight: the arithmetic, the two step functions, the latency, stability and interval theorems, and the whole-run theorems |
| [`logic/src/Sites.antt`](../logic/src/Sites.antt) | The word-level resource model: operator sites, held bits, and how both compose |
| [`budget/specs/Lib.antt`](../budget/specs/Lib.antt) | Also `Times` and `Fast`, one clock of each machine; `Promised`, the shared transaction-level specification; and `Bought`, what the multiplier selector promises |
| [`budget/src/times.rt`](../budget/src/times.rt) | The iterative multiplier |
| [`budget/src/direct.rt`](../budget/src/direct.rt) | The parallel multiplier |
| [`budget/src/choose.rt`](../budget/src/choose.rt) | The multiplier selector |
| [`budget/proofs/Times.antt`](../budget/proofs/Times.antt) | The bridge from what a builder drives to a step of the machine, and from a step to a whole run |
| [`examples/multipliers/src/main.rt`](../examples/multipliers/src/main.rt) | The multiplier example, and its own count of the sites |

## Results: the adders

Widths 4, 8 and 16, carry in at depth 0 (both words come straight off a port). "Gates" is ands, ors, xors and nots as
`Circuits.Cost` counts them; "depth" is the deeper of the sum's places and the carry out, in levels above the inputs.

| Width | Budget asked | Chosen | Split | Proved gates | Proved depth | Measured gates | Measured depth |
|---|---|---|---|---|---|---|---|
| 4 | 64 gates, 32 levels | ripple | — | 20 | 9 | 20 | 9 |
| 4 | 64 gates, 8 levels | carry-select | 2 | 41 | 8 | 41 | 8 |
| 4 | 8 gates, 4 levels | *refused* | — | — | — | 13 items, untouched | — |
| 8 | 64 gates, 32 levels | ripple | — | 40 | 17 | 40 | 17 |
| 8 | 128 gates, 16 levels | carry-select | 6 | 61 | 16 | 61 | 16 |
| 8 | 128 gates, 12 levels | carry-select | 4 | 77 | 12 | 77 | 12 |
| 8 | 30 gates, 12 levels | *refused* | — | — | — | 21 items, untouched | — |
| 16 | 128 gates, 64 levels | ripple | — | 80 | 33 | 80 | 33 |
| 16 | 256 gates, 32 levels | carry-select | 14 | 101 | 32 | 101 | 32 |
| 16 | 256 gates, 26 levels | carry-select | 11 | 125 | 26 | 125 | 26 |
| 16 | 256 gates, 20 levels | carry-select | 8 | 149 | 20 | 149 | 20 |
| 16 | 256 gates, 16 levels | *refused* | — | — | — | 37 items, untouched | — |

The carry-select adder is a family, one member for each place the word may be cut, and the selector cuts where the
levels it was given run out: its gate count falls by eight for every bit moved from the top half to the bottom, and
its depth is three levels of select above twice the longer half, so the cheapest member that fits a depth is the one
with the most uneven halves that depth allows. The four rows at width 16 are that curve — 80 gates at 33 levels, then
101 at 32, 125 at 26, 149 at 20 — and the last row is past its end: no cut of a sixteen-bit word reaches 16 levels,
since the best any cut can do is twice eight and four more.

The two other refusals are for want of gates, and they are a different thing from the last: at width 4 with 8 gates
and at width 8 with 30, a wider budget in gates would have bought something. Neither kind says more than that no
candidate of this portfolio passed the certified test.

The proved numbers are not bounds that happen to hold: `Costs` states the exact count of each kind of gate a call
adds, and the widths above put those counts at `5n` for the ripple and `5·low + 13·(n − low) + 5` for the
carry-select adder. The depth figures are bounds — `d + 2n + 1` and `d + 2·max(low, n − low) + 4` — and the measured
column says they are reached, so neither is slack at these widths.

Measured means counted off the circuit by `examples/adders`, which walks the items and works the depth out in its own
pass. That pass is `Circuits.Cost.expr_rank` written again in Rattle and is not proved to agree with it; it is there
so that the table reports something read off the circuit rather than something read back off the proof.

Every adder that was bought was then run against plain addition: every one of the 256 pairs of four-bit words, and
400 seeded pairs at eight and at sixteen bits. All agreed.

### External observations, which are the tools' and not this library's

Verilator 5.020 and Yosys 0.33, at width 8, on the nine-bit module each adder writes out. These numbers are about
Yosys's mapping and its own notion of a path; nothing here proves anything about them, and nothing about them bears on
the proofs above.

| | Yosys cells after `synth` | Yosys longest topological path |
|---|---|---|
| ripple | 37 | 15 |
| carry-select | 51 | 8 |

Yosys also proves the two equal on every pair of inputs, with a miter and `sat -prove-asserts`, which is an
independent check of the shared specification: two circuits this library says add, and that it says cost differently,
are the same function.

Yosys's counts are lower than the model's, by 3 cells for the ripple and 26 for the carry-select adder. The carry in
is a constant 0 here, so the bottom full adder folds away, and Yosys shares work between the two speculative sums,
which the cost model charges twice over. The shape of the tradeoff survives all of it: 1.4 times the cells for a
little under half the path, against the model's 1.9 times the gates for 0.7 of the depth.

## Results: the multipliers

One specification — an 8×8 unsigned multiply with a 16-bit result, offered and taken over a ready/valid handshake —
and five budgets for it. "Products", "sums" and "others" are operator sites as `Circuits.Sites` counts them; "bits" is
what the design holds from one clock to the next; "clocks" is availability latency, from an accepted request to the
product being there.

| Budget asked | Chosen | Proved sites | Proved bits | Proved clocks | Measured sites | Measured bits |
|---|---|---|---|---|---|---|
| 1×, 2+, 9?, 64 bits, 16 clocks | parallel | 1×, 0+, 0? | 17 | 1 | 1×, 0+, 0? | 17 |
| 0×, 2+, 9?, 64 bits, 16 clocks | iterative | 0×, 2+, 9? | 45 | 9 | 0×, 2+, 9? | 45 |
| 0×, 2+, 9?, 45 bits, 9 clocks | iterative | 0×, 2+, 9? | 45 | 9 | 0×, 2+, 9? | 45 |
| 0×, 2+, 9?, 64 bits, 4 clocks | *refused* | — | — | — | 4 items, untouched | — |
| 1×, 2+, 9?, 8 bits, 16 clocks | *refused* | — | — | — | 4 items, untouched | — |

The third row is the iterative multiplier's exact price in every column, so the budget test is tight rather than
generous. The fourth refusal is for want of clocks: the parallel one is not in the budget because it names a product
site, and the iterative one takes nine clocks where four were allowed. The fifth is for want of registers: both
candidates hold more than eight bits. Neither refusal says more than that no candidate of this portfolio passed the
certified test.

**The clock convention.** A moment `t` is what the circuit shows while clock `t` is given; an edge carries it to
moment `t + 1`. A request offered in moment `t` while `ready` is 1 is accepted by that edge. The parallel multiplier
has the product in moment `t + 1`; the iterative one loads by that edge, works step `k` in moment `t + k`, and has
the product in moment `t + 1 + steps`, which at eight steps is `t + 9`. Under a producer that always offers and a
consumer that always takes, acceptances are two clocks apart for the parallel one and `steps + 2` — ten — for the
iterative one.

**The handshake, and `parts/src/flow.rt`.** The brief asks for the existing ready/valid part to be used where
practical. The convention it fixes is used — a word moves on a clock at which both `valid` and `ready` are 1, and
neither side waits on the other to speak first — but its `stage` is not instantiated, because a `stage` is a buffer
between two parts and there is nothing here for it to buffer: the handshake is the multiplier's own registers. A
`stage` in front of the operands or behind the product would add a clock of latency and a word of registers to hide a
handshake the registers already implement. What *would* be worth reusing is `flow.rt`'s own specification, so that a
`Promised` multiplier and a `stage` could be composed and the latencies added; that is not done, and the two
specifications do not yet meet.

**The three latencies, kept apart.** Availability latency is proved, and is the `wait` above. Initiation interval is
proved, as `again` and `direct_again` in `Circuits.Multiply`, conditional on sustained readiness, which is the only
form it can take. Transfer latency — from acceptance to the consumer actually taking the word — is *not* bounded, and
cannot be: it depends on when the consumer raises `taken`, about which nothing is assumed. What is proved instead is
that waiting costs nothing: `waits` and `direct_waits` say the product is still there, unchanged, after however many
clocks the consumer leaves it.

**"One adder."** The iterative multiplier is charged two sum sites, not one. One is the accumulator's addition; the
other is the step counter's decrement. The brief asks for exactly this care: a site is one identified place in the
word-level design where an operator is named, and the counter's arithmetic is charged in the same column as the
datapath's. The two comparisons that read the counter and the two shifts are charged as well, in the `others` column,
along with the five bitwise operations in the control. Nothing in the design is free except wiring: signals,
literals, `invert`, `choose`, `join` and `slice`.

**What the sites say and do not say.** A site count is a count of the design, not of any netlist made from it. An
optimizer may share two sites or split one, and a sixteen-bit product site is not sixteen of anything. What it does
say is the thing the selector asks: does the design name a multiplication, or does it name an addition and spend
clocks instead? The numbers below show how far that is from a count of cells.

Every multiplier that was bought was then run against plain multiplication over two hundred seeded operand pairs,
offering each, waiting exactly the proved number of clocks, checking that `full` agreed, reading the product and
taking it. All agreed.

### External observations, which are the tools' and not this library's

Verilator 5.020 and Yosys 0.33, on the module each multiplier writes out. These are Yosys's cells, Yosys's flops and
Yosys's own notion of a path, after its own mapping; nothing here proves anything about them.

| | Yosys cells after `synth` | Yosys flops | Yosys longest topological path |
|---|---|---|---|
| parallel | 527 | 17 | 24 |
| iterative | 189 | 45 | 14 |

Two things to read off that table.

The flop counts are **exactly** the proved held bits, 17 and 45. That is the one column where the word-level model
and the tool are talking about the same thing, and they agree to the bit.

The cell counts run **the other way** from the site counts. The parallel multiplier names one product site and no
sums; the iterative one names no products and eleven other sites — and Yosys builds the parallel one out of 2.8 times
as many cells. That is not a contradiction: the site model is silent about how much a product site costs in cells, and
a sixteen-bit array multiplier is a large thing. It is the sharpest illustration in this work of the brief's own
warning that a gate is not a cell. A design that is cheaper in sites may be far more expensive in cells, and a budget
in sites is a budget about the design's structure, not about its area.

No miter is run between the two. They are not meant to hold the same values clock for clock — one answers in one clock
and the other in nine, which is the whole reason for having both — so cycle-accurate equivalence is false of them by
construction. What they share is the transaction-level specification, which is proved and which no gate-level
equivalence checker is in a position to state. This is a real limit of the outside tools here, not of the circuits:
for the adders, Yosys could check the shared specification independently; for the multipliers it cannot, and the only
independent evidence is the two hundred runs in the simulator.

## The questions the brief asks

### 1. What does the prototype prove, and over which inputs and environments?

Three kinds of statement, all in `bazel build //...`.

**Arithmetic.** `budget/specs/Lib.antt`'s `Adds c sum out a b carry` says that in every settled moment of the
circuit, `number sum + bit out · 2^n` is `number a + number b + bit carry`. That is over every moment, every input and
every width the builder was given — not over a bit pattern, a sample or a clock count. Both architectures answer to
it, and the selector hands it on.

**Cost.** `Costs old new ands ors xors nots flops` says that the items between the two circuits are exactly that many
of each kind. It is an equality, for every width. `Chosen` turns it into `gate_count more ≤ gates_allowed` and
`flop_count more ≡ 0` for the budget the caller named.

**Depth.** `arrival c i` is how many levels of gate stand under place `i`, counting a constant, a port and a flop as
roots and counting wiring — joining words and taking bits out of them — as free. `Deep c ids d` bounds a whole word.
The adders' depth clauses are relative: given that both operands stand no deeper than `d` and the carry in no deeper
than `d + 1`, the sum stands no deeper than `d + 2n` and the carry out no deeper than `d + 2n + 1`. The selector's
caller says where its inputs stand, and the budget's levels are counted from there.

**The multipliers, which are a different kind of statement.** `Circuits.Multiply` defines two state machines over
plain numbers — five registers for the iterative one, two for the parallel one — with no circuit anywhere in it, and
proves of them: the product is the product (`after_product`, `arrives`, `direct_arrives`), a held product does not
move (`held`, `waits`, `direct_held`, `direct_waits`), the machine never works and holds at once (`holds_idle`), and
acceptances can be `steps + 2` or 2 clocks apart (`again`, `direct_again`). Those are over every input stream, every
width and every step count.

Each builder then proves one thing about its circuit and one only: `Times` and `Fast` say that for *any* two moments
the circuit's transition relation allows, the five (or two) registers move exactly as the machine's step function
says. `runs` and `direct_runs` turn that, with the start values, into "the registers are the machine, at every
clock", and `Promised` reads the machine's theorems off that. So every claim about latency, stability and the product
is a claim about every run of the circuit, over every input stream and every consumer behaviour, and none of it is
about a simulation or a bounded number of clocks.

The environment is this library's circuit semantics and these two cost models. A gate is an item of a netlist. A level
is a step along a path through those items. A site is a place in a word-level design where an operator is named. A
held bit is a bit of a register. None of them is a cell and none is a nanosecond. Nothing here says that any of these
circuits can be built, or how fast it would run if it were.

### 2. What is actually selected or constructed from specification and budget?

`budget::pick::make_adder(g, a, b, carry, ready, gates_allowed, levels_allowed)` takes two words of a netlist, a carry
in, where those already stand, and a budget in gates and in levels. It returns `Option<Adder>`, and its single clause
is `specs.Chosen`:

- at `None`, `g.new ≡ g.old`: nothing was added, item for item, so a refused budget costs the caller nothing;
- at `Some(made)`, four things at once: `made.sum` and `made.carry_out` add, both stand within `ready +
  levels_allowed`, the items that were added hold at most `gates_allowed` gates, and they hold no flops at all.

It chooses by testing the closed-form price of each candidate against the budget, cheapest in gates first: the plain
ripple if `5n ≤ gates_allowed` and `2n + 1 ≤ levels_allowed`; else the carry-select adder cut at
`low = min(n, (levels_allowed − 4) / 2)`, which is the cheapest cut whose depth the budget can pay for, if
`n ≤ 2·low` and `5·low + 13·(n − low) + 5 ≤ gates_allowed` and `2·low + 4 ≤ levels_allowed`; else nothing. Each test
is the branch condition of an `if`, and the proof of that branch's clause is that condition put against the call's own
cost and depth clauses. A candidate cannot be returned without its certificate, because the certificate *is* the
return clause.

`add_guessed` is proved for every cut point, for every width, so moving the cut costs the selector nothing in proof:
the only thing its branch has to establish is that the top half is no longer than the bottom one, which is
`n ≤ 2·low`, the first of the three conditions. That is why the family can be searched at all.

`budget::choose::make_multiplier(circuit, wide, narrow, count, steps, products, sums, others, bits, wait, offer,
taken, a, b)` is the same shape one level up. Its single clause is `specs.Bought`:

- at `None`, `circuit.new ≡ circuit.old`;
- at `Some(m)`, seven things at once: `Promised` at `m.wait`, which is the shared specification over every run;
  `Uses circuit.old circuit.new m.products m.sums m.others m.bits`, the exact four counts; each of those four inside
  its budget; `m.wait` inside the clocks allowed; and the widths of `m.ready`, `m.full` and `m.product`.

It tries the parallel multiplier first, because it is the one that answers in a clock, and falls back to the
iterative one when the budget has no product site in it. The counts are fields of what comes back rather than numbers
hidden inside the proof, which is why the example can print the figures the proof is about and then count the same
four off the circuit.

What is *constructed* rather than selected is small and worth being honest about: both multipliers are written out,
and the selector chooses between two fixed architectures on five numbers. It does not search a family the way
`make_adder` searches cut points. The families are there to be searched — `steps` is a parameter, and a radix-4 or
two-bits-per-step variant would be another member — but this experiment's tradeoff is between architectures, not
within one.

A refusal is a statement about this portfolio and this cost model: no candidate here passed the certified test. It is
not a statement that no adder or multiplier of that shape exists. `pick.rt` and `choose.rt` each say so in their own
first paragraph.

### 3. What can the cost model express easily? What is awkward?

Easily:

- **Counting items by kind.** `Costs` is `Extends` with five numbers on it, and it composes the same way:
  `costs_refl`, `costs_trans`, `costs_added`. A chain of calls adds its numbers, and `costs_same` restates the sum as
  whatever the contract wanted. Every cost proof in this work is four `costs_trans` and five `omega`s.
- **The whole circuit's count.** `costs_whole` turns a contract about what a call added into `gate_count new ≡
  gate_count old + …`, so a caller can speak about the netlist and not only about the difference.
- **A budget.** `costs_within` turns exact counts into `gate_count more ≤ budget`, which is the only place an
  inequality enters.

Awkwardly:

- **Depth had to be made opaque, and then re-opened one item shape at a time.** `arrival` was first an `abbrev`, and
  every contract about it computed through one whole pass of `ranked` over the circuit; a rewrite that should have
  replaced `self.new` found nothing to replace, because the goal had already walked past it. Making `arrival`
  `unfoldable` fixed that, at the price of six lemmas — `arrival_gate`, `arrival_invert`, `arrival_literal`,
  `arrival_part`, `arrival_input`, `arrival_register` — one for each shape the gate subset can add. A seventh shape
  would need a seventh.
- **Depth is relative, so every contract carries the inputs' depth as an argument.** `add`'s depth clause is a
  function of `d`, which means every caller instantiates it, and a caller that splits a word instantiates it twice at
  different bounds and then has to weaken one to match the other. `deeper_within` needs its two arguments at the same
  bound, so half the depth proofs are `omega` wrappers that do nothing but raise a bound by one.
- **Nothing says a bound is reached.** The model proves `≤`, so a contract can always be satisfied by claiming a
  depth larger than the truth. The example measures the depth to show the bounds are tight; the proofs do not.
- **Flops are counted but unused.** `Costs` carries a flop count because a sequential architecture will need one, and
  every adder contract ends in `0`. The multipliers do not use it, because they are not netlists; `Circuits.Sites`
  counts their registers by width instead.

The word-level model, `Circuits.Sites`, was written second and is the better of the two for it. What it does easily:

- **The same three laws.** `uses_refl`, `uses_trans`, `uses_added` and `uses_same` are `Costs`' four, and every one of
  the ten price proofs in `budget/proofs/Spends.antt` is the same three lines: rewrite the expression the call built
  into its shape, count the one item `uses_added`, chain with `uses_trans`, restate with `uses_same`.
- **Counting inside expressions.** Unlike `count`, which looks only at the top of a wire, `expr_sites` walks the
  whole tree, which is what a word-level design needs: a `drive` holds three nested `choose`s and a `math both`, and
  only the last of them is charged.
- **A transparent definition.** `math_is`, `is_other`, `expr_sites`, `item_sites` and `item_held` are eleven lines of
  pattern matching. "What is charged" is readable in full, which is what makes the claim about "one adder" checkable
  rather than a matter of trust.

What was awkward there:

- **There is no weakening lemma, so the budget test is an inequality on fields rather than on the counts.** `Costs`
  has `costs_within`, which turns an exact count into `≤`. `Uses` has no such thing; instead the selector carries the
  exact counts as `u64` fields and the contract compares *those* with the budget. That turned out better — the
  example can print them — but it means the numbers appear twice, once in the proof and once in the struct, and the
  contract is what ties them together.
- **Registers are charged by width and memories by their whole contents, which is a choice, not a theorem.** A
  sixteen-bit register is sixteen held bits here. Nothing proves that is the right unit; it is the one that matched
  Yosys's flop count, which is a reason to like it and not a proof of anything.

### 4. Which proofs were generic and which were architecture- or width-specific?

Generic, and reusable by anything built on the netlist:

- All of `logic/src/Cost.antt`: the counting, its composition laws, the depth pass, the preservation lemmas
  (`still_arrival`, `still_within`, `still_deep`, `still_deep_bits`), and the take/drop lemmas that let a builder cut
  a word and keep its bounds.
- All of `logic/src/Adders.antt`: an addition may be stopped anywhere, and a guessed carry chosen afterwards is the
  carry. Nothing in it mentions a circuit.
- The cost and depth clauses on every method of `Netlist` and on `full_adder`, `add`, `mux` and `choose` in
  `gates/src/words.rt`. They are about one gate, or about a word of any width.

Architecture-specific:

- `both_ways` and `either_bit` in `budget/src/adder.rt`, and `add_guessed` itself, with its `5·low + 13·(n − low) + 5`
  and `d + 2m + 4`.
- `Chosen`, which names two candidates by naming the shape of what either returns.
- The selector's two branch proofs, one for each candidate.

The multipliers split the same way, and more sharply, because the brief asked for that separation explicitly.

Generic, and about no circuit at all:

- All of `logic/src/Multiply.antt` — 500 lines, in which the word "circuit" appears only in the prose. The
  arithmetic (`gathered`,
  `lifted`, `after`, `after_product`, `going_step`), the two step functions, the four transaction theorems for each,
  and the two whole-run theorems. Every one of them is for any width, any step count and any input streams.
- All of `logic/src/Sites.antt`.
- The bridge lemmas at the end of `Multiply.antt` — `busy_is`, `last_is`, `idle_is`, `not_is`, `goes_is`,
  `direct_goes`, `cond_bit`, `dec_choice`, `chose`, `not_says`, `both_says` — which are about what a *builder* writes
  (`ltb`, `eqb`, `bit_and`, `cond`) and what the machine wants, and are reusable by any builder of either machine.

Architecture-specific:

- The five builders of `times.rt` and the four of `direct.rt`, and their contracts.
- `Times`, `Fast`, `work_of`, `rest_of`, `HasWork`, `IsReady` — all of which name the registers.
- `Bought`, which names two candidates.

Width-specific: still nothing. `wide`, `narrow`, `count` and `steps` are all parameters, and the one numeric
relationship the proof needs is `narrow ≤ steps`, which is what makes the product finished. The example picks 16, 8,
4 and 8 only because something has to be run.

Worth noting where the line fell: the circuit-independent half took about three quarters of the proof effort and
iterates in two seconds under `tools/glance`; the circuit-dependent half is thin, and most of it was closed by the
crate's default tactic with no hand proof at all. That is the repository's own pattern — the handoff points at the
UART for it — and it held.

### 5. What failed, what had to be assumed, and what remains external or unproved?

Nothing was assumed. No axiom, no placeholder, no skipped proof, and nothing in the library marked `#[unconfined]`.
`bazel build //...` is green, `tests/outside.sh` passes unchanged, and `tests/adders.sh` and `tests/multipliers.sh`
pass.

**Which checks ran, and which did not.** Ran, on this machine: `bazel build //...` (every proof in the repository,
the new ones included), `tests/outside.sh` (Yosys's miter on the counter and the UART, and the Icarus test benches),
`tests/adders.sh`, `tests/multipliers.sh`, `bazel run //examples/adders` and `bazel run //examples/multipliers`.
Did **not** run, for want of tools that are not installed here and could not be fetched: `tests/formal.sh` and
`tests/deep_formal.sh` (no `sby`, no `z3`), `tests/fpga.sh` and `tests/deep_fpga.sh` (no `nextpnr-ecp5`), and
`tests/riscv.sh` and `tests/deep.sh` (no RISC-V gcc). None of those six touches anything added here — they are all
about `riscv/`, which this branch does not change by a single line (`git diff --name-only 46912e8..HEAD` names no
file under `riscv/`) — but they were not run, and this report does not claim they were. The outside tools that did
run are Yosys 0.33 and Verilator 5.020, the versions Ubuntu 24.04 has, rather than the Yosys 0.52 and Verilator 5.032
of Debian 13 that the handoff records for `main`. The only `#[unconfined]` functions are in the two examples — the measurement passes, the simulator loops,
`trial`, `written` and `main` — and none of them promises anything about a circuit: every clause they have is a
`requires`, which their callers discharge. The one function of the adder example that does promise something about a
circuit, `bought`, is not among them.

What failed on the way, and how:

- **`arrival` as an `abbrev`.** Described above. Cost two rewrites of the netlist proofs.
- **A naive `choose` invariant.** The first cost conjunct for `words::choose` named a wire item that the loop does
  not add — the `not` is built before the loop — so it had to be restated against the circuit the loop starts from.
- **`×` is flat.** `A × B × C` is one triple, not a pair of a pair, so `Chosen`'s seven factors are a seven-tuple and
  a four-component sub-proof has to be spread into it by hand. Worth knowing before writing a wide specification.
- **Machine-word overflow in the example.** Rattle checks that `usize` arithmetic does not run past a machine word,
  and `#[unconfined]` does not waive that. A counter incremented in a loop has no invariant to bound it, so every
  `+ 1` in the measurement pass goes through a remainder that never bites. It is ugly and it is honest.

And on the multiplier side:

- **`after` recursing the wrong way.** The iteration was first defined by recursion on the front of the step count,
  and the machine steps at the back, so the inductive step of `during` simply did not typecheck. Redefining `after`
  back-recursively — `let so_far = after w k … in` — fixed it and cost re-proving three lemmas.
- **`after` as an `abbrev`, for the same reason `arrival` was.** `rw` could not find `suc m` inside `after w (suc m)
  …` because the definition had already unfolded past it. Making `after` `unfoldable` and naming it on `unfolding`
  lines fixed that; `arrives` and `again` were then restated over `suc m` directly so that no index rewriting is
  needed at all.
- **`ltb 0 (suc (suc k))` does not reduce.** It becomes `is_le (compare 1 (suc (suc k)))`, which no amount of
  matching on `k` opens. The fix was to define `is_busy` and `is_last` by matching on `zero`, `suc zero` and
  `suc (suc _)`, and to bridge to what a builder actually writes with `busy_is` and `last_is`. This is the single
  most useful thing learned here: *define the machine on the shape the proof matches, and bridge to the circuit's
  comparison with a lemma*, rather than defining the machine on the circuit's comparison.
- **The six-item rule, exactly as the handoff describes it.** Five `drive`s in one function left `drive-5-requires`
  unproved. Splitting into `steer_control` (two drives) and `steer_data` (three) made both go through with no hand
  proof at all.
- **A trial that says "passes" can be a cache hit.** `bazel build //budget:budget.dev` reported up-to-date for a file
  that had just been added. Appending a deliberately false function confirmed the file really was being checked; it
  failed as it should, and was removed. Worth doing once when a new file first goes green.
- **Clause proofs can call each other.** `Promised` needs `Times` and the start values, both of which are other
  clauses of the same function. Rather than redoing either, the proof of the `promised` clause calls
  `times-multiplier-returns-clause-times known` directly — the clause proofs are ordinary definitions that take the
  same facts. For clauses the default tactic closed, and which therefore have no named proof, the facts had to be
  re-derived from the calls instead. That asymmetry is a small trap: a clause is cheaper to reuse when it was proved
  by hand.

External and unproved:

- Yosys's cell counts, flop counts, path lengths, and its equivalence check on the adders. Labelled as such above.
- That either cost model has anything to do with an implementation technology. Neither claims to.
- That the examples' measurement passes agree with `Circuits.Cost` and `Circuits.Sites`. Each is the same algorithm
  written twice.
- That the two multipliers are equivalent as circuits. They are not, and are not meant to be; only the shared
  specification is proved of both, and no outside tool here checks it.
- Everything the brief lists about transactions that the machine makes immediate rather than proves separately: no
  product is invented, duplicated, lost or reordered. `runs` makes what the registers hold a *function* of the input
  streams, so those are properties of that function, and the function is the machine. They are not stated as
  separate theorems, and a reader who wants them as theorems would have to write them.
- The simulator's agreement with the circuit's meaning is proved (`Values.antt`, `Edges.antt`), so the runtime checks
  are evidence about the *circuit*, not only about the simulator. They are still samples, not theorems.

### 6. Did the architecture choices demonstrate a real tradeoff? How should the next experiment change?

Yes, twice, and in two different ways.

**The multipliers.** One specification, two circuits, one clock against nine, 17 held bits against 45, one product
site against two sums and nine others. The budget picks between them on five numbers, and the example shows it
picking each and refusing both. This is the tradeoff the brief asked for, and it is a real one: neither architecture
dominates the other in the model, and the selector's answer changes when the budget does.

It also produced the most interesting negative result in this work. The iterative multiplier is the one textbooks
call the cheap one, and in this model it is *more* expensive in the column the model measures best: 45 held bits
against 17. Yosys agrees about the flops and disagrees about everything else, building the parallel one out of 2.8
times as many cells. The site model captures the structural question — does the design name a multiplication? — and
says nothing at all about area, and the two pull apart hard enough that a budget in sites and a budget in cells would
choose differently. That is a finding about the cost model, not about the circuits, and it is the thing the next
experiment should attack.

**The adders.** At width 16 the cost model gives four certified circuits for one specification — 80 gates at 33 levels, 101 at 32, 125 at 26, 149 at 20 — and the budget picks among them; Yosys, at
width 8, says 37 cells and a path of 15 for the ripple against 51 cells and a path of 8 for the balanced cut. Both
numbers move the same way. The selector takes the ripple whenever the depth allows it, the cheapest cut that fits
when it does not, and nothing when nothing fits, and says which in the table.

The tradeoff is still a narrow one in kind: one speculative split, at one level. Splitting the top half again, or
splitting into three, would give a second dimension, and the arithmetic for it is already there —
`Circuits.Adders.ripple_split` takes any cut point and says nothing about how many times it is applied.

What the next experiment should change:

1. **Split more than once.** The family here is one cut. `ripple_split` applied to the top half of its own result
   gives a tree, and the depth of a tree of cuts is where the interesting arithmetic is. The proof obligation is the
   same shape as `add_guessed`'s, which suggests a recursive builder whose contract is parametric in the cut list.
2. **Give the cost model a way to say a bound is reached.** Every depth claim here is `≤`, so a lazy contract is
   satisfiable by overstating. A dual `arrival c i ≥ d` for a named path would let a contract say "this is the
   critical path", which is what a user of a budget actually wants to know.
3. **Take the portfolio out of the selector.** `make_adder` has two candidates written into it as two `if`s. A
   selector over a list of candidates needs each candidate's price and certificate as a value, which Rattle cannot
   express today — a contract is not a first-class thing. The honest intermediate step is a selector per family,
   which is what this is.
4. **Make the two cost models meet.** This is now the sharpest open question. `Circuits.Sites` counts a design's
   operators; `Circuits.Cost` counts a netlist's gates; `gates::lower::lower` turns the first kind of circuit into
   the second and is *already proved* to preserve its meaning. What is missing is a theorem relating the two counts —
   "a product site of `n` bits lowers to at most so many gates" — which would turn a budget in sites into a budget in
   gates and close the gap this experiment opened. It is a real proof obligation about `lower`, not a modelling
   choice, and it is the obvious next thing.
5. **Search the multiplier family, not just the portfolio.** `make_multiplier` chooses between two written-out
   architectures; `make_adder` searches a family of cut points. A radix-4 iterative multiplier, or one that does two
   bits a step, is the same machine with a different `after`, and the arithmetic in `Circuits.Multiply` is already
   parametric in the step count. That would give the multiplier side the curve the adder side has.
6. **State the transaction properties as theorems, not as consequences.** No duplication, loss or reordering follows
   from `runs` making the state a function of the inputs, and a reader has to see that to believe it. Writing them
   out — even as three short corollaries — would make the specification answer the brief's list directly instead of
   by argument.

## What was added and changed

New:

- `logic/src/Cost.antt`, `logic/src/Adders.antt`, `logic/src/Multiply.antt`, `logic/src/Sites.antt`.
- `budget/` — the crate: `specs/Lib.antt`, `src/adder.rt`, `src/pick.rt`, `src/times.rt`, `src/direct.rt`,
  `src/choose.rt`, `proofs/`.
- `examples/adders/`, `examples/multipliers/`, `tests/adders.sh`, `tests/multipliers.sh`.

Changed, all by addition:

- `logic/src/Lib.antt`: four module lines.
- `logic/src/Gates.antt`: `part_bits`, an accessor that was missing.
- `gates/src/netlist.rt`: `root`, which makes a constant of its own; `into_circuit`, which hands the circuit over so a
  netlist can be run; and `cost`/`depth` clauses on `not`, `and`, `or`, `xor`, `port`, `part`, `output`, `flop` and
  `drive`.
- `gates/src/words.rt`: `cost` and `depth` clauses on `full_adder`, `add`, `mux` and `choose`, and a `depth` clause on
  `input`.
- `gates/proofs/`: the matching proofs, all written by hand, with two more conjuncts in each of `words-add`'s and
  `words-choose`'s loop invariants and one more in `words-input`'s.

No existing clause was weakened, no existing proof was rewritten except to carry a new conjunct, and
`gates/proofs/Lib.antt`'s `default_tactic` was left alone: the handoff says that changing it destabilises proofs that
have nothing to do with the change, and every new goal in `gates/` is proved by hand for that reason. The `budget`
crate has its own ruleset, copied from the one in `gates/` plus `still_within`.
