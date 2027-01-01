import Incremental.Rebind

/-!
# Selective replay of inline jobs after a dictionary change

Use the actual inline input, including de-indented children and unescaped
table cells. Definitions are already normalized. A lookup returns the
first binding in source order. Values include the destination and title.

Two laws are assumed of the stock inline tokenizer. All dictionary reads,
including tests for missing keys in emphasis masks, must be visible to the
filter. The projected value must be independent of other dictionary entries.
The caller must also establish stable blocks, reset raw HTML state before
each job and exclude jobs with shared anchor or task effects. Neither
JavaScript object identity nor the derivation of the cut is modeled.
-/
namespace Incremental.Affected

open List
open Rebind (Text Forest resolve)

structure Target where
  href : Text
  title : Option Text
  deriving DecidableEq

abbrev Dict := List (Text × Target)

def changed (old fresh : Dict) : List Text :=
  ((old.map Prod.fst ++ fresh.map Prod.fst).eraseDups).filter fun k =>
    old.lookup k != fresh.lookup k

private theorem missing (d : Dict) (k : Text) (absent : k ∉ d.map Prod.fst) :
    d.lookup k = none := by
  apply List.lookup_eq_none_iff.mpr
  intro p mem
  apply bne_iff_ne.mpr
  intro h
  exact absent (List.mem_map.mpr ⟨p, mem, h.symm⟩)

theorem changed_iff (old fresh : Dict) (k : Text) :
    k ∈ changed old fresh ↔ old.lookup k ≠ fresh.lookup k := by
  simp only [changed, mem_filter, mem_eraseDups, mem_append, bne_iff_ne]
  refine ⟨And.right, fun diff => ⟨?_, diff⟩⟩
  apply Classical.byContradiction
  intro neither
  exact diff ((missing old k (fun mem => neither (.inl mem))).trans
    (missing fresh k (fun mem => neither (.inr mem))).symm)

-- Only ASCII without backslashes reaches the substring filter. On
-- this domain the lower/upper/lower round trip is ASCII lowercase.
-- A vertical tab and a form feed stay in a label, but `fold` joins them
-- with spaces, so they do not reach the filter either.
def hazard (text : Text) : Bool := text.any fun c => c == 92 || c == 11 || c == 12 || c > 127

def fold : Text → Text
  | [] => []
  | u :: rest =>
    if (9 ≤ u ∧ u ≤ 13) ∨ u = 32 then
      let tail := fold rest
      if tail.head? = some 32 then tail else 32 :: tail
    else (if 65 ≤ u ∧ u ≤ 90 then u + 32 else u) :: fold rest

def affected (keys : List Text) (text : Text) : Bool :=
  text.contains 91 && keys.any fun k => hazard text || decide (k <:+: fold text)

variable {α β : Type} (project : Dict → Text → α) (reads : Text → Text → Prop)

/-- The dependency set ranges over all possible dictionaries, not
just the links that happened to resolve on the preceding write. -/
def Visible : Prop :=
  ∀ text k, reads text k → 91 ∈ text ∧ (hazard text = false → k <:+: fold text)

def Local : Prop :=
  ∀ old fresh text, (∀ k, reads text k → old.lookup k = fresh.lookup k) →
    project old text = project fresh text

theorem skip_correct (visible : Visible reads) (law : Local project reads)
    (old fresh : Dict) (text : Text)
    (skip : affected (changed old fresh) text = false) :
    project old text = project fresh text := by
  apply law
  intro k read
  apply Classical.byContradiction
  intro diff
  obtain ⟨opener, contained⟩ := visible text k read
  have hit : affected (changed old fresh) text = true := by
    apply Bool.and_eq_true_iff.mpr
    refine ⟨List.contains_iff_mem.mpr opener,
      List.any_eq_true.mpr ⟨k, (changed_iff old fresh k).mpr diff, ?_⟩⟩
    cases h : hazard text with
    | true => rfl
    | false => simp [contained h]
  simp [skip] at hit

def replay (old fresh : Dict) (text : Text) (cached : α) : α :=
  if affected (changed old fresh) text then project fresh text else cached

private theorem replay_correct (visible : Visible reads) (law : Local project reads)
    (old fresh : Dict) (text : Text) :
    replay project old fresh text (project old text) = project fresh text := by
  unfold replay
  split
  · rfl
  · rename_i miss
    exact skip_correct project reads visible law old fresh text (by simpa using miss)

/-- An unaffected container does not imply that its children can be
skipped. Visit descendants independently of the parent's own input. -/
theorem forest_correct (visible : Visible reads) (law : Local project reads)
    (old fresh : Dict) (source : Forest Unit) :
    (resolve project old source).map (fun b => replay project old fresh b.inlineInput) =
      resolve project fresh source := by
  induction source with
  | nil => rfl
  | cons b value children siblings hc hs =>
    unfold resolve at *
    simp only [Forest.map, hc, hs, replay_correct project reads visible law]

-- The header is the first row. Each cell carries its original
-- metadata (for example alignment) and its actual inline input.
def rows (dict : Dict) (source : List (List (β × Text))) :=
  source.map fun row => row.map fun c => (c, project dict c.2)

def updateRows (old fresh : Dict) (cached : List (List ((β × Text) × α))) :=
  cached.map fun row => row.map fun (c, value) => (c, replay project old fresh c.2 value)

theorem table_correct (visible : Visible reads) (law : Local project reads)
    (old fresh : Dict) (source : List (List (β × Text))) :
    updateRows project old fresh (rows project old source) = rows project fresh source := by
  simp only [rows, updateRows, map_map, Function.comp_def, replay_correct project reads visible law]

end Incremental.Affected
