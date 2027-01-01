import Incremental.Rewind

/-!
# A list label changes after a verified blank gap

The caller has a nonempty top-level cut and a list at the start of the
old tail, with no saved links or pending recovery. The letter or number
classifier operates on one Unicode scalar, possibly two UTF-16 units.
Whether this witness suffices for the preceding Marked block is a
grammar premise. The remaining list is free to change completely.
-/
namespace Incremental.ListEdit
open BlockCuts (Text bullet digit stop)

structure Head where
  marker : Text
  bold : Bool
  first : Text

def Head.raw (h : Head) : Text :=
  h.marker ++ [32] ++ (if h.bold then [42, 42] else []) ++ h.first

def validMarker (mark : Text) : Bool :=
  match mark.reverse with
  | [] => false
  | [u] => bullet u
  | p :: ds => stop p && ds.length ≤ 9 && ds.all digit

def Head.valid (letter : Text → Bool) (h : Head) : Bool :=
  validMarker h.marker && !h.first.isEmpty && letter h.first

def read (tail : Text) : Head :=
  let mark := tail.takeWhile (· != 32)
  let body := tail.drop (mark.length + 1)
  let bold := [42, 42].isPrefixOf body
  let word := if bold then body.drop 2 else body
  ⟨mark, bold, Rewind.firstScalar word⟩

def keep (letter : Text → Bool) (valid list : Bool) (fixed tail input : Text) : Bool :=
  let head := read tail
  valid && list && !(fixed ++ tail).contains 13 && [10, 10].isSuffixOf fixed &&
    head.valid letter && head.raw.isPrefixOf tail && (fixed ++ head.raw).isPrefixOf input

variable (letter : Text → Bool) (valid list : Bool) (fixed tail input : Text)

/-- Both documents share the entire verified cut and the full opener,
including the first scalar even if it needs a surrogate pair. -/
theorem shared (ok : keep letter valid list fixed tail input = true) :
    let head := read tail
    valid = true ∧ list = true ∧ 13 ∉ fixed ++ tail ∧ [10, 10] <:+ fixed ∧
      head.valid letter = true ∧ head.raw <+: tail ∧
      fixed ++ input.drop fixed.length = input ∧ head.raw <+: input.drop fixed.length := by
  simp only [keep, Bool.and_eq_true, Bool.not_eq_true',
    List.isSuffixOf_iff_suffix, List.isPrefixOf_iff_prefix] at ok
  obtain ⟨⟨⟨⟨⟨⟨v, l⟩, cr⟩, gap⟩, h⟩, old⟩, extra, eq⟩ := ok
  have rest : input.drop fixed.length = (read tail).raw ++ extra :=
    (congrArg (List.drop fixed.length) eq.symm).trans (by simp [List.append_assoc])
  exact ⟨v, l, by simpa using cr, gap, h, old, by rw [rest, ← List.append_assoc, eq],
    by rw [rest]; exact List.prefix_append ..⟩

/-- A tight list with just one ordinary item can replace its text job
directly. The caller classifies each nonempty word as letters or digits. -/
def label (word : Text → Bool) (marker line : Text) : Option Text :=
  let start := marker ++ [32, 42, 42]
  let rest := line.drop start.length
  let body := rest.take (rest.length - 2)
  if start.isPrefixOf line && [42, 42].isSuffixOf rest &&
      (body.splitOn 32).all (fun w => !w.isEmpty && word w) then some body
  else none

/-- The marker still belongs to the old list. Both delimiter pairs
belong to the new text job, outside its literal body. -/
theorem label_exact {word : Text → Bool} {body : Text}
    (ok : keep letter valid list fixed tail input = true)
    (hit : label word (read tail).marker (input.drop fixed.length) = some body) :
    (read tail).marker <+: tail ∧
    input = fixed ++ (read tail).marker ++ [32, 42, 42] ++ body ++ [42, 42] ∧
    ∀ w ∈ body.splitOn 32, w ≠ [] ∧ word w = true := by
  obtain ⟨_, _, _, _, _, old, join, _⟩ := shared letter valid list fixed tail input ok
  have mark : (read tail).marker <+: tail := by
    apply List.IsPrefix.trans _ old
    simp only [Head.raw, List.append_assoc]
    exact List.prefix_append ..
  simp only [label] at hit
  split at hit
  · rename_i guard
    cases hit
    simp only [Bool.and_eq_true, List.isPrefixOf_iff_prefix,
      List.isSuffixOf_iff_suffix, List.all_eq_true, Bool.not_eq_true'] at guard
    obtain ⟨⟨⟨rest, eq⟩, suffix⟩, words⟩ := guard
    refine ⟨mark, ?_, by simpa using words⟩
    rw [← eq] at suffix join ⊢
    simp only [List.drop_left] at suffix ⊢
    obtain ⟨inside, rfl⟩ := suffix
    rw [← join]
    simp [List.append_assoc]
  · contradiction

/-- The old content after the first scalar imposes no restriction.
A resumed pass must handle any newly introduced reference definitions. -/
theorem resume_correct {α : Type} (lex resume : Text → α)
    (ok : keep letter valid list fixed tail input = true)
    (certified : ∀ suffix, (read tail).raw <+: suffix →
      resume suffix = lex (fixed ++ suffix)) :
    resume (input.drop fixed.length) = lex input := by
  obtain ⟨_, _, _, _, _, _, eq, witness⟩ := shared letter valid list fixed tail input ok
  rw [certified _ witness, eq]

/-- The old suffix and its first bracket have been discarded. Retry
the replacement, even if it introduced a CR or a split CRLF. -/
theorem failed_edit {α : Type} (parse : Text → α) (extend : α → Text → α)
    (ok : keep letter valid list fixed tail input = true) (carry : Bool) :
    let failed : Retry.State α := ⟨fixed ++ input.drop fixed.length, carry, true, parse []⟩
    failed.cache = parse [] ∧
    (Retry.write parse extend failed [] none).cache = parse (Normalize.whole input) := by
  obtain ⟨_, _, _, _, _, _, eq, _⟩ := shared letter valid list fixed tail input ok
  dsimp only
  rw [Retry.retry_correct _ _ _ rfl, eq]
  simp

end Incremental.ListEdit
