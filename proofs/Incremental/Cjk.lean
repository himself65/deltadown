import Std

/-!
# A no-space cut before an observed BMP letter

The caller supplies the offset after an already tokenized, self-contained
span in neutral inline state, with earlier masks checked and no inherited
definitions. The UTF-16 range test excludes punctuation, combining marks,
surrogates and the Yijing symbols between the two Han ranges.

Only ASCII patterns (email addresses and URL introducers) are covered by
the crossing lemma. An existing URL can include non-ASCII path characters.
A URL token is never itself an eligible left span here. Delimiter flanking,
mask stability and a fresh restart after the span are grammar assumptions.
-/
namespace Incremental.Cjk

open List
abbrev Text := List UInt16

inductive Kind where
  | strong | em | del | codespan | other
  deriving DecidableEq

def allowed : Kind → Bool
  | .strong | .em | .del | .codespan => true
  | .other => false

def letter (u : UInt16) : Bool :=
  let n := u.toNat
  (0x3041 ≤ n && n ≤ 0x3096) || (0x30a1 ≤ n && n ≤ 0x30fa) ||
  (0x3400 ≤ n && n ≤ 0x4dbf) || (0x4e00 ≤ n && n ≤ 0x9fff) ||
  (0xac00 ≤ n && n ≤ 0xd7a3)

def accept (kind : Kind) (contained : Bool) (src : Text) (offset : Nat) : Bool :=
  allowed kind && contained && src[offset]?.any letter

variable {kind : Kind} {contained : Bool} {src : Text} {offset : Nat}

/-- The first suffix unit is present before the next write and stays
at the same offset. Neither side can split a surrogate pair there. -/
theorem partition (ok : accept kind contained src offset = true) (delta : Text) :
    (src.take offset).length = offset ∧
    src.take offset ++ (src.drop offset ++ delta) = src ++ delta ∧
    ∃ u, src[offset]? = some u ∧ (src.drop offset ++ delta).head? = some u ∧
      letter u ∧ 127 < u.toNat ∧ u.toNat < 0xd800 := by
  obtain ⟨u, atCut, valid⟩ := (Option.any_eq_true _ _).mp (Bool.and_eq_true_iff.mp ok).2
  obtain ⟨lt, _⟩ := List.getElem?_eq_some_iff.mp atCut
  refine ⟨by simp [Nat.min_eq_left (Nat.le_of_lt lt)],
    by rw [← append_assoc, take_append_drop], u, atCut, ?_, valid, ?_⟩
  · rw [head?_append, head?_drop, atCut]
    rfl
  · simp only [letter, Bool.and_eq_true, Bool.or_eq_true_iff, decide_eq_true_eq] at valid
    omega

def AsciiCrossing (suffix : Text) : Prop :=
  ∃ left right : Text, left ≠ [] ∧ right ≠ [] ∧ right <+: suffix ∧
    ∀ c ∈ left ++ right, c.toNat ≤ 127

theorem ascii_barrier (ok : accept kind contained src offset = true) (delta : Text) :
    ¬ AsciiCrossing (src.drop offset ++ delta) := by
  obtain ⟨u, _, head, _, high, _⟩ := (partition ok delta).2.2
  rintro ⟨left, right, _, nonempty, ⟨rest, eq⟩, ascii⟩
  cases right with
  | nil => contradiction
  | cons v tail =>
    rw [← eq] at head
    have same : v = u := Option.some.inj head
    exact Nat.not_le_of_lt high (ascii u (by simp [same]))

variable {α : Type} (lex : Text → List α)

/-- At the same observed letter, a self-contained span keeps its
flanking and leaves a neutral state. This is a local Marked obligation,
including exclusion of a URL or a mask starting before the span. -/
def Restart (kind : Kind) (contained : Bool) (fixed : Text) (observed : Option UInt16)
    (kept : List α) : Prop :=
  ∀ u rest, observed = some u → allowed kind → contained → letter u →
    ¬ AsciiCrossing (u :: rest) →
    lex (fixed ++ u :: rest) = kept ++ lex (u :: rest)

def Stable (raw pending : Text) (kept : List α) : Prop :=
  ∀ delta, lex (raw ++ delta) = kept ++ lex (pending ++ delta)

theorem append_correct {kept : List α} (ok : accept kind contained src offset = true)
    (restart : Restart lex kind contained (src.take offset) src[offset]? kept) :
    Stable lex src (src.drop offset) kept := by
  intro delta
  obtain ⟨_, raw, u, atCut, head, valid, _⟩ := partition ok delta
  obtain ⟨rest, suffix⟩ := head?_eq_some_iff.mp head
  obtain ⟨kindOk, self⟩ := Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1
  have clear := ascii_barrier ok delta
  rw [← raw, suffix]
  rw [suffix] at clear
  exact restart _ _ atCut kindOk self valid clear

/-- A second cut is relative to the re-lexed suffix. Concatenating
the two retained token prefixes loses neither new nor old text. -/
theorem advance_correct {raw pending delta live : Text} {kept more : List α}
    (old : Stable lex raw pending kept) (next : Stable lex (pending ++ delta) live more) :
    Stable lex (raw ++ delta) live (kept ++ more) := by
  intro future
  rw [append_assoc, old, ← append_assoc pending, next, append_assoc]

end Incremental.Cjk
