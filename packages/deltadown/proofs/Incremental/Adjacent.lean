import Incremental.BlockCuts

/-!
# A confirmed new marker after a list

The caller checks normalized raw boundaries, two distinct top-level list
tokens, neutral anchors and absence of pending labels or titles. The old
list must start at the previous verified cut. An unstable preceding
paragraph can consume a previously distinct list on append. In
particular, parsing the next line in isolation does not prove independence:
three spaces can start a child of "1. a" but a new list after "10. a".
The decision to end the preceding item is supplied by Marked. Here we
prove the marker witness cannot change on append and cannot match the
old list's sibling style. A digit sequence alone never suffices.
-/
namespace Incremental.Adjacent
open BlockCuts (Text digit stop bullet space)

private def run (p : UInt16 → Bool) (n : Nat) : Text → Option (Nat × UInt16 × Text)
  | [] => none
  | u :: us => if p u then run p (n + 1) us else some (n, u, us)

/-- A confirmed run depends only on the first unit outside it. -/
private theorem run_append (p : UInt16 → Bool) (n : Nat) (src more : Text)
    {count : Nat} {u : UInt16} {rest : Text} (seen : run p n src = some (count, u, rest)) :
    run p n (src ++ more) = some (count, u, rest ++ more) := by
  induction src generalizing n with
  | nil => contradiction
  | cons x xs ih =>
    by_cases h : p x
    · simp [run, h] at seen ⊢
      exact ih _ seen
    · simp [run, h] at seen ⊢
      obtain ⟨rfl, rfl, rfl⟩ := seen
      simp

structure Head where
  ordered : Bool
  indent : Nat
  mark : UInt16
  body : UInt16
  deriving DecidableEq, Repr

private def blank (c : UInt16) := c == 32
private def valid (n : Nat) (mark : UInt16) : Bool :=
  if n == 0 then bullet mark else n ≤ 9 && stop mark

-- Keep this narrower than the list rule: a space must separate the
-- marker from a nonempty body that cannot complete a thematic break.
def visible (ordered : Bool) (c : UInt16) : Bool :=
  !space c && (ordered || !([42, 45, 95] : Text).contains c)

def opener (src : Text) : Option Head := do
  let (i, first, rest) ← run blank 0 src
  let (digits, mark, after) ← run digit 0 (first :: rest)
  let (gap, body, _) ← run blank 0 after
  if i ≤ 3 && valid digits mark && 0 < gap && visible (digits != 0) body then
    some ⟨digits != 0, i, mark, body⟩
  else none

theorem opener_append (src more : Text) (h : Head) (old : opener src = some h) :
    opener (src ++ more) = some h ∧ h.indent ≤ 3 ∧ visible h.ordered h.body = true := by
  unfold opener at *
  cases one : run blank 0 src with
  | none => simp [one] at old
  | some intro =>
    obtain ⟨i, first, rest⟩ := intro
    cases two : run digit 0 (first :: rest) with
    | none => simp [one, two] at old
    | some marker =>
      obtain ⟨digits, mark, after⟩ := marker
      cases three : run blank 0 after with
      | none => simp [one, two, three] at old
      | some fields =>
        obtain ⟨gap, body, tail⟩ := fields
        have next := run_append digit 0 _ more two
        rw [List.cons_append] at next
        simp only [one, two, three, bind, Option.bind] at old
        rw [run_append blank 0 _ more one]
        simp only [bind, Option.bind, next, run_append blank 0 _ more three]
        refine ⟨old, ?_⟩
        split at old
        · rename_i guard
          cases old
          simp at guard
          exact ⟨guard.1.1.1, guard.2⟩
        · contradiction

-- Marked assigns a bare LF to list.raw. A longer gap is a separate
-- space token; its last LF must precede the next marker's indentation.
def separator (raw gap : Text) : Bool :=
  (raw.getLast? == some 10 && gap.isEmpty) ||
    (gap.getLast? == some 10 && gap.all (fun c => c == 32 || c == 10))

def accept (independent previous ordered : Bool) (raw gap src : Text) : Bool :=
  independent && previous != ordered && separator raw gap &&
    (opener src).any (fun h => h.ordered == ordered)

/-- The same marker remains outside the preceding sibling grammar.
The independent-token witness supplies the original indentation decision.
A numbered marker already starts with a digit, so its body may begin with
an emphasis delimiter. An unordered opener excludes all rule characters. -/
theorem different (independent previous ordered : Bool) (raw gap src more : Text)
    (old : accept independent previous ordered raw gap src = true) :
    accept independent previous ordered raw gap (src ++ more) = true ∧
    ∃ h, opener (src ++ more) = some h ∧ h.ordered ≠ previous ∧ space h.body = false ∧
      (h.ordered = false → h.body ∉ ([42, 45, 95] : Text)) := by
  unfold accept at *
  cases seen : opener src with
  | none => simp [seen] at old
  | some h =>
    obtain ⟨extended, _, body⟩ := opener_append src more h seen
    refine ⟨by rwa [extended, ← seen], h, extended, ?_⟩
    simp [seen] at old
    obtain ⟨⟨⟨_, distinct⟩, _⟩, rfl⟩ := old
    simp only [visible, Bool.and_eq_true, Bool.not_eq_true'] at body
    refine ⟨Ne.symm distinct, body.1, ?_⟩
    intro plain
    simpa [plain] using body.2

/-- Both representations of the LF put the suffix at the same source
position as the accumulated raw token lengths, including after append. -/
theorem partition (before raw gap src more : Text) :
    let cut := before.length + raw.length + gap.length
    let text := before ++ raw ++ gap ++ src ++ more
    text.take cut = before ++ raw ++ gap ∧ text.drop cut = src ++ more := by
  dsimp only
  rw [List.append_assoc _ src more, ← List.length_append, ← List.length_append]
  rw [List.take_left, List.drop_left]
  exact ⟨rfl, rfl⟩

end Incremental.Adjacent
