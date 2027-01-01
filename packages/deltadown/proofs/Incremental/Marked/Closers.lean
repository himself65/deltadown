import Incremental.Marked.VeilSpans

/-!
# Closing runs in two parts

If no run goes from one part of the mask to the other, the closing runs of the whole are
the ones of both parts.
-/
namespace Incremental.Marked
open List

theorem closers_shift (u : UInt16) (n c p : Nat) (spaced : Bool) (s : Text) :
    closers u n (c + p) spaced s = (closers u n p spaced s).map fun (k, l) => (c + k, l) := by
  induction n generalizing p spaced s with
  | zero => rfl
  | succ n ih =>
    cases s with
    | nil => rfl
    | cons v s =>
      rw [closers, closers]
      dsimp only
      split
      · rw [Nat.add_assoc, ih, map_append]; cases spaced <;> rfl
      · rw [Nat.add_assoc, ih]

theorem runOf_cons (u : UInt16) (s : Text) : runOf u (u :: s) = runOf u s + 1 := by simp [runOf]

theorem closers_enough (u : UInt16) {n m : Nat} (p : Nat) (spaced : Bool) {s : Text} (one : s.length ≤ n)
    (two : s.length ≤ m) : closers u n p spaced s = closers u m p spaced s := by
  induction n generalizing m p spaced s with
  | zero => rw [length_eq_zero_iff.mp (Nat.le_zero.mp one)]; cases m <;> rfl
  | succ n ih =>
    cases s with
    | nil => cases m <;> rfl
    | cons v s =>
      rw [length_cons] at one two
      obtain ⟨m, rfl⟩ : ∃ i, m = i + 1 := ⟨m - 1, by omega⟩
      rw [closers, closers]
      dsimp only
      split
      · rename_i same
        obtain rfl : v = u := by simpa using same
        have : ((v :: s).drop (runOf v (v :: s))).length ≤ s.length := by
          rw [length_drop, runOf_cons, length_cons]; omega
        rw [ih (m := m) _ _ (by omega) (by omega)]
      · rw [ih (m := m) _ _ (by omega) (by omega)]

/-- Only a run at the start asks for a space before it. -/
theorem closers_spaced {u : UInt16} {s : Text} (other : s.head? ≠ some u) (n p : Nat) (a b : Bool) :
    closers u n p a s = closers u n p b s := by
  cases n with
  | zero => rfl
  | succ n =>
    cases s with
    | nil => rfl
    | cons v s =>
      have : (v == u) = false := by simpa using other
      rw [closers, closers, this]
      rfl

theorem runOf_append {u : UInt16} {x : Text} (more : x ≠ []) (y : Text) (h : x.getLast? ≠ some u ∨ y.head? ≠ some u) :
    runOf u (x ++ y) = runOf u x := by
  by_cases all : ∀ v ∈ x, (v == u) = true
  · have next : y.head? ≠ some u := by
      refine h.resolve_left fun h => h ?_
      rw [getLast?_eq_some_getLast more]
      exact congrArg some (by simpa using all _ (getLast_mem more))
    have : y.takeWhile (· == u) = [] := by
      cases y with
      | nil => rfl
      | cons v y => exact takeWhile_cons_of_neg (by simpa using next)
    unfold runOf
    rw [takeWhile_append_all all, takeWhile_all all, this, append_nil]
  · unfold runOf
    rw [takeWhile_append_not all]

/-- A run of `u` at the start of `y` is the start of a run, and it stands after a space. -/
def Edge (u : UInt16) (x y : Text) : Prop := x = [] ∨ x.getLast? = some 32 ∨ x.getLast? = some 10 ∨ y.head? ≠ some u

