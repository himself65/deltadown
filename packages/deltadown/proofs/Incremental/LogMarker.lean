import Incremental.MarkerOwnership

/-!
# Ruling out one reference-definition marker

After a literal ]: in normalized UTF-16, a bare destination on the same
line cannot be followed by spaces and an ordinary ASCII word. Marked's
block.def requires either the end of the line or a title opener there.
A destination beginning with '<' may absorb spaces and even more '>'
characters. A title can close several lines later. We make no prediction
in either case.

The caller supplies the original units immediately after the marker on
this physical line. Container stripping must leave those units unchanged.
This check says nothing about other markers or a previous prefix that
already contributed a binding. Such a binding must still be withdrawn.
-/
namespace Incremental.LogMarker

open CodeLabels (Text)
open MarkerOwnership (positions)

-- ECMAScript white space and line terminators.
def white (u : UInt16) : Bool :=
  (9 ≤ u && u ≤ 13) || (0x2000 ≤ u && u ≤ 0x200a) ||
    [32, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000, 0xfeff].contains u

def letter (u : UInt16) : Bool := (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)

private def word : Text → Bool
  | [] => false
  | u :: rest => if u = 32 then word rest else letter u

private def destination : Text → Bool
  | [] => false
  | u :: rest => if u = 32 then word rest else !white u && destination rest

/-- Equivalent to the anchored check for spaces, a bare destination,
one or more ASCII spaces, then an ASCII letter. -/
def reject : Text → Bool
  | [] => false
  | u :: rest => if u = 32 then reject rest else u != 60 && !white u && destination rest

-- Necessary grammar only. Accept every possible continuation after a
-- title opener or LF, regardless of escapes, closure or balance.
inductive AfterSpaces : Text → Prop where
  | endLine : AfterSpaces []
  | next (rest : Text) : AfterSpaces (10 :: rest)
  | double (rest : Text) : AfterSpaces (34 :: rest)
  | single (rest : Text) : AfterSpaces (39 :: rest)
  | paren (rest : Text) : AfterSpaces (40 :: rest)
  | space {rest : Text} : AfterSpaces rest → AfterSpaces (32 :: rest)

inductive BareTail : Text → Prop where
  | endLine : BareTail []
  | next (rest : Text) : BareTail (10 :: rest)
  | gap {rest : Text} : AfterSpaces rest → BareTail (32 :: rest)
  | unit {u : UInt16} {rest : Text} : white u = false → BareTail rest → BareTail (u :: rest)

inductive Possible : Text → Prop where
  | next (rest : Text) : Possible (10 :: rest)
  | angle (rest : Text) : Possible (60 :: rest)
  | gap {rest : Text} : Possible rest → Possible (32 :: rest)
  | bare {u : UInt16} {rest : Text} :
    u ≠ 60 → white u = false → BareTail rest → Possible (u :: rest)

private theorem after_ok {s : Text} (ok : AfterSpaces s) : word s = false := by
  induction ok with
  | space _ ih => exact ih
  | _ => rfl

private theorem tail_ok {s : Text} (ok : BareTail s) : destination s = false := by
  induction ok with
  | gap rest => exact after_ok rest
  | @unit u _ clean _ ih =>
    have h : u ≠ 32 := fun eq => by rw [eq] at clean; contradiction
    simp [destination, h, ih]
  | _ => rfl

/-- Marked's additional balance or title checks can only reject more. -/
theorem possible_ok {s : Text} (ok : Possible s) : reject s = false := by
  induction ok with
  | gap _ ih => exact ih
  | @bare u _ _ clean rest =>
    have h : u ≠ 32 := fun eq => by rw [eq] at clean; contradiction
    simp [reject, h, tail_ok rest]
  | _ => rfl

private theorem word_append (s more : Text) (hit : word s = true) :
    word (s ++ more) = true := by
  induction s with
  | nil => contradiction
  | cons u rest ih =>
    by_cases h : u = 32 <;> simp [word, h] at hit ⊢
    · exact ih hit
    · exact hit

private theorem destination_append (s more : Text) (hit : destination s = true) :
    destination (s ++ more) = true := by
  induction s with
  | nil => contradiction
  | cons u rest ih =>
    by_cases h : u = 32 <;> simp [destination, h] at hit ⊢
    · exact word_append _ _ hit
    · exact ⟨hit.1, ih hit.2⟩

theorem reject_append (s more : Text) (hit : reject s = true) :
    reject (s ++ more) = true := by
  induction s with
  | nil => contradiction
  | cons u rest ih =>
    by_cases h : u = 32 <;> simp [reject, h] at hit ⊢
    · exact ih hit
    · exact ⟨hit.1, destination_append _ _ hit.2⟩

/-- The offset is the closing bracket, even when the colon starts a
later write. The suffix is arbitrary and can include further markers. -/
theorem no_definition (src more : Text) (i : Nat) (marker : i ∈ positions src)
    (hit : reject (src.drop (i + 2)) = true) :
    ¬ Possible ((src ++ more).drop (i + 2)) := by
  have colon : src[i + 1]? = some 58 := by
    exact beq_iff_eq.mp (Bool.and_eq_true_iff.mp (List.mem_filter.mp marker).2).2
  obtain ⟨bound, _⟩ := List.getElem?_eq_some_iff.mp colon
  rw [List.drop_append_of_le_length (by omega)]
  intro possible
  have h := reject_append _ more hit
  rw [possible_ok possible] at h
  contradiction

/-- Read at most 128 normalized UTF-16 units after the colon. A miss
can leave an impossible destination in recovery. Only a hit is decisive. -/
def boundedReject (src : Text) (i : Nat) : Bool :=
  reject ((src.drop (i + 2)).take 128)

theorem bounded_no_definition (src more : Text) (i : Nat) (marker : i ∈ positions src)
    (hit : boundedReject src i = true) :
    ¬ Possible ((src ++ more).drop (i + 2)) := by
  apply no_definition src more i marker
  unfold boundedReject at hit
  simpa only [List.take_append_drop] using reject_append _ ((src.drop (i + 2)).drop 128) hit

end Incremental.LogMarker
