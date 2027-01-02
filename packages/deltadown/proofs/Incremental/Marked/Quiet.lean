import Incremental.Marked.Shift

/-!
# Text that opens nothing

`Settle.firstOpener` finds how much of a text cannot open a span, whatever follows.
`Quiet` says the same unit by unit. The mask keeps this text.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- The units of delimiter runs -/
abbrev runMark (u : UInt16) : Prop := u ∈ ([42, 95, 126] : Text)

/-- The first `n` units stay plain text. `before` is the unit before them in this text. -/
inductive Quiet (unicode : Unicode) : (before : Option UInt16) → Nat → Text → Prop
  | nil {b : Option UInt16} {s : Text} : Quiet unicode b 0 s
  | unit {b : Option UInt16} {u : UInt16} {n : Nat} {s : Text} : Settle.opens u = false →
      Quiet unicode (some u) n s → Quiet unicode b (n + 1) (u :: s)
  | run {b : Option UInt16} {u v : UInt16} {k n : Nat} {s : Text} : runMark u → v ≠ u → b ≠ some u →
      BlockCuts.space v = true ∨ u = 95 ∧ Settle.wordUnit unicode.toUnicode b = true ∧ v ≠ 42 →
      Quiet unicode (some u) n (v :: s) → Quiet unicode b (k + 1 + n) (replicate (k + 1) u ++ v :: s)
  | slash {b : Option UInt16} {n : Nat} {s : Text} : Settle.afterSlash unicode.toUnicode s = true →
      Quiet unicode (some 92) n s → Quiet unicode b (n + 1) (92 :: s)
  | angle {b : Option UInt16} {n : Nat} {s : Text} : Quiet unicode (some 60) n (32 :: s) →
      Quiet unicode b (n + 1) (60 :: 32 :: s)
  | label {b : Option UInt16} {v : UInt16} {n : Nat} {x s : Text} :
      (∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60) → v ≠ 40 → v ≠ 91 →
      Quiet unicode (some 91) n (x ++ 93 :: v :: s) → Quiet unicode b (n + 1) (91 :: (x ++ 93 :: v :: s))

theorem opens_units {u : UInt16} (h : Settle.opens u = false) :
    u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 42 ∧ u ≠ 95 ∧ u ≠ 126 ∧ u ≠ 60 := by
  simpa [Settle.opens, contains_eq_mem] using h

/-! ## From `firstOpener` -/

theorem wordUnit_ascii (sound : unicode.Sound) {u : UInt16} (small : u < 128) (other : alphanumeric u = false) :
    Settle.wordUnit unicode.toUnicode (some u) = false := by
  have small : u.toNat < 128 := by simpa [UInt16.lt_iff_toNat_lt] using small
  have no : ¬((48 ≤ u.toNat ∧ u.toNat ≤ 57) ∨ (65 ≤ u.toNat ∧ u.toNat ≤ 90) ∨ (97 ≤ u.toNat ∧ u.toNat ≤ 122)) := by
    intro h; rw [alphanumeric_iff.mpr h] at other; contradiction
  have letter : unicode.letter u.toNat = false := by
    rw [Bool.eq_false_iff]; intro h; have := (sound.letter _ small).mp h; omega
  have number : unicode.number u.toNat = false := by
    rw [Bool.eq_false_iff]; intro h; have := (sound.number _ small).mp h; omega
  rw [Settle.wordUnit, letter, number, Bool.or_false, Bool.and_false]

