import Std

/-!
# Rebinding references in a stable block prefix

The block lexer has already determined the cut, tree shape, raw slices and
inline inputs. Each node projects its own inline input independently using
the document's current link dictionary. Children may depend on the dictionary
even when the parent has no inline input. Cross-block lexical state and the
choice of a stable cut are outside this model.
-/
namespace Incremental.Rebind

abbrev Text := List UInt16
variable {α β γ δ : Type}

structure Block where
  raw : Text
  inlineInput : Text
  deriving DecidableEq

/-- An ordered forest of blocks, each with an optional child forest.
A node without inline text uses an empty inline input. -/
inductive Forest (α : Type) where
  | nil
  | cons (block : Block) (value : α) (children siblings : Forest α)
  deriving DecidableEq

def Forest.map (f : Block → α → β) : Forest α → Forest β
  | .nil => .nil
  | .cons b a children siblings =>
    .cons b (f b a) (children.map f) (siblings.map f)

def Forest.append : Forest α → Forest α → Forest α
  | .nil, tail => tail
  | .cons b a children siblings, tail => .cons b a children (siblings.append tail)

private theorem map_append (f : Block → α → β) (head tail : Forest α) :
    (head.append tail).map f = (head.map f).append (tail.map f) := by
  induction head with
  | nil => rfl
  | cons _ _ _ _ _ ih => simp [Forest.map, Forest.append, ih]

private theorem map_map (f : Block → β → γ) (g : Block → α → β) (head : Forest α) :
    (head.map g).map f = head.map (fun b a => f b (g b a)) := by
  induction head <;> simp [Forest.map, *]

/-- Erase projected values but retain every raw slice, inline input,
parent-child relation and sibling position. -/
def shape (xs : Forest α) : Forest Unit := xs.map (fun _ _ => ())

variable (project : δ → Text → α)

/-- The only lexical assumption. A node whose own inline input has no
opening bracket cannot depend on the dictionary. -/
def Independent : Prop :=
  ∀ old new text, 91 ∉ text → project old text = project new text

def resolve (dict : δ) (source : Forest Unit) : Forest α :=
  source.map (fun b _ => project dict b.inlineInput)

/-- Always descend through children on a changed dictionary. -/
def rebind [DecidableEq δ] (old new : δ) (cached : Forest α) : Forest α :=
  if old = new then cached
  else cached.map (fun b a =>
    if b.inlineInput.contains 91 then project new b.inlineInput else a)

theorem raw_order [DecidableEq δ] (old new : δ) (cached : Forest α) :
    shape (rebind project old new cached) = shape cached := by
  unfold rebind shape
  split
  · rfl
  · rw [map_map]

theorem rebind_correct [DecidableEq δ] (independent : Independent project)
    (old new : δ) (source : Forest Unit) :
    rebind project old new (resolve project old source) = resolve project new source := by
  unfold rebind resolve
  split
  · subst new
    rfl
  · rw [map_map]
    congr 1
    funext b _
    split
    · rfl
    · rename_i absent
      exact independent old new _ (by simpa using absent)

/-- Keep only the stable prefix of the old cache. The replacement tail
is the output of fresh block lexing, including any changed definitions. -/
theorem update_correct [DecidableEq δ] (independent : Independent project)
    (old new : δ) (stable tail : Forest Unit) :
    (rebind project old new (resolve project old stable)).append (resolve project new tail) =
      resolve project new (stable.append tail) := by
  rw [rebind_correct project independent]
  exact (map_append _ stable tail).symm

-- An unchanged container has a dependent child and an independent sibling.
private def sample (d : Nat) (s : Text) := if s.contains 91 then d else 0
private def nested (n : Nat) : Forest Nat :=
  .cons ⟨[62, 32, 91, 65, 93], []⟩ 0
    (.cons ⟨[91, 65, 93], [91, 65, 93]⟩ n .nil .nil)
    (.cons ⟨[66], [66]⟩ 0 .nil .nil)

example : rebind sample 0 1 (nested 0) = nested 1 := by decide

end Incremental.Rebind
