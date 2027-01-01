import Incremental.Marked.NoTags

/-!
# More text behind the target of a link

Once the target of a link is complete, more text behind it changes nothing in it.
-/
namespace Incremental.Marked
open List

theorem dropWhile_more {p : UInt16 → Bool} {s w : Text} {u : UInt16} (h : s.dropWhile p = u :: w) (z : Text) :
    (s ++ z).dropWhile p = u :: w ++ z := by
  induction s with
  | nil => contradiction
  | cons a s ih =>
    rw [cons_append]
    cases yes : p a with
    | true =>
      rw [dropWhile_cons_of_pos yes] at h ⊢
      exact ih h
    | false =>
      have yes : ¬p a = true := by rw [yes]; decide
      rw [dropWhile_cons_of_neg yes] at h ⊢
      rw [← h]; rfl

theorem skipLine_more {s w : Text} {u : UInt16} (h : skipLine s = u :: w) (z : Text) : skipLine (s ++ z) = u :: w ++ z := by
  unfold skipLine at h ⊢
  cases after : s.dropWhile spaceTab with
  | nil => rw [after] at h; contradiction
  | cons a t =>
    rw [dropWhile_more after]
    rw [after] at h
    split at h
    · rename_i after eq
      cases eq
      exact dropWhile_more h z
    · rename_i other
      have same := cons.inj h
      cases same.1
      cases same.2
      split
      · rename_i eq; cases eq; exact absurd rfl (other _)
      · rfl

theorem linkClose_more {s after : Text} (h : linkClose s = some after) (z : Text) : linkClose (s ++ z) = some (after ++ z) := by
  unfold linkClose at h ⊢
  split at h
  · rename_i eq
    cases h
    rw [dropWhile_more eq]; rfl
  · contradiction

