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

/-!
# A complete neighbour after a self-contained inline span

This second layer leaves the BMP-letter rule above intact. It also admits
a complete surrogate pair, ordinary punctuation and other observed units.
The caller certifies that the span is self-contained, is not a bare URL,
and that masks and earlier delimiters are stable. The email lemma concerns
the bare ASCII address alphabet. It cannot rule out an existing URL path.
-/
namespace Incremental.Settles

open Cjk (Text Stable)

private def high (u : UInt16) : Bool := 0xd800 ≤ u && u ≤ 0xdbff
private def low (u : UInt16) : Bool := 0xdc00 ≤ u && u ≤ 0xdfff

-- ECMAScript white space and line terminators, plus unsettled openers.
private def blocked (u : UInt16) : Bool :=
  ([9, 10, 11, 12, 13, 32, 160, 0x1680, 0x2028, 0x2029, 0x202f,
    0x205f, 0x3000, 0xfeff, 92, 96, 91, 42, 95, 126, 60] : Text).contains u ||
    (0x2000 ≤ u && u ≤ 0x200a)

def scalar : Text → Option Text
  | [] => none
  | u :: rest =>
    if high u then
      match rest with
      | v :: _ => if low v then some [u, v] else none
      | [] => none
    else if low u || blocked u then none else some [u]

/-- Punctuation followed by a space already supplies a complete scalar.
A line feed needs the first visible character of the next line. -/
def observe (xs : Text) : Option Text :=
  match xs with
  | [] => none
  | u :: tail => if u == 32 then some [32] else
    if u == 10 then (scalar tail).map (10 :: ·) else scalar xs

def email (u : UInt16) : Bool :=
  (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122) || (48 ≤ u && u ≤ 57) ||
    ([46, 95, 43, 45, 64] : Text).contains u

def accept (contained : Bool) (left right : Text) : Bool :=
  contained && (observe right).isSome &&
    !(left.getLast?.any email && right.head?.any email)

/-- The new rule retains every original BMP-letter cut. -/
theorem includes_cjk {kind : Cjk.Kind} {contained : Bool} {src : Text} {offset : Nat}
    (old : Cjk.accept kind contained src offset) :
    accept contained (src.take offset) (src.drop offset) := by
  obtain ⟨_, _, u, _, head, letter, highAscii, below⟩ := Cjk.partition old []
  rw [List.append_nil] at head
  obtain ⟨tail, eq⟩ := List.head?_eq_some_iff.mp head
  have self := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp old).1).2
  have valid : 0x3041 ≤ u.toNat := by
    simp only [Cjk.letter, Bool.and_eq_true, Bool.or_eq_true_iff, decide_eq_true_eq] at letter
    omega
  have properties : u ≠ 32 ∧ u ≠ 10 ∧ high u = false ∧ low u = false ∧
      blocked u = false ∧ email u = false := by
    simp [high, low, blocked, email]
    simp only [← UInt16.toNat_inj, UInt16.le_iff_toNat_le, UInt16.lt_iff_toNat_lt]
    simp only [UInt16.reduceToNat]
    omega
  obtain ⟨sp, lf, hi, lo, ok, noEmail⟩ := properties
  simp [accept, eq, self, sp, lf, observe, scalar, hi, lo, ok, noEmail]

private theorem scalar_stable {xs seen : Text} (ok : scalar xs = some seen) (delta : Text) :
    seen ≠ [] ∧ seen <+: xs ∧ scalar (xs ++ delta) = some seen := by
  cases xs with
  | nil => contradiction
  | cons u tail =>
    by_cases h : high u
    · cases tail with
      | nil => simp [scalar, h] at ok
      | cons v rest =>
        by_cases l : low v
        · simp [scalar, h, l] at ok
          subst seen
          exact ⟨by simp, ⟨rest, rfl⟩, by simp [scalar, h, l]⟩
        · simp [scalar, h, l] at ok
    · by_cases b : low u || blocked u
      · simp [scalar, h, b] at ok
      · simp [scalar, h, b] at ok
        subst seen
        exact ⟨by simp, ⟨tail, rfl⟩, by simp [scalar, h, b]⟩

theorem observe_stable {xs seen : Text} (ok : observe xs = some seen) (delta : Text) :
    seen ≠ [] ∧ seen <+: xs ∧ observe (xs ++ delta) = some seen := by
  cases xs with
  | nil => contradiction
  | cons u tail =>
    by_cases sp : u = 32
    · subst u
      simp [observe] at ok
      subst seen
      exact ⟨by simp, ⟨tail, rfl⟩, rfl⟩
    by_cases lf : u = 10
    · subst u
      simp [observe] at ok
      obtain ⟨units, eq, rfl⟩ := ok
      obtain ⟨_, ⟨rest, rfl⟩, next⟩ := scalar_stable eq delta
      exact ⟨by simp, ⟨rest, rfl⟩, by simpa [observe] using next⟩
    · simp [observe, sp, lf] at ok
      obtain ⟨ne, pre, stable⟩ := scalar_stable ok delta
      exact ⟨ne, pre, by simpa [observe, sp, lf] using stable⟩

def EmailCrossing (left right : Text) : Prop :=
  ∃ l r : Text, l ≠ [] ∧ r ≠ [] ∧ l <:+ left ∧ r <+: right ∧
    ∀ u ∈ l ++ r, email u

variable {contained : Bool} {left right : Text}

/-- An underscore can close emphasis and also be part of a GFM address.
A complete neighbour alone would let an email swallow a retained span. -/
theorem email_barrier (ok : accept contained left right) (delta : Text) :
    ¬ EmailCrossing left (right ++ delta) := by
  obtain ⟨both, safe⟩ := Bool.and_eq_true_iff.mp ok
  have nonempty : right ≠ [] := by
    intro eq
    simp [eq, observe] at both
  rintro ⟨l, r, lne, rne, ⟨pre, eq₁⟩, ⟨post, eq₂⟩, all⟩
  have x : left.getLast?.any email := by
    rw [← eq₁, List.getLast?_append, List.getLast?_eq_some_getLast lne]
    exact all _ (List.mem_append_left _ (List.getLast_mem lne))
  have y : right.head?.any email := by
    have h : (right ++ delta).head? = right.head? := by
      rw [List.head?_append, List.head?_eq_some_head nonempty]
      rfl
    rw [← h, ← eq₂, List.head?_append, List.head?_eq_some_head rne]
    exact all _ (List.mem_append_right _ (List.head_mem rne))
  simp [x, y] at safe

/-- The local grammar obligation remains explicit. Every accepted right
witness survives future writes, and a bare address cannot cross this cut. -/
theorem append_correct {α : Type} (lex : Text → List α) (kept : List α)
    (ok : accept contained left right)
    (restart : ∀ seen suffix, observe right = some seen → observe suffix = some seen →
      contained → ¬ EmailCrossing left suffix → lex (left ++ suffix) = kept ++ lex suffix) :
    Stable lex (left ++ right) right kept := by
  obtain ⟨self, present⟩ := Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1
  obtain ⟨seen, hit⟩ := Option.isSome_iff_exists.mp present
  intro delta
  rw [List.append_assoc]
  exact restart seen _ hit (observe_stable hit delta).2.2 self (email_barrier ok delta)

end Incremental.Settles
