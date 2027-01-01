import pathlib
head='''from RattleGenerated.Prelude use ThisTarget
mod Netlists ⦃this_target : ThisTarget⦄ where

from Circuits.Circuit use Settled, Sound
from Circuits.Gates use IsBit, IsGates, and_level, gates-append, gates_empty, level, level_is, not_level, or_level, still_bit, xor_level
from Circuits.Growth use Extends, still_settled
use Rattle.gates.crate.needs as needs
from std.Bool use false, true
from std.Path use refl

'''
T='''pub netlist-impl-Netlist-OP-wire-requires {𝓁} : needs.netlist-impl-Netlist-OP-wire-requires-goal {𝓁}
unfolding IsBit
netlist-impl-Netlist-OP-wire-requires known = rw (EXPRS) REQ

pub netlist-impl-Netlist-OP-invariant_of-self {𝓁} : needs.netlist-impl-Netlist-OP-invariant_of-self-goal {𝓁}
netlist-impl-Netlist-OP-invariant_of-self known =
  let (_, gates) = known.invariant_of-self.holds in
  let (zero, zero_is) = known.invariant_of-self.zero_is in
  let (one, one_is) = known.invariant_of-self.one_is in
  let grows = known.wire.ensures.grows in
  record {
    holds = (known.wire.ensures.sound, rw (known.wire.ensures.value, EXPRS) (gates-append _ gates SHAPE));
    zero_is = (still_bit grows zero, λ now settled. zero_is now (still_settled grows settled));
    one_is = (still_bit grows one, λ now settled. one_is now (still_settled grows settled)) }

pub netlist-impl-Netlist-OP-returns-clause-bit {𝓁} : needs.netlist-impl-Netlist-OP-returns-clause-bit-goal {𝓁}
unfolding IsBit
netlist-impl-Netlist-OP-returns-clause-bit known = rw (known.end-self) (rw (EXPRW) at known.wire.ensures.fits)

pub netlist-impl-Netlist-OP-returns-clause-level {𝓁} : needs.netlist-impl-Netlist-OP-returns-clause-level-goal {𝓁}
netlist-impl-Netlist-OP-returns-clause-level known now settled' =
  let settled = rw (known.end-self) at settled' in
  let grows = known.wire.ensures.grows in
  OP_level known.borrow-wire.new known.wire.ensures.sound settled BITS
    (rw (EXPRS) at (known.wire.ensures.holds now settled))

'''
out=head
for op in("and","or","xor","not"):
    two=op!="not"
    ex=f"known.{op}.ensures.value, known.at.ensures.value"+(", known.at-2.ensures.value" if two else "")
    out+=T.replace("OP",op).replace("EXPRS",ex).replace("EXPRW",", ".join(ex.split(", ")[:2])).replace("REQ","(REQ0, REQ1, refl)" if two else "REQA").replace("SHAPE","(refl, refl)" if two else "refl").replace("BITS","(still_bit grows REQ0) (still_bit grows REQ1)" if two else "(still_bit grows REQA)")
out=out.replace('REQ0','(rw (known.fields_of-self.is) at known.requires.0)').replace('REQ1','(rw (known.fields_of-self.is) at known.requires.1)').replace('REQA','(rw (known.fields_of-self.is) at known.requires)')
out+='''pub netlist-impl-Netlist-new-invariant_of-result {𝓁} : needs.netlist-impl-Netlist-new-invariant_of-result-goal {𝓁}
unfolding IsBit
netlist-impl-Netlist-new-invariant_of-result known =
  let grows = known.wire-one.ensures.grows in
  record {
    holds = (known.wire-one.ensures.sound, rw (known.wire-one.ensures.value, known.lit-2.ensures.value)
      (gates-append _ (rw (known.wire-zero.ensures.value, known.lit.ensures.value, known.new-circuit.ensures.value) (gates-append _ gates_empty refl)) refl));
    zero_is = (still_bit grows (rw known.lit.ensures.value at known.wire-zero.ensures.fits),
      λ now settled. level_is (now.value known.wire-zero.result.index) false (rw known.lit.ensures.value at (known.wire-zero.ensures.holds now (still_settled grows settled))));
    one_is = (rw known.lit-2.ensures.value at known.wire-one.ensures.fits,
      λ now settled. level_is (now.value known.wire-one.result.index) true (rw known.lit-2.ensures.value at (known.wire-one.ensures.holds now settled))) }
'''
open(pathlib.Path(__file__).parents[2] / "gates/proofs/Netlists.antt", "w").write(out)
