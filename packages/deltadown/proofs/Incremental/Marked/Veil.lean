import Incremental.Marked.Deep
import Incremental.Marked.Scan

/-!
# The mask from left to right

Without definitions the mask of a text is made in one pass, which has no memory except
for a backtick before its place. So the mask of a text is the mask of its start and then the
mask of its rest, if the pass comes to the place between them.
-/
namespace Incremental.Marked
open List

/-! ## Sizes -/

theorem skipText_length {n : Nat} {s after : Text} (h : skipText n s = some after) :
    after.length + 2 ≤ s.length := by
  induction n generalizing s with
  | zero => contradiction
  | succ n ih =>
    unfold skipText at h
    split at h
    · contradiction
    · rename_i u t
      split at h
      · obtain ⟨next, h⟩ := Option.ite_none_right_eq_some.mp h
        cases h
        cases t with
        | nil => simp at next
        | cons => simp
      · split at h
        · contradiction
        · split at h
          · obtain ⟨⟨_, size⟩, _, h⟩ := Option.bind_eq_some_iff.mp h
            have := ih h
            rw [length_drop] at this
            omega
          · have := ih h
            simp; omega

theorem skipTarget_length {inner : Bool} {s after : Text} (h : skipTarget inner s = some after) :
    after.length + 1 ≤ s.length := by
  fun_induction skipTarget inner s with
  | case1 => contradiction
  | case2 => cases h; simp
  | case3 => contradiction
  | case4 _ _ _ _ _ ih => have := ih h; simp; omega
  | case5 => contradiction
  | case6 _ _ _ _ _ _ _ ih => have := ih h; simp at this ⊢; omega
  | case7 _ _ _ _ _ _ ih => have := ih h; simp at this ⊢; omega
  | case8 => cases h; simp
  | case9 _ _ _ _ _ _ _ ih => have := ih h; simp at this ⊢; omega

theorem simpleCode_size {s : Text} {run size : Nat} (h : simpleCode s = some (run, size)) :
    0 < run ∧ 2 * run < size ∧ size ≤ s.length := by
  unfold simpleCode at h
  dsimp only at h
  split at h
  · rename_i ok
    cases h
    simp only [Bool.and_eq_true, bne_iff_ne, ne_eq, beq_iff_eq] at ok
    obtain ⟨⟨run, inner⟩, close⟩ := ok
    have one := runOf_le 96 s
    have two := (takeWhile_sublist (l := s.drop (runOf 96 s)) (· != 96)).length_le
    have three := runOf_le 96 (s.drop (runOf 96 s + ((s.drop (runOf 96 s)).takeWhile (· != 96)).length))
    rw [close] at three
    rw [length_drop] at two three
    omega
  · contradiction

theorem attributes_length {space : UInt16 → Bool} {n : Nat} {s after : Text}
    (h : attributes space n s = some after) : after.length < s.length := by
  induction n generalizing s with
  | zero => contradiction
  | succ n ih =>
    unfold attributes at h
    have le := dropWhile_length space s
    split at h
    · rename_i eq
      cases h; rw [eq] at le; simp at le; omega
    · rename_i eq
      cases h; rw [eq] at le; simp at le; omega
    · split at h
      · contradiction
      · obtain ⟨t, one, two⟩ := Option.bind_eq_some_iff.mp h
        have := tagAttribute_length one
        have := ih two
        omega

