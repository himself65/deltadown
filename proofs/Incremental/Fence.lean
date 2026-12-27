import Std

/-!
# Appending to an open, unindented code fence

The caller has recognized the opening line, including its LF, and has
already normalized CR and CRLF. The language tag stays fixed. For this
restricted case the reference operation on the body removes exactly one
final LF, if present. Recognition of the fence by Marked, the global
reference-definition guard and the fallback lexer are outside this model.

The alphabet is UTF-16 code units. Neither well-formed Unicode nor whole
lines at chunk boundaries are required.
-/

namespace Incremental.Fence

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

/-- Whole-body specification. The opening LF never contributes to afterLF. -/
def parseOpen (header body : Text) : State :=
  ⟨header ++ body, trimLF body, endsLF body⟩

/-- The empty write in src/index.ts and the append arithmetic in src/literals.ts. -/
def write (s : State) (chunk : Text) : State :=
  if chunk = [] then s else
    { raw := s.raw ++ chunk
      text := s.text ++ saved s.afterLF ++ trimLF chunk
      afterLF := endsLF chunk }

/-- The marker guard hands control back to Marked even for a single marker. -/
def run (marker : UInt16) (s : State) : List Text → Option State
  | [] => some s
  | chunk :: rest =>
    if marker ∈ chunk then none else run marker (write s chunk) rest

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
theorem write_correct (header body chunk : Text) :
    write (parseOpen header body) chunk = parseOpen header (body ++ chunk) := by
  by_cases h : chunk = []
  · simp [h, write]
  · simp only [write, ite_eq_right h, parseOpen]
    rw [restore, List.append_assoc, append_text body chunk h, append_end body chunk h]

/-- For every chunking the fast path either signals a marker or returns the
same raw text, displayed code and LF flag as processing the full body. -/
theorem run_correct (marker : UInt16) (header body : Text) (chunks : List Text) :
    run marker (parseOpen header body) chunks =
      if marker ∈ chunks.flatten then none else some (parseOpen header (body ++ chunks.flatten)) := by
  induction chunks generalizing body with
  | nil => simp [run]
  | cons chunk rest ih =>
    by_cases h : marker ∈ chunk
    · simp [run, h]
    · simp [run, h, write_correct, ih, List.append_assoc]

/-- For every prefix of a marker-free stream the body remains marker-free
and the cached token equals a fresh whole-body computation. -/
theorem prefix_correct (marker : UInt16) (header body : Text) (chunks : List Text)
    (initial : marker ∉ body) (safe : marker ∉ chunks.flatten) (n : Nat) :
    marker ∉ body ++ (chunks.take n).flatten ∧
    run marker (parseOpen header body) (chunks.take n) =
      some (parseOpen header (body ++ (chunks.take n).flatten)) := by
  have h : marker ∉ (chunks.take n).flatten := by
    intro member
    obtain ⟨chunk, inPrefix, found⟩ := List.mem_flatten.mp member
    exact safe (List.mem_flatten.mpr ⟨chunk, List.mem_of_mem_take inPrefix, found⟩)
  simp [initial, h, run_correct]

end Incremental.Fence
