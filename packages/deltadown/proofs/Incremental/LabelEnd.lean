import Incremental.MarkerOwnership

/-!
# Detecting a candidate reference label at a new or existing marker

Inputs are normalized UTF-16 units. The caller supplies a tail beginning
at a fresh line and the correct previous trailing-bracket bit. Container
stripping must preserve occurrences of brackets and escapes. The only
units it may remove before a label on its opening line are whitespace and
container punctuation. This deliberately permits more than Marked does.
No assumption about the destination or a future title is needed.
-/
namespace Incremental.LabelEnd

open CodeLabels (Text)
open MarkerOwnership (positions)

-- ECMAScript whitespace, container punctuation and decimal digits.
def allowed (u : UInt16) : Bool :=
  (9 ≤ u && u ≤ 13) || (0x2000 ≤ u && u ≤ 0x200a) || (48 ≤ u && u ≤ 57) ||
    [32, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000, 0xfeff,
     62, 42, 43, 45, 46, 41].contains u

-- Both searches run backwards from immediately before the tested unit.
/-- Nothing else stands between here and the start of the line. -/
def margin : Text → Bool
  | [] => true
  | u :: rest => u == 10 || (allowed u && margin rest)

private def nearest : Text → Bool
  | [] => true
  | u :: rest =>
    if u = 91 ∨ u = 93 then rest.head? == some 92 || (u == 91 && margin rest)
    else nearest rest

def endsLabel (left : Text) : Bool :=
  left.getLast? == some 92 || nearest left.reverse

/-- A forward grammar. The body can continue a label opened before
this tail. A backslash quotes the next unit, including either bracket. -/
inductive Body : Text → Prop where
  | empty : Body []
  | plain {u : UInt16} {rest : Text} :
    u ≠ 91 → u ≠ 93 → u ≠ 92 → Body rest → Body (u :: rest)
  | escaped {u : UInt16} {rest : Text} : Body rest → Body (92 :: u :: rest)

def Possible (left : Text) : Prop :=
  Body left ∨ ∃ prior indent body : Text,
    (prior = [] ∨ prior.getLast? = some 10) ∧
    (∀ u ∈ indent, allowed u = true) ∧ Body body ∧
    left = prior ++ indent ++ [91] ++ body

private theorem body_search (body : Text) (valid : Body body)
    (acc : Text) (initial : nearest acc = true) :
    nearest (body.reverse ++ acc) = true := by
  induction valid generalizing acc with
  | empty => exact initial
  | plain notOpen notClose _ _ ih =>
    simp only [List.reverse_cons, List.append_assoc, List.singleton_append]
    apply ih
    simp [nearest, notOpen, notClose, initial]
  | @escaped u rest _ ih =>
    simp only [List.reverse_cons, List.append_assoc, List.singleton_append]
    apply ih
    by_cases bracket : u = 91 ∨ u = 93 <;> simp [nearest, bracket, initial]

theorem margin_append (indent prior : Text)
    (valid : ∀ u ∈ indent, allowed u = true) (start : margin prior = true) :
    margin (indent ++ prior) = true := by
  induction indent with
  | nil => exact start
  | cons u rest ih =>
    have ok := valid u (by simp)
    have more := ih (fun x mem => valid x (by simp [mem]))
    simp [margin, ok, more]

theorem ends_complete (left : Text) (possible : Possible left) :
    endsLabel left = true := by
  apply Bool.or_eq_true_iff.mpr
  right
  rcases possible with body | ⟨prior, indent, body, start, valid, label, rfl⟩
  · simpa using body_search left body [] rfl
  rw [List.reverse_append]
  apply body_search _ label
  have base : margin prior.reverse = true := by
    rcases start with rfl | last
    · rfl
    · obtain ⟨xs, rfl⟩ := List.getLast?_eq_some_iff.mp last
      simp [margin]
  have ok := margin_append indent.reverse _ (by simpa using valid) base
  simp [nearest, ok]

/-- Covers both scanning back to the last candidate and inspecting one
token's source interval. The left context always starts at the tail. -/
def inRange (src : Text) (lo hi : Nat) : Bool :=
  (positions src).any fun i => lo ≤ i && i < hi && endsLabel (src.take i)

theorem range_safe (src : Text) (lo hi : Nat) (miss : inRange src lo hi = false)
    (i : Nat) (hit : i ∈ positions src) (lower : lo ≤ i) (upper : i < hi) :
    ¬ Possible (src.take i) := by
  intro possible
  have found : inRange src lo hi = true :=
    List.any_eq_true.mpr ⟨i, hit, by simp [lower, upper, ends_complete _ possible]⟩
  simp [miss] at found

def detect (tail chunk : Text) : Bool :=
  let split := tail.getLast? == some 93 && chunk.head? == some 58
  let src := tail ++ chunk
  (split || !(positions chunk).isEmpty) &&
    inRange src (tail.length - (if split then 1 else 0)) src.length

/-- A newly visible colon is at or after the old length. If exactly
at that length, scanning must include the final unit of the old tail. -/
theorem detect_new (tail chunk : Text) (i : Nat)
    (hit : i ∈ positions (tail ++ chunk)) (newColon : tail.length ≤ i + 1)
    (possible : Possible ((tail ++ chunk).take i)) : detect tail chunk = true := by
  have atPos := hit
  simp only [positions, List.mem_filter, List.mem_range, Bool.and_eq_true, beq_iff_eq] at atPos
  obtain ⟨lt, close, colon⟩ := atPos
  let split := tail.getLast? == some 93 && chunk.head? == some 58
  have either : (split = true ∧ tail.length = i + 1) ∨
      (i - tail.length ∈ positions chunk ∧ tail.length ≤ i) := by
    by_cases inside : i < tail.length
    · left
      have eq : tail.length = i + 1 := by omega
      rw [List.getElem?_append_left inside] at close
      rw [List.getElem?_append_right newColon, ← eq, Nat.sub_self] at colon
      refine ⟨?_, eq⟩
      simp only [split, Bool.and_eq_true, beq_iff_eq, List.getLast?_eq_getElem?,
        List.head?_eq_getElem?, eq, Nat.add_sub_cancel]
      exact ⟨close, colon⟩
    · right
      have late : tail.length ≤ i := by omega
      refine ⟨?_, late⟩
      rw [List.getElem?_append_right late] at close
      rw [List.getElem?_append_right newColon,
        show i + 1 - tail.length = i - tail.length + 1 by omega] at colon
      rw [List.length_append] at lt
      simp [positions, close, colon]
      omega
  have scan : (split || !(positions chunk).isEmpty) = true := by
    rcases either with ⟨yes, _⟩ | ⟨mem, _⟩
    · simp [yes]
    · simp [List.ne_nil_of_mem mem]
  have lower : tail.length - (if split then 1 else 0) ≤ i := by
    rcases either with ⟨yes, eq⟩ | ⟨_, le⟩
    · simp [yes, eq]
    · omega
  exact Bool.and_eq_true_iff.mpr ⟨scan, List.any_eq_true.mpr
    ⟨i, hit, by
      simp only [split, Bool.and_eq_true, decide_eq_true_eq] at lower ⊢
      exact ⟨⟨lower, lt⟩, ends_complete _ possible⟩⟩⟩

end Incremental.LabelEnd
