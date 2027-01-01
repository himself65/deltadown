import Incremental.Marked.FixedRuns

/-!
# What emphasis without special characters looks like

Such a span has the same run at both ends. This follows from the sizes that the loop finds
and from the text in the span.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- No unit of this text opens a span. -/
def Clean (x : Text) : Prop := ∀ u ∈ x, u ∉ ([92, 96, 91, 42, 95, 126, 60] : Text)

theorem Clean.units {x : Text} (h : Clean x) : ∀ u ∈ x, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60 := by
  intro u isIn
  have := h u isIn
  simp only [mem_cons, not_mem_nil, or_false, not_or] at this
  exact ⟨this.1, this.2.1, this.2.2.1, this.2.2.2.2.2.2⟩

theorem Clean.mark {x : Text} (h : Clean x) {a : UInt16} (mark : runMark a) : a ∉ x := by
  intro isIn
  have := h a isIn
  simp only [runMark, mem_cons, not_mem_nil, or_false] at mark
  rcases mark with rfl | rfl | rfl <;> exact this (by decide)

theorem mark_walls {a : UInt16} (mark : runMark a) : a ≠ 92 ∧ a ≠ 96 ∧ a ≠ 91 ∧ a ≠ 60 := by
  simp only [runMark, mem_cons, not_mem_nil, or_false] at mark
  rcases mark with rfl | rfl | rfl <;> decide

/-- A run in the mask is a run in the text. -/
theorem scan_run {a : UInt16} (mark : runMark a) {k : Nat} {t : Text} (h : k ≤ runOf a (scan unicode false t)) :
    ∃ r, t = replicate k a ++ r := by
  induction k generalizing t with
  | zero => exact ⟨t, rfl⟩
  | succ k ih =>
    cases t with
    | nil => rw [scan_nil] at h; exact absurd h (by simp [runOf])
    | cons u y =>
      have first : (scan unicode false (u :: y)).head? = some a := by
        cases eq : scan unicode false (u :: y) with
        | nil => rw [eq] at h; exact absurd h (by simp [runOf])
        | cons v t =>
          rw [eq] at h
          refine congrArg some (Decidable.byContradiction fun other => ?_)
          have : runOf a (v :: t) = 0 := runOf_of (n := 0) (t := v :: t) (by simpa using other)
          omega
      have same : u = a := by
        rcases scan_first first with h | rfl | rfl
        · exact h.symm
        · exact absurd mark (by decide)
        · exact absurd mark (by decide)
      subst same
      have units := mark_walls mark
      rw [scan_unit units.1 units.2.1 units.2.2.1 units.2.2.2, runOf_cons] at h
      obtain ⟨r, rfl⟩ := ih (by omega : k ≤ runOf u (scan unicode false y))
      exact ⟨r, rfl⟩