/-- A bracket that stays text -/
theorem bracket_quiet (sound : unicode.Sound) {b : UInt16} {s : Text} {k : Nat}
    (h : Settle.bracket unicode.toUnicode b s = some k) : ∃ x v t, s = x ++ 93 :: v :: t ∧ k = x.length + 1 ∧
      (∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60) ∧ v ≠ 40 ∧ v ≠ 91 ∧
      ∀ n, Quiet unicode (some 93) n (v :: t) → Quiet unicode (some b) (x.length + 1 + n) (x ++ 93 :: v :: t) := by
  induction s generalizing b k with
  | nil => contradiction
  | cons u s ih =>
    unfold Settle.bracket at h
    split at h
    · rename_i v t eq
      cases eq
      obtain ⟨no, h⟩ := Option.ite_none_left_eq_some.mp h
      simp only [Bool.or_eq_true, beq_iff_eq, not_or] at no
      cases h
      refine ⟨[], v, t, rfl, rfl, by simp, no.1, no.2, fun n quiet => ?_⟩
      rw [length_nil, Nat.zero_add, Nat.add_comm]
      exact .unit (by decide) quiet
    · rename_i eq
      cases eq
      obtain ⟨ok, h⟩ := Option.ite_none_right_eq_some.mp h
      obtain ⟨k, inner, rfl⟩ := Option.map_eq_some_iff.mp h
      obtain ⟨x, v, t, rfl, rfl, free, one, two, quiet⟩ := ih inner
      refine ⟨u :: x, v, t, rfl, rfl, ?_, one, two, fun n rest => ?_⟩
      · intro w isIn
        rcases mem_cons.mp isIn with rfl | isIn
        · rcases Bool.or_eq_true_iff.mp ok with h | h
          · obtain rfl : w = 95 := by simpa using (Bool.and_eq_true_iff.mp h).1
            decide
          · simp only [Bool.not_eq_true', Bool.or_eq_false_iff] at h
            have := opens_units h.2
            exact ⟨this.2.2.1, by simpa using h.1, this.1, this.2.1, this.2.2.2.2.2.2⟩
        · exact free w isIn
      · have inner' := quiet n rest
        rw [length_cons, show x.length + 1 + 1 + n = x.length + 1 + n + 1 by omega, cons_append]
        by_cases line : u = 95
        · subst line
          have word : Settle.wordUnit unicode.toUnicode (some b) = true := by
            rcases Bool.or_eq_true_iff.mp ok with h | h
            · exact (Bool.and_eq_true_iff.mp h).2
            · exact absurd h (by decide)
          -- The next unit is neither a star nor another underscore.
          obtain ⟨w, r, next, other⟩ : ∃ w r, x ++ 93 :: v :: t = w :: r ∧ w ≠ 42 ∧ w ≠ 95 := by
            cases x with
            | nil => exact ⟨93, _, rfl, by decide⟩
            | cons w x =>
              refine ⟨w, _, rfl, ?_⟩
              unfold Settle.bracket at inner
              split at inner
              · rename_i eq
                exact absurd (cons.inj eq).1 (free w mem_cons_self).2.1
              · rename_i eq
                cases eq
                obtain ⟨ok, _⟩ := Option.ite_none_right_eq_some.mp inner
                rw [wordUnit_ascii sound (by decide) (by decide), Bool.and_false, Bool.false_or] at ok
                simp only [Bool.not_eq_true', Bool.or_eq_false_iff] at ok
                have := opens_units ok.2
                exact ⟨this.2.2.2.1, this.2.2.2.2.1⟩
              · contradiction
          rw [next] at inner' ⊢
          have := Quiet.run (k := 0) (b := some b) (u := 95) (by decide) other.2 (by
            rintro eq
            rw [Option.some.inj eq, wordUnit_ascii sound (by decide) (by decide)] at word; contradiction)
            (.inr ⟨rfl, word, other.1⟩) inner'
          rw [Nat.zero_add, Nat.add_comm 1] at this
          exact this
        · refine .unit ?_ inner'
          rcases Bool.or_eq_true_iff.mp ok with h | h
          · exact absurd (by simpa using (Bool.and_eq_true_iff.mp h).1) line
          · simp only [Bool.not_eq_true', Bool.or_eq_false_iff] at h; exact h.2
    · contradiction

theorem run_split {u : UInt16} {s : Text} {v : UInt16} (next : (s.dropWhile (· == u)).head? = some v) :
    ∃ t, u :: s = replicate ((s.takeWhile (· == u)).length + 1) u ++ v :: t ∧ v ≠ u := by
  obtain ⟨t, eq⟩ : ∃ t, s.dropWhile (· == u) = v :: t := by
    cases h : s.dropWhile (· == u) with
    | nil => rw [h] at next; contradiction
    | cons w t => rw [h] at next; cases next; exact ⟨t, rfl⟩
  refine ⟨t, ?_, ?_⟩
  · have all : s.takeWhile (· == u) = replicate (s.takeWhile (· == u)).length u :=
      eq_replicate_iff.mpr ⟨rfl, fun v h => by simpa using all_eq_true.mp all_takeWhile v h⟩
    rw [replicate_succ, cons_append, ← all, ← eq, takeWhile_append_dropWhile]
  · rintro rfl
    have := head?_dropWhile_not (· == v) s
    rw [eq] at this
    simp at this

/-- The units before the first opener are quiet. -/
theorem quiet_opener (sound : unicode.Sound) {fuel : Nat} {b : Option UInt16} {s : Text}
    (apart : ∀ u, runMark u → b = some u → s.head? ≠ some u) :
    Quiet unicode b (Settle.firstOpener unicode.toUnicode {} fuel b s) s := by
  induction fuel generalizing b s with
  | zero => exact .nil
  | succ fuel ih =>
    cases s with
    | nil => exact .nil
    | cons u s =>
      have single (other : ¬runMark u) (n : Nat) (eq : n = 1 + Settle.firstOpener unicode.toUnicode {} fuel (some u) s)
          (step : ∀ n, Quiet unicode (some u) n s → Quiet unicode b (n + 1) (u :: s)) : Quiet unicode b n (u :: s) := by
        rw [eq, Nat.add_comm]
        refine step _ (ih fun v mark eq => ?_)
        rw [← Option.some.inj eq] at mark
        exact absurd mark other
      have run (mark : runMark u) {v : UInt16} (next : (s.dropWhile (· == u)).head? = some v)
          (ends : BlockCuts.space v = true ∨ u = 95 ∧ Settle.wordUnit unicode.toUnicode b = true ∧ v ≠ 42) (n : Nat)
          (eq : n = (s.takeWhile (· == u)).length + 1 + Settle.firstOpener unicode.toUnicode {} fuel
            ((u :: s).take ((s.takeWhile (· == u)).length + 1)).getLast?
            ((u :: s).drop ((s.takeWhile (· == u)).length + 1))) : Quiet unicode b n (u :: s) := by
        obtain ⟨t, whole, other⟩ := run_split next
        rw [eq]
        generalize (s.takeWhile (· == u)).length = k at whole
        have before : b ≠ some u := fun eq => apart u mark eq rfl
        rw [whole, take_left' (by simp), drop_left' (by simp), getLast?_replicate, ite_eq_right (by omega)]
        refine .run mark other before ends (ih fun w _ eq => ?_)
        rw [← Option.some.inj eq]; simpa using other
      unfold Settle.firstOpener
      generalize eq : Settle.inert unicode.toUnicode {} b (u :: s) = n
      match n with
      | 0 => exact .nil
      | n + 1 =>
        unfold Settle.inert at eq
        dsimp only at eq
        split at eq
        · rename_i free
          cases eq
          have free : Settle.opens u = false := by simpa using free
          exact single (by simp [runMark, opens_units free]) _ rfl fun n => .unit free
        · split at eq
          · rename_i both
            simp only [Bool.and_eq_true, beq_iff_eq] at both
            obtain ⟨⟨rfl, word⟩, after⟩ := both
            cases next : (s.dropWhile (· == 95)).head? with
            | none => rw [next] at after; contradiction
            | some v =>
              rw [next] at after
              exact run (by decide) next (.inr ⟨rfl, word, by simpa using after⟩) _ (by rw [← eq]; rfl)
          · split at eq
            · rename_i both
              simp only [Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq, or_assoc] at both
              obtain ⟨mark, after⟩ := both
              cases next : (s.dropWhile (· == u)).head? with
              | none => rw [next] at after; contradiction
              | some v =>
                rw [next] at after
                exact run (by simpa [runMark] using mark) next (.inl after) _ (by rw [← eq]; rfl)
            · rw [show Settle.skipTilde {} s = false from rfl, Bool.and_false, ite_eq_right (by decide)] at eq
              split at eq
              · rename_i both
                obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp both
                obtain rfl : u = 92 := by simpa using one
                cases eq
                exact single (by decide) _ rfl fun n => .slash two
              · split at eq
                · rename_i both
                  obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp both
                  obtain rfl : u = 60 := by simpa using one
                  cases s with
                  | nil => contradiction
                  | cons v s =>
                    obtain rfl : v = 32 := by simpa using two
                    cases eq
                    exact single (by decide) _ rfl fun n => .angle
                · split at eq
                  · rename_i one
                    obtain rfl : u = 91 := by simpa using one
                    cases found : Settle.bracket unicode.toUnicode 91 s with
                    | none => rw [found] at eq; contradiction
                    | some k =>
                      rw [found] at eq
                      obtain ⟨x, v, t, rfl, rfl, free, one, two, quiet⟩ := bracket_quiet sound found
                      obtain rfl : x.length + 1 = n := by simpa using eq
                      have last : ((91 :: (x ++ 93 :: v :: t)).take (x.length + 1 + 1)).getLast? = some 93 := by
                        rw [take_succ_cons, show x ++ 93 :: v :: t = (x ++ [93]) ++ v :: t by simp, take_left' (by simp),
                          ← cons_append, getLast?_concat]
                      have left : (91 :: (x ++ 93 :: v :: t)).drop (x.length + 1 + 1) = v :: t := by
                        rw [drop_succ_cons, show x ++ 93 :: v :: t = (x ++ [93]) ++ v :: t by simp, drop_left' (by simp)]
                      show Quiet unicode b (x.length + 1 + 1 + Settle.firstOpener unicode.toUnicode {} fuel
                        ((91 :: (x ++ 93 :: v :: t)).take (x.length + 1 + 1)).getLast?
                        ((91 :: (x ++ 93 :: v :: t)).drop (x.length + 1 + 1))) _
                      rw [last, left]
                      have inner := quiet _ (ih (b := some 93) (s := v :: t) fun u mark eq => by
                        rw [← Option.some.inj eq] at mark; exact absurd mark (by decide))
                      rw [Nat.add_right_comm]
                      exact .label free one two inner
                  · contradiction

/-! ## More text and less -/

theorem afterSlash_more {s : Text} (h : Settle.afterSlash unicode.toUnicode s = true) (z : Text) :
    Settle.afterSlash unicode.toUnicode (s ++ z) = true := by
  match s with
  | [] => contradiction
  | [u] =>
    have h : (u == 32 || Settle.wordUnit unicode.toUnicode (some u) || false) = true := h
    rw [Bool.or_false] at h
    unfold Settle.afterSlash
    dsimp only [cons_append]
    rw [h]
    rfl
  | u :: v :: s => exact h

theorem Quiet.more {b : Option UInt16} {n : Nat} {s : Text} (h : Quiet unicode b n s) (z : Text) :
    Quiet unicode b n (s ++ z) := by
  induction h with
  | nil => exact .nil
  | unit free _ ih => exact .unit free ih
  | run mark other before ends _ ih => rw [append_assoc]; exact .run mark other before ends ih
  | slash after _ ih => exact .slash (afterSlash_more after z) ih
  | angle _ ih => exact .angle ih
  | label free one two _ ih =>
    simp only [cons_append, append_assoc] at ih ⊢
    exact .label free one two ih

/-- Less quiet text, which does not end in a run. -/
theorem Quiet.part {b : Option UInt16} {n m : Nat} {s : Text} (h : Quiet unicode b n s) (le : m ≤ n)
    (ends : m = n ∨ ∀ u, s[m - 1]? = some u → ¬runMark u) : Quiet unicode b m s := by
  have inner {u : UInt16} {n m : Nat} {s : Text} (le : m + 1 ≤ n + 1)
      (ends : m + 1 = n + 1 ∨ ∀ v, (u :: s)[m + 1 - 1]? = some v → ¬runMark v) (some : 0 < m) :
      m ≤ n ∧ (m = n ∨ ∀ v, s[m - 1]? = Option.some v → ¬runMark v) := by
    refine ⟨by omega, ends.imp (by omega) fun h v eq => h v ?_⟩
    obtain ⟨m, rfl⟩ : ∃ i, m = i + 1 := ⟨m - 1, by omega⟩
    exact eq
  induction h generalizing m with
  | nil => rw [Nat.le_zero.mp le]; exact .nil
  | @unit b u n s free _ ih =>
    cases m with
    | zero => exact .nil
    | succ m =>
      refine .unit free ?_
      by_cases zero : m = 0
      · subst zero; exact .nil
      · obtain ⟨le, ends⟩ := inner le ends (by omega)
        exact ih le ends
  | @run b u v k n s mark other before after _ ih =>
    by_cases zero : m = 0
    · subst zero; exact .nil
    · by_cases long : k + 1 ≤ m
      · obtain ⟨m, rfl⟩ : ∃ i, m = k + 1 + i := ⟨m - (k + 1), by omega⟩
        refine .run mark other before after ?_
        by_cases zero : m = 0
        · subst zero; exact .nil
        · refine ih (by omega) (ends.imp (by omega) fun h w eq => h w ?_)
          rw [getElem?_append_right (by simp; omega), length_replicate, show k + 1 + m - 1 - (k + 1) = m - 1 by omega]
          exact eq
      · rcases ends with h | h
        · omega
        · refine absurd mark (h u ?_)
          rw [getElem?_append_left (by simp; omega), getElem?_replicate, ite_eq_left (by omega)]
  | @slash b n s after _ ih =>
    cases m with
    | zero => exact .nil
    | succ m =>
      refine .slash after ?_
      by_cases zero : m = 0
      · subst zero; exact .nil
      · obtain ⟨le, ends⟩ := inner le ends (by omega)
        exact ih le ends
  | @angle b n s _ ih =>
    cases m with
    | zero => exact .nil
    | succ m =>
      refine .angle ?_
      by_cases zero : m = 0
      · subst zero; exact .nil
      · obtain ⟨le, ends⟩ := inner le ends (by omega)
        exact ih le ends
  | @label b v n x s free one two _ ih =>
    cases m with
    | zero => exact .nil
    | succ m =>
      refine .label free one two ?_
      by_cases zero : m = 0
      · subst zero; exact .nil
      · obtain ⟨le, ends⟩ := inner le ends (by omega)
        exact ih le ends

/-! ## The mask -/

theorem afterSlash_calm (sound : unicode.Sound) {s : Text} (h : Settle.afterSlash unicode.toUnicode s = true) :
    ∀ c size, point s = some (c, size) → unicode.isMark c = false := by
  have single {u : UInt16} (h : (u == 32 || Settle.wordUnit unicode.toUnicode (some u)) = true) :
      Plain.high u = false ∧ unicode.isMark u.toNat = false := by
    rcases Bool.or_eq_true_iff.mp h with h | h
    · obtain rfl : u = 32 := by simpa using h
      exact ⟨rfl, sound.ascii 32 (by decide)⟩
    · simp only [Settle.wordUnit, Bool.and_eq_true, Bool.not_eq_true', Bool.or_eq_true] at h
      exact ⟨h.1.1, (sound.word _ h.2).1⟩
  intro c size eq
  match s with
  | [] => contradiction
  | [u] =>
    have h : (u == 32 || Settle.wordUnit unicode.toUnicode (some u) || false) = true := h
    rw [Bool.or_false] at h
    cases eq
    exact (single h).2
  | u :: v :: s =>
    have h : (u == 32 || Settle.wordUnit unicode.toUnicode (some u) || (Plain.high u && Plain.low v &&
      (unicode.letter (Plain.pair u v) || unicode.number (Plain.pair u v)))) = true := h
    unfold point at eq
    dsimp only at eq
    rcases Bool.or_eq_true_iff.mp h with h | h
    · obtain ⟨one, two⟩ := single h
      rw [one] at eq
      cases eq
      exact two
    · obtain ⟨both, known⟩ := Bool.and_eq_true_iff.mp h
      rw [both] at eq
      obtain ⟨rfl, _⟩ := Prod.mk.inj (Option.some.inj eq)
      exact (sound.word _ (Bool.or_eq_true_iff.mp known)).1

/-- The mask keeps quiet text. -/
theorem Quiet.masked (sound : unicode.Sound) {b : Option UInt16} {n : Nat} {s : Text} (h : Quiet unicode b n s) :
    scan unicode false s = s.take n ++ scan unicode false (s.drop n) := by
  induction h with
  | nil => rfl
  | @unit b u n s free _ ih =>
    have no := opens_units free
    rw [scan_unit no.1 no.2.1 no.2.2.1 no.2.2.2.2.2.2, ih]; rfl
  | @run b u v k n s mark other before after _ ih =>
    have free : ∀ w ∈ replicate (k + 1) u, w ≠ 92 ∧ w ≠ 96 ∧ w ≠ 91 ∧ w ≠ 60 := by
      intro w h
      rw [(mem_replicate.mp h).2]
      refine ⟨?_, ?_, ?_, ?_⟩ <;> rintro rfl <;> exact absurd mark (by decide)
    have size : (replicate (k + 1) u).length = k + 1 := length_replicate
    rw [scan_units free, ih]
    generalize replicate (k + 1) u = x at size
    rw [← size, take_length_add_append, drop_length_add_append, append_assoc]
  | slash after _ ih => rw [scan_slash (afterSlash_calm sound after), ih]; rfl
  | angle _ ih => rw [scan_angle, ih]; rfl
  | label free one two _ ih =>
    rw [scan_label (fun u h => ⟨(free u h).1, (free u h).2.1, (free u h).2.2.1, (free u h).2.2.2.1⟩)
      (by simpa using one), ih]
    rfl

end Incremental.Marked
