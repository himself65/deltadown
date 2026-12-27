import Std

/-!
# Rejecting non-literal sources before splitting paragraphs

The screen permits every UTF-16 unit that might occur in a literal part,
plus LF for separators. A successful literal parser must be able to
reconstruct its source by joining those parts with LF LF. Empty parts are
permitted here, including the trailing empty part of a final separator.
-/
namespace Incremental.Literal

abbrev Text := List UInt16
variable (allowed : UInt16 → Bool)

def screen (src : Text) : Bool := src.all fun u => u == 10 || allowed u

/-- Scanning the entire text is equivalent to scanning the parts separately,
even when some parts are empty or contain LF. -/
theorem screen_parts (parts : List Text) :
    screen allowed (List.intercalate [10, 10] parts) = parts.all (screen allowed) := by
  induction parts with
  | nil => rfl
  | cons part rest ih =>
    cases rest with
    | nil => simp
    | cons next more =>
      rw [List.intercalate_cons_cons, List.all_cons, ← ih]
      simp [screen]

/-- Any additional validation in the parser (initial letter, URL checks,
etc.) still runs after a pass. A rejection cannot discard a valid result. -/
theorem early_reject {α : Type} (parse : Text → Option α)
    (literal : ∀ src value, parse src = some value →
      ∃ parts : List Text, src = List.intercalate [10, 10] parts ∧
        ∀ part ∈ parts, ∀ u ∈ part, allowed u = true)
    (src : Text) :
    (if screen allowed src then parse src else none) = parse src := by
  cases h : parse src with
  | none => simp
  | some value =>
    obtain ⟨parts, rfl, valid⟩ := literal src value h
    have passes : parts.all (screen allowed) = true := by
      refine List.all_eq_true.mpr fun part hp => List.all_eq_true.mpr fun u hu => ?_
      simp [valid part hp u hu]
    simp [screen_parts, passes]

private def ascii (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

/-- The ASCII exclusions in the early check in `src/literals.ts`. -/
def markup : Text := ascii "\\`*_[~<@:&|#>"

/-- Upper bound on the units admitted by `literalLine`. Allow *all*
non-ASCII units, so Unicode categories and surrogate pairs require no
classification here. -/
def possibleUnit (u : UInt16) : Bool :=
  u >= 128 || (65 <= u && u <= 90) || (97 <= u && u <= 122) ||
    (48 <= u && u <= 57) || (ascii " .,?'()%-").contains u

theorem markup_correct {α : Type} (parse : Text → Option α)
    (literal : ∀ src value, parse src = some value →
      ∃ parts : List Text, src = List.intercalate [10, 10] parts ∧
        ∀ part ∈ parts, ∀ u ∈ part, possibleUnit u = true)
    (src : Text) :
    (if screen (fun u => !markup.contains u) src then parse src else none) = parse src := by
  apply early_reject
  intro source value success
  obtain ⟨parts, rfl, valid⟩ := literal source value success
  refine ⟨parts, rfl, fun part hp u hu => ?_⟩
  have excluded : markup.all (fun x => !possibleUnit x) = true := by decide
  simp
  intro member
  have := List.all_eq_true.mp excluded u member
  simp [valid part hp u hu] at this

example : screen (fun u => !markup.contains u) [65, 10, 10, 0x4e00, 10, 10] = true := by decide
example : screen (fun u => !markup.contains u) (ascii "A\n\nB*") = false := by decide
example : screen (fun u => !markup.contains u) (ascii "A\n\nwww.") = true := by decide

end Incremental.Literal