theorem tagSize_bounds {s : Text} {k : Nat} (h : tagSize s = some k) : 3 ≤ k ∧ k ≤ s.length := by
  have into {mark inner : Text} (long : inner.length + 2 ≤ s.length) (full : 0 < mark.length)
      (h : ((find mark inner).map fun i => s.length - (inner.drop (i + mark.length)).length) = some k)
      (found : ∀ i, find mark inner = some i → i + mark.length ≤ inner.length) :
      3 ≤ k ∧ k ≤ s.length := by
    obtain ⟨i, isAt, rfl⟩ := Option.map_eq_some_iff.mp h
    have := found i isAt
    rw [length_drop]; omega
  have found (mark : Text) : ∀ (inner : Text) (i : Nat), find mark inner = some i → i + mark.length ≤ inner.length := by
    intro inner
    induction inner with
    | nil =>
      intro i h
      unfold find at h
      split at h
      · rename_i e; cases h; simp [isEmpty_iff.mp e]
      · contradiction
    | cons u inner ih =>
      intro i h
      unfold find at h
      split at h
      · rename_i pre
        cases h
        have := (isPrefixOf_iff_prefix.mp pre).length_le
        omega
      · obtain ⟨j, isAt, rfl⟩ := Option.map_eq_some_iff.mp h
        have := ih j isAt
        simp; omega
  unfold tagSize at h
  dsimp only at h
  split at h
  · rename_i inner
    split at h
    · rename_i head
      cases h
      cases inner with
      | nil => simp at head
      | cons => simp
    · split at h
      · rename_i pre
        cases h
        have := (isPrefixOf_iff_prefix.mp pre).length_le
        simp [units, HtmlOpener.units] at this ⊢; omega
      · exact into (by simp) (by decide) h fun i => found _ _ i
  · rename_i inner _
    split at h
    · rename_i pre
      have := (isPrefixOf_iff_prefix.mp pre).length_le
      exact into (inner := inner.drop 7) (by simp) (by decide) h fun i => found _ _ i
    · split at h
      · exact into (by simp) (by decide) h fun i => found _ _ i
      · contradiction
  · exact into (by simp) (by decide) h fun i => found _ _ i
  · rename_i inner
    split at h
    · contradiction
    · split at h
      · rename_i eq
        cases h
        have one := dropWhile_length white (inner.dropWhile fun u => letter u || digit u || u == 45)
        have two := dropWhile_length (fun u => letter u || digit u || u == 45) inner
        rw [eq] at one
        simp at one two ⊢; omega
      · contradiction
  · rename_i inner _ _ _ _
    split at h
    · contradiction
    · rename_i head
      obtain ⟨after, eq, rfl⟩ := Option.map_eq_some_iff.mp h
      have one := attributes_length eq
      have two := dropWhile_length (fun u => letter u || digit u || u == 45) inner
      have three : (inner.dropWhile fun u => letter u || digit u || u == 45).length < inner.length := by
        cases inner with
        | nil => simp at head
        | cons u inner =>
          have : letter u = true := by simpa using head
          rw [dropWhile_cons_of_pos (by simp [this])]
          have := dropWhile_length (fun u => letter u || digit u || u == 45) inner
          simp; omega
      simp; omega
  · contradiction

theorem autolinkSize_bounds {s : Text} {k : Nat} {isMail : Bool} (h : autolinkSize s = some (k, isMail)) :
    2 ≤ k ∧ k ≤ s.length := by
  have fits {inner : Text} {n : Nat} (h : (inner.drop n).head? = some 62) : n + 2 ≤ (60 :: inner).length := by
    have : (inner.drop n).length ≠ 0 := by intro none; rw [length_eq_zero_iff.mp none] at h; contradiction
    rw [length_drop] at this
    simp; omega
  unfold autolinkSize at h
  split at h
  · dsimp only at h
    split at h
    · obtain ⟨close, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h
      exact ⟨by omega, fits (by simpa using close)⟩
    · split at h
      · obtain ⟨close, h⟩ := Option.ite_none_right_eq_some.mp h
        cases h
        simp only [Bool.and_eq_true, beq_iff_eq] at close
        exact ⟨by omega, fits close.2⟩
      · contradiction
  · contradiction

/-! ## Runs and code -/

theorem runOf_split (u : UInt16) (s : Text) : ∃ t, s = replicate (runOf u s) u ++ t ∧ t.head? ≠ some u := by
  refine ⟨s.dropWhile (· == u), ?_, ?_⟩
  · have : s.takeWhile (· == u) = replicate (runOf u s) u :=
      eq_replicate_iff.mpr ⟨rfl, fun v h => by simpa using all_eq_true.mp all_takeWhile v h⟩
    rw [← this, takeWhile_append_dropWhile]
  · intro h
    have := head?_dropWhile_not (· == u) s
    rw [h] at this
    simp at this

theorem runOf_of {u : UInt16} {n : Nat} {t : Text} (h : t.head? ≠ some u) : runOf u (replicate n u ++ t) = n := by
  have stop : t.takeWhile (· == u) = [] := by
    cases t with
    | nil => rfl
    | cons v t => rw [takeWhile_cons_of_neg]; simpa using h
  unfold runOf
  rw [takeWhile_append_of_pos (by simp), stop, append_nil, length_replicate]

