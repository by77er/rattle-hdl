# Resource-bounded synthesis: first milestone

A report on the prototype asked for in [`resource-bounded-synthesis.md`](resource-bounded-synthesis.md). The first
milestone is done and green. The second, the time-multiplexed multiplier, was not attempted; the last section says why
and what it would take.

Branch `research/resource-bounded-costs`, on top of `research/resource-bounded-synthesis`, which sits on `main` at
`46912e8`. The three commits `main` had gained since the brief's baseline `9d17c7e` touch `riscv/src/pipeline.rt`,
`riscv/proofs/Pipelines.antt`, `riscv/specs/Lib.antt` and add `both_bit` to `logic/src/Plain.antt`; all of them are
additions, and none of them bears on anything here.

## Trying it

```
tools/setup.sh                      # Rattle at 3237c1496 in ../ext/rattle
bazel build //...                   # everything, with every proof: this is the verdict
bazel run //examples/adders         # the table below, then the chosen adder as SystemVerilog
tests/adders.sh                     # Verilator's lint, Yosys's equivalence check and Yosys's own cell counts
tests/outside.sh                    # the library's existing outside checks, unchanged
```

`bazel run //examples/adders` prints the table to standard error and writes SystemVerilog to standard output.
`bazel-bin/examples/adders/adders ripple` and `... guessed` each write one adder on its own, as a module called
`adder`, which is what `tests/adders.sh` hands to the tools.

To play with it, change the three numbers in a `trial(...)` line of `examples/adders/src/main.rt` — the width, the
gates allowed and the levels allowed — and run it again. A looser depth buys the ripple, a tighter one the
carry-select adder, and too little of either buys nothing.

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

## Results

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

The environment is this library's circuit semantics and this cost model. A gate is an item of a netlist. A level is a
step along a path through those items. Neither is a cell and neither is a nanosecond. Nothing here says that any of
these circuits can be built, or how fast it would run if it were.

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

A refusal is a statement about this portfolio and this cost model: no candidate here passed the certified test. It is
not a statement that no adder of that width and depth exists. `pick.rt` says so in its own first paragraph.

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
  every contract here ends in `0`.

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

Width-specific: nothing. Every proof here is for any width, and the selector's test is arithmetic on the width. The
example picks 4, 8 and 16 only because something has to be run.

### 5. What failed, what had to be assumed, and what remains external or unproved?

Nothing was assumed. No axiom, no placeholder, no skipped proof, and nothing in the library marked `#[unconfined]`.
`bazel build //...` is green, `tests/outside.sh` passes unchanged, and `tests/adders.sh` passes. The only
`#[unconfined]` functions are in the example — the measurement pass, the simulator loops, `trial` and `main` — and
none of them promises anything: every clause they have is a `requires`, which their callers discharge. The one
function of the example that does promise something about a circuit, `bought`, is not among them.

What failed on the way, and how:

- **`arrival` as an `abbrev`.** Described above. Cost two rewrites of the netlist proofs.
- **A naive `choose` invariant.** The first cost conjunct for `words::choose` named a wire item that the loop does
  not add — the `not` is built before the loop — so it had to be restated against the circuit the loop starts from.
- **`×` is flat.** `A × B × C` is one triple, not a pair of a pair, so `Chosen`'s seven factors are a seven-tuple and
  a four-component sub-proof has to be spread into it by hand. Worth knowing before writing a wide specification.
- **Machine-word overflow in the example.** Rattle checks that `usize` arithmetic does not run past a machine word,
  and `#[unconfined]` does not waive that. A counter incremented in a loop has no invariant to bound it, so every
  `+ 1` in the measurement pass goes through a remainder that never bites. It is ugly and it is honest.

External and unproved:

- Yosys's cell counts, its path length, and its equivalence check. Labelled as such above.
- That this library's cost model has anything to do with an implementation technology. It does not claim to.
- That the example's measurement pass agrees with `Circuits.Cost`. It is the same algorithm written twice.
- The simulator's agreement with the circuit's meaning is proved (`Values.antt`, `Edges.antt`), so the runtime checks
  are evidence about the *circuit*, not only about the simulator. They are still samples, not theorems.

### 6. Did the architecture choices demonstrate a real tradeoff? How should the next experiment change?

Yes, and it survives leaving the library. At width 16 the cost model gives four certified circuits for one
specification — 80 gates at 33 levels, 101 at 32, 125 at 26, 149 at 20 — and the budget picks among them; Yosys, at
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
4. **Then go to the multiplier, not before.** The brief's second milestone needs flops, a ready/valid protocol and
   latency proved over whole runs of the clock. The cost model already counts flops and `Circuits.Time` already has
   the machinery for runs, but the combination — "this word is stable from clock `k` to clock `k + L`, and the
   circuit accepts a new transaction every `II` clocks" — is the thing the handoff says the deeper core's theorem ran
   into. It wants its own milestone and its own brief, and it should not be bolted onto this one.

## What was added and changed

New:

- `logic/src/Cost.antt`, `logic/src/Adders.antt`.
- `budget/` — the crate: `specs/Lib.antt`, `src/adder.rt`, `src/pick.rt`, `proofs/`.
- `examples/adders/`, `tests/adders.sh`.

Changed, all by addition:

- `logic/src/Lib.antt`: two module lines.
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
