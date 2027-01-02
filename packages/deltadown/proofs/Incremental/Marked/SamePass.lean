import Incremental.Marked.Mails

/-!
# Two passes that see the same

A pass over a text reads the mask, the addresses and the unit before its place. If two
passes see the same at every place, they give the same tokens. The flag for a link in
the text so far is only a result, so the two can differ in it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- The states agree, except for the flag `emitted`. -/
def State.like (a b : State) : Prop := a.inLink = b.inLink ∧ a.inRaw = b.inRaw

theorem State.like.same (a : State) : a.like a := ⟨rfl, rfl⟩

/-- The function for the text in a span does not read this flag. -/
def Respects (nested : Nested) : Prop := ∀ a b t, a.like b → (nested a t).1 = (nested b t).1 ∧
  (nested a t).2.like (nested b t).2

/-! ## Addresses -/

/-- Plain text up to the next address -/
def reach (next : Option Nat) (s : Text) : Text :=
  match next with
  | some (d + 1) => s.take (d + 1)
  | _ => s

theorem ahead_zero (mails : List (Nat × Nat)) (place : Nat) :
    ((mails.find? fun (_, stop) => place < stop).any fun (start, _) => decide (start ≤ place)) =
      (ahead mails place == some 0) := by
  unfold ahead
  cases mails.find? fun (_, stop) => decide (place < stop) with
  | none => rfl
  | some m =>
    rw [Option.any_some, Option.map_some]
    obtain ⟨start, _⟩ := m
    rw [Bool.eq_iff_iff]
    simp
    omega

theorem plain_ahead (state : State) (s : Text) (length : Nat) (mails : List (Nat × Nat)) (before : Option Nat) :
    plainPiece state s length mails before =
      let next := if state.inLink then none else ahead mails (length - s.length)
      (if !state.inLink && (next == some 0 || (s.head?.any ((units "hHfFwmx").contains) && urlStart s))
        then urlPiece state s else none).getD (wordsPiece state (reach next s) before) := by
  unfold plainPiece
  dsimp only
  cases state.inLink with
  | true => rfl
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte, Bool.not_false, Bool.true_and, ahead_zero]
    congr 2
    unfold ahead
    cases mails.find? fun (_, stop) => decide (length - s.length < stop) with
    | none => rfl
    | some m =>
      obtain ⟨start, stop⟩ := m
      rw [Option.map_some]
      dsimp only
      split
      · obtain ⟨d, eq⟩ : ∃ d, start - (length - s.length) = d + 1 := ⟨start - (length - s.length) - 1, by omega⟩
        rw [eq]; rfl
      · rw [Nat.sub_eq_zero_of_le (by omega)]; rfl

