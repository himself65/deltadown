import Std

/-!
# Trailing spaces in literal list items and headings

Model the raw suffix after the literal guard. The algebra
works on arbitrary UTF-16 units, treating only U+0020 as a space because the
guard excludes other whitespace. Recognition, nested tokens and fallback
to Marked are outside the model.
-/
namespace Incremental.ListTail

abbrev Text := List UInt16
private def space (u : UInt16) : Bool := u == 32

@[ext] structure State where
  body : Text
  spaces : Text

def full (src : Text) : State :=
  ⟨(src.reverse.dropWhile space).reverse, (src.reverse.takeWhile space).reverse⟩

/-- Only the saved spaces and the new chunk are rescanned. -/
def write (s : State) (chunk : Text) : State :=
  let delta := full (s.spaces ++ chunk)
  ⟨s.body ++ delta.body, delta.spaces⟩

/-- Visible list raw and optional space token. A single space stays at
the end of the list raw, but the state for the next write keeps it apart. -/
def visible (s : State) : Text × Option Text :=
  match s.spaces with
  | [] => (s.body, none)
  | [u] => (s.body ++ [u], none)
  | _ :: _ :: _ => (s.body, some s.spaces)

private theorem restore (src : Text) :
    (full src).body ++ (full src).spaces = src := by
  simp only [full, ← List.reverse_append, List.takeWhile_append_dropWhile, List.reverse_reverse]

private theorem run_twice (xs : Text) :
    (xs.takeWhile space).takeWhile space = xs.takeWhile space := by
  induction xs with
  | nil => rfl
  | cons x xs ih => by_cases h : space x <;> simp [h, ih]

theorem write_correct (src chunk : Text) :
    write (full src) chunk = full (src ++ chunk) := by
  have tail : (full ((full src).spaces ++ chunk)).spaces = (full (src ++ chunk)).spaces := by
    simp only [full, List.reverse_append, List.reverse_reverse, List.takeWhile_append, run_twice]
  apply State.ext
  · apply List.append_cancel_right (bs := (full (src ++ chunk)).spaces)
    rw [restore, ← tail]
    simp only [write, List.append_assoc, restore]
    rw [← List.append_assoc, restore]
  · exact tail

private theorem stream_full (src : Text) (chunks : List Text) :
    chunks.foldl write (full src) = full (src ++ chunks.flatten) := by
  induction chunks generalizing src with
  | nil => simp
  | cons chunk rest ih => simp [write_correct, ih]

theorem every_prefix (src : Text) (chunks : List Text) (n : Nat) :
    let s := (chunks.take n).foldl write (full src)
    let input := src ++ (chunks.take n).flatten
    s.body ++ s.spaces = input ∧ visible s = visible (full input) := by
  simp [stream_full, restore]

/-- A literal ATX heading keeps trailing spaces in its outer raw only.
The fixed marker includes all whitespace before the first body unit.
Both the heading text and the sole text child's raw use the second field. -/
def heading (marker : Text) (s : State) : Text × Text :=
  (marker ++ s.body ++ s.spaces, s.body)

theorem heading_prefix (marker src : Text) (chunks : List Text) (n : Nat) :
    let input := src ++ (chunks.take n).flatten
    heading marker ((chunks.take n).foldl write (full src)) =
      (marker ++ input, (input.reverse.dropWhile space).reverse) := by
  simp only [heading, stream_full, List.append_assoc, restore]
  rfl

example : heading [35, 35, 32] ([[32, 32], [66, 32]].foldl write (full [65])) =
    ([35, 35, 32, 65, 32, 32, 66, 32], [65, 32, 32, 66]) := by decide

example : visible (write (full [45, 32, 97]) [32]) = ([45, 32, 97, 32], none) := by decide
example : visible (write (full [45, 32, 97, 32]) [32]) =
    ([45, 32, 97], some [32, 32]) := by decide
example : visible ([[32], [], [32], [98]].foldl write (full [45, 32, 97])) =
    ([45, 32, 97, 32, 32, 98], none) := by decide

end Incremental.ListTail
