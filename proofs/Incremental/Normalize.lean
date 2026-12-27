import Std

/-!
# Chunk-independent newline normalization

This models just the newline preprocessing in `src/index.ts`. Text is a list
of UTF-16 code units, so cuts between surrogate halves are also permitted.
No assumptions about Markdown syntax or the placement of chunk boundaries.
-/
namespace Incremental.Normalize

abbrev Text := List UInt16
def cr : UInt16 := 13
def lf : UInt16 := 10

/-- Whole-input replacement: CR LF consumes two units, lone CR consumes one.
Every other unit passes through unmodified. -/
def whole : Text → Text
  | [] => []
  | [x] => [if x == cr then lf else x]
  | x :: y :: ys =>
    if x == cr && y == lf then lf :: whole ys
    else (if x == cr then lf else x) :: whole (y :: ys)

def endsCR (xs : Text) : Bool := xs.getLast? == some cr

def strip (previousCR : Bool) : Text → Text
  | [] => []
  | x :: xs => if previousCR && x == lf then xs else x :: xs

structure State where
  text : Text
  previousCR : Bool

def initial : State := ⟨[], false⟩

/-- The first empty check preserves the flag. An LF-only chunk after a CR
emits nothing but clears the flag, even though its stripped tail is empty. -/
def write (s : State) (chunk : Text) : State :=
  if chunk.isEmpty then s else
    let tail := strip s.previousCR chunk
    ⟨s.text ++ whole tail, endsCR tail⟩

/-- A one-unit-at-a-time transducer, used only to relate the two algorithms. -/
private def scan : Bool → Text → Text
  | _, [] => []
  | prev, x :: xs =>
    if prev && x == lf then scan false xs
    else (if x == cr then lf else x) :: scan (x == cr) xs

private theorem strip_false (xs : Text) : strip false xs = xs := by
  cases xs <;> simp [strip]

private theorem scan_eq (p : Bool) (xs : Text) :
    scan p xs = whole (strip p xs) := by
  induction xs generalizing p with
  | nil => rfl
  | cons x xs ih =>
    rw [scan, strip]
    split
    · rw [ih, strip_false]
    · rw [ih]
      cases xs with
      | nil => simp [whole, strip]
      | cons y ys =>
        rw [strip, whole]
        by_cases h : (x == cr && y == lf) = true
        · rw [ite_eq_left h, ite_eq_left h, ite_eq_left ((Bool.and_eq_true _ _).mp h).1]
        · rw [ite_eq_right h, ite_eq_right h]

private def carry (prev : Bool) (xs : Text) : Bool :=
  if xs.isEmpty then prev else endsCR xs

private theorem carry_cons (prev : Bool) (x : UInt16) (xs : Text) :
    carry prev (x :: xs) = carry (x == cr) xs := by
  cases xs <;> simp [carry, endsCR]

private theorem scan_append (prev : Bool) (xs ys : Text) :
    scan prev (xs ++ ys) = scan prev xs ++ scan (carry prev xs) ys := by
  induction xs generalizing prev with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.cons_append, scan, carry_cons]
    split
    · rename_i h
      have hx : x = lf := by simpa using (Bool.and_eq_true _ _).mp h |>.2
      subst x
      exact ih false
    · simp only [List.cons_append, ih]

/-- The regex replacement on the concatenated raw text factors into the
previously emitted output and the replacement on the stripped chunk. -/
theorem whole_append (prior chunk : Text) :
    whole (prior ++ chunk) = whole prior ++ whole (strip (endsCR prior) chunk) := by
  have carry_eq : carry false prior = endsCR prior := by
    cases prior <;> rfl
  have h := scan_append false prior chunk
  rwa [carry_eq, scan_eq, scan_eq, scan_eq, strip_false, strip_false] at h

private theorem ends_append (prior : Text) (x : UInt16) (xs : Text) :
    endsCR (prior ++ x :: xs) = endsCR (strip (endsCR prior) (x :: xs)) := by
  rw [strip]
  split
  · rename_i h
    have hx : x = lf := by simpa using (Bool.and_eq_true _ _).mp h |>.2
    subst x
    cases xs <;> simp [endsCR, List.getLast?_cons]
    decide
  · cases xs <;> simp [endsCR, List.getLast?_cons]

def reference (src : Text) : State := ⟨whole src, endsCR src⟩

theorem write_correct (prior chunk : Text) :
    write (reference prior) chunk = reference (prior ++ chunk) := by
  cases chunk with
  | nil => simp [write]
  | cons x xs =>
    simp only [write, reference, List.isEmpty_cons, Bool.false_eq_true, ite_false]
    rw [whole_append, ends_append]

private theorem foldl_write_correct (prior : Text) (chunks : List Text) :
    chunks.foldl write (reference prior) = reference (prior ++ chunks.flatten) := by
  induction chunks generalizing prior with
  | nil => simp
  | cons chunk chunks ih =>
    simp [write_correct, ih]

/-- The complete visible output and the CR flag match a fresh scan of the
raw source after any finite sequence of writes. -/
theorem stream_correct (chunks : List Text) :
    chunks.foldl write initial = reference chunks.flatten := by
  exact foldl_write_correct [] chunks

/-- In particular, no flush or end-of-stream correction is needed. -/
theorem every_prefix (chunks : List Text) (n : Nat) :
    ((chunks.take n).foldl write initial).text = whole (chunks.take n).flatten := by
  rw [stream_correct]
  rfl

/-- The implementation can skip the regex on a stripped chunk with no CR. -/
theorem unchanged (xs : Text) (h : cr ∉ xs) : whole xs = xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    have h' : x ≠ cr ∧ cr ∉ xs := by simpa [eq_comm] using h
    have htail := ih h'.2
    cases xs with
    | nil => simp [whole, h'.1]
    | cons y ys =>
      rw [whole]
      simp [h'.1, htail]

end Incremental.Normalize
