import Incremental.Fence
import Incremental.LabelEnd
import Incremental.LogMarker
import Incremental.Normalize

/-!
# Is there any possible opener before a new closing bracket?

The source splits into the raw fields of stable top-level tokens and
the still-live tail. All offsets count normalized UTF-16 units. In this
model a label can start at any opening bracket, even an escaped one.
A closing bracket ends the label unless quoted by a pending backslash.
The caller still handles earlier pending titles and lexical state.
-/
namespace Incremental.MarkerPrefix

open List
open Normalize (Text whole endsCR strip)
open Fence (firstBracket trackBracket OpenLabel)
open MarkerOwnership (positions)

def absolute (total window i : Nat) := total - window + i

def absent (total : Nat) (first : Option Nat) (window : Text) (i : Nat) : Bool :=
  first.all fun j => absolute total window.length i ≤ j

private theorem has_opener {text : Text} {pending : Bool} (h : OpenLabel text pending) :
    91 ∈ text := by
  induction h <;> simp_all

/-- An opener later in this very write is too late for the marker. -/
theorem absent_safe (stable window : Text) (i : Nat) (valid : i ≤ window.length)
    (ok : absent (stable ++ window).length (firstBracket (stable ++ window)) window i = true)
    (pending : Bool) : ¬ OpenLabel (stable ++ window.take i) pending := by
  intro active
  have clean : 91 ∉ stable ++ window.take i := by
    apply (Fence.bracket_guard _ (window.drop i)).mp
    rw [length_append, length_take, Nat.min_eq_left valid, append_assoc, take_append_drop]
    simp only [absent, absolute, length_append, Nat.add_sub_cancel] at ok
    cases found : firstBracket (stable ++ window) with
    | none => trivial
    | some _ =>
      simpa [found, Fence.clearBefore] using ok
  exact clean (has_opener active)

-- Inspect the last bracket of one token. If it is a close, also
-- require a preceding unit within the same token and reject a slash.
private def finalClose : Text → Bool
  | [] => false
  | u :: back =>
    if u = 91 then false
    else if u = 93 then back.head?.any (· != 92)
    else finalClose back

private def closedRev : List Text → Bool
  | [] => false
  | raw :: earlier => finalClose raw.reverse || (!raw.contains 91 && closedRev earlier)

def closed (blocks : List Text) : Bool := closedRev blocks.reverse

private def Witness (src : Text) : Prop :=
  ∃ pre rest : Text, ∃ u : UInt16, u ≠ 92 ∧ 91 ∉ rest ∧ src = pre ++ [u, 93] ++ rest

private theorem extend {src : Text} (h : Witness src) (more : Text) (clean : 91 ∉ more) :
    Witness (src ++ more) := by
  obtain ⟨pre, rest, u, plain, noStart, rfl⟩ := h
  exact ⟨pre, rest ++ more, u, plain, by simp [noStart, clean], append_assoc ..⟩

private theorem token_witness (back : Text) (ok : finalClose back = true) :
    Witness back.reverse := by
  induction back with
  | nil => contradiction
  | cons u rest ih =>
    rw [finalClose] at ok
    split at ok
    · contradiction
    split at ok
    · subst u
      cases rest with
      | nil => contradiction
      | cons a more =>
        exact ⟨more.reverse, [], a, by simpa using ok, by simp, by simp⟩
    · rename_i notOpen _
      rw [reverse_cons]
      exact extend (ih ok) _ (by simp [Ne.symm notOpen])

private theorem blocks_witness (back : List Text) (ok : closedRev back = true) :
    Witness back.reverse.flatten := by
  induction back with
  | nil => contradiction
  | cons raw rest ih =>
    rw [reverse_cons, flatten_append, flatten_singleton]
    rcases Bool.or_eq_true_iff.mp ok with found | more
    · have w := token_witness raw.reverse found
      rw [reverse_reverse] at w
      obtain ⟨pre, after, u, plain, clean, rfl⟩ := w
      exact ⟨rest.reverse.flatten ++ pre, after, u, plain, clean, by simp⟩
    · obtain ⟨absentHere, earlier⟩ := Bool.and_eq_true_iff.mp more
      exact extend (ih earlier) raw (by simpa using absentHere)

