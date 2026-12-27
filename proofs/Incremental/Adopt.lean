import Incremental.MarkerOwnership
import Incremental.Affected

/-!
# Advancing a structural cut while still recovering

The caller has a verified top-level cut after LF, no pending title in
the old stable region and a failed canResume check. The new region is
structurally stable except for potential definitions. The next write
still requires rebind or a full replay. The dictionary carried into that
write contains only the inherited definitions, even if the current snapshot
also resolves a provisional suffix. Inline resolution is covered by Affected.
-/
namespace Incremental.Adopt

open CodeLabels (Text safe)
open MarkerOwnership (positions keepPrefix tail_safe)

-- A missing marker has index -1. Otherwise testing its first position
-- is equivalent to testing the lower bound on all positions.
def accept (count : Nat) (src : Text) (offset : Nat) : Bool :=
  let hits := positions src
  count > 0 && src[offset]? == some 91 &&
    !hits.isEmpty && hits.all (fun i => offset ≤ i)

variable {count offset : Nat} {src : Text}

/-- The saved index counts both groups. The new tail is a partition
of the original normalized source even after another append. -/
theorem partition (stable extra : List Text) (more : Text)
    (tokens : extra.length = count) (raw : extra.flatten = src.take offset)
    (ok : accept count src offset = true) :
    (stable ++ extra).length = stable.length + count ∧ stable.length < stable.length + count ∧
    (stable ++ extra).flatten ++ (src.drop offset ++ more) = stable.flatten ++ (src ++ more) := by
  simp only [accept, Bool.and_eq_true, decide_eq_true_eq] at ok
  refine ⟨by simp [tokens], Nat.lt_add_of_pos_right ok.1.1.1, ?_⟩
  rw [List.flatten_append, raw, List.append_assoc, ← List.append_assoc (src.take offset),
    List.take_append_drop]

/-- Any newly pending destination or title requires a literal ]: whose
close is before the cut, including a pair straddling the cut. -/
theorem no_pending (pending : Prop) (marker : pending → ∃ i ∈ positions src, i < offset)
    (ok : accept count src offset = true) :
    (∀ i ∈ positions src, offset ≤ i) ∧ ¬ pending := by
  simp only [accept, Bool.and_eq_true, List.all_eq_true,
    decide_eq_true_eq] at ok
  refine ⟨ok.2, fun h => ?_⟩
  obtain ⟨i, hit, lt⟩ := marker h
  exact Nat.not_le_of_lt lt (ok.2 i hit)

/-- The first unit after a verified LF is unescaped. It blocks even an
unclosed earlier label, independently of future suffix markers. -/
theorem fresh_label (more : Text) (ok : accept count src offset = true) :
    keepPrefix (src.drop offset ++ more) = true ∧ safe (some false) (src.drop offset ++ more) := by
  simp only [accept, Bool.and_eq_true, beq_iff_eq] at ok
  have first : (src.drop offset).head? = some 91 := by rw [List.head?_drop]; exact ok.1.1.2
  obtain ⟨rest, eq⟩ := List.head?_eq_some_iff.mp first
  rw [eq]
  exact ⟨rfl, tail_safe _ rfl⟩

/-- No marker occurs in the part of the recent input being saved. -/
theorem no_markers (ok : accept count src offset = true) :
    positions (src.take offset) = [] := by
  apply List.eq_nil_iff_forall_not_mem.mpr
  intro i hit
  simp only [positions, List.mem_filter, List.mem_range, List.length_take,
    Nat.lt_min, Bool.and_eq_true, beq_iff_eq, List.getElem?_take] at hit
  obtain ⟨⟨bound, lt⟩, left, right⟩ := hit
  rw [ite_eq_left bound] at left
  split at right
  · have marker : i ∈ positions src := by
      simp only [positions, List.mem_filter, List.mem_range, Bool.and_eq_true, beq_iff_eq]
      exact ⟨lt, left, right⟩
    simp only [accept, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at ok
    exact Nat.not_le_of_lt bound (ok.2 i marker)
  · contradiction

/-- Every definition produced by the adopted blocks must come from a
literal marker in their normalized source. In particular, the new prefix
cannot contribute even a duplicate of an inherited key. -/
theorem inherited_exact (inherited : Affected.Dict) (definitions : Text → Affected.Dict)
    (origin : ∀ text entry, entry ∈ definitions text → positions text ≠ [])
    (ok : accept count src offset = true) :
    definitions (src.take offset) = [] ∧
      inherited ++ definitions (src.take offset) = inherited := by
  have empty : definitions (src.take offset) = [] :=
    List.eq_nil_iff_forall_not_mem.mpr fun entry mem => origin _ entry mem (no_markers ok)
  simp [empty]

/-- A later duplicate may change or disappear in the provisional suffix.
It cannot shadow an earlier destination or title. -/
theorem first_wins (inherited suffix : Affected.Dict) (key : Text) (value : Affected.Target)
    (bound : inherited.lookup key = some value) :
    (inherited ++ suffix).lookup key = some value := by
  simp [List.lookup_append, bound]

end Incremental.Adopt