theorem quoted_more {close : UInt16} {s text after : Text} (h : quoted close s = some (text, after)) (z : Text) :
    quoted close (s ++ z) = some (text, after ++ z) := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing s text after with
  | ind n ih =>
    match s with
    | [] => contradiction
    | [u] =>
      rw [quoted] at h
      obtain ⟨eq, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h
      cases z with
      | nil => rw [append_nil, quoted, ite_eq_left eq]; rfl
      | cons v z => rw [cons_append, nil_append, quoted, ite_eq_left eq]
    | u :: v :: s =>
      simp only [length_cons] at size
      rw [cons_append, cons_append, quoted]
      rw [quoted] at h
      split at h
      · rename_i eq
        cases h
        rw [ite_eq_left eq]; rfl
      · rename_i other
        obtain ⟨open', h⟩ := Option.ite_none_left_eq_some.mp h
        rw [ite_eq_right other, ite_eq_right open']
        split at h
        · rename_i slash
          obtain ⟨⟨t, a⟩, found, eq⟩ := Option.map_eq_some_iff.mp h
          cases eq
          rw [ite_eq_left slash, ih _ (by omega) found rfl]; rfl
        · rename_i slash
          obtain ⟨⟨t, a⟩, found, eq⟩ := Option.map_eq_some_iff.mp h
          cases eq
          rw [ite_eq_right slash, ← cons_append, ih _ (by rw [length_cons]; omega) found rfl]; rfl

theorem dropWhile_other {p : UInt16 → Bool} {u : UInt16} {w : Text} (no : p u = false) : (u :: w).dropWhile p = u :: w :=
  dropWhile_cons_of_neg (by rw [no]; decide)

/-- Only blank units are skipped. -/
theorem skipLine_blank (s : Text) : (skipLine s).dropWhile blankUnit = s.dropWhile blankUnit := by
  have step (t : Text) : (t.dropWhile spaceTab).dropWhile blankUnit = t.dropWhile blankUnit := by
    induction t with
    | nil => rfl
    | cons a t ih =>
      cases yes : spaceTab a with
      | false => rw [dropWhile_other yes]
      | true =>
        have blank : blankUnit a = true := by
          simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at yes
          rcases yes with rfl | rfl <;> decide
        rw [dropWhile_cons_of_pos yes, ih, dropWhile_cons_of_pos blank]
  unfold skipLine
  rw [← step s]
  split
  · rename_i after eq
    rw [eq, step, dropWhile_cons_of_pos (by decide)]
  · rfl

/-- A title after its first unit, and what follows the link -/
def titleOf (u : UInt16) (inner : Text) : Option (Option Text × Text) :=
  let close : Option UInt16 := if u == 34 || u == 39 then some u else if u == 40 then some 41 else none
  close.bind fun close => (quoted close inner).bind fun (text, after) => (linkClose after).map (some text, ·)

theorem linkTail_parts {s inner : Text} {u : UInt16} (h : skipLine s = u :: inner) : linkTail s =
    (if ((u :: inner).length == s.length) = true then none else titleOf u inner).or ((linkClose s).map (none, ·)) := by
  unfold linkTail
  dsimp only
  rw [h, Option.orElse_eq_orElse, Option.orElse_eq_or]
  rfl

theorem linkTail_skip {s : Text} {title : Option Text} {after : Text} (h : linkTail s = some (title, after)) :
    ∃ u inner, skipLine s = u :: inner := by
  cases eq : skipLine s with
  | cons u inner => exact ⟨u, inner, rfl⟩
  | nil =>
    have close : linkClose s = none := by
      have := skipLine_blank s
      unfold linkClose
      rw [← this, eq]; rfl
    unfold linkTail at h
    dsimp only at h
    rw [eq, close] at h
    split at h <;> contradiction

/-- After the destination stand white space or the last parenthesis. -/
theorem linkTail_first {s : Text} {title : Option Text} {after : Text} (h : linkTail s = some (title, after)) :
    ∃ v w, s = v :: w ∧ (v = 41 ∨ v ≤ 32) := by
  obtain ⟨u, inner, eq⟩ := linkTail_skip h
  rw [linkTail_parts eq] at h
  cases s with
  | nil => contradiction
  | cons v w =>
    refine ⟨v, w, rfl, Decidable.byContradiction fun no => ?_⟩
    have blank : blankUnit v = false ∧ spaceTab v = false ∧ v ≠ 10 := by
      refine ⟨?_, ?_, ?_⟩
      · rw [Bool.eq_false_iff]
        intro yes
        simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at yes
        rcases yes with (rfl | rfl) | rfl <;> exact no (.inr (by decide))
      · rw [Bool.eq_false_iff]
        intro yes
        simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at yes
        rcases yes with rfl | rfl <;> exact no (.inr (by decide))
      · rintro rfl; exact no (.inr (by decide))
    have same : skipLine (v :: w) = v :: w := by
      unfold skipLine
      rw [dropWhile_other blank.2.1]
      split
      · rename_i eq; exact absurd (cons.inj eq).1 blank.2.2
      · rfl
    have close : linkClose (v :: w) = none := by
      unfold linkClose
      rw [dropWhile_other blank.1]
      split
      · rename_i eq; exact absurd (.inl (cons.inj eq).1) no
      · rfl
    rw [same] at eq
    rw [← eq, close, ite_eq_left (beq_self_eq_true _)] at h
    contradiction

theorem linkTail_more {s : Text} {title : Option Text} {after : Text} (h : linkTail s = some (title, after)) (z : Text) :
    linkTail (s ++ z) = some (title, after ++ z) := by
  obtain ⟨u, inner, eq⟩ := linkTail_skip h
  rw [linkTail_parts eq] at h
  rw [linkTail_parts (inner := inner ++ z) (skipLine_more eq z)]
  have same : ((u :: (inner ++ z)).length == (s ++ z).length) = ((u :: inner).length == s.length) := by
    rw [Bool.eq_iff_iff, beq_iff_eq, beq_iff_eq, length_cons, length_cons, length_append, length_append]; omega
  have close {title : Option Text} {after : Text} (h : (linkClose s).map (Option.none, ·) = some (title, after)) :
      (linkClose (s ++ z)).map (Option.none, ·) = some (title, after ++ z) := by
    obtain ⟨_, found, eq⟩ := Option.map_eq_some_iff.mp h
    cases eq
    rw [linkClose_more found]; rfl
  rw [same]
  split
  · rename_i yes
    rw [ite_eq_left yes] at h
    exact close h
  · rename_i yes
    rw [ite_eq_right yes, Option.or_eq_some_iff] at h
    rcases h with h | ⟨no, h⟩
    · obtain ⟨mark, kind, h⟩ := Option.bind_eq_some_iff.mp h
      obtain ⟨⟨text, rest⟩, one, h⟩ := Option.bind_eq_some_iff.mp h
      obtain ⟨_, two, h⟩ := Option.map_eq_some_iff.mp h
      cases h
      have : titleOf u (inner ++ z) = some (some text, after ++ z) := by
        unfold titleOf
        dsimp only
        rw [kind, Option.bind_some, quoted_more one, Option.bind_some]
        dsimp only
        rw [linkClose_more two]; rfl
      rw [this]; rfl
    · have : titleOf u (inner ++ z) = none := by
        obtain ⟨_, found, _⟩ := Option.map_eq_some_iff.mp h
        have blank := skipLine_blank s
        rw [eq] at blank
        unfold linkClose at found
        rw [← blank] at found
        unfold titleOf
        dsimp only
        have quote : u ≠ 34 ∧ u ≠ 39 ∧ u ≠ 40 := by
          refine ⟨?_, ?_, ?_⟩ <;> (rintro rfl; rw [dropWhile_other (by decide)] at found; contradiction)
        rw [ite_eq_right (by simp [quote]), ite_eq_right (by simp [quote])]
        rfl
      rw [this]
      exact close h

/-! ## The destination -/

theorem hrefUnit_more {u : UInt16} {s : Text} (slash : u = 92 → s ≠ []) (z : Text) :
    hrefUnit (u :: s ++ z) = hrefUnit (u :: s) ∧ hrefUnit (u :: s) ≤ (u :: s).length := by
  rw [cons_append]
  by_cases eq : u = 92
  · subst eq
    obtain ⟨v, s, rfl⟩ := exists_cons_of_ne_nil (slash rfl)
    have unit (s : Text) : hrefUnit (92 :: v :: s) = if 32 < v then 2 else if blankUnit v then 1 else 0 := rfl
    rw [cons_append, unit, unit]
    refine ⟨rfl, ?_⟩
    simp only [length_cons]
    split
    · omega
    · split <;> omega
  · have unit (s : Text) : hrefUnit (u :: s) = if 32 < u && u != 40 && u != 41 then 1 else 0 := by
      unfold hrefUnit; exact ite_eq_right (by simpa using eq)
    rw [unit, unit]
    refine ⟨rfl, ?_⟩
    simp only [length_cons]
    split <;> omega

/-- The destination ends before white space or a parenthesis. -/
theorem hrefSize_more {n m level : Nat} {s : Text} (z : Text) (one : s.length ≤ n) (two : (s ++ z).length ≤ m)
    (stop : ∃ v w, s.drop (hrefSize n level s) = v :: w ∧ (v = 41 ∨ v ≤ 32)) :
    hrefSize m level (s ++ z) = hrefSize n level s := by
  generalize size : s.length = k
  induction k using Nat.strongRecOn generalizing n m level s with
  | ind k ih =>
    obtain ⟨v, w, eq, kind⟩ := stop
    cases s with
    | nil => rw [drop_nil] at eq; contradiction
    | cons u after =>
      have no : v ≠ 92 ∧ v ≠ 40 := by
        constructor <;> (rintro rfl; exact absurd kind (by decide))
      simp only [length_cons, length_append] at one two size
      obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩
      obtain ⟨m, rfl⟩ : ∃ r, m = r + 1 := ⟨m - 1, by omega⟩
      rw [hrefSize] at eq ⊢
      rw [hrefSize]
      dsimp only at eq ⊢
      have slash : u = 92 → after ≠ [] := by
        rintro rfl rfl
        have unit : hrefUnit [92] = 0 := rfl
        rw [unit, ite_eq_right (by decide)] at eq
        have : ((level == 0 || ([92] : Text).head? != some 40) = true) := by
          rw [show (([92] : Text).head? != some 40) = true by decide, Bool.or_true]
        rw [ite_eq_left this] at eq
        exact no.1 (cons.inj eq).1.symm
      obtain ⟨same, le⟩ := hrefUnit_more slash z
      rw [same]
      by_cases some : hrefUnit (u :: after) = 0
      · have unit : ¬(hrefUnit (u :: after) != 0) = true := by rw [some]; decide
        rw [ite_eq_right unit] at eq
        rw [ite_eq_right unit, ite_eq_right unit]
        have head : (u :: after ++ z).head? = (u :: after).head? := rfl
        rw [head]
        split at eq
        · rename_i plain; rw [ite_eq_left plain, ite_eq_left plain]
        · rename_i plain
          rw [ite_eq_right plain, ite_eq_right plain]
          have plain : level ≠ 0 ∧ u = 40 := by simpa using plain
          split at eq
          · rename_i close
            simp only [drop_succ_cons, drop_zero] at close eq ⊢
            obtain ⟨t, rest⟩ : ∃ t, after.drop (hrefSize n (level - 1) after) = 41 :: t := by
              cases rest : after.drop (hrefSize n (level - 1) after) with
              | nil => rw [rest] at close; exact absurd close (by decide)
              | cons a t => rw [rest] at close; exact ⟨t, by rw [show a = 41 by simpa using close]⟩
            have inner := @ih after.length (by omega) n m (level - 1) after (by omega) (by rw [length_append]; omega)
              ⟨41, t, rest, .inl rfl⟩ rfl
            have within : hrefSize n (level - 1) after < after.length := by
              refine Nat.lt_of_not_le fun le => ?_
              rw [drop_eq_nil_of_le le] at rest; contradiction
            have tail : ((u :: after ++ z).drop (hrefSize n (level - 1) after + 1)).head? = Option.some 41 := by
              rw [cons_append, drop_succ_cons, drop_append_of_le_length (by omega), rest]; rfl
            have step : (u :: after ++ z).drop 1 = after ++ z := rfl
            have next : (u :: after ++ z).drop (hrefSize n (level - 1) after + 2) =
                after.drop (hrefSize n (level - 1) after + 1) ++ z := by
              rw [cons_append, drop_succ_cons, drop_append_of_le_length (by omega)]
            have whole := @ih (after.drop (hrefSize n (level - 1) after + 1)).length (by rw [length_drop]; omega) n m level _
              (by rw [length_drop]; omega) (by rw [length_append, length_drop]; omega)
              ⟨v, w, by
                rw [drop_drop, ← eq, show hrefSize n (level - 1) after + 2 +
                  hrefSize n level (after.drop (hrefSize n (level - 1) after + 1)) = hrefSize n (level - 1) after + 1 +
                    hrefSize n level (after.drop (hrefSize n (level - 1) after + 1)) + 1 by omega, drop_succ_cons], kind⟩ rfl
            rw [step, inner, tail, ite_eq_left (beq_self_eq_true _), ite_eq_left close, next, whole]
          · rw [drop_zero, plain.2] at eq
            exact absurd (cons.inj eq).1.symm no.2
      · have unit : (hrefUnit (u :: after) != 0) = true := by simpa using some
        rw [ite_eq_left unit] at eq
        rw [ite_eq_left unit, ite_eq_left unit, drop_append_of_le_length le]
        have short : ((u :: after).drop (hrefUnit (u :: after))).length + 1 ≤ k := by
          rw [length_drop, length_cons]; omega
        exact congrArg (_ + ·) (@ih _ short n m level _ (by omega) (by rw [length_append]; omega)
          ⟨v, w, by rw [drop_drop]; exact eq, kind⟩ rfl)

/-- A complete target stays the same. -/
theorem linkTarget_more {s href after : Text} {title : Option Text} (angle : (s.dropWhile blankUnit).head? ≠ some 60)
    (h : linkTarget s = some (href, title, after)) (z : Text) :
    linkTarget (s ++ z) = some (href, title, after ++ z) := by
  have plain (w : Text) (angle : (w.dropWhile blankUnit).head? ≠ some 60) : linkTarget w =
      (linkTail ((w.dropWhile blankUnit).drop (hrefSize (w.dropWhile blankUnit).length 3 (w.dropWhile blankUnit)))).map
        fun (title, after) =>
          ((w.dropWhile blankUnit).take (hrefSize (w.dropWhile blankUnit).length 3 (w.dropWhile blankUnit)), title, after) := by
    unfold linkTarget
    dsimp only
    generalize w.dropWhile blankUnit = t at angle
    split
    · exact absurd rfl angle
    · rfl
  rw [plain s angle] at h
  obtain ⟨⟨title, rest⟩, found, eq⟩ := Option.map_eq_some_iff.mp h
  cases eq
  obtain ⟨v, w, first, kind⟩ := linkTail_first found
  cases start : s.dropWhile blankUnit with
  | nil => rw [start, drop_nil] at first; contradiction
  | cons a t =>
    have long := dropWhile_more start z
    rw [start] at angle first found
    have size := hrefSize_more (m := (a :: t ++ z).length) (level := 3) z (Nat.le_refl _) (Nat.le_refl _) ⟨v, w, first, kind⟩
    have within : hrefSize (a :: t).length 3 (a :: t) ≤ (a :: t).length := by
      refine Nat.le_of_not_lt fun more => ?_
      rw [drop_eq_nil_of_le (Nat.le_of_lt more)] at first; contradiction
    rw [plain (s ++ z) (by rw [long]; exact angle), long, size, drop_append_of_le_length within,
      take_append_of_le_length within, linkTail_more found]
    rfl

end Incremental.Marked
