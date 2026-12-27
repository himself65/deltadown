import Incremental.CodeLabels

/-!
# Reference markers under lists

The input is normalized UTF-16. Each occurrence is identified by its
closing bracket's offset, even when two code lines are identical. Marked
supplies the block tree. A source map accounts for stripped indentation.
Only the proof uses this map. The runtime compares the two counts.

A stable cut, a fresh boundary (no inherited escape), accurate source
maps and the opacity of fenced bodies are caller obligations. Pending
titles need an independent check, even when every label is local.
-/
namespace Incremental.MarkerOwnership

open CodeLabels

-- The pair cannot overlap another copy of itself.
def positions (raw : Text) : List Nat :=
  (List.range raw.length).filter fun i => raw[i]? == some 93 && raw[i + 1]? == some 58

structure Code where
  raw : Text
  indented : Bool
  origin : Nat → Nat

inductive Tree where
  | code (block : Code)
  | list (children : List Tree)
  | other

/-- Children of all list items in source order. A non-list container
such as a block quote stops traversal, regardless of its descendants. -/
def visited : Tree → List Code
  | .list children => children.flatMap visited
  | .code c => [c]
  | .other => []

/-- One occurrence on the opener disqualifies the entire token. -/
def eligible (c : Code) : Bool :=
  !c.indented && c.raw.contains 10 &&
    (positions c.raw).all fun i => c.raw.idxOf 10 < i

def claimed (tree : Tree) : List Nat :=
  (visited tree).flatMap fun c => if eligible c then (positions c.raw).map c.origin else []

/-- The executable count does not construct source maps. -/
def fencedMarkers (tree : Tree) : Nat :=
  ((visited tree).map fun c => if eligible c then (positions c.raw).length else 0).sum

theorem claimed_length (tree : Tree) : (claimed tree).length = fencedMarkers tree := by
  rw [claimed, List.length_flatMap, fencedMarkers]
  congr 2
  funext c
  split <;> simp

def accept (raw : Text) (tree : Tree) : Bool :=
  check ⟨false, false⟩ raw && fencedMarkers tree == (positions raw).length

/-- A submultiset of actual source offsets. In particular, two children
cannot both claim the same occurrence and hide an unrelated marker. -/
def Faithful (raw : Text) (tree : Tree) : Prop :=
  ∃ outside, (claimed tree ++ outside).Perm (positions raw)

theorem all_owned (raw : Text) (tree : Tree)
    (origin : Faithful raw tree) (ok : accept raw tree = true) :
    (claimed tree).Perm (positions raw) := by
  obtain ⟨outside, partition⟩ := origin
  have size := partition.length_eq
  rw [List.length_append, claimed_length] at size
  have count := beq_iff_eq.mp (Bool.and_eq_true _ _ ▸ ok).2
  have empty : outside = [] := List.eq_nil_of_length_eq_zero (by omega)
  simpa [empty] using partition

def InBody (tree : Tree) (i : Nat) : Prop :=
  ∃ c ∈ visited tree, c.indented = false ∧ 10 ∈ c.raw ∧
    ∃ j ∈ positions c.raw, c.raw.idxOf 10 < j ∧ c.origin j = i

theorem after_opener (raw : Text) (tree : Tree)
    (origin : Faithful raw tree) (ok : accept raw tree = true) :
    ∀ i ∈ positions raw, InBody tree i := by
  intro i hit
  have found := (all_owned raw tree origin ok).mem_iff.mpr hit
  obtain ⟨c, seen, mapped⟩ := List.mem_flatMap.mp found
  split at mapped
  · rename_i valid
    simp only [eligible, Bool.and_eq_true, Bool.not_eq_true', List.contains_iff_mem,
      List.all_eq_true, decide_eq_true_eq] at valid
    obtain ⟨j, mem, eq⟩ := List.mem_map.mp mapped
    exact ⟨c, seen, valid.1.1, valid.1.2, j, mem, valid.2 j mem, eq⟩
  · contradiction

/-- At a stable list, no earlier label can consume one of these markers.
Nor can one start a new definition inside an opaque body. The caller
must also inspect all other blocks and markers after the cut. -/
theorem resume_safe (raw : Text) (tree : Tree) (pendingTitle : Prop)
    (defines : Nat → Prop) (titles : ¬ pendingTitle)
    (bodyLaw : ¬ pendingTitle → ∀ i, InBody tree i → ¬ defines i)
    (origin : Faithful raw tree) (ok : accept raw tree = true) :
    safe (some false) raw ∧ ∀ i ∈ positions raw, ¬ defines i := by
  have localCheck := (Bool.and_eq_true _ _ ▸ ok).1
  exact ⟨local_markers raw localCheck, fun i hit =>
    bodyLaw titles i (after_opener raw tree origin ok i hit)⟩

/-- A second use of the local-label guard: a re-lexed tail need not be
code. Here only an earlier label crossing the cut is at issue. -/
def firstOpener : Bool → Text → Bool
  | _, [] => false
  | fresh, u :: rest =>
    (fresh && u == 91) || (!marker u rest && firstOpener (u == 10) rest)

def keepPrefix (raw : Text) : Bool :=
  firstOpener true raw || check ⟨false, false⟩ raw

