import Incremental.Marked.Pairs

/-!
# Emphasis that no later text changes

A span with the same run at both ends and no special character in it stays the same, if the
text behind it starts with a character that is known.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## The loops over two texts -/

theorem orphan_zero {a other : UInt16} {x y : Text} {k : Nat} (mark : a = 42 ∨ a = 95) (apart : other ≠ a)
    (free : ∀ u ∈ x, u ≠ 42 ∧ u ≠ 95) (pos : 0 < k) : orphan a other (x ++ (replicate k a ++ y)) = 0 := by
  obtain ⟨k, rfl⟩ : ∃ i, k = i + 1 := ⟨k - 1, by omega⟩
  have first : (x ++ (replicate (k + 1) a ++ y)).takeWhile (fun v => v != 42 && v != 95) = x := by
    have stop : (replicate (k + 1) a ++ y).takeWhile (fun v => v != 42 && v != 95) = [] := by
      rw [replicate_succ, cons_append]
      exact takeWhile_cons_of_neg (by rcases mark with rfl | rfl <;> decide)
    rw [takeWhile_append_all (fun u h => by have := free u h; simp [this]), stop, append_nil]
  unfold orphan
  dsimp only
  rw [first, drop_left, replicate_succ, cons_append]
  have : ([other, other] : Text).isPrefixOf (a :: (replicate k a ++ y)) = false := by
    rw [List.isPrefixOf_cons_cons, beq_eq_false_iff_ne.mpr apart, Bool.false_and]
  rw [this, Bool.false_and, Bool.false_and]
  rfl

/-- The last character of this text is no space, and no `a`. -/
def Tight (a : UInt16) (x : Text) : Prop := ∀ v, x.getLast? = some v → v ≠ a ∧ asciiSpace v = false

theorem runDelimiter_some {a : UInt16} {x : Text} {last : Nat × Nat} {j : Nat} {side : Side} {d : Delimiter}
    (wide : last.2 ≤ x.length) (h : runDelimiter unicode a x.length (some last) j side = some d) :
    d.place + d.width = x.length ∧ d.length = j := by
  obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
  dsimp only
  omega

/-- Behind a space a run only opens. -/
theorem runDelimiter_tight {a : UInt16} {x : Text} {last : Nat × Nat} {j : Nat} {side : Side} {d : Delimiter}
    (free : a ∉ x) (ends : ∀ v, x.getLast? = some v → Plain.low v = false → last.1 = v.toNat)
    (h : runDelimiter unicode a x.length (some last) j side = some d) (closes : d.role ≠ .opens) : Tight a x := by
  intro v eq
  refine ⟨fun same => free (same ▸ mem_of_getLast? eq), Bool.eq_false_iff.mpr fun space => closes ?_⟩
  have units : v = 32 ∨ v = 9 ∨ v = 10 ∨ v = 13 ∨ v = 12 := by
    simp only [asciiSpace, blankUnit, Bool.or_eq_true, beq_iff_eq] at space
    rcases space with (((h | h) | h) | h) | h <;> simp [h]
  have isWhite : whitePoint v.toNat = true ∧ Plain.low v = false := by
    rcases units with rfl | rfl | rfl | rfl | rfl <;> decide
  obtain ⟨role', found, rfl⟩ := Option.map_eq_some_iff.mp h
  have before : unicode.side (a == 42) last.1 = .space := by
    unfold Unicode.side
    rw [ends v eq isWhite.2, isWhite.1]; rfl
  rw [before] at found
  cases side <;> cases found <;> rfl

