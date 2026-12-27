import Std

/-!
# Choosing an inline cut under CJK emphasis

The current block, including any list marker and trailing spaces, survives
separately from the provisional inline cursor. The caller has normalized
line endings and established the block boundary and cursor kind. Under
CJK emphasis an underscore in settled prose may still open beside
punctuation, and the tokenizer looks behind a variation selector.

A cursor with either hazard is never created. The block branch then passes
the whole current block to ordinary processing. Any other cursor survives,
whatever later writes add to its pending text. Completed tags settle as
atoms, so their contents are not prose here. Marked grammar, cursor
classification and correctness of the continuations remain external.
-/
namespace Incremental.Dialect

abbrev Text := List UInt16

inductive Kind where
  | inline | list | fence | other
  deriving DecidableEq

def sensitive : Kind → Bool
  | .inline | .list => true
  | .fence | .other => false

structure Cursor where
  kind : Kind
  prior : Text
  pending : Text

def Cursor.tail (s : Cursor) := s.prior ++ s.pending

def Cursor.append (s : Cursor) (chunk : Text) : Cursor :=
  { s with pending := s.pending ++ chunk }

/-- The full-width marks after which a word can start without a space. -/
def wide (u : UInt16) : Bool :=
  [0x3001, 0x3002, 0x300a, 0x300b, 0xff01, 0xff08, 0xff09, 0xff0c, 0xff1a,
    0xff1b, 0xff1f, 0x201c, 0x201d].contains u

def selector (u : UInt16) : Bool := 0xfe00 ≤ u && u ≤ 0xfe0f

/-- The cut separates a selector from the mark that it modifies. -/
def Cursor.splits (s : Cursor) : Bool :=
  s.prior.getLast?.any wide && s.pending.head?.any selector

/-- Only the CJK rules reopen an underscore. A cut before a selector is
refused under either setting, which costs a stock stream nothing in practice. -/
def reject (enabled : Bool) (s : Cursor) : Bool :=
  sensitive s.kind && (s.splits || enabled && s.prior.any (· == 95))

inductive Plan where
  | block (input : Text)
  | resume (input : Text)
  deriving DecidableEq

def plan (enabled : Bool) (s : Cursor) (chunk : Text) : Plan :=
  if reject enabled s then .block (s.tail ++ chunk)
  else .resume (s.pending ++ chunk)

variable {enabled : Bool} {s : Cursor} {chunk : Text}

theorem reject_iff :
    reject enabled s ↔ (s.kind = .inline ∨ s.kind = .list) ∧
      (s.splits ∨ enabled ∧ 95 ∈ s.prior) := by
  cases eq : s.kind <;> simp [reject, sensitive, eq]

/-- An underscore in settled prose discards the entire inline cursor.
The pending input alone is insufficient. -/
theorem discard_cut (active : enabled) (kind : s.kind = .inline ∨ s.kind = .list)
    (hit : 95 ∈ s.prior) : plan enabled s chunk = .block (s.tail ++ chunk) := by
  have drop := reject_iff.mpr ⟨kind, .inr ⟨active, hit⟩⟩
  simp [plan, drop]

/-- Later text never revisits the decision, not even an underscore or a
selector in it. A cut at a mark always has a first pending unit. -/
theorem append_keeps (some : s.pending ≠ []) :
    reject enabled (s.append chunk) = reject enabled s := by
  cases eq : s.pending with
  | nil => exact absurd eq some
  | cons u rest => simp [reject, Cursor.splits, Cursor.append, eq]

/-- Any sequence of later writes resumes from the same cut. -/
theorem resume_all (keep : reject enabled s = false) (some : s.pending ≠ [])
    (next : Text) : plan enabled (s.append chunk) next =
      .resume (s.pending ++ chunk ++ next) := by
  rw [plan, append_keeps some, keep]
  rfl

/-- The continuation may rebuild text tokens or decline its own fast path.
Only cursors that this guard admits need its ordinary correctness law. -/
theorem resolve_correct {α : Type} (block resume : Text → α)
    (valid : reject enabled s = false →
      resume (s.pending ++ chunk) = block (s.tail ++ chunk)) :
    (match plan enabled s chunk with
      | .block src => block src
      | .resume src => resume src) = block (s.tail ++ chunk) := by
  cases eq : reject enabled s with
  | true => simp [plan, eq]
  | false => simpa [plan, eq] using valid eq

end Incremental.Dialect
