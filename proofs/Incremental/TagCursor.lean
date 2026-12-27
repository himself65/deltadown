import Incremental.Tag

/-!
# A paragraph cursor after stable literal tags

Assume a single-line paragraph, a stable tag opening and no outer delimiter
or link whose interpretation can cross the cut. Tag recognition and these
guards are external. Each completed tag is represented by its value. The JS
comparison separately checks object identity for tags, never for their gaps.
-/
namespace Incremental.TagCursor
open List
open Tag (Text)

structure Entry where
  gap : Text
  raw : Text
  text : Text
  deriving DecidableEq

def Entry.source (e : Entry) : Text := e.gap ++ e.raw

structure Cursor where
  previous : List Entry
  gap : Text
  opening : Text
  closing : Text
  cut : Tag.Cut
  deriving DecidableEq

def start (previous : List Entry) (gap opening closing body : Text) : Cursor :=
  ⟨previous, gap, opening, closing, Tag.split closing body⟩

def Cursor.current (s : Cursor) : Entry :=
  ⟨s.gap, s.cut.raw s.opening s.closing, s.cut.text⟩

def Cursor.source (s : Cursor) : Text :=
  s.previous.flatMap Entry.source ++ s.current.source ++ s.cut.rest.getD []

def Cursor.completed (s : Cursor) : List Entry :=
  if s.cut.rest.isSome then s.previous ++ [s.current] else s.previous

def push (s : Cursor) (more : Text) : Cursor :=
  { s with cut := Tag.push s.closing s.cut more }

variable (prior : List Entry) (gap opening closing body : Text)

theorem source_exact :
    (start prior gap opening closing body).source =
      prior.flatMap Entry.source ++ gap ++ opening ++ body := by
  have cut := Tag.partition opening closing body
  simp only [start, Cursor.source, Cursor.current, Entry.source, append_assoc, cut]

theorem push_exact (more : Text) :
    push (start prior gap opening closing body) more =
      start prior gap opening closing (body ++ more) := by
  simp only [push, start, Tag.push_exact]

theorem every_prefix (chunks : List Text) (n : Nat) :
    (chunks.take n).foldl push (start prior gap opening closing body) =
      start prior gap opening closing (body ++ (chunks.take n).flatten) := by
  generalize chunks.take n = parts
  induction parts generalizing body with
  | nil => simp
  | cons more parts ih => rw [foldl_cons, push_exact, ih, flatten_cons, append_assoc]

/-- Only the hidden proper prefix and the incoming text enter the scan. -/
theorem open_step (more : Text) (nonempty : closing ≠ [])
    (live : (Tag.split closing body).rest = none) :
    let s := start prior gap opening closing body
    let input := s.cut.held ++ more
    let next := Tag.split closing input
    input.length < closing.length + more.length ∧
    (push s more).cut = ⟨s.cut.text ++ next.text, next.held, next.rest⟩ := by
  obtain ⟨pre, ne, _⟩ := Tag.held_prefix closing body nonempty
  have le := pre.length_le
  have lt : (Tag.split closing body).held.length < closing.length :=
    Nat.lt_of_le_of_ne le fun eq => ne (pre.eq_of_length eq)
  simp [push, start, Tag.push, live, lt]

private theorem prior_prefix (s : Cursor) : s.previous <+: s.completed := by
  by_cases done : s.cut.rest.isSome <;> simp [Cursor.completed, done]

/-- The cut advances past a tag only once its closing delimiter is complete. -/
theorem stable_prefix (s : Cursor) (more : Text) :
    s.completed <+: (push s more).completed := by
  cases eq : s.cut.rest with
  | none =>
    rw [show s.completed = s.previous by simp [Cursor.completed, eq]]
    exact prior_prefix (push s more)
  | some rest => simp [Cursor.completed, push, Cursor.current, Tag.push, Tag.Cut.raw, eq]

/-- Recognition supplies the next opening after the committed cut. The
previous tag's remainder is exactly the gap in front of the next one. -/
def beginNext (s : Cursor) (opening closing body : Text) : Cursor :=
  start s.completed (s.cut.rest.getD []) opening closing body

theorem begin_exact (s : Cursor) (done : s.cut.rest.isSome) :
    let next := beginNext s opening closing body
    next.source = s.source ++ opening ++ body ∧ s.completed <+: next.completed := by
  dsimp only [beginNext]
  constructor
  · rw [source_exact]
    simp [Cursor.completed, done, Cursor.source, flatMap_append, append_assoc]
  · exact prior_prefix (beginNext s opening closing body)

end Incremental.TagCursor