/-- The closing run ends where no backtick comes next, and no backtick stands before it. -/
theorem codeCloser_some {n place run k : Nat} {s : Text} (h : codeCloser n place run s = some k)
    (le : run ≤ place) : ∃ a b front, s = a ++ b ∧ k + n = place + a.length ∧ b.head? ≠ some 96 ∧
      replicate run 96 ++ a = front ++ replicate n 96 ∧ front.getLast? ≠ some 96 := by
  induction s generalizing place run with
  | nil =>
    unfold codeCloser at h
    obtain ⟨eq, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h
    obtain rfl : run = n := by simpa using eq
    exact ⟨[], [], [], rfl, by simp; omega, by simp, by simp, by simp⟩
  | cons u s ih =>
    unfold codeCloser at h
    split at h
    · rename_i tick
      obtain rfl : u = 96 := by simpa using tick
      obtain ⟨a, b, front, rfl, size, stop, whole, last⟩ := ih h (by omega)
      refine ⟨96 :: a, b, front, rfl, by simp; omega, stop, ?_, last⟩
      rw [← whole, replicate_succ', append_assoc, singleton_append]
    · rename_i tick
      split at h
      · rename_i eq
        cases h
        obtain rfl : run = n := by simpa using eq
        exact ⟨[], u :: s, [], rfl, by simp; omega, by simpa using tick, by simp, by simp⟩
      · obtain ⟨a, b, front, rfl, size, stop, whole, last⟩ := ih h (Nat.zero_le _)
        refine ⟨u :: a, b, replicate run 96 ++ u :: front, rfl, by simp; omega, stop, ?_, ?_⟩
        · rw [append_assoc, cons_append, ← whole]; rfl
        · rw [getLast?_append, getLast?_cons]
          cases e : front.getLast? with
          | none => simpa using tick
          | some v => rw [e] at last; simpa using last

/-- A closing run is found again if more text comes after the unit after it. -/
theorem codeCloser_more {n place run k : Nat} {s : Text} (z : Text) (h : codeCloser n place run s = some k)
    (le : run ≤ place) (next : k + n < place + s.length) : codeCloser n place run (s ++ z) = some k := by
  induction s generalizing place run with
  | nil =>
    unfold codeCloser at h
    obtain ⟨eq, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h
    obtain rfl : run = n := by simpa using eq
    simp at next; omega
  | cons u s ih =>
    unfold codeCloser at h
    rw [cons_append, codeCloser]
    simp only [length_cons] at next
    split
    · rename_i tick
      rw [ite_eq_left tick] at h
      exact ih h (by omega) (by omega)
    · rename_i tick
      rw [ite_eq_right tick] at h
      split
      · rename_i eq
        rw [ite_eq_left eq] at h; exact h
      · rename_i eq
        rw [ite_eq_right eq] at h
        exact ih h (Nat.zero_le _) (by omega)

/-- A code span with its two runs. -/
theorem codeSpan_some {s : Text} {run close : Nat} (h : codeSpan s = some (run, close)) :
    ∃ inner after, s = replicate run 96 ++ inner ++ replicate run 96 ++ after ∧ close = run + inner.length ∧
      0 < run ∧ inner ≠ [] ∧ inner.head? ≠ some 96 ∧ inner.getLast? ≠ some 96 ∧ after.head? ≠ some 96 := by
  unfold codeSpan at h
  dsimp only at h
  obtain ⟨some, h⟩ := Option.ite_none_left_eq_some.mp h
  obtain ⟨k, found, h⟩ := Option.map_eq_some_iff.mp h
  cases h
  obtain ⟨t, eq, stop⟩ := runOf_split 96 s
  have some : runOf 96 s ≠ 0 := by simpa using some
  have rest : s.drop (runOf 96 s) = t := by
    conv => lhs; rw [eq]
    rw [runOf_of stop]; exact drop_left' (by simp)
  rw [rest] at found
  obtain ⟨a, b, front, rfl, size, next, whole, last⟩ := codeCloser_some found (Nat.le_refl _)
  rw [replicate_zero, nil_append] at whole
  subst whole
  have more : front ≠ [] := by
    intro none
    subst none
    rw [nil_append] at stop
    cases h : runOf 96 s with
    | zero => exact some h
    | succ n => rw [h] at stop; simp [replicate_succ] at stop
  refine ⟨front, b, ?_, ?_, by omega, more, ?_, last, next⟩
  · rw [← append_assoc] at eq; simpa only [append_assoc] using eq
  · simp at size; omega
  · rw [append_assoc] at stop
    cases front with
    | nil => contradiction
    | cons => exact stop

theorem codeSpan_more {s : Text} {run close : Nat} (z : Text) (h : codeSpan s = some (run, close))
    (next : close + run < s.length) : codeSpan (s ++ z) = some (run, close) := by
  obtain ⟨inner, after, eq, size, some, more, first, _, _⟩ := codeSpan_some h
  have one : runOf 96 s = run := by
    rw [eq, append_assoc, append_assoc]
    refine runOf_of ?_
    cases inner with
    | nil => contradiction
    | cons => exact first
  have two : runOf 96 (s ++ z) = run := by
    rw [eq]; simp only [append_assoc]
    refine runOf_of ?_
    cases inner with
    | nil => contradiction
    | cons => exact first
  unfold codeSpan at h ⊢
  dsimp only at h ⊢
  rw [one] at h
  rw [two]
  have zero : ¬ (run == 0) = true := by simp; omega
  rw [ite_eq_right zero] at h ⊢
  obtain ⟨k, found, h⟩ := Option.map_eq_some_iff.mp h
  cases h
  have le : run ≤ s.length := one ▸ runOf_le 96 s
  rw [drop_append_of_le_length le, codeCloser_more z found (Nat.le_refl _) (by rw [length_drop]; omega)]
  rfl

end Incremental.Marked
