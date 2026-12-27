import Std

/-!
# Text with its final LF held back

An open paragraph ends its raw with an LF that its text does not have. No
blank line occurs in such a paragraph, so at most one LF is held.
-/
namespace Incremental.HeldLine
open List

abbrev Text := List UInt16

structure State where
  raw : Text
  text : Text
  afterLF : Bool
  deriving Repr, DecidableEq

private def lf : UInt16 := 10

private def endsLF (xs : Text) : Bool := xs.getLast? == some lf

private def trimLF (xs : Text) : Text :=
  if endsLF xs then xs.dropLast else xs

private def saved (afterLF : Bool) : Text := if afterLF then [lf] else []

/-- Whole-input specification. -/
def view (raw : Text) : State := ⟨raw, trimLF raw, endsLF raw⟩

/-- A write puts the old LF back before it holds back a new one. -/
def write (s : State) (chunk : Text) : State :=
  if chunk = [] then s else
    { raw := s.raw ++ chunk
      text := s.text ++ saved s.afterLF ++ trimLF chunk
      afterLF := endsLF chunk }

private theorem restore (xs : Text) :
    trimLF xs ++ saved (endsLF xs) = xs := by
  unfold trimLF saved
  split
  · rename_i h
    have last : xs.getLast? = some lf := by simpa [endsLF] using h
    obtain ⟨ys, rfl⟩ := List.getLast?_eq_some_iff.mp last
    rw [List.dropLast_concat]
  · simp

private theorem append_end (body chunk : Text) (h : chunk ≠ []) :
    endsLF (body ++ chunk) = endsLF chunk := by
  unfold endsLF
  rw [List.getLast?_append, List.getLast?_eq_some_getLast h]
  rfl

private theorem append_text (body chunk : Text) (h : chunk ≠ []) :
    trimLF (body ++ chunk) = body ++ trimLF chunk := by
  unfold trimLF
  rw [append_end body chunk h, List.dropLast_append_of_ne_nil h]
  split <;> rfl

/-- Appending recovers the old trailing LF before removing a possible new one. -/
theorem write_correct (raw chunk : Text) :
    write (view raw) chunk = view (raw ++ chunk) := by
  by_cases h : chunk = []
  · simp [h, write]
  · simp only [write, ite_eq_right h, view]
    rw [restore, append_text raw chunk h, append_end raw chunk h]

end Incremental.HeldLine
