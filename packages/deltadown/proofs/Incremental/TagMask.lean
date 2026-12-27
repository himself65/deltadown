/-!
# Restoring literal tags under ordinary Markdown spans

The caller supplies a tree for the masked inline input. A tag occupies one
HTML leaf. The hypotheses concern fresh marker lookup, restoration at actual
string boundaries, and Marked's parse of this masked input. Neither tag
recognition nor the surrounding emphasis and link grammar is assumed to
have a unique parse on the original unmasked source.
-/
namespace Incremental.TagMask

inductive Payload where
  | tag (name text : String) (done : Bool) (fields : List (String × String))
  | pending
  deriving DecidableEq

structure Slot where
  index : Nat
  raw : String
  payload : Payload
  deriving DecidableEq

def Slot.marker (t : Slot) : String := "<miq" ++ toString t.index ++ ">"

inductive Kind where
  | em | strong | del | link (href : String)
  deriving DecidableEq

def Kind.wrap : Kind → String → String
  | .em, s => "*" ++ s ++ "*"
  | .strong, s => "**" ++ s ++ "**"
  | .del, s => "~~" ++ s ++ "~~"
  | .link href, s => "[" ++ s ++ "](" ++ href ++ ")"

inductive Body where
  | word (s : String)
  | slot (t : Slot)
  | pair (a b : Body)
  | span (k : Kind) (child : Body)

def spell (slot : Slot → String) : Body → String
  | .word s => s
  | .slot t => slot t
  | .pair a b => spell slot a ++ spell slot b
  | .span k child => k.wrap (spell slot child)

-- Raw and text are stored separately at every depth, as in Marked.
inductive View where
  | word (s : String)
  | html (key : String)
  | slot (t : Slot)
  | pair (a b : View)
  | span (k : Kind) (raw text : String) (child : View)
  deriving DecidableEq

def emit (slot : Slot → String) (leaf : Slot → View) : Body → View
  | .word s => .word s
  | .slot t => leaf t
  | .pair a b => .pair (emit slot leaf a) (emit slot leaf b)
  | .span k child =>
    let text := spell slot child
    .span k (k.wrap text) text (emit slot leaf child)

def masked := emit Slot.marker (fun t => .html t.marker)
def original := emit Slot.raw View.slot

variable (lookup : String → Option Slot) (expand : String → String)

def restore : View → View
  | .word s => .word (expand s)
  | .html key => ((lookup key).map View.slot).getD (.html key)
  | .slot t => .slot t
  | .pair a b => .pair (restore a) (restore b)
  | .span k raw text child => .span k (expand raw) (expand text) (restore child)

-- Substitution is literal on ordinary fragments, has an inverse for
-- every hole, and cannot form an accidental marker across a boundary.
-- These laws apply only at the boundaries of this particular tree.
def Fresh : Body → Prop
  | .word s => expand s = s
  | .slot t => lookup t.marker = some t ∧ expand t.marker = t.raw
  | .pair a b => Fresh a ∧ Fresh b ∧
      expand (spell Slot.marker a ++ spell Slot.marker b) =
        expand (spell Slot.marker a) ++ expand (spell Slot.marker b)
  | .span k child => Fresh child ∧
      expand (k.wrap (spell Slot.marker child)) = k.wrap (expand (spell Slot.marker child))

theorem restore_exact (body : Body) (fresh : Fresh lookup expand body) :
    expand (spell Slot.marker body) = spell Slot.raw body ∧
    restore lookup expand (masked body) = original body := by
  induction body with
  | word s =>
    simp [Fresh] at fresh
    simp [spell, masked, original, emit, restore, fresh]
  | slot t =>
    obtain ⟨found, raw⟩ := fresh
    simp [spell, masked, original, emit, restore, found, raw]
  | pair a b left right =>
    obtain ⟨fa, fb, boundary⟩ := fresh
    obtain ⟨sa, ta⟩ := left fa
    obtain ⟨sb, tb⟩ := right fb
    unfold masked original at ta tb
    simp [spell, masked, original, emit, restore, boundary, sa, sb, ta, tb]
  | span k child ih =>
    obtain ⟨fc, boundary⟩ := fresh
    obtain ⟨raw, tokens⟩ := ih fc
    unfold masked original at tokens
    simp [masked, original, spell, emit, restore, boundary, raw, tokens]

/-- Restoring the actual parse yields the same outer nesting, including
the raw spelling and label text of every enclosing link and span. -/
theorem nested (parse : String → View) (body : Body) (fresh : Fresh lookup expand body)
    (atomic : parse (spell Slot.marker body) = masked body) :
    restore lookup expand (parse (spell Slot.marker body)) = original body := by
  rw [atomic, (restore_exact lookup expand body fresh).2]

end Incremental.TagMask
