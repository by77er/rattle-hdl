# From specifications to resource-bounded circuits in Rattle

Research brief and implementation handoff  
Repository: [by77er/rattle-hdl](https://github.com/by77er/rattle-hdl)  
Inspected baseline: [9d17c7ed41ec4486397b285090d67bf11a376920](https://github.com/by77er/rattle-hdl/commit/9d17c7ed41ec4486397b285090d67bf11a376920)  
Prepared: 2027-01-01

## 0. Mission for the implementing researcher

Explore whether Rattle's existing constructive verification machinery can be used to **select or construct hardware that satisfies a behavioral specification and a statically checked resource budget**, rather than merely to verify a circuit the programmer has already described.

Work in the existing `rattle-hdl` repository. Preserve its verified behavior and design philosophy. Start from the current checkout, read the README and HANDOFF, and check whether newer commits change the assumptions in this document. Make a small, genuinely working research prototype that can be exercised by somebody who is not the author.

The first deliverable is a specification-driven adder constructor: given a word width and a budget on abstract gates and combinational depth, choose a certified implementation or report that the supported portfolio cannot meet the budget. It should produce a circuit that can be simulated and emitted as SystemVerilog through the existing machinery.

The second, conditional deliverable is a time-multiplexed arithmetic unit with a verified transaction protocol and bounded latency. Do not attempt the second until the first is useful and green.

The aim is to learn something about **proof → circuit**, not to replace the existing HDL with an elaborate new syntax or promise a general-purpose synthesis system before there is evidence that the smaller idea works.

## 1. Motivation and hypotheses

A circuit can be understood as a witness of a specification:

```text
Realizes(specification, budget)
  = Σ (circuit : Circuit).
      WellFormed(circuit)
    × Implements(circuit, specification)
    × WithinBudget(circuit, budget)
```

Here Σ is a dependent pair: the returned circuit is accompanied by evidence about that particular circuit. The notation is schematic, not a proposed extension to Rattle's parser.

For sequential devices, behavioral correctness means an observable trace or transition relation, not just equality of functions on bit vectors. A useful specification includes reset, progress, and environmental assumptions, so a circuit cannot satisfy it merely by never producing an answer.

The research hypotheses are:

1. **Existing Rattle contracts and AnTT predicates suffice for a first form of resource-indexed hardware.** No language changes should be necessary for the initial experiment.
2. **Resource bounds compose with the existing append-only circuit model.** We can measure the resources contributed by an extension independently of the existing circuit.
3. **Search can be outside the trusted proof kernel.** A finite search over verified constructors can return a certified witness without requiring its selection heuristic to be trusted for correctness.
4. **Time and resource usage must be separate dimensions.** A logical cycle, a unit of abstract gate depth, and a nanosecond are three different things.
5. **A useful abstraction should reduce proof burden, not multiply it.** The prototype should expose meaningful boundaries where reuse, automation, or indexed types improve the current experience.

A negative result is valuable. If the present Rattle compiler, ghost contracts, or AnTT tactics cannot support a concise generic cost contract, identify the blocking theorem, minimal reproducer, and best workable small alternative.

## 2. Where the repository already stands

The current repository is already substantially closer to constructive hardware than a typical HDL with assertions attached. The following is a source-based reading, not an independent rerun of its build or formal suites.

| Aspect | Existing implementation | Research opportunity |
|---|---|---|
| Circuit representation | `logic/src/Circuit.antt`: `Circuit = List Item`; `Settled`, `Steps`, `Follows`, `Starts`, `Sound` define structural and clock behavior. | Extend the model with computable resource and depth predicates. |
| Expression semantics | `logic/src/Expr.antt`: `width`, `meaning`, `compute`; arithmetic is width-bounded. | Use the same semantic relation for alternative implementations. |
| Builder contracts | `hdl/src/circuit.rt`: model-linked Rattle values, `requires` and `ensures`, ghost `Sound`; `Signal` stores width and index. | Add cost contracts or wrappers while retaining the builder API. |
| Linear obligations | `Next`, `Port`, and `Start` represent unfinished physical construction obligations. | Distinguish *allocation* and *scheduled use* of resources. |
| Compositional extension | `logic/src/Growth.antt`: `Extends old new = Σ more. new ≡ old ++ more`; preservation lemmas. | Derive exact incremental costs and monotone bounds. |
| Time | `logic/src/Time.antt`: `Run` models an initial state and a succession of clock steps. UART contracts already quantify over runs and prove bounded progress. | Package these facts as reusable latency, throughput and transaction predicates. |
| Gate construction | `gates/src/words.rt` builds arithmetic from single-bit operations. `logic/src/Gates.antt` and `gates/src/lower.rt` establish semantic lowering. | Prove counts/depth of competing implementations, then select one. |
| Simulation / emission | Verified correspondence for simulator and a modeled SystemVerilog subset, with stated external-tool assumptions. | Use existing paths to validate and inspect generated witnesses. |
| ISA implementations | Two-stage RV32I has a clock-by-clock refinement theorem under stated assumptions. Five-stage core passes reported external checks but lacks the corresponding full ISA refinement theorem. | Ultimately express microarchitectures as implementations of a common retirement-level contract. |

### The central distinction

Today, roughly:

```text
Rattle builder + behavioral contract
       │
       ├─ checked implementation proof
       ▼
   Circuit value
       ├─ simulator
       ├─ verified gate lowering (supported subset)
       └─ SystemVerilog writer (modeled subset)
```

The proposed additional layer:

```text
Behavioral spec + resource/timing budget
       ▼
Constructive implementation selection
       │
       ├─ circuit-builder witness
       ├─ functional/protocol proof
       └─ budget proof
       ▼
Existing Circuit representation and backends
```

Do not confuse verified lowering of an already constructed circuit with synthesis *from a specification*. Both matter; the new layer is the latter, initially restricted to a useful finite design space.

### An important correction to the earlier brainstorming

There is no need to add a global `Signal<T, t>` type to obtain cycle guarantees. A Rattle signal names a wire whose value changes over a run; a pipeline transaction has an age, not an absolute time inherent in its wire. Fixed-latency combinational or pipelined *interfaces* may profit from temporal indices, but elastic streams, feedback, stalls and multiple clocks need a richer model. Start with predicates on runs, not a blanket replacement of signals.

Likewise, a linear `Next` token establishes that a register's next-state obligation is discharged, not that an ALU can be invoked only once per cycle. Keep those different notions explicit.

## 3. Experiment A: prove the cost of a gate construction

### A.1 Define an abstract technology

Write a small AnTT model adjacent to the current gate theory (a prospective `logic/src/Cost.antt`). Naming and placement can change to follow existing conventions.

Count the following in an explicit gate-level circuit:

- AND, OR, XOR, NOT gates (optionally distinguish literal/port wiring).
- One-bit registers.
- Optional total gate count as the sum of the gate counts.
- Unit-weight combinational depth, with inputs and flop outputs as depth-zero roots.

Choose and document precisely which items cost zero, how constant wires and aliases count, how outputs are evaluated, and whether black-box instances or multi-clock circuits are excluded. For the first experiment, use the explicit one-clock gate subset without black boxes. Depth is per combinational path; traversing a register is not another logic level.

This is a **logical cost model**, not a foundry or FPGA mapping. A gate in this model may use several cells or share a LUT with others after synthesis. A register bit is not a measurement of post-map flops. Unit-weight depth is not a clock frequency.

For illustration:

```text
cost : Circuit → ResourceVector

added(old, new) = cost(suffix)
  given Extends old new with new ≡ old ++ suffix

cost(old ++ suffix) ≡ cost(old) + cost(suffix)
```

Counts have a natural additive composition. Depth does not: it follows dependency paths, includes the arrival depth of incoming signals, and takes maxima across alternatives. Prove the relevant monotonicity and composition rules rather than forcing depth into the same additive measure. A component-local bound may be expressed as an increment above the maximum arrival depth of its input signals.

The append-only list is helpful: dependencies of each valid combinational expression point to earlier signals. Treat registers as roots even when their drivers are appended later.

### A.2 Add precise contracts to one known construction

Start with `gates/src/words.rt::full_adder` and `add`:

- The current full adder builds 2 XORs, 2 ANDs and 1 OR, i.e. five explicit gates.
- The existing ripple adder repeatedly invokes that builder once for each bit.
- Subject to the documented cost model and no additional charged items in the builder, derive an incremental cost of 5n gates for n bits, partitioned into the operator counts.
- Prove a finite upper bound on output and carry depth. Prefer a simple sound bound to a tight one that makes proofs unusable.
- Maintain the existing semantic and width contracts; ensure the incoming carry and all input bits are part of the interface.

A natural starting lemma should say what a single builder call adds. See whether this can be derived from existing append contracts rather than manually duplicating the complete proof of arithmetic.

The actual gate model may count constants differently: compare incremental costs, not a netlist's total count including setup.

### A.3 Produce a competing implementation

Implement a second verified adder exposing the same carry-in/carry-out interface. A grouped carry-lookahead, block-carry, or parallel-prefix design is suitable. Choose the smallest architecture for which the expected cost/depth tradeoff is real and the proof can be maintained. Do not add a fast adder merely to discover it has the same depth as the ripple implementation.

Use a shared arithmetic specification, for word width n:

```text
sum + 2^n * carry_out = a + b + carry_in
sum < 2^n
carry_out ∈ {0, 1}
```

The behavioral contract must hold for every admissible input valuation; it should not depend on the internal choice of adder.

If generic arbitrary-width proof construction is difficult, narrow the first prototype to widths divisible by a fixed block size or to a clearly documented small set of widths. Generalization is secondary to a sound working experiment.

The key result: demonstrate an actual pair of tested configurations in which the ripple candidate is preferable under a gate-count budget and the alternative meets a tighter depth budget that ripple cannot certify. Report verified bounds as bounds, not necessarily exact minimum depth.

## 4. Experiment B: specification-driven selection

Package the two candidates behind a common interface that knows the requested specification and budget. The surface API below is illustrative pseudocode; actually implement it using idiomatic Rattle contracts and ordinary data types, not hypothetical dependent generic syntax.

```rust
struct Budget {
    max_gates: u64,
    max_depth: u64,
}

enum Architecture { Ripple, Grouped }

fn make_adder(g: &mut Netlist,
              a: &[usize], b: &[usize], carry: usize,
              budget: Budget)
    -> Result<Adder, NoCandidate>
    // requires same width and valid input bits
    // Ok implies the common arithmetic specification
    // Ok implies added-gate-count <= budget.max_gates
    // Ok implies component depth <= budget.max_depth
    // Err leaves g unchanged
```

A return value should include the chosen architecture and, preferably, a useful cost report or a verified cost bound. Decide whether this is a Rattle struct with ghost fields, a result contract, or an AnTT dependent pair related to a runtime value. Do not force the entire program type system to change just to express the concept.

Use simple, deterministic enumeration of verified constructors:

1. Compute a conservative bound for each candidate at the requested size.
2. Filter by both budgets.
3. Select a candidate according to a documented deterministic objective (e.g. minimum certified gate count, then depth).
4. Invoke only that candidate's builder and prove the result contract.

Selection must occur before mutating the caller's append-only circuit, or the implementation must use an explicitly isolated scratch construction whose commits are safe. On rejection the caller's circuit should not change.

If depth is local, declare the inputs as component boundary roots or relate the bound to their actual arrival depths. Do not silently claim a global depth guarantee for a nested builder.

**A sound rejection statement:** no supported candidate passed the certified budget test. Unless the bound is exact and the search space exhaustive, do not claim no circuits exist. Searching a verified portfolio is a deliberately modest initial form of spec-to-circuit construction.

### Demonstration and tests

Provide one small example executable, using the repository's Bazel conventions, that accepts width and budget or has reproducible example configurations. It should show:

| Case | Expected observable outcome |
|---|---|
| Loose depth, small area budget | Ripple candidate is selected and certified. |
| Tight depth, sufficient gates | Faster candidate is selected and certified. |
| Budget impossible for the portfolio | Clear rejection; caller circuit unchanged. |
| Arithmetic extremes | Carries and wrapping are correct at zero, all ones, and overflow boundaries. |
| Exhaustive small-width simulation | Every input combination agrees with an independent arithmetic oracle. |
| Wider randomized simulation | Both implementations agree with the oracle across reproducible seeds. |
| SystemVerilog export | Both candidates produce valid RTL under the established writer assumptions. |

If convenient, synthesize the same candidate variants on a fixed FPGA target and report gate-model cost, mapped LUTs/flops and achieved frequency separately. No mapping result is implied by the proof of unit gate depth. An external tool test is useful evidence, not a substitute for a proof.

## 5. Experiment C (conditional): time as a contract, resources through time

Once A/B work, investigate a fixed-width unsigned 8×8 multiplier with a 16-bit result. This is the smallest useful next step from a purely combinational search to scheduling and stateful hardware.

### Behavioral specification

Define input/output transaction acceptance with a ready/valid interface, using `parts/src/flow.rt` where practical. Hold output data stable while valid and not accepted. When an output is accepted, it must equal the product of the oldest accepted, not-yet-completed input. No duplication, loss, or reordering. No output is invented. Reset semantics must be explicit.

Distinguish three quantities:

- **Availability latency:** time from an input acceptance until its result is valid.
- **Transfer latency:** time until the output is consumed; cannot be bounded without an assumption on the consumer.
- **Initiation interval (II):** spacing of accepted requests under the specified environment (e.g. continuously ready output and continuously offered inputs).

Use an unambiguous convention inherited from `Time.Run`: inputs are sampled in a moment t, an edge moves the circuit to moment t+1. If a request is accepted at t, a result registered by that edge is visible at t+1. A serial multiplier that initializes at acceptance and then performs eight iterations can target availability at t+9. Starting the first iteration on the acceptance edge may shorten it. Establish the actual bound from the proof rather than assuming that the number of arithmetic iterations is the interface latency.

For the iterative design, if there is output backpressure, allow stalling before the next input; prove a bounded result availability from an accepted input without relying on the consumer accepting an earlier result, or constrain acceptance accordingly. Prove an II bound under sustained readiness, including the start/finish edges.

A possible reusable AnTT interface, schematic:

```text
ImplementsTransactions(c, inputs, outputs, f)
Progress(c, clock, A, L)
Rate(c, clock, A, II)
Uses(c, resource_model, budget)
```

Here A states environment assumptions and reset behavior. In particular, a fresh reset aborting work should not be treated as a violation of an ordinary forward-progress guarantee.

### Alternative constructions

- Parallel direct multiply with a registered result.
- Iterative shift-and-add using one explicit shared arithmetic datapath, state registers, and an iteration counter.

Be precise about the phrase “one adder.” It denotes one identified allocated datapath in a defined word-level design or schedule, not exactly one physical FPGA adder after optimization. The counter and other auxiliary arithmetic are additional operations. Charge them in the overall circuit cost. At the structural level, prove the number of distinct data-path operators/sites according to a transparent definition, or instead prove the cost of the lowered netlist.

A schedule could assign each arithmetic operation a time slot and a resource identity, then check that the same exclusive slot is not occupied by two operations at once. The lowerer should instantiate resources by identity and route operands accordingly. This is distinct from the existing register `Next` token.

### A constructive invariant for the serial multiplier

For the eight-bit multiplier B and multiplicand A, track an accumulated product, a shifted multiplicand, a shifted multiplier, and a count of processed bits.

For the current iteration k, a useful invariant is

```text
accumulator + shifted_multiplicand * shifted_multiplier = A * B
shifted_multiplicand = A * 2^k
shifted_multiplier   = floor(B / 2^k)
```

With unsigned bounds proving the 16-bit arithmetic is sufficient, the next step adds the current shifted multiplicand if the low bit of the remaining multiplier is set, then shifts. At k=8 the remaining multiplier is zero, so the accumulator equals the full product.

Use the repository's established pattern: a circuit-independent mathematical transition theory, builder contracts that link register next-state behavior to that theory, then a whole-run theorem. The UART is an excellent example of this separation.

## 6. Longer-term architectural direction: ISA → microarchitecture

This is where the project becomes particularly interesting for the owner's wider emulator/compiler/HDL workflow, but it is deliberately not a blocker for the initial prototype.

The current RV32I model already distinguishes ISA-level semantics from concrete state. The two cores show why architectural correctness and resource/timing refinement should be separate:

| Reported baseline on same ECP5 | Two-stage | Five-stage |
|---|---:|---:|
| Logic cells | 2,098 | 2,125 |
| Flops | 145 | 439 |
| Block RAMs | 16 | 16 |
| nextpnr frequency | ~29 MHz | ~47 MHz |
| Full Rattle ISA refinement theorem | Proved under stated assumptions | Not yet established in the inspected documentation |

These are repository-reported tool results, not new measurements. Neither implementation has been demonstrated on physical hardware in the inspected documentation.

The handoff's retirement theorem obstacle is especially instructive. Architectural effects of adjacent instructions can enter physical state on the same edge (store at memory stage, earlier register write at writeback). The raw state at an instant is not necessarily a clean architectural prefix. A correct common contract should compare **retired architectural traces** through a suitable abstraction, not require a naive cycle-by-cycle equality of raw microarchitectural registers.

Eventually consider:

```text
ImplementsISA(core, ISA, retirement_observation)
  × BoundedProgress(core, environment)
  × Resources(core, budget)
  × TargetTiming(core, target, certificate_or_assumption)
```

For progress, distinguish accepted instructions that must retire from speculative or wrong-path fetches that must be annulled. A blanket theorem “every fetched instruction eventually retires” is false in a pipeline with flushing.

The repo already discusses possible remedies to the retirement abstraction (a pending register-write overlay, delaying stores with an interlock or forwarding, or an edge-oriented relation). Keep those as research options; do not refactor the deep core merely to fit a new interface. First prove the useful local arithmetic experiment and use its lessons to guide any future pipeline proof.

## 7. Engineering strategy, trust boundary and scope

### Work in small, reviewable steps

1. Read current README and HANDOFF, inspect relevant tests and baseline build status. Keep new changes isolated, ideally in a research branch.
2. Define cost semantics with proof-friendly predicates. Prove small facts about constructors and `Extends`.
3. Certify the existing ripple implementation. Check immediately with the repository's normal AnTT / Rattle workflow.
4. Add and certify the alternative adder. Put a shared spec in the appropriate theory.
5. Build bounded selection and a playable example. Exercise rejection and verify that it does not mutate the caller.
6. Document findings, run the required build and applicable tests. Only then proceed to the sequential experiment.

The handoff reports that facts fall out of the tactic's reach after approximately five or six circuit additions, and that global automation changes can destabilize unrelated proofs. Avoid sweeping tactic changes. Prefer small lemmas, scoped rulesets, explicitly carried facts, and targeted regression tests. Keep existing baseline proofs intact.

### Trust boundary

- AnTT/Rattle proof checking is trusted as in the existing project.
- Logical gate counts and depth are theorems about the explicit cost semantics, not about an unknown implementation technology.
- The simulator and writer retain their existing documented hypotheses and scope.
- A selection heuristic, solver, or optimizer can propose a candidate, but the chosen candidate must be checked against its proof-producing constructor or certificate. The heuristic may be incomplete without compromising soundness.
- No unchecked assumption, placeholder axiom, skipped proof or build bypass should be introduced to claim success.
- Existing Yosys limitations in HANDOFF matter. Inspect actual versions and do not infer closed-machine correctness from bare-core formal checks or stale synthesis results.

### Not in scope for the first prototype

- New Rattle language syntax or compiler features.
- General synthesis of arbitrary logical propositions.
- Globally optimal gate count or timing.
- Proofs of real setup/hold timing, metastability, routing, power or process-specific area.
- Automatic arbitrary pipelining, retiming, memory inference, or hardware synthesis from the entire RISC-V ISA.
- Unrelated refactors of the existing verified core or its proof automation.

## 8. Definition of done and handback package

A useful handback includes the following.

### Required (first milestone)

- [ ] New AnTT cost model, with documented assumptions and composition laws.
- [ ] Existing ripple adder's behavior retained and incremental cost/depth bound certified.
- [ ] A second equivalent architecture with a certified, demonstrably different cost/depth tradeoff.
- [ ] A shared arithmetic spec covering both architectures.
- [ ] A bounded selector that produces only a certified implementation (or reports unsupported budget without mutating the caller).
- [ ] A runnable example and concise usage documentation.
- [ ] Demonstrations of both architecture choices and rejection; small exhaustive and wider seeded tests.
- [ ] Successful proof/build verification, or an explicit description of any blockers and exactly which checks did not run.
- [ ] Results table with width, chosen architecture, proved gate/depth bounds, measured counts if available, and separately labeled external synthesis observations.
- [ ] No regression of existing verified components or misleading claims about physical realizability.

### Optional (second milestone)

- [ ] Shared transaction-level multiplier specification and explicit cycle convention.
- [ ] Parallel and iterative implementations, with different latency/resource profiles.
- [ ] Non-vacuous correctness, output stability, progress and conditional II proofs.
- [ ] A small reproducible budget-based choice demo using the existing simulator/RTL generation.

### Hand back

Return the branch/commit reference, actual commands for building and trying the prototype, a brief research report, and the key files to review. The report should answer:

1. What does the prototype prove, and over which inputs and environments?
2. What is actually selected or constructed from specification and budget?
3. What can the cost model express easily? What is awkward?
4. Which proofs were generic and which were architecture/width specific?
5. What failed, what had to be assumed, and what remains external or unproved?
6. Did the architecture choices demonstrate a real tradeoff? How should the next experiment change?

The most valuable outcome is a small tool or example the owner can bring back and play with: adjust the same specification's budget, see a different valid circuit selected, run both, and inspect the evidence that justifies the selection.

## 9. Source reading list

The following are repository sources consulted for this brief. URLs are pinned to the inspected baseline for reproducibility; the implementing researcher should check the latest checkout.

- [README.md](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/README.md): features, claims, assumptions and build commands.
- [HANDOFF.md](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/HANDOFF.md): design rules, tooling, proof ergonomics, and deep-core retirement obstacle.
- [logic/src/Circuit.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/logic/src/Circuit.antt), [Expr.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/logic/src/Expr.antt), [Growth.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/logic/src/Growth.antt), [Time.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/logic/src/Time.antt): existing structural, expression, extension, and run semantics.
- [hdl/src/circuit.rt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/hdl/src/circuit.rt): model-linked builder, `Signal`, linear construction obligations.
- [gates/src/words.rt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/gates/src/words.rt), [netlist.rt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/gates/src/netlist.rt), [lower.rt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/gates/src/lower.rt), [logic/src/Gates.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/logic/src/Gates.antt): existing gate constructors and lowering theorem.
- [parts/src/flow.rt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/parts/src/flow.rt), [uart/src/uart.rt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/uart/src/uart.rt), [uart/logic/src/Line.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/uart/logic/src/Line.antt): transaction and whole-run behavioral examples.
- [riscv/specs/Lib.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/riscv/specs/Lib.antt), [riscv/proofs/Cores.antt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/riscv/proofs/Cores.antt), [riscv/src/pipeline.rt](https://github.com/by77er/rattle-hdl/blob/9d17c7ed41ec4486397b285090d67bf11a376920/riscv/src/pipeline.rt): architecture refinement, comparator for larger future experiments.