/-- The mask behind a run at the start of a text -/
theorem window_run {a : UInt16} (mark : runMark a) {m s t : Text} {k : Nat} (split : s = replicate k a ++ t) :
    (m ++ scan unicode false s).length - s.length = m.length ∧
      (m ++ scan unicode false s).drop (m.length + k) = scan unicode false t := by
  refine ⟨by rw [length_append, scan_length]; omega, ?_⟩
  rw [drop_length_add_append, split, scan_units (fun u h => by rw [eq_of_mem_replicate h]; exact mark_walls mark),
    drop_left' length_replicate]

/-- Where the closing run of emphasis stands in the mask -/
theorem emphasis_place {m s : Text} {b : Option Nat} {size outer : Nat} (mark : s.headD 0 = 42 ∨ s.headD 0 = 95)
    (h : emphasis unicode (m ++ scan unicode false s) b s = some (size, outer)) :
    ∃ k t i close, 0 < k ∧ s = replicate k (s.headD 0) ++ t ∧ t.head? ≠ some (s.headD 0) ∧ 0 < i ∧ 0 < close ∧
      size = k + i + close ∧ outer = (if min k close % 2 = 1 then 1 else 2) ∧
        close ≤ runOf (s.headD 0) ((scan unicode false t).drop i) ∧ (scan unicode false t)[i - 1]? ≠ some (s.headD 0) := by
  generalize head : s.headD 0 = a at mark
  have isMark : runMark a := by rcases mark with rfl | rfl <;> decide
  obtain ⟨t, split, other⟩ := runOf_split a s
  have full : 0 < runOf a s := by
    cases s with
    | nil => rcases mark with rfl | rfl <;> exact absurd head (by decide)
    | cons v s => obtain rfl : v = a := head; rw [runOf_cons]; omega
  obtain ⟨start, window⟩ := window_run (unicode := unicode) (m := m) isMark split
  rw [emphasis_at] at h
  dsimp only at h
  rw [head, start, window] at h
  obtain ⟨⟨c, _⟩, _, h⟩ := Option.bind_eq_some_iff.mp h
  unfold emphasisAt at h
  obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
  obtain ⟨⟨i, close⟩, found, h⟩ := Option.map_eq_some_iff.mp h
  obtain ⟨whole, h⟩ := Prod.mk.inj h
  generalize orphan a (if (a == 42) = true then 95 else 42) (scan unicode false t) = skipped at found
  obtain ⟨d, isIn, eq, pos, less⟩ := pair_some (by dsimp only; omega) ⟨Int.le_refl _, Int.le_refl _⟩ (fun d h => by
    obtain ⟨_, _, _, pos, _⟩ := delimiters_place isMark (fun b h => absurd h (by simp)) h
    exact pos) found
  obtain ⟨j, place, length, _, first, apart⟩ := delimiters_place isMark (fun b h => absurd h (by simp)) isIn
  have later : 0 < j := Nat.pos_of_ne_zero fun zero => first zero rfl
  refine ⟨runOf a s, t, skipped + j, close.toNat, full, split, other, by omega, by omega, by omega, ?_, ?_, ?_⟩
  · rw [← h]
    have same : (min (runOf a s : Int) close % 2 != 0) = true ↔ min (runOf a s) close.toNat % 2 = 1 := by
      rw [bne_iff_ne]; omega
    by_cases odd : min (runOf a s) close.toNat % 2 = 1
    · rw [ite_eq_left odd, ite_eq_left (same.mpr odd)]
    · rw [ite_eq_right odd, ite_eq_right fun h => odd (same.mp h)]
  · rw [drop_drop] at length; omega
  · have := apart later
    rw [getElem?_drop] at this
    rwa [show skipped + j - 1 = skipped + (j - 1) by omega]

/-- The text in a span, as in `spanPiece` -/
def spanText (s : Text) (size outer : Nat) : Text := ((s.take size).drop outer).take ((s.take size).length - 2 * outer)

/-- A run, a text without special characters, and the same run -/
structure Framed (a : UInt16) (k : Nat) (x s : Text) (size : Nat) : Prop where
  pos : 0 < k
  le : k ≤ 3
  full : x ≠ []
  clean : Clean x
  split : ∃ r, s = replicate k a ++ (x ++ (replicate k a ++ r))
  size : size = 2 * k + x.length

/-- Text without special characters is in the mask, and no run stands in it. -/
theorem window_clean {a : UInt16} (mark : runMark a) {x t : Text} {i close : Nat} (clean : Clean x) (some : 0 < close)
    (run : close ≤ runOf a ((scan unicode false (x ++ t)).drop i)) :
    x.length ≤ i ∧ (scan unicode false (x ++ t)).drop i = (scan unicode false t).drop (i - x.length) := by
  rw [scan_units clean.units] at run ⊢
  have le : x.length ≤ i := by
    refine Nat.le_of_not_lt fun less => clean.mark mark ?_
    rw [drop_append_of_le_length (Nat.le_of_lt less)] at run
    cases rest : x.drop i with
    | nil => rw [drop_eq_nil_iff] at rest; omega
    | cons v w =>
      rw [rest] at run
      have : v = a := Decidable.byContradiction fun other => by
        have : runOf a (v :: w ++ scan unicode false t) = 0 := runOf_of (n := 0) (by simpa using other)
        omega
      rw [← this]
      exact mem_of_mem_drop (rest ▸ mem_cons_self)
  exact ⟨le, by rw [drop_append, drop_eq_nil_of_le le, nil_append]⟩

/-- Emphasis with a text without special characters -/
theorem shape_clean {m s : Text} {b : Option Nat} {size outer : Nat} (mark : s.headD 0 = 42 ∨ s.headD 0 = 95)
    (h : emphasis unicode (m ++ scan unicode false s) b s = some (size, outer)) (clean : Clean (spanText s size outer)) :
    outer ≤ 2 ∧ Framed (s.headD 0) outer (spanText s size outer) s size := by
  obtain ⟨k, t, i, close, pos, split, other, first, some, whole, kind, run, apart⟩ := emphasis_place mark h
  have isMark : runMark (s.headD 0) := by rcases mark with h | h <;> rw [h] <;> decide
  generalize s.headD 0 = a at *
  have within : i + close ≤ t.length := by
    have := runOf_le a ((scan unicode false t).drop i)
    rw [length_drop, scan_length] at this
    omega
  have long : s.length = k + t.length := by rw [split, length_append, length_replicate]
  have text : spanText s size outer = (s.drop outer).take (size - 2 * outer) := by
    unfold spanText
    rw [length_take, Nat.min_eq_left (by omega), drop_take, take_take, Nat.min_eq_left (by omega)]
  rw [text] at clean ⊢
  have two : outer = 1 ∨ outer = 2 ∧ 2 ≤ k ∧ 2 ≤ close := by
    rw [kind]; split
    · exact .inl rfl
    · exact .inr ⟨rfl, by omega, by omega⟩
  have same : outer = k := by
    refine Nat.le_antisymm (by omega) (Nat.le_of_not_lt fun less => ?_)
    have head : (s.drop outer).head? = Option.some a := by
      rw [split, drop_append_of_le_length (by rw [length_replicate]; omega), drop_replicate]
      obtain ⟨n, eq⟩ : ∃ n, k - outer = n + 1 := ⟨k - outer - 1, by omega⟩
      rw [eq]; rfl
    refine (clean.mark isMark) ?_
    obtain ⟨n, eq⟩ : ∃ n, size - 2 * outer = n + 1 := ⟨size - 2 * outer - 1, by omega⟩
    cases rest : s.drop outer with
    | nil => rw [rest] at head; contradiction
    | cons v w => rw [rest] at head; rw [eq, ← Option.some.inj head]; exact mem_cons_self
  subst same
  have inner : s.drop outer = t := by rw [split, drop_left' length_replicate]
  rw [inner] at clean ⊢
  have size' : (t.take (size - 2 * outer)).length = size - 2 * outer := by rw [length_take]; omega
  have parts := take_append_drop (size - 2 * outer) t
  generalize t.take (size - 2 * outer) = x at clean size' parts ⊢
  generalize t.drop (size - 2 * outer) = t' at parts
  subst parts
  obtain ⟨le, window⟩ := window_clean isMark clean some run
  have eq : i = x.length ∧ close = outer := by omega
  rw [window, eq.1, Nat.sub_self, drop_zero, eq.2] at run
  obtain ⟨r, rfl⟩ := scan_run isMark run
  exact ⟨by omega, pos, by omega, fun none => by rw [none, length_nil] at eq; omega, clean, ⟨r, split⟩, by omega⟩

/-- Emphasis around strong emphasis without special characters -/
theorem shape_nested {m s x : Text} {b : Option Nat} {size : Nat} (mark : s.headD 0 = 42 ∨ s.headD 0 = 95)
    (h : emphasis unicode (m ++ scan unicode false s) b s = some (size, 1)) (clean : Clean x) (full : x ≠ [])
    (text : spanText s size 1 = replicate 2 (s.headD 0) ++ (x ++ replicate 2 (s.headD 0))) :
    Framed (s.headD 0) 3 x s size := by
  obtain ⟨k, t, i, close, pos, split, other, first, some, whole, _, run, apart⟩ := emphasis_place mark h
  have isMark : runMark (s.headD 0) := by rcases mark with h | h <;> rw [h] <;> decide
  generalize s.headD 0 = a at *
  have within : i + close ≤ t.length := by
    have := runOf_le a ((scan unicode false t).drop i)
    rw [length_drop, scan_length] at this
    omega
  have long : s.length = k + t.length := by rw [split, length_append, length_replicate]
  have inner : spanText s size 1 = (s.drop 1).take (size - 2) := by
    unfold spanText
    rw [length_take, Nat.min_eq_left (by omega), drop_take, take_take, Nat.min_eq_left (by omega)]
  rw [inner] at text
  have size' : size = x.length + 6 := by
    have := congrArg length text
    simp only [length_take, length_drop, length_append, length_replicate] at this
    omega
  have shape : s = replicate 3 a ++ (x ++ (replicate 2 a ++ s.drop (size - 1))) := by
    obtain ⟨k, rfl⟩ : ∃ i, k = i + 1 := ⟨k - 1, by omega⟩
    have parts := take_append_drop (size - 2) (s.drop 1)
    rw [text, drop_drop, show 1 + (size - 2) = size - 1 by omega] at parts
    have head : s = a :: s.drop 1 := by rw [split]; rfl
    refine head.trans ((congrArg (a :: ·) parts.symm).trans ?_)
    simp [replicate_succ]
  have start : x.head? ≠ Option.some a := by
    intro eq
    cases x with
    | nil => contradiction
    | cons v x => exact clean.mark isMark (Option.some.inj eq ▸ mem_cons_self)
  generalize s.drop (size - 1) = s' at shape
  have three : k = 3 := by
    have one : runOf a s = k := by rw [split]; exact runOf_of other
    have two : runOf a s = 3 := by
      rw [shape]
      refine runOf_of ?_
      cases x with
      | nil => contradiction
      | cons v x => exact start
    omega
  subst three
  have inner : t = x ++ (replicate 2 a ++ s') := by
    rw [split] at shape
    exact append_cancel_left shape
  subst inner
  obtain ⟨le, window⟩ := window_clean isMark clean some run
  have units : ∀ u ∈ replicate 2 a, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60 :=
    fun u h => by rw [eq_of_mem_replicate h]; exact mark_walls isMark
  rw [scan_units clean.units, scan_units units] at apart
  have place : i = x.length := by
    refine Nat.le_antisymm (Nat.le_of_not_lt fun more => apart ?_) le
    have near : i - 1 - x.length < 2 := by omega
    rw [getElem?_append_right (by omega)]
    match i - 1 - x.length, near with
    | 0, _ => rfl
    | 1, _ => rfl
  rw [window, place, Nat.sub_self, drop_zero, scan_units units] at run
  have run : 1 ≤ runOf a (scan unicode false s') := by
    have : runOf a (replicate 2 a ++ scan unicode false s') = runOf a (scan unicode false s') + 2 := by
      show runOf a (a :: a :: scan unicode false s') = _
      rw [runOf_cons, runOf_cons]
    omega
  obtain ⟨r, rfl⟩ := scan_run isMark run
  exact ⟨by omega, by omega, full, clean, ⟨r, by rw [split]; simp [replicate_succ]⟩, by omega⟩

/-- Deleted text without special characters -/
theorem shape_deleted {m s : Text} {b : Option Nat} {size outer : Nat}
    (h : deleted unicode (m ++ scan unicode false s) b s = some (size, outer)) (clean : Clean (spanText s size outer)) :
    outer ≤ 2 ∧ Framed 126 outer (spanText s size outer) s size := by
  have isMark : runMark 126 := by decide
  obtain ⟨t, split, other⟩ := runOf_split 126 s
  obtain ⟨start, window⟩ := window_run (unicode := unicode) (m := m) isMark split
  rw [deleted_at] at h
  dsimp only at h
  rw [start, window] at h
  obtain ⟨⟨c, _⟩, _, h⟩ := Option.bind_eq_some_iff.mp h
  unfold deletedAt at h
  obtain ⟨no, h⟩ := Option.ite_none_left_eq_some.mp h
  obtain ⟨i, found, h⟩ := Option.map_eq_some_iff.mp h
  obtain ⟨whole, same⟩ := Prod.mk.inj h
  have range : runOf 126 s ≠ 0 ∧ runOf 126 s ≤ 2 := by
    simp only [Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq, not_or] at no
    omega
  rw [same] at split whole range found
  obtain ⟨d, isIn, eq, length⟩ := pairDel_some found
  obtain ⟨j, place, run, _, first, _⟩ := delimiters_place isMark (fun b h => absurd h (by simp)) isIn
  obtain rfl : i = j := by omega
  have later : 0 < i := Nat.pos_of_ne_zero fun zero => first zero rfl
  have within : i + outer ≤ t.length := by
    have := runOf_le 126 ((scan unicode false t).drop i)
    rw [length_drop, scan_length] at this
    omega
  have long : s.length = outer + t.length := by rw [split, length_append, length_replicate]
  have text : spanText s size outer = t.take i := by
    unfold spanText
    rw [length_take, Nat.min_eq_left (by omega), drop_take, take_take, Nat.min_eq_left (by omega)]
    conv => lhs; rw [split]
    rw [drop_left' length_replicate]
    congr 1; omega
  rw [text] at clean ⊢
  have size' : (t.take i).length = i := by rw [length_take]; omega
  have parts := take_append_drop i t
  generalize t.take i = x at clean size' parts ⊢
  generalize t.drop i = t' at parts
  subst parts
  have run : outer ≤ runOf 126 ((scan unicode false (x ++ t')).drop i) := by omega
  rw [(window_clean isMark clean (by omega) run).2, size', Nat.sub_self, drop_zero] at run
  obtain ⟨r, rfl⟩ := scan_run isMark run
  exact ⟨range.2, by omega, by omega, fun none => by rw [none, length_nil] at size'; omega, clean, ⟨r, split⟩, by omega⟩

end Incremental.Marked
