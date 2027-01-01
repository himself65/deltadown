import Incremental.Marked.Flat
import Incremental.Marked.Local

/-!
# One pass over a text without definitions

`inlineAt` counts the spans in each other. With enough levels their number does not
matter, so `deep` can read the text of every span. A token that waits for more text is
then the same as one that is glued to the result later.
-/
namespace Incremental.Marked
open List

/-! ## Enough levels -/

theorem bracketStart_short {s inner : Text} {isImage : Bool} (h : bracketStart s = some (isImage, inner)) :
    inner.length < s.length := by
  unfold bracketStart at h
  split at h
  · cases h; simp; omega
  · cases h; simp
  · contradiction

theorem blockLabel_short {s label after : Text} (h : blockLabel s = some (label, after)) :
    label.length < s.length := by
  rw [blockLabel_some h]; simp

theorem linkRule_short {s : Text} {b : Bracket} (h : linkRule s = some b) : b.label.length < s.length := by
  obtain ⟨⟨isImage, inner⟩, start, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨k, _, h⟩ := exists_of_findSome?_eq_some h
  have := bracketStart_short start
  dsimp only at h
  split at h
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    dsimp only
    rw [length_take]; omega
  · contradiction

theorem refRule_short {s : Text} {b : Bracket} (h : refRule s = some b) : b.label.length < s.length := by
  obtain ⟨⟨isImage, inner⟩, start, h⟩ := Option.bind_eq_some_iff.mp h
  have := bracketStart_short start
  simp only [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.or_eq_some_iff] at h
  rcases h with h | ⟨_, h⟩
  · obtain ⟨k, _, h⟩ := exists_of_findSome?_eq_some h
    split at h
    · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
      dsimp only
      rw [length_take]; omega
    · contradiction
  · obtain ⟨⟨label, after⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    have := blockLabel_short found
    dsimp only
    omega

theorem emphasis_outer {unicode : Unicode} {masked s : Text} {before : Option Nat} {size outer : Nat}
    (h : emphasis unicode masked before s = some (size, outer)) : outer = 1 ∨ outer = 2 := by
  unfold emphasis at h
  obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨_, _, h⟩ := Option.map_eq_some_iff.mp (Option.ite_none_left_eq_some.mp h).2
  cases h
  split <;> simp

theorem deleted_outer {unicode : Unicode} {masked s : Text} {before : Option Nat} {size outer : Nat}
    (h : deleted unicode masked before s = some (size, outer)) : outer = 1 ∨ outer = 2 := by
  unfold deleted at h
  obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨no, h⟩ := Option.ite_none_left_eq_some.mp h
  obtain ⟨_, _, h⟩ := Option.map_eq_some_iff.mp h
  cases h
  simp only [Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq, not_or] at no
  omega