/-- The lengths of the closing runs from a place on -/
def partnersOf (u : UInt16) (masked : Text) (from' : Nat) : Nat :=
  (((closers u masked.length 0 true masked).filter fun (start, _) => from' ≤ start).map (·.2)).sum

/-! ## One piece -/

/-- At the text `s` both passes see the same. -/
structure Sees (unicode : Unicode) (s masked : Text) (mails : List (Nat × Nat)) (before : Option Nat)
    (masked' : Text) (mails' : List (Nat × Nat)) (before' : Option Nat) : Prop where
  mail : ahead mails (masked.length - s.length) = ahead mails' (masked'.length - s.length)
  last : ∀ u ∈ ([42, 95, 126] : Text), s.headD 0 = u →
    (lastCloser u masked ≤ (masked.length - s.length : Nat) ↔ lastCloser u masked' ≤ (masked'.length - s.length : Nat))
  partners : ∀ u ∈ ([42, 95, 126] : Text), s.headD 0 = u → partnersOf u masked (masked.length - s.length + runOf u s) =
    partnersOf u masked' (masked'.length - s.length + runOf u s)
  emphasis : s.headD 0 = 42 ∨ s.headD 0 = 95 →
    Marked.emphasis unicode masked before s = Marked.emphasis unicode masked' before' s
  deleted : s.headD 0 = 126 → Marked.deleted unicode masked before s = Marked.deleted unicode masked' before' s

/-- The results agree. If `before` differs, the token was text that ends with `_`. -/
structure Agrees (before before' : Option Nat) (s : Text) (p p' : Piece) : Prop where
  token : p.token = p'.token
  size : p.size = p'.size
  state : p.state.like p'.state
  before : p.before = p'.before ∨ s.headD 0 = 95 ∧ p.before = before ∧ p'.before = before'

theorem wordsRest_units {b u : UInt16} {s : Text} (isIn : u ∈ s.take (wordsRest b s)) : special u = false := by
  induction s generalizing b with
  | nil => simp at isIn
  | cons v s ih =>
    unfold wordsRest at isIn
    split at isIn
    · simp at isIn
    · rename_i go
      have first : special v = false := by
        simp only [Bool.or_eq_true, not_or, Bool.not_eq_true] at go
        exact go.1.1
      split at isIn
      · obtain rfl : u = v := by simpa using isIn
        exact first
      · rw [Nat.add_comm, take_succ_cons] at isIn
        rcases mem_cons.mp isIn with rfl | h
        · exact first
        · exact ih h

/-- Plain text only ends with `_` if this is its first unit. -/
theorem words_last {s : Text} (first : s.headD 0 ≠ 95) : (s.take (wordsSize s)).getLast? ≠ some 95 := by
  cases s with
  | nil => simp
  | cons u after =>
    have first : u ≠ 95 := first
    intro last
    have isIn := mem_of_getLast? last
    unfold wordsSize at last isIn
    dsimp only at last isIn
    split at last
    · rw [ite_eq_left (by assumption)] at isIn
      exact first (show u = 95 from (by simpa using isIn : (95 : UInt16) = u).symm)
    · rw [ite_eq_right (by assumption)] at isIn
      have run : ∀ v ∈ (u :: after).take (if u == 96 || u == 126 then runOf u (u :: after) else 1), v = u := by
        intro v h
        split at h
        · rw [runOf, ← prefix_iff_eq_take.mp (takeWhile_prefix _)] at h
          simpa using all_eq_true.mp all_takeWhile v h
        · simpa using h
      generalize (if u == 96 || u == 126 then runOf u (u :: after) else 1) = n at last isIn run
      split at last
      · rw [ite_eq_left (by assumption)] at isIn
        exact first (run 95 isIn).symm
      · rw [ite_eq_right (by assumption), take_add, mem_append] at isIn
        rcases isIn with h | h
        · exact first (run 95 h).symm
        · exact absurd (wordsRest_units h) (by decide)

theorem reach_head (next : Option Nat) (s : Text) : (reach next s).headD 0 = s.headD 0 := by
  unfold reach
  split
  · cases s <;> rfl
  · rfl

theorem outputLink_agrees {nested : Nested} {a b : State} (like : a.like b) (s : Text) (k : Bracket)
    (target : Affected.Target) (before before' : Option Nat) :
    (outputLink nested a s k target = none ∧ outputLink nested b s k target = none) ∨
      ∃ p p', outputLink nested a s k target = some p ∧ outputLink nested b s k target = some p' ∧
        Agrees before before' s p p' := by
  have same : (⟨true, a.inRaw, false⟩ : State) = ⟨true, b.inRaw, false⟩ := by rw [like.2]
  unfold outputLink
  dsimp only
  rw [same]
  split
  · exact .inl ⟨rfl, rfl⟩
  · exact .inr ⟨_, _, rfl, rfl, rfl, rfl, ⟨like.1, by dsimp only; rw [like.2]⟩, .inl rfl⟩

/-- Both give no token here, or both give the same. -/
def Both (before before' : Option Nat) (s : Text) (o o' : Option Piece) : Prop :=
  (o = none ∧ o' = none) ∨ ∃ p p', o = some p ∧ o' = some p' ∧ Agrees before before' s p p'

theorem Both.or {before before' : Option Nat} {s : Text} {o o' q q' : Option Piece} (h : Both before before' s o o')
    (h' : Both before before' s q q') : Both before before' s (o <|> q) (o' <|> q') := by
  rcases h with ⟨rfl, rfl⟩ | ⟨p, p', rfl, rfl, h⟩
  · exact h'
  · exact .inr ⟨p, p', rfl, rfl, h⟩

theorem Both.map {α : Type} {before before' : Option Nat} {s : Text} (o : Option α) {f g : α → Piece}
    (h : ∀ x, Agrees before before' s (f x) (g x)) : Both before before' s (o.map f) (o.map g) := by
  cases o with
  | none => exact .inl ⟨rfl, rfl⟩
  | some x => exact .inr ⟨_, _, rfl, rfl, h x⟩

theorem Both.ite {before before' : Option Nat} {s : Text} {c c' : Bool} (same : c = c') {o o' : Option Piece}
    (h : Both before before' s o o') : Both before before' s (if c then none else o) (if c' then none else o') := by
  subst same
  cases c
  · exact h
  · exact .inl ⟨rfl, rfl⟩

theorem piece_agrees {nested : Nested} (respects : Respects nested) {a b : State} (like : a.like b) {s masked masked' : Text}
    {mails mails' : List (Nat × Nat)} {before before' : Option Nat}
    (sees : Sees unicode s masked mails before masked' mails' before') :
    Agrees before before' s (piece unicode (fun _ => none) nested a s masked mails before)
      (piece unicode (fun _ => none) nested b s masked' mails' before') := by
  have simple (t : Token) (k : Nat) (o : Option Nat) : Agrees before before' s ⟨t, k, a, o⟩ ⟨t, k, b, o⟩ :=
    ⟨rfl, rfl, like, .inl rfl⟩
  have escape : Both before before' s (escapePiece a s) (escapePiece b s) := by
    unfold escapePiece
    split
    · split
      · exact .inr ⟨_, _, rfl, rfl, simple _ _ _⟩
      · exact .inl ⟨rfl, rfl⟩
    · exact .inl ⟨rfl, rfl⟩
  have tag : Both before before' s (tagPiece a s) (tagPiece b s) := by
    unfold tagPiece
    rw [like.1, like.2]
    exact .map _ fun _ => ⟨rfl, rfl, ⟨rfl, rfl⟩, .inl rfl⟩
  have link : Both before before' s (linkPiece nested a s) (linkPiece nested b s) := by
    unfold linkPiece
    cases linkRule s with
    | none => exact .inl ⟨rfl, rfl⟩
    | some k => exact .ite rfl (outputLink_agrees like s k _ _ _)
  have ref : Both before before' s (refPiece (fun _ => none) nested a s) (refPiece (fun _ => none) nested b s) := by
    unfold refPiece
    cases refRule s with
    | none => exact .inl ⟨rfl, rfl⟩
    | some k =>
      refine .ite rfl (.inr ⟨_, _, rfl, rfl, ?_, rfl, like, .inl rfl⟩)
      dsimp only; rw [like.2]
  have surplus : Both before before' s (surplusPiece a s masked mails before) (surplusPiece b s masked' mails' before') := by
    unfold surplusPiece
    dsimp only
    cases mark : s.headD 0 != 42 && s.headD 0 != 95 && s.headD 0 != 126 with
    | true => exact .inl ⟨rfl, rfl⟩
    | false =>
      have isIn : s.headD 0 ∈ ([42, 95, 126] : Text) := by
        simp only [Bool.and_eq_false_iff, bne_eq_false_iff_eq] at mark
        rcases mark with (h | h) | h <;> rw [h] <;> decide
      simp only [Bool.false_eq_true, ↓reduceIte]
      rw [ahead_zero, ahead_zero, sees.mail, like.1]
      refine .ite rfl ?_
      have last := sees.last _ isIn rfl
      have partners := sees.partners _ isIn rfl
      unfold partnersOf at partners
      rw [partners]
      by_cases le : lastCloser (s.headD 0) masked ≤ (masked.length - s.length : Nat)
      · rw [ite_eq_left le, ite_eq_left (last.mp le)]
        exact .inr ⟨_, _, rfl, rfl, by simp only [plainRun, like.2], rfl, like, .inl rfl⟩
      · rw [ite_eq_right le, ite_eq_right fun h => le (last.mpr h)]
        refine .ite rfl (.inr ⟨_, _, rfl, rfl, by simp only [plainRun, like.2], rfl, like, ?_⟩)
        unfold plainRun
        dsimp only
        split
        · rename_i line; exact .inr ⟨by simpa using line, rfl, rfl⟩
        · exact .inl rfl
  have span (info : Text → Info) (size outer : Nat) :
      Agrees before before' s (spanPiece nested a s info size outer) (spanPiece nested b s info size outer) := by
    unfold spanPiece
    have := respects a b (((s.take size).drop outer).take ((s.take size).length - 2 * outer)) like
    exact ⟨by dsimp only; rw [this.1], rfl, this.2, .inl rfl⟩
  have emphasis : Both before before' s (emphasisPiece unicode nested a s masked before)
      (emphasisPiece unicode nested b s masked' before') := by
    unfold emphasisPiece
    dsimp only
    split
    · rename_i mark
      rw [sees.emphasis (by simpa using mark)]
      exact .map _ fun _ => span _ _ _
    · split
      · rename_i mark
        rw [sees.deleted (by simpa using mark)]
        exact .map _ fun _ => span _ _ _
      · exact .inl ⟨rfl, rfl⟩
  have code : Both before before' s (codePiece a s) (codePiece b s) := .map _ fun _ => simple _ _ _
  have line : Both before before' s (breakPiece a s) (breakPiece b s) := by
    unfold breakPiece
    dsimp only
    split
    · exact .inl ⟨rfl, rfl⟩
    · exact .inr ⟨_, _, rfl, rfl, simple _ _ _⟩
  have auto : Both before before' s (autolinkPiece a s) (autolinkPiece b s) := .map _ fun _ => simple _ _ _
  have words (next : Option Nat) : Agrees before before' s (wordsPiece a (reach next s) before)
      (wordsPiece b (reach next s) before') := by
    unfold wordsPiece
    refine ⟨by dsimp only; rw [like.2], rfl, like, ?_⟩
    dsimp only
    split
    · rename_i last
      by_cases first : s.headD 0 = 95
      · exact .inr ⟨first, rfl, rfl⟩
      · exact absurd (by simpa using last) (words_last (s := reach next s) (by rw [reach_head]; exact first))
    · exact .inl rfl
  have plain : Agrees before before' s (plainPiece a s masked.length mails before)
      (plainPiece b s masked'.length mails' before') := by
    rw [plain_ahead, plain_ahead, sees.mail, like.1]
    have url (c : Bool) : Both before before' s (if c then urlPiece a s else none) (if c then urlPiece b s else none) := by
      cases c
      · exact .inl ⟨rfl, rfl⟩
      · exact .map _ fun _ => simple _ _ _
    dsimp only
    rcases url _ with ⟨one, two⟩ | ⟨p, p', one, two, h⟩
    · rw [one, two]; exact words _
    · rw [one, two]; exact h
  unfold piece
  rcases escape.or (tag.or (link.or (ref.or (surplus.or (emphasis.or (code.or (line.or auto))))))) with
    ⟨one, two⟩ | ⟨p, p', one, two, h⟩
  · rw [one, two]; exact plain
  · rw [one, two]; exact h

/-! ## The whole pass -/

/-- Two passes give the same, if they see the same at every place. -/
theorem pass_agrees {nested : Nested} (respects : Respects nested) {masked masked' : Text} {mails mails' : List (Nat × Nat)}
    {rel : Text → Option Nat → Option Nat → Prop}
    (sees : ∀ s before before', s ≠ [] → rel s before before' → Sees unicode s masked mails before masked' mails' before')
    (next : ∀ s before before' k o o', rel s before before' →
      (o = o' ∨ s.headD 0 = 95 ∧ o = before ∧ o' = before') → rel (s.drop k) o o')
    {s : Text} {before before' : Option Nat} {a b : State} (last : Option Token) (like : a.like b) (start : rel s before before') :
    (pass unicode (fun _ => none) nested masked mails a before last s).1 =
        (pass unicode (fun _ => none) nested masked' mails' b before' last s).1 ∧
      (pass unicode (fun _ => none) nested masked mails a before last s).2.like
        (pass unicode (fun _ => none) nested masked' mails' b before' last s).2 := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing s before before' a b last with
  | ind n ih =>
    rw [pass, pass]
    by_cases nil : s = []
    · rw [dite_eq_left nil, dite_eq_left nil]; exact ⟨rfl, like⟩
    · rw [dite_eq_right nil, dite_eq_right nil]
      have h := piece_agrees respects like (sees s before before' nil start)
      have short : ∀ k, (s.drop (k + 1)).length < n := by
        intro k; have := length_pos_iff.mpr nil; rw [length_drop]; omega
      have go (last : Option Token) := ih _ (short _) last h.state
        (next s before before' ((piece unicode (fun _ => none) nested a s masked mails before).size - 1 + 1) _ _ start h.before) rfl
      dsimp only
      rw [← h.token, ← h.size]
      split
      · exact go _
      · have := go (some (piece unicode (fun _ => none) nested a s masked mails before).token)
        exact ⟨by rw [this.1], this.2⟩

theorem Sees.same (s masked : Text) (mails : List (Nat × Nat)) (before : Option Nat) :
    Sees unicode s masked mails before masked mails before :=
  ⟨rfl, fun _ _ _ => Iff.rfl, fun _ _ _ => rfl, fun _ => rfl, fun _ => rfl⟩

theorem inlineAt_respects (n : Nat) : Respects (inlineAt unicode (fun _ => none) n) := by
  induction n with
  | zero => exact fun _ _ _ like => ⟨rfl, like⟩
  | succ n ih =>
    intro a b t like
    exact pass_agrees ih (rel := fun _ b b' => b = b') (fun _ _ _ _ eq => eq ▸ .same ..)
      (fun _ _ _ _ _ _ eq h => h.elim id fun h => h.2.1.trans (eq.trans h.2.2.symm)) none like rfl

theorem deep_respects : Respects (deep unicode) := fun a b t like => inlineAt_respects t.length a b t like

end Incremental.Marked
