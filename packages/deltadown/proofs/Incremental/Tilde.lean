import Incremental.Lookback

/-!
# Extending an ASCII paragraph containing literal tildes

The caller retains the entire normalized raw. The initial block is a
letter-led paragraph with one literal text token in neutral inline state.
The guard applies to the whole paragraph, including the text before the
first tilde. A later closing tilde, escape or other rejected input always
leaves the earlier characters available for a fresh parse.
-/
namespace Incremental.Tilde

open List
open Lookback (keep)
abbrev Text := List UInt16

private def alpha (u : UInt16) : Bool :=
  (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)

def alnum (u : UInt16) : Bool := alpha u || (48 ≤ u && u ≤ 57)

private def unit (prev u : UInt16) : Bool :=
  alnum u || [32, 46, 44, 47, 45, 38].contains u ||
    (u == 95 && alnum prev) || (u == 126 && prev == 32)

def scan : UInt16 → Text → Bool
  | _, [] => true
  | prev, u :: rest => unit prev u && scan u rest

/-- The previous unit is needed only at the first character of an append. -/
theorem scan_append (prev : UInt16) (old more : Text) :
    scan prev (old ++ more) = (scan prev old && scan (old.getLast?.getD prev) more) := by
  induction old generalizing prev with
  | nil => simp [scan]
  | cons u rest ih => simp [scan, ih, getLast?_cons, Bool.and_assoc]

-- Only W needs folding in the URL introducer.
private def foldW (u : UInt16) : UInt16 := if u == 87 then 119 else u

def valid (raw : Text) : Bool :=
  raw.head?.any alpha && scan 0 raw &&
    decide (¬ [119, 119, 119, 46] <:+: raw.map foldW)

/-- Every tilde has a space immediately to its left, including across
writes. Every underscore follows an ASCII letter or digit. Neither a
backslash nor the start of a numeric reference can be hidden by a cut. -/
theorem marker_guard (left right : Text) (u : UInt16) (ok : valid (left ++ u :: right) = true) :
    (u = 126 → left.getLast? = some 32) ∧
    (u = 95 → alnum (left.getLast?.getD 0)) ∧ u ≠ 92 ∧ u ≠ 35 ∧ u ≠ 59 := by
  have pass := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2
  rw [scan_append, scan] at pass
  have one := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp pass).2).1
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rintro rfl
    cases h : left.getLast? <;> simp [unit, h, alnum, alpha] at one ⊢
    exact one
  · rintro rfl
    simpa [unit, alnum, alpha] using one
  all_goals rintro rfl <;> simp [unit, alnum, alpha] at one

structure Cursor where
  prev : UInt16
  window : Text

def cursor (raw : Text) : Cursor := ⟨raw.getLast?.getD 0, keep 3 (raw.map foldW)⟩

def step (state : Cursor) (more : Text) : Option Cursor :=
  let window := state.window ++ more.map foldW
  if scan state.prev more ∧ ¬ [119, 119, 119, 46] <:+: window then
    some ⟨more.getLast?.getD state.prev, keep 3 window⟩
  else none

/-- The bounded state and a whole-source guard make the same decision.
A successful step reconstructs the state for a further arbitrary write. -/
theorem step_exact (raw more : Text) (ok : valid raw = true) :
    step (cursor raw) more =
    if valid (raw ++ more) then some (cursor (raw ++ more)) else none := by
  simp only [valid, Bool.and_eq_true, decide_eq_true_eq] at ok
  obtain ⟨u, head, letter⟩ := (Option.any_eq_true _ _).mp ok.1.1
  have first : (raw ++ more).head?.any alpha = true := by
    rw [head?_append, head]
    exact letter
  simp only [step, cursor, valid, first, scan_append, ok.1.2, Bool.true_and,
    map_append, getLast?_append, Option.getD_or, Lookback.update,
    Bool.and_eq_true, decide_eq_true_eq, Lookback.www (more.map foldW) ok.2]

/-- Assume stock Marked recognizes every admitted source as this
single literal paragraph. Rejection invokes the reference on the full
raw, so a later write can still close any earlier tilde. -/
theorem write_correct {α : Type} (lex literal : Text → α)
    (grammar : ∀ src, valid src → literal src = lex src)
    (raw more : Text) (ok : valid raw = true) :
    (match step (cursor raw) more with
      | some _ => literal (raw ++ more)
      | none => lex (raw ++ more)) = lex (raw ++ more) := by
  rw [step_exact _ _ ok]
  by_cases pass : valid (raw ++ more) = true
  · simpa [pass] using grammar _ pass
  · simp [pass]

end Incremental.Tilde