/-- A witness may be several tokens before the cut. No intervening
token or unit of the tail before this marker can contain a new '['. -/
theorem closed_safe (blocks : List Text) (left : Text)
    (ok : closed blocks = true) (clean : 91 ∉ left) (pending : Bool) :
    ¬ OpenLabel (blocks.flatten ++ left) pending := by
  have found := blocks_witness blocks.reverse ok
  rw [reverse_reverse] at found
  obtain ⟨pre, after, u, plain, noStart, eq⟩ := extend found left clean
  rw [eq]
  exact Fence.closed_label_guard pre after u plain noStart pending

def delta (prior chunk : Text) : Text := whole (strip (endsCR prior) chunk)

/-- A split CRLF may emit no unit at all. The marker's absolute
position and the first '[' use the same normalized representation. -/
theorem normalized_offset (prior chunk stable tail : Text)
    (partition : whole prior = stable ++ tail) (i : Nat) :
    let window := tail ++ delta prior chunk
    let src := whole (prior ++ chunk)
    let offset := absolute src.length window.length i
    offset = stable.length + i ∧ src.take offset = stable ++ window.take i ∧
      trackBracket (firstBracket (whole prior)) (whole prior).length (delta prior chunk) =
        firstBracket src := by
  dsimp only
  rw [Fence.bracket_append, Normalize.whole_append, partition, append_assoc]
  simp only [delta, absolute, length_append, Nat.add_sub_cancel, take_length_add_append]
  simp [append_assoc]

theorem split_offset (prior chunk stable tail : Text)
    (partition : whole prior = stable ++ tail)
    (last : tail.getLast? = some 93) (first : (delta prior chunk).head? = some 58) :
    let window := tail ++ delta prior chunk
    tail.length - 1 ∈ positions window ∧
      absolute (whole (prior ++ chunk)).length window.length (tail.length - 1) =
        (whole prior).length - 1 := by
  dsimp only
  constructor
  · obtain ⟨before, rfl⟩ := getLast?_eq_some_iff.mp last
    obtain ⟨after, h⟩ := head?_eq_some_iff.mp first
    rw [h]
    simp [positions]
  · rw [(normalized_offset prior chunk stable tail partition (tail.length - 1)).1, partition]
    obtain ⟨before, rfl⟩ := getLast?_eq_some_iff.mp last
    simp

/-- The colon must be in the new normalized chunk. The marker can
start in the last unit of the old tail. Other markers are independent. -/
def detect (blocks : List Text) (tail chunk : Text) : Bool :=
  let window := tail ++ chunk
  let src := blocks.flatten ++ window
  (positions window).any fun i =>
    tail.length ≤ i + 1 && LabelEnd.endsLabel (window.take i) &&
    !absent src.length (firstBracket src) window i &&
    !(closed blocks && !(window.take i).contains 91) &&
    !LogMarker.boundedReject window i

/-- A genuine definition must have a possible label, a global opener
and a possible destination at the very same marker. -/
theorem detect_new (blocks : List Text) (tail chunk : Text) (i : Nat)
    (hit : i ∈ positions (tail ++ chunk)) (newColon : tail.length ≤ i + 1)
    (possible : LabelEnd.Possible ((tail ++ chunk).take i))
    (active : OpenLabel (blocks.flatten ++ (tail ++ chunk).take i) false)
    (destination : ∃ more, LogMarker.Possible (((tail ++ chunk) ++ more).drop (i + 2))) :
    detect blocks tail chunk = true := by
  have valid := List.mem_range.mp (List.mem_filter.mp hit).1
  apply List.any_eq_true.mpr
  refine ⟨i, hit, ?_⟩
  simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true']
  refine ⟨⟨⟨⟨newColon, LabelEnd.ends_complete _ possible⟩, ?_⟩, ?_⟩, ?_⟩
  · exact Bool.eq_false_iff.mpr fun h =>
      absent_safe blocks.flatten _ i (Nat.le_of_lt valid) h false active
  · apply Bool.eq_false_iff.mpr
    intro both
    obtain ⟨ok, clean⟩ := Bool.and_eq_true_iff.mp both
    exact closed_safe blocks _ ok (by simpa using clean) false active
  · obtain ⟨more, ok⟩ := destination
    exact Bool.eq_false_iff.mpr fun h => LogMarker.bounded_no_definition _ more i hit h ok

end Incremental.MarkerPrefix
