# Handoff

For whoever goes on with this from a fresh clone. [README.md](README.md) says what the library is and what is proved. This file
says where the work stands, what comes next and in which order, the design that it should follow, and what to watch out for.
Delete it when the work is done.

## Where it stands

`main` is green: `bazel build //...` checks every proof, and `tests/outside.sh` passes. There is no other branch, since nothing
was left half written.

Done:

- The meaning of circuits, the builder, and the writer of SystemVerilog with its proof (`logic/`, `hdl/`).
- Counters, queues, delays, synchronisers, edges (`parts/`).
- The UART, proved on whole runs of the clock, not only step by step (`uart/`).
- Gates for words (`gates/`): a `Netlist` of nothing but one-bit gates, flops and ports, and on top of it constants, the bitwise
  operations, adding, subtracting, multiplying, shifting by a fixed or variable number of places, comparing, choosing, picking a
  word by its address, ports, and flops that hold a word.

- An expression of a source circuit as gates (`gates/src/lower.rt`): `value(g, source, places, e)`, proved to give a word
  whose value is the expression's at `seen places`. `Covers` in `logic/src/Gates.antt` says that `places` reaches a whole
  circuit.
- Easier writing, the first half of section 2: the operators (`hdl/src/ops.rt`) and the connectives (`hdl/src/connect.rt`). An
  expression now carries its width (`hdl/src/expr.rt`), which is what lets an operator make a literal as wide as the other side.

In progress: **turning a whole circuit into gates.** What is left is going through the items, the whole theorem, and an
example. See step 1 below, which is now only its later parts.

## What to build, in order

The owner asked for all of this: a library that people can use for real projects, and a RISC-V core that exercises it. The gates
came first, then modules, memories and easier writing, then clocks, the simulator and the rest of the library, and then the core.
The order may change where the work says so, and here it does: **settle the new core of the language before finishing the gates.**
Items and moments are about to change, and the proof about gates goes through every kind of item, so it would be written twice.
Turning expressions into gates hardly depends on that and can be done at any time.

### 1. Gates

1. ~~Expressions.~~ Done: `gates/src/lower.rt`. `value(g, source, places, e)` recurs over `Expr`, and `Covers g places source`
   says that each signal of the source has its bits among the gates and each memory 2 ^ places words of them. The operations
   it builds on are in `gates/src/words.rt`: `input`, `output`, `hold`, `feed`, `math`, `test`, `choose`, `shift`, `slide`,
   `pick`, `invert`.
2. Items: go through the source and keep, for the part done so far, that the gates' `Settled`, `Follows` and `Starts` give the
   source's, at `seen places`. Adding a row to `places` changes `seen` only beyond the items done, so it needs a lemma that the
   meaning of an expression that fits a circuit depends only on that circuit's items. A memory becomes 2 ^ places words of flops: a
   write is, for each word, `matches(address, word) & enable` choosing between the value and the old word. Ports keep their names.
3. `Circuit` needs a public `items(&self) -> &[Item]`, since `items` is private to `hdl`.
4. State the whole theorem so that a circuit that does nothing can't satisfy it: the same inputs by name and width, the same
   outputs by name and value, and both circuits always have a next clock (`Runs.antt`, for sound and complete circuits; the writer checks
   completeness).
5. An example that writes the counter and the UART as gates. Lint them, run the same test benches on them, and have Yosys prove the
   gates equal to the SystemVerilog (`equiv_make`, `equiv_induct`, or a miter with `sat -tempinduct`; registers have to be matched
   by name, so give the flops names that say register and bit).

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
- Signed numbers as another reading of the same bits, in two's complement, with theorems in `ℤ`. Less-than, arithmetic right shift and
  widening can be built from what is there, with no new kind of expression.
- Bundles: named groups of signals, as Rattle structs, with a trait that gives the width and packs and unpacks them. Look at what
  Rattle's derives can do.
- Connectives, half done: `hdl/src/connect.rt` has `bit`, `zeros`, `ones`, `widened`, `widened_signed`, `any_bit`, `all_bits`
  and `first_of`, the priority selection, whose loop is carried by `chosen` and `chosen_last` in `logic/src/Expr.antt`. All-ones
  is `invert` of zero, so it needs no number and has no width to fit in, and a reduction is a comparison with zero or with all
  ones. Still to come: concat of many at once, repeat, one-hot selection. Repeat needs a word twice, and an expression is used up
  where it is put, so it takes a signal, as `widened_signed` does. `when` is `mux`.

### 3. Modules

