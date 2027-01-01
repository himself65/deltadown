import Incremental.Marked.NoTags

/-!
# Where delimiter runs stand

The loops in `emphasis` and `deleted` choose one of the runs in the text behind the
opening run. The first run is the same with every text behind it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## Characters -/

theorem runMark_plain {u : UInt16} (mark : runMark u) : Plain.high u = false ∧ Plain.low u = false := by
  simp only [runMark, mem_cons, not_mem_nil, or_false] at mark
  rcases mark with rfl | rfl | rfl <;> decide

/-- A text goes on with a unit that is no second half of a pair. -/
theorem point_before {u : UInt16} (low : Plain.low u = false) {x : Text} (full : x ≠ []) (w : Text) :
    point (x ++ u :: w) = point x := by
  match x with
  | [] => contradiction
  | [v] => simp [point, low]
  | v :: v' :: x => rfl

/-- The units of a character that is no mark -/
theorem point_other {u : UInt16} (mark : runMark u) {s : Text} {c size : Nat} (h : point s = some (c, size))
    (other : c ≠ u.toNat) : 1 ≤ size ∧ size ≤ s.length ∧ ∀ i, i < size → s[i]? ≠ some u := by
  obtain ⟨one, le⟩ := point_some h
  refine ⟨one, le, fun i less eq => ?_⟩
  unfold point at h
  split at h
  · contradiction
  · cases h
    obtain rfl : i = 0 := by omega
    exact other (congrArg UInt16.toNat (Option.some.inj eq))
  · rename_i v w t
    split at h
    · rename_i pair
      obtain ⟨_, rfl⟩ := Prod.mk.inj (Option.some.inj h)
      obtain ⟨high, low⟩ := Bool.and_eq_true_iff.mp pair
      obtain ⟨noHigh, noLow⟩ := runMark_plain mark
      rcases (by omega : i = 0 ∨ i = 1) with rfl | rfl
      · rw [Option.some.inj eq, noHigh] at high; exact Bool.false_ne_true high
      · have : w = u := Option.some.inj eq
        rw [this, noLow] at low; exact Bool.false_ne_true low
    · cases h
      obtain rfl : i = 0 := by omega
      exact other (congrArg UInt16.toNat (Option.some.inj eq))

theorem point_same {u : UInt16} {s : Text} {size : Nat} (h : point s = some (u.toNat, size)) :
    ∃ t, s = u :: t := by
  have small : u.toNat < 65536 := u.toNat_lt
  unfold point at h
  split at h
  · contradiction
  · rename_i v
    have := (Prod.mk.inj (Option.some.inj h)).1
    exact ⟨[], by rw [UInt16.toNat_inj.mp this]⟩
  · rename_i v w t
    split at h
    · have := (Prod.mk.inj (Option.some.inj h)).1
      unfold Plain.pair at this; omega
    · have := (Prod.mk.inj (Option.some.inj h)).1
      exact ⟨w :: t, by rw [UInt16.toNat_inj.mp this]⟩

/-- A text with one character ends with it. -/
theorem point_last {s : Text} {c size : Nat} {v : UInt16} (h : point s = some (c, size)) (whole : s.length ≤ size)
    (last : s.getLast? = some v) (low : Plain.low v = false) : c = v.toNat := by
  unfold point at h
  split at h
  · contradiction
  · rw [← Option.some.inj last]; exact (Prod.mk.inj (Option.some.inj h)).1.symm
  · rename_i a b t
    split at h
    · rename_i pair
      obtain ⟨_, rfl⟩ := Prod.mk.inj (Option.some.inj h)
      obtain rfl : t = [] := length_eq_zero_iff.mp (by simp only [length_cons] at whole; omega)
      have : b = v := Option.some.inj last
      rw [this, low, Bool.and_false] at pair
      exact absurd pair Bool.false_ne_true
    · obtain ⟨_, rfl⟩ := Prod.mk.inj (Option.some.inj h)
      simp only [length_cons] at whole
      omega

/-! ## Places of delimiters -/

/-- What the rules read behind a run of `u` -/
def sideBehind (unicode : Unicode) (u : UInt16) (y : Text) : Side :=
  match point (if u == 42 then y.dropWhile (· == 126) else y) with
  | some (c, _) => unicode.side false c
  | none => .space

/-- A run as a delimiter -/
def runDelimiter (unicode : Unicode) (u : UInt16) (place : Nat) (before : Option (Nat × Nat)) (length : Nat) (side : Side) :
    Option Delimiter :=
  before.bind fun (c, width) => (role (u != 95) (unicode.side (u == 42) c) side).map fun role =>
    { place := place - width, width, length, role }

