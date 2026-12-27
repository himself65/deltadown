import Std

/-!
# Withdrawing an inline cut under CJK emphasis

The current block, including any list marker and trailing spaces, survives
separately from the provisional inline cursor. The caller has normalized
line endings and established the block boundary and cursor kind. Under
CJK emphasis an underscore may open beside punctuation and a variation
selector may make the tokenizer look behind the retained cut.

The block branch passes the whole current block to ordinary processing.
That processing may still use its own list, block or inline shortcuts.
The model covers selection and input preservation. Marked grammar, cursor
classification and correctness of unguarded continuations remain external.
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

def hazard (u : UInt16) : Bool :=
  u == 95 || (0xfe00 ≤ u && u ≤ 0xfe0f)

def withdraw (enabled : Bool) (s : Cursor) (chunk : Text) : Bool :=
  enabled && sensitive s.kind && (s.tail.any hazard || chunk.any hazard)

inductive Plan where
  | block (input : Text)
  | resume (input : Text)
  deriving DecidableEq

def plan (enabled : Bool) (s : Cursor) (chunk : Text) : Plan :=
  if withdraw enabled s chunk then .block (s.tail ++ chunk)
  else .resume (s.pending ++ chunk)

variable {enabled : Bool} {s : Cursor} {chunk : Text}

/-- Scanning tail and delta separately also catches hazards before the
old cut. An occurrence at either edge of the write is sufficient. -/
theorem withdraw_iff :
    withdraw enabled s chunk ↔ enabled ∧ (s.kind = .inline ∨ s.kind = .list) ∧
      ∃ u ∈ s.tail ++ chunk, u = 95 ∨ 0xfe00 ≤ u ∧ u ≤ 0xfe0f := by
  rw [withdraw, ← List.any_append]
  cases eq : s.kind <;> simp [-List.any_append, sensitive, List.any_eq_true, hazard]

/-- A visible hazard discards the entire inline cursor, including any
chosen split inside a text token. The pending input alone is insufficient. -/
theorem discard_cut (active : enabled) (kind : s.kind = .inline ∨ s.kind = .list)
    {u : UInt16} (atRisk : u ∈ s.tail ++ chunk)
    (hit : u = 95 ∨ 0xfe00 ≤ u ∧ u ≤ 0xfe0f) :
    plan enabled s chunk = .block (s.tail ++ chunk) := by
  have drop := withdraw_iff.mpr ⟨active, kind, u, atRisk, hit⟩
  simp [plan, drop]

/-- A different previous split cannot alter replay of the same block. -/
theorem replay_independent {other : Cursor} (drop : withdraw enabled s chunk)
    (kind : other.kind = s.kind) (same : other.tail = s.tail) :
    plan enabled other chunk = .block (s.tail ++ chunk) := by
  have also : withdraw enabled other chunk := by
    simpa [withdraw, same, kind] using drop
  simp [plan, also, same]

/-- The continuation may rebuild text tokens or decline its own fast path.
Only cases in which this guard survives need its ordinary correctness law. -/
theorem resolve_correct {α : Type} (block resume : Text → α)
    (valid : withdraw enabled s chunk = false →
      resume (s.pending ++ chunk) = block (s.tail ++ chunk)) :
    (match plan enabled s chunk with
      | .block src => block src
      | .resume src => resume src) = block (s.tail ++ chunk) := by
  cases eq : withdraw enabled s chunk with
  | true => simp [plan, eq]
  | false => simpa [plan, eq] using valid eq

end Incremental.Dialect