- Instances in the SystemVerilog: one definition and several uses, not a flat copy.
- A module's contract carries over to each use, without its items showing in the proof of the circuit around it.
- Outside modules, like an FPGA's clock generator, by title, parameters and ports. What they do is a stated assumption.
- The gates have to follow: turn each module into gates once, and keep the instances.

### 4. Memories

- Clocked reads and more ports, in forms that Yosys maps to block RAM for iCE40 and ECP5. Check that it does, by counting cells.
- State what happens when one address is read and written in the same clock.
- Starting contents, which a core needs for its program.
- More than one write port, with a stated order if two write the same place. Byte enables, or one memory for each byte.

### 5. Clocks

- A meaning for several clocks with no known relation.
- Crossings with proofs: a handshake, and an asynchronous queue with Gray-coded pointers. Metastability is a stated assumption.
- A circuit that reads a signal of another clock without a crossing has to be refused before anything is written out.

### 6. Simulator

- Written in Rattle, compiled and fast, with VCD output, so that nobody has to write a test in SystemVerilog.
- Prove that its results follow the circuit's meaning, or say plainly that this is only tested.

### 7. The rest of the library

- Registers with enable and clear, shift registers, clock dividers and baud ticks, memories.
- Ready/valid: pipeline stages, skid buffers, fork, join, arbiters with fixed priority and round robin, with fairness proved.
- A bus: AXI4-Lite first, both sides, with its rules as a predicate on runs.

### 8. A RISC-V core

- RV32I, in order, pipelined. It has to use the features for real: modules, clocked memories, bundles, the bus, and the UART as its
  output, so that a program can print through it. Use a second clock where that makes sense.
- Prove it against a meaning of RV32I instruction by instruction, including that it makes progress, and not only that it never does
  something wrong. Look for a formal RISC-V model in AnTT or Rattle before writing one. Rattle's checkout has an x86 model in
  `x86-model`, which shows the style.
- Test it with the official `riscv-tests` if they are available, and with `riscv-formal` on the SystemVerilog as an independent check.
- Synthesise it for a real FPGA family, and report size and speed from the tools as estimates. Running it on a board needs
  hardware, and that is the owner's to do.

If parts are done side by side, keep sections 2 to 5 in one pair of hands until their interfaces are settled.

Worth telling the owner about: when modules, memories and the new way of writing are in, when the core runs a program, and when
it is proved.

## A design for the new core of the language

Thought through but not written. None of it is tried, so check the doubtful points first, marked with a question mark.

**Nested modules.** An item `instance name module` holds the module's own circuit. Its moment is part of the outer one. A moment
can't be a recursive record, since it would have no smallest case, but it can hold values by path: beside `value : ℕ → ℕ` and
`word : ℕ → ℕ → ℕ` a `deep_value : ℕ → List ℕ → ℕ → ℕ` and a `deep_word`, with `inside i now` taking one step down. Then
`inside (inside …)` computes, and everything said of flat circuits stays as it is. An instance says that the module's own
`Settled` and `Follows` hold `inside` it. So a theorem about a module, which holds of all moments, applies to each use as it is. That is
how contracts carry over. In Rattle the item can hold an `Rc` of the module, whose contract sees just the value.

- **Answered, and it works.** AnTT does not take a datatype nested through a list: `Item` with a `List Item` in it is refused,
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

**Loops through modules.** A tap may stand before some inputs are connected, or else two modules with handshakes can't be joined. The
rule: a tap may be read once every input that its output depends on without a register in between is connected. Work out these
dependencies for each output. Don't settle for "all inputs", since a pipeline stage has `valid` going one way and `ready` the other.
Check it when the circuit is written out, as completeness is checked now, not in contracts. Then prove that such a circuit always
has a next moment, as `Runs.antt` does for flat ones: settle the module again each time an input is connected, and show that outputs
that don't depend on that input stay the same.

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

**SystemVerilog.** An instance declares a net for each port, `name_i_port`, and connects them by name. Since these names can clash with
others, they go into the check that names differ. `Nets` in `Verilog.antt` needs the same paths as moments.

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
| Yosys, Verilator, Icarus Verilog | 0.33, 5.020, 12.0 | Ubuntu 24.04: `apt install yosys verilator iverilog` |
| Python 3, for the scripts | 3.13 | any recent one |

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
- Verilator 5.020 doesn't take `$urandom_range` inside a delay.
- An operator renames the call in a proved body: `plus(a, b)` is `known.plus-3` and `a + b` is `known.add-3`, and the `get-N`
  after it shift, since `.get()` is gone too. The counter had no proofs and was rewritten; the queue and the UART were left as
  they were. Write new code with the operators, or be ready to renumber.