private theorem inactive (raw : Text) : safe none raw := by
  induction raw <;> simp [safe, consume, *]

private theorem first_safe (raw : Text) (fresh : Bool) (prior : Option Bool)
    (boundary : fresh = true → prior ≠ some true)
    (hit : firstOpener fresh raw = true) : safe prior raw := by
  induction raw generalizing fresh prior with
  | nil => trivial
  | cons u rest ih =>
    simp only [firstOpener, Bool.or_eq_true_iff, Bool.and_eq_true, beq_iff_eq,
      Bool.not_eq_true'] at hit
    rcases hit with ⟨newline, rfl⟩ | ⟨miss, later⟩
    · have unescaped := boundary newline
      cases prior with
      | none => exact inactive _
      | some quoted =>
        cases quoted
        · simp [safe, marker, consume, inactive]
        · contradiction
    · rw [safe]
      refine ⟨by simp [miss], ih _ _ ?_ later⟩
      intro lf
      have eq : u = 10 := by simpa using lf
      subst u
      rcases prior with _ | (_ | _) <;> decide

-- When no marker is present, check succeeds independently of the
-- opener, so finding a later line opener has no observable effect.
theorem tail_safe (raw : Text) (ok : keepPrefix raw = true) :
    safe (some false) raw := by
  rcases Bool.or_eq_true_iff.mp ok with first | localCheck
  · exact first_safe raw true _ (by simp) first
  · exact local_markers raw localCheck

/- A confirmed sibling cut inside a re-lexed tail. The outer cut
follows at least one stable token. Both cuts follow an unescaped LF.
The caller checks the list shape, task and anchor exclusions, and mode
or promotion rules separately. A dictionary is represented by its
entries. The proof never depends on their type or enumeration order. -/
variable {α : Type}

/-- An absent marker has JS index -1, so it cannot satisfy the guard.
Otherwise the first index is at least the cut iff all indices are. -/
def siblingProbe (kept suffix : Text) (inherited : Bool) (old : List α) : Bool :=
  let hits := positions (kept ++ suffix)
  keepPrefix (kept ++ suffix) && !inherited && old.isEmpty &&
    !hits.isEmpty && hits.all (fun i => kept.length ≤ i) && check ⟨false, false⟩ suffix

def siblingJoin (kept suffix : Text) (inherited : Bool) (old fresh : List α) : Bool :=
  siblingProbe kept suffix inherited old && fresh.isEmpty

theorem sibling_safe (kept suffix : Text) (inherited : Bool) (old fresh : List α)
    (ok : siblingJoin kept suffix inherited old fresh = true) :
    positions kept = [] ∧ safe (some false) (kept ++ suffix) ∧ safe (some false) suffix ∧
      inherited = false ∧ old = [] ∧ fresh = [] := by
  simp only [siblingJoin, siblingProbe, Bool.and_eq_true, Bool.not_eq_true',
    List.isEmpty_iff, List.all_eq_true, decide_eq_true_eq] at ok
  obtain ⟨⟨⟨⟨⟨⟨outer, h⟩, prior⟩, _⟩, bounds⟩, inner⟩, current⟩ := ok
  refine ⟨?_, tail_safe _ outer, local_markers _ inner, h, prior, current⟩
  apply List.eq_nil_iff_forall_not_mem.mpr
  intro i markerAt
  simp only [positions, List.mem_filter, List.mem_range, Bool.and_eq_true, beq_iff_eq] at markerAt
  obtain ⟨lt, bracket, colon⟩ := markerAt
  obtain ⟨lt', _⟩ := List.getElem?_eq_some_iff.mp colon
  have hit : i ∈ positions (kept ++ suffix) := by
    simp only [positions, List.mem_filter, List.mem_range, List.length_append, Bool.and_eq_true,
      beq_iff_eq, List.getElem?_append_left lt, List.getElem?_append_left lt', bracket, colon]
    exact ⟨by omega, trivial, trivial⟩
  exact Nat.not_le_of_lt lt (bounds i hit)

/-- Under stable structural parsing and with no inherited title, a
definition missing from the suffix pass must come from older context,
use a marker in the kept items, or consume a label across one of the
two cuts. This origin law about Marked is an explicit assumption. -/
theorem sibling_links (kept suffix : Text) (inherited : Bool) (old fresh full : List α)
    (ok : siblingJoin kept suffix inherited old fresh = true)
    (origin : ∀ entry ∈ full, entry ∈ fresh ∨ inherited = true ∨ entry ∈ old ∨
      positions kept ≠ [] ∨ ¬ safe (some false) (kept ++ suffix) ∨ ¬ safe (some false) suffix) :
    full = old ∧ full = [] := by
  obtain ⟨empty, outer, inner, noLinks, prior, current⟩ :=
    sibling_safe kept suffix inherited old fresh ok
  have noneFound : full = [] := by
    apply List.eq_nil_iff_forall_not_mem.mpr
    intro entry found
    simpa [empty, outer, inner, noLinks, prior, current] using origin entry found
  exact ⟨noneFound.trans prior.symm, noneFound⟩

end Incremental.MarkerOwnership
