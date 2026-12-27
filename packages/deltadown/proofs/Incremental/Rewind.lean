import Incremental.BlockCuts
import Incremental.Retry

/-!
# Replacing an undecided suffix

The caller passes an observed stable cut before a nonempty tail. Offsets
are raw UTF-16 units, so a CR anywhere in the previous source disables it.
The parser premise includes re-reading any jobs affected by new definitions.
No claim about discovering an arbitrary Marked boundary is made here.
-/
namespace Incremental.Rewind
open BlockCuts (Text space digit bullet Opener)

def simple (old : Text) (u : UInt16) :=
  !(space u || digit u || bullet u || (u == 62 && old.contains 60))

def line (src : Text) : Nat :=
  if src.contains 10 then src.idxOf 10 + 1 else 0

def apart (fixed tail input : Text) : Bool :=
  [10, 10].isSuffixOf fixed &&
    (input.drop fixed.length).head?.any (simple (fixed ++ tail))

def width (fixed tail input : Text) : Nat :=
  if apart fixed tail input then 0
  else
    let first := line tail
    first + line (tail.drop first)

def accept (valid : Bool) (fixed tail input : Text) : Bool :=
  let n := width fixed tail input
  valid && !(fixed ++ tail).contains 13 && (apart fixed tail input || n != 0) &&
    (fixed ++ tail.take n).isPrefixOf input

theorem no_opener (old : Text) (u : UInt16) (rest : Text) (ok : simple old u = true) :
    ¬ Opener (u :: rest) ∧ (u = 62 → 60 ∉ old) := by
  simp [simple] at ok
  constructor
  · intro h
    cases h <;> simp_all
  · intro eq
    subst u
    simp_all

theorem shared (valid : Bool) (fixed tail input : Text)
    (ok : accept valid fixed tail input = true) :
    valid = true ∧ 13 ∉ fixed ++ tail ∧ (apart fixed tail input = true ∨ width fixed tail input ≠ 0) ∧
      fixed ++ input.drop fixed.length = input ∧
      tail.take (width fixed tail input) <+: input.drop fixed.length := by
  simp [accept, List.isPrefixOf_iff_prefix] at ok
  obtain ⟨⟨⟨v, cr⟩, n⟩, extra, eq⟩ := ok
  have endEq : input.drop fixed.length = tail.take (width fixed tail input) ++ extra := by
    exact (congrArg (List.drop fixed.length) eq.symm).trans (by simp [List.append_assoc])
  exact ⟨v, by simp [cr], n, by rw [endEq, ← List.append_assoc, eq],
    by rw [endEq]; exact List.prefix_append ..⟩

/-- A saved index belongs to the prefix exactly when it is strictly
before the cut. The end of the list represents a missing bracket. -/
theorem bracket (fixed old fresh : Text) :
    (if (fixed ++ old).idxOf 91 < fixed.length then (fixed ++ old).idxOf 91
     else fresh.idxOf 91 + fixed.length) = (fixed ++ fresh).idxOf 91 := by
  by_cases h : 91 ∈ fixed
  · simp [List.idxOf_append, h, List.idxOf_lt_length_iff]
  · simp [List.idxOf_append, h] <;> omega

theorem resume_correct {α : Type} (lex : Text → α) (resume : Text → α)
    (valid : Bool) (fixed tail input : Text)
    (ok : accept valid fixed tail input = true)
    (certified : ∀ suffix, (apart fixed tail input = true →
      suffix.head?.any (simple (fixed ++ tail)) = true) → tail.take (width fixed tail input) <+: suffix →
      resume suffix = lex (fixed ++ suffix)) :
    resume (input.drop fixed.length) = lex input := by
  obtain ⟨_, _, _, eq, witness⟩ := shared valid fixed tail input ok
  have opener : apart fixed tail input = true →
      (input.drop fixed.length).head?.any (simple (fixed ++ tail)) = true := by
    simp [apart]
  rw [certified _ opener witness, eq]

/-- Replacement failure exposes no borrowed tokens. Even an empty next
write retries the entire replacement, including any CR introduced by it. -/
theorem failed_edit {α : Type} (parse : Text → α) (extend : α → Text → α)
    (valid : Bool) (fixed tail input : Text)
    (ok : accept valid fixed tail input = true) (carry : Bool) :
    let failed : Retry.State α := ⟨fixed ++ input.drop fixed.length, carry, true, parse []⟩
    failed.cache = parse [] ∧
    (Retry.write parse extend failed [] none).cache = parse (Normalize.whole input) := by
  dsimp only
  rw [Retry.retry_correct _ _ _ rfl, (shared valid fixed tail input ok).2.2.2.1]
  simp

end Incremental.Rewind
