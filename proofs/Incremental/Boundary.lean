import Std

/-!
# Skipping a block-boundary scan

Candidate i ends after the first i tokens. `eligible i` represents additional
constraints, including earlier breaks, HTML state and list continuation.
The scan returns the greatest accepted token count, or zero. The matching
source offset is the length of the corresponding raw prefix.
-/
namespace Incremental.Boundary

abbrev Text := List UInt16

variable (space : UInt16 → Bool) (eligible : Nat → Bool) (raw : List Text) (src : Text)

def candidate (i : Nat) : Bool :=
  let p := (raw.take i).flatten
  eligible i && decide (p <+: src) && decide ([10, 10] <:+ p) &&
    (src.drop p.length).head?.any (fun u => !space u)

def scan : Nat → Nat
  | 0 => 0
  | i + 1 => if candidate space eligible raw src (i + 1) then i + 1 else scan i

theorem no_separator (absent : ¬ [10, 10] <:+: src) (n : Nat) :
    scan space eligible raw src n = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [scan, ih]
    split
    · rename_i found
      simp [candidate] at found
      obtain ⟨⟨⟨_, matched⟩, gap⟩, _⟩ := found
      exact (absent (gap.isInfix.trans matched.isInfix)).elim
    · rfl

private theorem monotone {i j : Nat} (le : i ≤ j) :
    (raw.take i).flatten.length ≤ (raw.take j).flatten.length := by
  have shorter := List.take_prefix i (raw.take j)
  rw [List.take_take, Nat.min_eq_left le] at shorter
  obtain ⟨tail, h⟩ := shorter
  rw [← h, List.flatten_append, List.length_append]
  omega

/-- If adding the next raw reaches or overshoots the end of the source,
no subsequent position can have a following non-whitespace unit. -/
theorem stop {i n : Nat} (le : i ≤ n)
    (endReached : src.length ≤ (raw.take (i + 1)).flatten.length) :
    scan space eligible raw src n = scan space eligible raw src i := by
  induction n with
  | zero => rw [show i = 0 by omega]
  | succ n ih =>
    by_cases last : i = n + 1
    · rw [last]
    have filled := Nat.le_trans endReached (monotone raw (j := n + 1) (by omega))
    have reject : candidate space eligible raw src (n + 1) = false := by
      dsimp only [candidate]
      rw [List.drop_eq_nil_of_le filled]
      simp
    simp [scan, reject, ih (by omega)]

def forward : Nat → Nat → Nat → Nat
  | 0, _, best => best
  | n + 1, i, best =>
    if src.length ≤ (raw.take (i + 1)).flatten.length then best
    else forward n (i + 1) (if candidate space eligible raw src (i + 1) then i + 1 else best)

private theorem forward_correct (n i : Nat) :
    forward space eligible raw src n i (scan space eligible raw src i) =
      scan space eligible raw src (i + n) := by
  induction n generalizing i with
  | zero => rfl
  | succ n ih =>
    rw [forward]
    split
    · rename_i reached
      exact (stop space eligible raw src (by omega) reached).symm
    · rw [← scan, show i + (n + 1) = i + 1 + n by omega, ih]

def optimized : Nat :=
  if [10, 10] <:+: src then forward space eligible raw src raw.length 0 0 else 0

theorem optimized_correct :
    optimized space eligible raw src = scan space eligible raw src raw.length := by
  unfold optimized
  split
  · simpa [scan] using forward_correct space eligible raw src raw.length 0
  · rename_i absent
    exact (no_separator space eligible raw src absent _).symm

example : optimized (· == 32) (fun _ => true) [[65], [10, 10], [66]]
    [65, 10, 10, 66] = 2 := by decide
example : optimized (· == 32) (fun _ => true) [[65, 10, 10]] [65, 10, 10] = 0 := by decide

-- Even the only token could represent a strict prefix of the source.
example : optimized (· == 32) (fun _ => true) [[65, 10, 10]] [65, 10, 10, 66] = 1 := by decide
-- An oversized final raw cannot displace a previous cut.
example : optimized (· == 32) (fun _ => true) [[65, 10, 10], [66, 10]]
    [65, 10, 10, 66] = 1 := by decide

end Incremental.Boundary
