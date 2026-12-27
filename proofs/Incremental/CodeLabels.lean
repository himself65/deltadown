/-!
A stable code token cannot itself start a definition. A reference label
started earlier could still consume a marker inside its raw source.
The caller supplies a normalized token starting at an unescaped boundary,
rules out pending titles, and handles markers outside this token separately.
-/
namespace Incremental.CodeLabels

abbrev Text := List UInt16

structure Cursor where
  slash : Bool
  witness : Bool

def step (s : Cursor) (u : UInt16) : Cursor :=
  ⟨u == 92, if u = 91 then !s.slash
    else if u = 92 ∨ u = 93 then false else s.witness⟩

def marker (u : UInt16) (rest : Text) := u == 93 && rest.head? == some 58

def check : Cursor → Text → Bool
  | _, [] => true
  | s, u :: rest => (!marker u rest || s.witness) && check (step s u) rest

-- An independently tracked label opened before this token. None means
-- it has ended or hit an unescaped opener. Some true quotes one unit.
def consume : Option Bool → UInt16 → Option Bool
  | none, _ => none
  | some true, _ => some false
  | some false, u => if u = 91 ∨ u = 93 then none else some (u == 92)

def safe : Option Bool → Text → Prop
  | _, [] => True
  | prior, u :: rest =>
      (marker u rest = true → prior ≠ some false) ∧ safe (consume prior u) rest

def Inv (s : Cursor) (prior : Option Bool) : Prop :=
  (s.witness = true → prior = none) ∧ (prior = some true → s.slash = true)

theorem step_inv (s : Cursor) (prior : Option Bool) (u : UInt16) (h : Inv s prior) :
    Inv (step s u) (consume prior u) := by
  rcases s with ⟨slash, w⟩
  rcases prior with _ | (_ | _) <;> cases slash <;> cases w <;>
    simp [Inv, step, consume] at h ⊢ <;>
    grind

theorem no_crossing (xs : Text) (s : Cursor) (prior : Option Bool)
    (h : Inv s prior) (ok : check s xs = true) : safe prior xs := by
  induction xs generalizing s prior with
  | nil => trivial
  | cons u rest ih =>
    simp only [check, Bool.and_eq_true] at ok
    constructor
    · intro hit
      have w : s.witness = true := by simpa [hit] using ok.1
      simp [h.1 w]
    · exact ih _ _ (step_inv s prior u h) ok.2

theorem local_markers (xs : Text) (ok : check ⟨false, false⟩ xs = true) :
    safe (some false) xs :=
  no_crossing xs _ _ (by simp [Inv]) ok

-- Prefixing one unit and dropping it preserves even lone surrogates.
-- The JavaScript engine's representation and heap use are not modeled.
theorem copy_units (xs : Text) : ((32 : UInt16) :: xs).drop 1 = xs := rfl

end Incremental.CodeLabels