theorem delimiters_other {u : UInt16} {n place : Nat} {before : Option (Nat × Nat)} {s : Text} {c size : Nat}
    (h : point s = some (c, size)) (other : c ≠ u.toNat) : delimiters unicode u (n + 1) place before s =
      delimiters unicode u n (place + size) (some (c, size)) (s.drop size) := by
  rw [delimiters, h]
  dsimp only
  rw [ite_eq_left (by simpa using other)]

theorem delimiters_run {u : UInt16} (mark : runMark u) {n place : Nat} {before : Option (Nat × Nat)} {s : Text}
    (head : s.head? = some u) : delimiters unicode u (n + 1) place before s =
      (runDelimiter unicode u place before (runOf u s) (sideBehind unicode u (s.drop (runOf u s)))).toList ++
        delimiters unicode u n (place + runOf u s) (some (u.toNat, 1)) (s.drop (runOf u s)) := by
  obtain ⟨t, rfl⟩ : ∃ t, s = u :: t := by
    cases s with
    | nil => contradiction
    | cons v t => exact ⟨t, by rw [Option.some.inj head]⟩
  have point : point (u :: t) = some (u.toNat, 1) := by
    cases t with
    | nil => rfl
    | cons v t => simp [Incremental.Marked.point, (runMark_plain mark).1]
  rw [delimiters, point]
  dsimp only
  rw [ite_eq_right (by simp)]
  rfl