section
variable {unicode : Unicode} {find : Text → Option Affected.Target} {nested nested' : Nested}
variable {state : State} {s : Text}

/-- Two functions for the text in a span agree about all shorter texts. -/
abbrev Matching (nested nested' : Nested) (s : Text) : Prop :=
  ∀ state t, t.length < s.length → nested state t = nested' state t

theorem outputLink_short {b : Bracket} {target : Affected.Target} (short : b.label.length < s.length)
    (inner : Matching nested nested' s) :
    outputLink nested state s b target = outputLink nested' state s b target := by
  unfold outputLink
  rw [inner _ _ short]

theorem spanPiece_short {info : Text → Info} {size outer : Nat} (more : s ≠ []) (out : outer = 1 ∨ outer = 2)
    (inner : Matching nested nested' s) :
    spanPiece nested state s info size outer = spanPiece nested' state s info size outer := by
  unfold spanPiece
  dsimp only
  rw [inner]
  have := length_pos_iff.mpr more
  simp only [length_take, length_drop]
  omega

theorem piece_short {masked : Text} {mails : List (Nat × Nat)} {before : Option Nat} (more : s ≠ [])
    (inner : Matching nested nested' s) : piece unicode find nested state s masked mails before =
      piece unicode find nested' state s masked mails before := by
  have one : linkPiece nested state s = linkPiece nested' state s := by
    unfold linkPiece
    cases h : linkRule s with
    | none => rfl
    | some b => simp only [Option.bind_some, outputLink_short (linkRule_short h) inner]
  have two : refPiece find nested state s = refPiece find nested' state s := by
    unfold refPiece
    cases h : refRule s with
    | none => rfl
    | some b => simp only [Option.bind_some, outputLink_short (refRule_short h) inner]
  have three : emphasisPiece unicode nested state s masked before =
      emphasisPiece unicode nested' state s masked before := by
    unfold emphasisPiece
    dsimp only
    split
    · exact Option.map_congr fun (size, outer) h =>
        spanPiece_short more (emphasis_outer (Option.mem_def.mp h)) inner
    · split
      · exact Option.map_congr fun (size, outer) h =>
          spanPiece_short more (deleted_outer (Option.mem_def.mp h)) inner
      · rfl
  unfold piece
  rw [one, two, three]

theorem pass_short {masked : Text} {mails : List (Nat × Nat)} {before : Option Nat} {last : Option Token}
    (inner : Matching nested nested' s) : pass unicode find nested masked mails state before last s =
      pass unicode find nested' masked mails state before last s := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing state before last s with
  | ind n ih =>
    unfold pass
    dsimp only
    split
    · rfl
    · rename_i more
      rw [piece_short more inner]
      have short {k : Nat} : (s.drop (k + 1)).length < n := by
        have := length_pos_iff.mpr more
        rw [length_drop]; omega
      have later (state : State) (before : Option Nat) (last : Option Token) (k : Nat) :=
        ih _ short (state := state) (before := before) (last := last) (s := s.drop (k + 1))
          (fun state t small => inner state t (by rw [size]; exact Nat.lt_trans small short)) rfl
      simp only [later]

end

theorem inlineAt_levels {unicode : Unicode} {find : Text → Option Affected.Target} {n m : Nat} {state : State}
    {s : Text} (one : s.length ≤ n) (two : s.length ≤ m) :
    inlineAt unicode find n state s = inlineAt unicode find m state s := by
  generalize size : s.length = k
  induction k using Nat.strongRecOn generalizing n m state s with
  | ind k ih =>
    have empty {n : Nat} : inlineAt unicode find n state [] = ([], state) := by
      cases n with
      | zero => rfl
      | succ n => unfold inlineAt pass; rfl
    cases n with
    | zero => rw [length_eq_zero_iff.mp (by omega : s.length = 0), empty, empty]
    | succ n =>
      cases m with
      | zero => rw [length_eq_zero_iff.mp (by omega : s.length = 0), empty, empty]
      | succ m =>
        unfold inlineAt
        exact pass_short fun state t small => ih t.length (by omega) (by omega) (by omega) rfl

/-! ## Without definitions -/

/-- The lexer for the text in a span. -/
def deep (unicode : Unicode) : Nested := fun state s => inlineAt unicode (fun _ => none) s.length state s

/-- The mask of a text if there are no definitions. -/
def veil (unicode : Unicode) (s : Text) : Text := mask unicode (fun _ => false) s

/-- The tokens from one place of a text on. The mask and the addresses are those of the whole text. -/
def out (unicode : Unicode) (masked : Text) (mails : List (Nat × Nat)) (state : State) (before : Option Nat)
    (s : Text) : List Token :=
  (pass unicode (fun _ => none) (deep unicode) masked mails state before none s).1

theorem inline_out (unicode : Unicode) (s : Text) :
    inline unicode [] s = out unicode (veil unicode s) (emails s.length 0 true s) {} none s := by
  have find : Links.find unicode [] = fun _ => none := rfl
  unfold inline out
  rw [find]
  cases size : s.length with
  | zero => rw [length_eq_zero_iff.mp size]; unfold inlineAt pass; rfl
  | succ n =>
    unfold inlineAt
    exact congrArg Prod.fst (size ▸ pass_short fun state t small => inlineAt_levels (by omega) (Nat.le_refl _))

/-! ## The token that waits for more text -/

/-- Put a token before the others. Two texts become one. -/
def glue (last : Token) : List Token → List Token
  | [] => [last]
  | t :: more => match last.join t with
    | some t => t :: more
    | none => last :: t :: more

/-- Plain text -/
def Token.isWords : Token → Bool
  | .node _ (.words ..) _ => true
  | _ => false

theorem join_other {a b : Token} (h : a.isWords = false ∨ b.isWords = false) : a.join b = none := by
  obtain ⟨rawA, infoA, childrenA⟩ := a
  obtain ⟨rawB, infoB, childrenB⟩ := b
  cases infoA <;> cases infoB <;> first | rfl | simp [Token.isWords] at h

/-- Only text is glued to text. -/
theorem glue_cons {a : Token} {more : List Token}
    (h : a.isWords = false ∨ ∀ t ∈ more.head?, t.isWords = false) : glue a more = a :: more := by
  cases more with
  | nil => rfl
  | cons t more => rw [glue, join_other (h.imp_right fun h => h t (by simp))]

theorem glue_glue (a b : Token) (more : List Token) :
    glue a (glue b more) = match a.join b with
      | some t => glue t more
      | none => a :: glue b more := by
  by_cases other : a.isWords = false
  · rw [join_other (.inl other), glue_cons (.inl other)]
  by_cases plain : b.isWords = false
  · rw [join_other (.inr plain), glue_cons (.inl plain), glue_cons (.inr (by simpa using plain))]
  obtain ⟨rawA, infoA, childrenA⟩ := a
  obtain ⟨rawB, infoB, childrenB⟩ := b
  cases infoA <;> first | exact absurd rfl other | skip
  cases infoB <;> first | exact absurd rfl plain | skip
  rename_i textA escapedA textB escapedB
  cases more with
  | nil => simp only [glue]
  | cons c more =>
    by_cases last : c.isWords = false
    · rw [glue_cons (a := .node rawB _ childrenB) (.inr (by simpa using last))]
      cases h : (Token.node rawA (.words textA escapedA) childrenA).join (.node rawB (.words textB escapedB) childrenB) with
      | none => simp only [glue, h]
      | some t => simp only [glue, h, join_other (a := t) (.inr last)]
    · obtain ⟨rawC, infoC, childrenC⟩ := c
      cases infoC <;> first | exact absurd rfl last | skip
      rename_i textC escapedC
      simp only [glue, Token.join]
      by_cases ab : (escapedA.getD false == escapedB.getD false) = true <;>
        by_cases bc : (escapedB.getD false == escapedC.getD false) = true <;>
        simp_all

theorem pass_last {unicode : Unicode} {find : Text → Option Affected.Target} {nested : Nested}
    {masked : Text} {mails : List (Nat × Nat)} {state : State} {before : Option Nat} (t : Token) (s : Text) :
    pass unicode find nested masked mails state before (some t) s =
      (glue t (pass unicode find nested masked mails state before none s).1,
        (pass unicode find nested masked mails state before none s).2) := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing state before t s with
  | ind n ih =>
    rw [pass, pass]
    dsimp only
    split
    · rfl
    · rename_i more
      have short {k : Nat} : (s.drop (k + 1)).length < n := by
        have := length_pos_iff.mpr more
        rw [length_drop]; omega
      have later (state : State) (before : Option Nat) (t : Token) (k : Nat) :=
        ih _ short (state := state) (before := before) t (s.drop (k + 1)) rfl
      simp only [Option.bind_some, Option.bind_none, later, Option.toList_none, Option.toList_some, nil_append,
        glue_glue]
      split <;> rename_i h <;> rw [h] <;> rfl

section
variable {unicode : Unicode} {masked : Text} {mails : List (Nat × Nat)} {state : State} {before : Option Nat}
variable {s : Text}

theorem out_nil : out unicode masked mails state before [] = [] := by unfold out pass; rfl

/-- One step of the loop. -/
theorem out_step {p : Piece} (more : s ≠ [])
    (eq : piece unicode (fun _ => none) (deep unicode) state s masked mails before = p) (size : 0 < p.size) :
    out unicode masked mails state before s =
      glue p.token (out unicode masked mails p.state p.before (s.drop p.size)) := by
  unfold out
  rw [pass, dite_eq_right more]
  dsimp only
  rw [eq, Option.bind_none]
  dsimp only
  rw [pass_last, Nat.sub_add_cancel size]
  rfl

end

end Incremental.Marked