theorem closers_split {u : UInt16} (mark : u ≠ 32 ∧ u ≠ 10) {n p : Nat} {spaced : Bool} {x y : Text}
    (edge : Edge u x y) (first : x = [] → spaced = true ∨ y.head? ≠ some u) (enough : (x ++ y).length ≤ n) :
    ∃ front, (∀ r ∈ front, r.1 < p + x.length) ∧
      closers u n p spaced (x ++ y) = front ++ closers u y.length (p + x.length) true y := by
  induction n generalizing p spaced x with
  | zero =>
    have := length_eq_zero_iff.mp (Nat.le_zero.mp enough)
    obtain ⟨rfl, rfl⟩ := append_eq_nil_iff.mp this
    exact ⟨[], by simp, rfl⟩
  | succ n ih =>
    cases x with
    | nil =>
      refine ⟨[], by simp, ?_⟩
      rw [nil_append] at enough ⊢
      rw [nil_append, length_nil, Nat.add_zero, closers_enough u p spaced enough (Nat.le_refl y.length)]
      rcases first rfl with rfl | other
      · rfl
      · exact closers_spaced other ..
    | cons v x =>
      rw [cons_append, length_cons, length_append] at enough
      rw [cons_append, closers]
      dsimp only
      split
      · rename_i same
        obtain rfl : v = u := by simpa using same
        have side : (v :: x).getLast? ≠ some v ∨ y.head? ≠ some v := by
          rcases edge with h | h | h | h
          · contradiction
          · rw [h]; exact .inl (by simpa using Ne.symm mark.1)
          · rw [h]; exact .inl (by simpa using Ne.symm mark.2)
          · exact .inr h
        have run : runOf v (v :: (x ++ y)) = runOf v (v :: x) := runOf_append (x := v :: x) (by simp) y side
        have full : 0 < runOf v (v :: x) := by rw [runOf_cons]; omega
        have le := runOf_le v (v :: x)
        have left : (v :: (x ++ y)).drop (runOf v (v :: x)) = (v :: x).drop (runOf v (v :: x)) ++ y :=
          drop_append_of_le_length (l₁ := v :: x) le
        have last (more : (v :: x).drop (runOf v (v :: x)) ≠ []) :
            ((v :: x).drop (runOf v (v :: x))).getLast? = (v :: x).getLast? := by
          conv => rhs; rw [← take_append_drop (runOf v (v :: x)) (v :: x)]
          exact (getLast?_right more).symm
        have other (none : (v :: x).drop (runOf v (v :: x)) = []) : y.head? ≠ some v := by
          refine side.resolve_left fun h => h ?_
          have whole : v :: x = replicate (runOf v (v :: x)) v := by
            obtain ⟨t, eq, _⟩ := runOf_split v (v :: x)
            have := congrArg (List.drop (runOf v (v :: x))) eq
            rw [none, drop_left' (by simp)] at this
            rw [← this, append_nil] at eq
            exact eq
          rw [whole, getLast?_replicate, ite_eq_right (by omega)]
        obtain ⟨front, before, eq⟩ := ih (p := p + runOf v (v :: x)) (spaced := false)
          (x := (v :: x).drop (runOf v (v :: x))) (by
            by_cases more : (v :: x).drop (runOf v (v :: x)) = []
            · exact .inl more
            · rcases edge with h | h | h | h
              · contradiction
              · exact .inr (.inl (by rw [last more, h]))
              · exact .inr (.inr (.inl (by rw [last more, h])))
              · exact .inr (.inr (.inr h)))
          (fun none => .inr (other none)) (by rw [length_append, length_drop, length_cons]; rw [length_cons] at le; omega)
        have size : p + runOf v (v :: x) + ((v :: x).drop (runOf v (v :: x))).length = p + (v :: x).length := by
          rw [length_drop]; omega
        rw [size] at before eq
        rw [run, left, eq]
        refine ⟨(if spaced then [] else [(p, runOf v (v :: x))]) ++ front, fun r h => ?_, by rw [append_assoc]⟩
        rcases mem_append.mp h with h | h
        · split at h
          · contradiction
          · rw [mem_singleton.mp h, length_cons]; dsimp only; omega
        · exact before r h
      · obtain ⟨front, before, eq⟩ := ih (p := p + 1) (spaced := asciiSpace v) (x := x) (by
            rcases edge with h | h | h | h
            · contradiction
            · by_cases more : x = []
              · exact .inl more
              · exact .inr (.inl (by rw [← h]; exact (getLast?_right (a := [v]) more).symm))
            · by_cases more : x = []
              · exact .inl more
              · exact .inr (.inr (.inl (by rw [← h]; exact (getLast?_right (a := [v]) more).symm)))
            · exact .inr (.inr (.inr h)))
          (fun nil => by
            subst nil
            rcases edge with h | h | h | h
            · contradiction
            · left; cases h; rfl
            · left; cases h; rfl
            · exact .inr h) (by rw [length_append]; omega)
        refine ⟨front, fun r h => ?_, ?_⟩
        · have := before r h; rw [length_cons]; omega
        · rw [eq, length_cons]; congr 2; omega

/-- The closing runs of both parts of a mask -/
theorem closers_parts {u : UInt16} (mark : u ≠ 32 ∧ u ≠ 10) {x y : Text} (edge : Edge u x y) :
    ∃ front, (∀ r ∈ front, r.1 < x.length) ∧ closers u (x ++ y).length 0 true (x ++ y) =
      front ++ (closers u y.length 0 true y).map fun (k, l) => (x.length + k, l) := by
  obtain ⟨front, before, eq⟩ := closers_split mark (p := 0) edge (fun _ => .inl rfl) (Nat.le_refl (x ++ y).length)
  rw [Nat.zero_add] at before eq
  refine ⟨front, before, ?_⟩
  rw [eq, ← closers_shift, Nat.add_zero]

/-- The last closing run is in the second part, or there is none in it. -/
theorem lastCloser_parts {u : UInt16} (mark : u ≠ 32 ∧ u ≠ 10) {x y : Text} (edge : Edge u x y) :
    (lastCloser u y = -1 ∧ lastCloser u (x ++ y) < x.length) ∨ lastCloser u (x ++ y) = x.length + lastCloser u y := by
  obtain ⟨front, before, eq⟩ := closers_parts mark edge
  unfold lastCloser
  rw [eq]
  cases last : (closers u y.length 0 true y).getLast? with
  | none =>
    left
    rw [getLast?_eq_none_iff] at last
    rw [last, map_nil, append_nil]
    refine ⟨rfl, ?_⟩
    cases last : front.getLast? with
    | none => dsimp only; omega
    | some r =>
      have := before r (mem_of_getLast? last)
      obtain ⟨k, l⟩ := r
      dsimp only at this ⊢; omega
  | some r =>
    right
    rw [getLast?_append, getLast?_map, last]
    obtain ⟨k, l⟩ := r
    dsimp only [Option.map_some, Option.some_or]
    omega

theorem partners_parts {u : UInt16} (mark : u ≠ 32 ∧ u ≠ 10) {x y : Text} (edge : Edge u x y) (i : Nat) :
    (((closers u (x ++ y).length 0 true (x ++ y)).filter fun (start, _) => x.length + i ≤ start).map (·.2)).sum =
      (((closers u y.length 0 true y).filter fun (start, _) => i ≤ start).map (·.2)).sum := by
  obtain ⟨front, before, eq⟩ := closers_parts mark edge
  have none : front.filter (fun (start, _) => decide (x.length + i ≤ start)) = [] := by
    refine filter_eq_nil_iff.mpr fun r h => ?_
    have := before r h
    obtain ⟨k, l⟩ := r
    dsimp only at this ⊢
    simp; omega
  rw [eq, filter_append, none, nil_append, filter_map, map_map]
  congr 2
  refine filter_congr fun r _ => ?_
  obtain ⟨k, l⟩ := r
  simp

end Incremental.Marked