/-- If the first run closes the span, this does not depend on the other runs. -/
theorem pair_keep {o : Opener} {k : Nat} {limit size close : Int} {d : Delimiter} {more : List Delimiter} (pos : 0 < k)
    (length : d.length = k) (same : o.length = k)
    (later : ∀ d' ∈ more, d.place + d.width + k < d'.place + d'.width ∧ 0 < d'.length)
    (h : pair o { total := k, limit } (d :: more) = some (size, close))
    (whole : (k + size + close).toNat = 2 * k + (d.place + d.width)) :
    d.role ≠ .opens ∧ close = k ∧
      ∀ (o' : Opener) more' limit', o'.length = k → o'.whole = o.whole → o'.canClose = o.canClose → (d.place : Int) ≤ limit' → pair o' { total := k, limit := limit' } (d :: more') = some (size, close) := by
  have within : (d.place : Int) ≤ limit := by
    refine Int.not_lt.mp fun less => ?_
    rw [pair, ite_eq_left less] at h
    contradiction
  obtain ⟨yes, no⟩ := pair_first more length pos same within
  cases closes : closesFirst o k d.role with
  | false =>
    obtain ⟨p, pos, opened, found⟩ := no closes _ h
    obtain ⟨d', isIn, eq, _, _⟩ := pair_some pos opened (fun d h => (later d h).2) found
    have := (later d' isIn).1
    omega
  | true =>
    have eq := (yes closes).symm.trans h
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Option.some.inj eq)
    refine ⟨fun opens => ?_, rfl, fun o' more' limit' same' two three within => ?_⟩
    · unfold closesFirst at closes
      rw [opens] at closes
      exact absurd closes Bool.false_ne_true
    · refine (pair_first more' length pos same' within).1 ?_
      rw [← closes]
      unfold closesFirst
      rw [two, three]

/-- The first run closes the emphasis, whatever stands behind it. -/
theorem emphasisAt_keep {a : UInt16} (mark : a = 42 ∨ a = 95) {x y y' : Text}
    (free : ∀ u ∈ x, u ≠ 42 ∧ u ≠ 95) (full : x ≠ []) {k : Nat} (pos : 0 < k) {start last last' : Int} {earlier outer c : Nat} {runBefore before : Option Nat} {inRun : Bool}
    (next : y.head? ≠ some a) (next' : y'.head? ≠ some a) (same : sideBehind unicode a y = sideBehind unicode a y')
    (late : Tight a x → start + k + x.length ≤ last')
    (h : emphasisAt unicode a start last k earlier runBefore before inRun (x ++ (replicate k a ++ y)) c =
      some (2 * k + x.length, outer)) :
    Tight a x ∧ emphasisAt unicode a start last' k earlier runBefore before inRun (x ++ (replicate k a ++ y')) c =
      some (2 * k + x.length, outer) := by
  have isMark : runMark a := by rcases mark with rfl | rfl <;> decide
  have apart : (if a == 42 then (95 : UInt16) else 42) ≠ a := by rcases mark with rfl | rfl <;> decide
  have noA : a ∉ x := fun h => by have := free a h; rcases mark with rfl | rfl <;> simp at this
  obtain ⟨last₀, _, wide, _, ends, rule⟩ := delimiters_from (unicode := unicode) isMark noA (place := 0) (before := none)
    (fun b h => absurd h (by simp)) (fun h => absurd h full)
  rw [Nat.zero_add] at wide
  unfold emphasisAt at h ⊢
  dsimp only at h ⊢
  rw [orphan_zero mark apart free pos, drop_zero] at h ⊢
  obtain ⟨more, eq, later⟩ := rule k y _ pos next (Nat.le_refl _)
  obtain ⟨more', eq', _⟩ := rule k y' _ pos next' (Nat.le_refl _)
  rw [Nat.zero_add] at eq eq'
  rw [eq] at h
  rw [eq', ← same]
  obtain ⟨ok, h⟩ := Option.ite_none_left_eq_some.mp h
  obtain ⟨⟨size, close⟩, found, h⟩ := Option.map_eq_some_iff.mp h
  dsimp only at h
  obtain ⟨whole, h⟩ := Prod.mk.inj h
  rw [Nat.zero_add] at later
  cases first : runDelimiter unicode a x.length (some last₀) k (sideBehind unicode a y) with
  | none =>
    rw [first] at found
    obtain ⟨d, isIn, eq, _, _⟩ := pair_some (by dsimp only; omega) ⟨Int.le_refl _, Int.le_refl _⟩ (fun d h => (later d h).2) found
    have := (later d isIn).1
    omega
  | some d =>
    obtain ⟨place, length⟩ := runDelimiter_some wide first
    rw [first] at found
    obtain ⟨role, eq, keep⟩ := pair_keep pos length rfl (by rw [place]; exact later) found (by rw [place]; exact whole)
    have tight := runDelimiter_tight noA ends first role
    have late := late tight
    refine ⟨tight, ?_⟩
    rw [ite_eq_right]
    · rw [Option.toList_some, singleton_append]
      refine (congrArg _ (keep _ more' _ ?_ ?_ ?_ ?_)).trans ?_
      · rfl
      · rfl
      · rfl
      · omega
      · rw [Option.map_some]
        dsimp only
        rw [whole, h]
    · intro bad
      refine ok ?_
      simp only [Bool.or_eq_true, decide_eq_true_eq] at bad ⊢
      rcases bad with (((h | h) | h) | h) | h
      · omega
      · exact .inl (.inl (.inl (.inr h)))
      · exact .inl (.inl (.inr h))
      · exact .inl (.inr h)
      · omega

/-- The first run ends the deleted text, whatever stands behind it. -/
theorem deletedAt_keep {x y y' : Text} (free : 126 ∉ x) (full : x ≠ []) {k : Nat} (pos : 0 < k) {start last last' : Int}
    {outer c : Nat} {before : Option Nat} {line : Bool} (next : y.head? ≠ some 126) (next' : y'.head? ≠ some 126)
    (same : sideBehind unicode 126 y = sideBehind unicode 126 y') (late : Tight 126 x → start + k + x.length ≤ last')
    (h : deletedAt unicode start last k before line (x ++ (replicate k 126 ++ y)) c = some (2 * k + x.length, outer)) :
    Tight 126 x ∧ deletedAt unicode start last' k before line (x ++ (replicate k 126 ++ y')) c =
      some (2 * k + x.length, outer) := by
  have isMark : runMark 126 := by decide
  obtain ⟨last₀, _, wide, _, ends, rule⟩ := delimiters_from (unicode := unicode) isMark free (place := 0) (before := none)
    (fun b h => absurd h (by simp)) (fun h => absurd h full)
  rw [Nat.zero_add] at wide
  unfold deletedAt at h ⊢
  dsimp only at h ⊢
  obtain ⟨more, eq, later⟩ := rule k y _ pos next (Nat.le_refl _)
  obtain ⟨more', eq', _⟩ := rule k y' _ pos next' (Nat.le_refl _)
  rw [Nat.zero_add] at eq eq' later
  rw [eq] at h
  rw [eq', ← same]
  obtain ⟨ok, h⟩ := Option.ite_none_left_eq_some.mp h
  obtain ⟨size, found, h⟩ := Option.map_eq_some_iff.mp h
  obtain ⟨whole, h⟩ := Prod.mk.inj h
  cases first : runDelimiter unicode 126 x.length (some last₀) k (sideBehind unicode 126 y) with
  | none =>
    rw [first] at found
    obtain ⟨d, isIn, eq, _⟩ := pairDel_some found
    have := (later d isIn).1
    omega
  | some d =>
    obtain ⟨place, length⟩ := runDelimiter_some wide first
    rw [first, Option.toList_some, singleton_append] at found
    have within : (d.place : Int) ≤ last - (start + k) := by
      refine Int.not_lt.mp fun less => ?_
      rw [pairDel, ite_eq_left less] at found
      contradiction
    have role : d.role ≠ .opens := by
      intro opens
      rw [(pairDel_first more length within).2 opens] at found
      obtain ⟨d', isIn, eq, _⟩ := pairDel_some found
      have := (later d' isIn).1
      omega
    have tight := runDelimiter_tight free ends first role
    have late := late tight
    refine ⟨tight, ?_⟩
    rw [ite_eq_right]
    · rw [Option.toList_some, singleton_append, (pairDel_first more' length (by omega)).1 role, Option.map_some, place, h]
      congr 2
      omega
    · intro bad
      refine ok ?_
      simp only [Bool.or_eq_true, decide_eq_true_eq] at bad ⊢
      rcases bad with ((((h | h) | h) | h) | h) | h
      · omega
      · exact .inl (.inl (.inl (.inl (.inr h))))
      · exact .inl (.inl (.inl (.inr h)))
      · exact .inl (.inl (.inr h))
      · exact .inl (.inr h)
      · omega

/-! ## The text behind the span -/

/-- The first character of this text is known, and it opens nothing. -/
def Firm (r : Text) : Prop := ∃ u w, r = u :: w ∧ Settle.opens u = false ∧ Plain.low u = false ∧
  (Plain.high u = true → ∃ v w', w = v :: w' ∧ Plain.low v = true)

theorem settles_firm {n r : Text} (h : Settle.settles n = true) (part : n <+: r) : Firm r := by
  obtain ⟨t, rfl⟩ := part
  have firm {n : Text} (h : Settle.solid n = true) : Firm (n ++ t) := by
    cases n with
    | nil => exact absurd h Bool.false_ne_true
    | cons u n =>
      rcases Bool.or_eq_true_iff.mp h with h | h
      · obtain ⟨high, low⟩ := Bool.and_eq_true_iff.mp h
        cases n with
        | nil => exact absurd low Bool.false_ne_true
        | cons v n =>
          have range : 55296 ≤ u ∧ u ≤ 56319 := by simpa [Plain.high] using high
          refine ⟨u, v :: n ++ t, rfl, ?_, ?_, fun _ => ⟨v, n ++ t, rfl, low⟩⟩
          · rw [Bool.eq_false_iff]
            intro h
            simp only [Settle.opens, contains_iff_mem, mem_cons, not_mem_nil, or_false] at h
            rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> exact absurd range.1 (by decide)
          · rw [Bool.eq_false_iff]
            intro h
            have : 56320 ≤ u := by
              have : 56320 ≤ u ∧ u ≤ 57343 := by simpa [Plain.low] using h
              exact this.1
            exact absurd (UInt16.le_trans this range.2) (by decide)
      · have : ((BlockCuts.space u = false ∧ Settle.opens u = false) ∧ Plain.high u = false) ∧ Plain.low u = false := by
          simpa using h
        exact ⟨u, n ++ t, rfl, this.1.1.2, this.2, fun high => by rw [this.1.2] at high; exact absurd high Bool.false_ne_true⟩
  rcases Bool.or_eq_true_iff.mp h with h | h
  · rcases Bool.or_eq_true_iff.mp h with h | h
    · unfold Settle.spaced at h
      split at h
      · exact ⟨32, _, rfl, by decide, by decide, fun high => absurd high (by decide)⟩
      · rename_i u w _ _ _
        have units : u = 46 ∨ u = 44 ∨ u = 33 ∨ u = 63 ∨ u = 59 ∨ u = 58 := by
          simpa [Settle.mark] using h
        refine ⟨u, _, rfl, ?_, ?_, fun high => absurd high ?_⟩ <;>
          rcases units with rfl | rfl | rfl | rfl | rfl | rfl <;> decide
      · exact absurd h Bool.false_ne_true
    · exact firm h
  · obtain ⟨head, h⟩ := Bool.and_eq_true_iff.mp h
    cases n with
    | nil => exact absurd head (by decide)
    | cons u n =>
      obtain rfl : u = 10 := by simpa using head
      exact ⟨10, n ++ t, rfl, by decide, by decide, fun high => absurd high (by decide)⟩

/-- The mask keeps the first character. -/
theorem firm_scan {r : Text} (h : Firm r) : ∃ u w, Settle.opens u = false ∧ ∀ z, ∃ w',
    scan unicode false (r ++ z) = u :: w' ∧ point (u :: w') = some w := by
  obtain ⟨u, w, rfl, no, _, high⟩ := h
  have units : u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60 := by
    refine ⟨?_, ?_, ?_, ?_⟩ <;> (rintro rfl; exact absurd no (by decide))
  have first (z : Text) : scan unicode false (u :: w ++ z) = u :: scan unicode false (w ++ z) :=
    scan_unit units.1 units.2.1 units.2.2.1 units.2.2.2 false (w ++ z)
  cases pair : Plain.high u with
  | false =>
    refine ⟨u, (u.toNat, 1), no, fun z => ⟨_, first z, ?_⟩⟩
    cases scan unicode false (w ++ z) with
    | nil => rfl
    | cons v t => simp [point, pair]
  | true =>
    obtain ⟨v, w, rfl, low⟩ := high pair
    have units : v ≠ 92 ∧ v ≠ 96 ∧ v ≠ 91 ∧ v ≠ 60 := by
      refine ⟨?_, ?_, ?_, ?_⟩ <;> (rintro rfl; exact absurd low (by decide))
    refine ⟨u, (Plain.pair u v, 2), no, fun z => ⟨_, first z, ?_⟩⟩
    rw [cons_append, scan_unit units.1 units.2.1 units.2.2.1 units.2.2.2 false (w ++ z)]
    show some (if (Plain.high u && Plain.low v) = true then (Plain.pair u v, 2) else (u.toNat, 1)) = _
    rw [pair, low]; rfl

/-- What the rules for a run read behind it is the same for all longer texts. -/
theorem firm_side {r : Text} (h : Firm r) {a : UInt16} (mark : runMark a) :
    (∀ z, (scan unicode false (r ++ z)).head? ≠ some a) ∧
      ∀ z z', sideBehind unicode a (scan unicode false (r ++ z)) = sideBehind unicode a (scan unicode false (r ++ z')) := by
  obtain ⟨u, w, no, all⟩ := firm_scan (unicode := unicode) h
  have other (v : UInt16) (h : runMark v) : u ≠ v := by
    rintro rfl
    simp only [runMark, mem_cons, not_mem_nil, or_false] at h
    rcases h with rfl | rfl | rfl <;> exact absurd no (by decide)
  have side (z : Text) : sideBehind unicode a (scan unicode false (r ++ z)) = unicode.side false w.1 := by
    obtain ⟨w', eq, point⟩ := all z
    have skip : (if a == 42 then (u :: w').dropWhile (· == 126) else u :: w') = u :: w' := by
      split
      · exact dropWhile_cons_of_neg (by simpa using other 126 (by decide))
      · rfl
    unfold sideBehind
    rw [eq, skip, point]
  refine ⟨fun z eq => ?_, fun z z' => by rw [side, side]⟩
  obtain ⟨w', first, _⟩ := all z
  rw [first] at eq
  exact other a mark (Option.some.inj eq)

end Incremental.Marked
