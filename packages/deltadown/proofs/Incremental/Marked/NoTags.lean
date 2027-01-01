import Incremental.Marked.Fixed

/-!
# A text without tags

Only a tag opens or closes an anchor or a raw element. So the state after a text without an
angle bracket is the state before it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

theorem deep_pass (state : State) (s : Text) : deep unicode state s =
    pass unicode (fun _ => none) (deep unicode) (veil unicode s) (emails s.length 0 true s) state none none s := by
  unfold deep
  cases size : s.length with
  | zero => rw [length_eq_zero_iff.mp size]; unfold inlineAt pass; rfl
  | succ n =>
    have step : inlineAt unicode (fun _ => none) (n + 1) state s = pass unicode (fun _ => none)
      (inlineAt unicode (fun _ => none) n) (veil unicode s) (emails s.length 0 true s) state none none s := rfl
    rw [step, size]
    exact pass_short fun state t small => inlineAt_levels (n := n) (m := t.length) (by omega) (Nat.le_refl _)

theorem linkRule_label {s : Text} {b : Bracket} (h : linkRule s = some b) : ∀ u ∈ b.label, u ∈ s := by
  obtain ⟨⟨isImage, inner⟩, start, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨k, _, h⟩ := exists_of_findSome?_eq_some h
  have sub : ∀ u ∈ inner, u ∈ s := by
    unfold bracketStart at start
    split at start
    · cases start; exact fun u h => mem_cons_of_mem _ (mem_cons_of_mem _ h)
    · cases start; exact fun u h => mem_cons_of_mem _ h
    · contradiction
  dsimp only at h
  split at h
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact fun u h => sub u ((take_sublist _ _).subset h)
  · contradiction

/-- The function for the text in a span keeps the state for all shorter texts. -/
abbrev Keeps (nested : Nested) (n : Nat) : Prop := ∀ state t, t.length < n → 60 ∉ t → (nested state t).2.like state

theorem piece_plain {nested : Nested} {state : State} {s masked : Text} {mails : List (Nat × Nat)} {b : Option Nat}
    (keeps : Keeps nested s.length) (free : 60 ∉ s) (more : s ≠ []) :
    (piece unicode (fun _ => none) nested state s masked mails b).state.like state := by
  have head : s.headD 0 ≠ 60 := by
    cases s with
    | nil => decide
    | cons u s => rintro rfl; exact free mem_cons_self
  have span {info : Text → Info} {size outer : Nat} (out : outer = 1 ∨ outer = 2) :
      (spanPiece nested state s info size outer).state.like state := by
    refine keeps state _ ?_ fun h => free ?_
    · have := length_pos_iff.mpr more
      simp only [length_take, length_drop]; omega
    · exact (take_sublist _ _).subset ((drop_sublist _ _).subset ((take_sublist _ _).subset h))
  refine piece_cases (P := fun q => q.state.like state) ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_
  · intro q h
    unfold escapePiece at h
    split at h
    · obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h; exact .same _
    · contradiction
  · intro q h; rw [tag_none head] at h; contradiction
  · intro q h
    obtain ⟨k, rule, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    unfold outputLink at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    have := keeps { state with inLink := true, emitted := false } k.label (linkRule_short rule)
      fun h => free (linkRule_label rule _ h)
    refine ⟨rfl, ?_⟩
    dsimp only
    split
    · rfl
    · exact this.2
  · intro q h
    obtain ⟨k, _, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact .same _
  · intro q h
    unfold surplusPiece at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    split at h
    · cases h; exact .same _
    · obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
      cases h; exact .same _
  · intro q h
    unfold emphasisPiece at h
    dsimp only at h
    split at h
    · obtain ⟨⟨_, outer⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
      exact span (emphasis_outer found)
    · obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      obtain ⟨_, found, rfl⟩ := Option.map_eq_some_iff.mp h
      exact span (deleted_outer found)
  · intro q h
    obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact .same _
  · intro q h
    unfold breakPiece at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact .same _
  · intro q h; rw [autolink_none head] at h; contradiction
  · generalize eq : plainPiece state s masked.length mails b = q
    rw [plain_ahead] at eq
    dsimp only at eq
    generalize (if state.inLink = true then none else ahead mails (masked.length - s.length)) = next at eq
    split at eq
    · cases url : urlPiece state s with
      | none => rw [url] at eq; subst eq; exact .same _
      | some p =>
        rw [url] at eq
        cases eq
        obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp url
        exact .same _
    · subst eq; exact .same _

theorem State.like.trans {a b c : State} (h : a.like b) (h' : b.like c) : a.like c := ⟨h.1.trans h'.1, h.2.trans h'.2⟩

theorem pass_plain {nested : Nested} {state : State} {s masked : Text} {mails : List (Nat × Nat)} {b : Option Nat}
    {last : Option Token} (keeps : Keeps nested s.length) (free : 60 ∉ s) :
    (pass unicode (fun _ => none) nested masked mails state b last s).2.like state := by
  generalize size : s.length = n at keeps
  induction n using Nat.strongRecOn generalizing state b last s with
  | ind n ih =>
    rw [pass]
    dsimp only
    split
    · exact .same _
    · rename_i more
      have short {k : Nat} : (s.drop (k + 1)).length < n := by
        have := length_pos_iff.mpr more
        rw [length_drop]; omega
      have step := piece_plain (unicode := unicode) (state := state) (masked := masked) (mails := mails) (b := b)
        (size ▸ keeps) free more
      generalize piece unicode (fun _ => none) nested state s masked mails b = q at step ⊢
      have next (b : Option Nat) (last : Option Token) (k : Nat) :=
        ih _ short (state := q.state) (b := b) (last := last) (s := s.drop (k + 1))
          (fun h => free ((drop_sublist _ _).subset h)) rfl fun state t small => keeps state t (Nat.lt_trans small short)
      split
      · exact (next ..).trans step
      · exact (next ..).trans step

/-- Without an angle bracket the state stays the same. -/
theorem deep_plain {s : Text} (free : 60 ∉ s) (state : State) : (deep unicode state s).2.like state := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing state s with
  | ind n ih =>
    rw [deep_pass]
    exact pass_plain (fun state t small none => ih _ (size ▸ small) none state rfl) free

end Incremental.Marked