/-- Each delimiter is a whole run of `u` behind another character. -/
theorem delimiters_place {u : UInt16} (mark : runMark u) {n place : Nat} {before : Option (Nat × Nat)} {s : Text}
    (fit : ∀ b ∈ before, b.2 ≤ place) {d : Delimiter} (isIn : d ∈ delimiters unicode u n place before s) :
    ∃ i, d.place + d.width = place + i ∧ d.length = runOf u (s.drop i) ∧ 0 < d.length ∧ (i = 0 → before ≠ none) ∧
      (0 < i → s[i - 1]? ≠ some u) := by
  induction n generalizing place before s with
  | zero => contradiction
  | succ n ih =>
    cases here : point s with
    | none => rw [delimiters, here] at isIn; contradiction
    | some p =>
      obtain ⟨c, size⟩ := p
      by_cases same : c = u.toNat
      · subst same
        obtain ⟨t, rfl⟩ := point_same here
        have full : 0 < runOf u (u :: t) := by rw [runOf_cons]; omega
        obtain ⟨rest, eq, other⟩ := runOf_split u (u :: t)
        have drop : (u :: t).drop (runOf u (u :: t)) = rest := by
          conv => lhs; rw [eq]
          rw [drop_left' (by rw [length_replicate, ← eq])]
        rw [delimiters_run mark rfl] at isIn
        rcases mem_append.mp isIn with isIn | isIn
        · rw [Option.mem_toList] at isIn
          obtain ⟨⟨c, width⟩, rfl, isIn⟩ := Option.bind_eq_some_iff.mp isIn
          obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp isIn
          have := fit _ rfl
          dsimp only at this ⊢
          exact ⟨0, by omega, rfl, full, fun _ => Option.some_ne_none _, fun h => absurd h (by omega)⟩
        · obtain ⟨i, one, two, three, _, five⟩ := ih (fun b h => by cases h; dsimp only; omega) isIn
          by_cases zero : i = 0
          · subst zero
            rw [drop_zero, drop] at two
            have : runOf u rest = 0 := runOf_of (n := 0) other
            omega
          · refine ⟨runOf u (u :: t) + i, by omega, by rw [two, drop_drop], three, by omega, fun _ => ?_⟩
            have := five (by omega)
            rw [getElem?_drop] at this
            rwa [show runOf u (u :: t) + i - 1 = runOf u (u :: t) + (i - 1) by omega]
      · obtain ⟨one, le, free⟩ := point_other mark here same
        rw [delimiters_other here same] at isIn
        obtain ⟨i, first, two, three, _, five⟩ := ih (fun b h => by cases h; dsimp only; omega) isIn
        refine ⟨size + i, by omega, by rw [two, drop_drop], three, by omega, fun _ => ?_⟩
        by_cases zero : i = 0
        · subst zero; exact free _ (by omega)
        · have := five (by omega)
          rw [getElem?_drop] at this
          rwa [show size + i - 1 = size + (i - 1) by omega]

/-- The first run is the same with every text behind it, and all others start later. -/
theorem delimiters_from {u : UInt16} (mark : runMark u) {x : Text} (free : u ∉ x) {place : Nat} {before : Option (Nat × Nat)}
    (fit : ∀ b ∈ before, 0 < b.2 ∧ b.2 ≤ place) (full : x = [] → before ≠ none) :
    ∃ last : Nat × Nat, 0 < last.2 ∧ last.2 ≤ place + x.length ∧ (x = [] → before = some last) ∧
      (∀ v, x.getLast? = some v → Plain.low v = false → last.1 = v.toNat) ∧ ∀ j y n, 0 < j → y.head? ≠ some u →
        (x ++ (replicate j u ++ y)).length ≤ n → ∃ more, delimiters unicode u n place before (x ++ (replicate j u ++ y)) =
          (runDelimiter unicode u (place + x.length) (some last) j (sideBehind unicode u y)).toList ++ more ∧
            ∀ d ∈ more, place + x.length + j < d.place + d.width ∧ 0 < d.length := by
  generalize size : x.length = k
  induction k using Nat.strongRecOn generalizing x place before with
  | ind k ih =>
    subst size
    by_cases empty : x = []
    · subst empty
      obtain ⟨last, rfl⟩ := Option.ne_none_iff_exists'.mp (full rfl)
      obtain ⟨one, two⟩ := fit _ rfl
      refine ⟨last, one, by omega, fun _ => rfl, fun v h => absurd h (by simp), fun j y n pos other enough => ?_⟩
      rw [nil_append] at enough ⊢
      obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by rw [length_append, length_replicate] at enough; omega⟩
      have run : runOf u (replicate j u ++ y) = j := runOf_of other
      have head : (replicate j u ++ y).head? = some u := by
        obtain ⟨j, rfl⟩ : ∃ i, j = i + 1 := ⟨j - 1, by omega⟩
        rfl
      rw [delimiters_run mark head, run, drop_left' length_replicate]
      refine ⟨_, rfl, fun d isIn => ?_⟩
      obtain ⟨i, place, length, pos, _, _⟩ := delimiters_place mark (fun b h => by cases h; dsimp only; omega) isIn
      refine ⟨?_, pos⟩
      have : i ≠ 0 := by
        rintro rfl
        rw [drop_zero] at length
        have : runOf u y = 0 := runOf_of (n := 0) other
        omega
      rw [length_nil]; omega
    · cases here : point x with
      | none =>
        cases x with
        | nil => contradiction
        | cons v x => cases x <;> contradiction
      | some p =>
        obtain ⟨c, size⟩ := p
        have other : c ≠ u.toNat := by
          rintro rfl
          obtain ⟨t, rfl⟩ := point_same here
          exact free mem_cons_self
        obtain ⟨one, le, _⟩ := point_other mark here other
        obtain ⟨last, pos, wide, same, ends, rule⟩ := ih (x.drop size).length (by rw [length_drop]; omega) (x := x.drop size)
          (fun h => free (mem_of_mem_drop h)) (place := place + size) (before := some (c, size))
          (fun b h => by cases h; dsimp only; omega) (fun _ => Option.some_ne_none _) rfl
        have whole : place + size + (x.drop size).length = place + x.length := by rw [length_drop]; omega
        rw [whole] at wide rule
        refine ⟨last, pos, wide, fun h => absurd h empty, fun v h low => ?_, fun j y n pos next enough => ?_⟩
        · by_cases rest : x.drop size = []
          · rw [← Option.some.inj (same rest)]
            exact point_last here (drop_eq_nil_iff.mp rest) h low
          · refine ends v ?_ low
            rw [← h]
            conv => rhs; rw [← take_append_drop size x]
            exact (getLast?_right rest).symm
        · have shape : ∃ w, replicate j u ++ y = u :: w := by
            obtain ⟨j, rfl⟩ : ∃ i, j = i + 1 := ⟨j - 1, by omega⟩
            exact ⟨_, rfl⟩
          have first : point (x ++ (replicate j u ++ y)) = some (c, size) := by
            obtain ⟨w, shape⟩ := shape
            rw [shape, point_before (runMark_plain mark).2 empty, here]
          obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by rw [length_append] at enough; omega⟩
          rw [delimiters_other first other, drop_append_of_le_length le]
          exact rule j y n pos next (by rw [length_append] at enough ⊢; rw [length_drop]; omega)

end Incremental.Marked
