import Incremental.Marked.Delims

/-!
# The run that closes a span

The closing run is one of the delimiters. If the first one closes the span, the text behind
it is not read.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## The loop for emphasis -/

/-- The closing run is one of the delimiters, and the span uses a part of it. -/
theorem pair_some {o : Opener} {p : Pairing} {ds : List Delimiter} {size close : Int} (pos : 0 < p.total)
    (opened : 0 ≤ p.opened ∧ p.opened ≤ p.mid) (full : ∀ d ∈ ds, 0 < d.length) (h : pair o p ds = some (size, close)) :
    ∃ d ∈ ds, size = (d.place + d.width : Nat) ∧ 0 < close ∧ close ≤ d.length := by
  induction ds generalizing p with
  | nil => contradiction
  | cons d more ih =>
    have len := full d mem_cons_self
    have next {p : Pairing} (h : pair o p more = some (size, close)) (pos : 0 < p.total)
        (opened : 0 ≤ p.opened ∧ p.opened ≤ p.mid) :
        ∃ d' ∈ d :: more, size = (d'.place + d'.width : Nat) ∧ 0 < close ∧ close ≤ d'.length := by
      obtain ⟨d', isIn, rest⟩ := ih pos opened (fun d h => full d (mem_cons_of_mem _ h)) h
      exact ⟨d', mem_cons_of_mem _ isIn, rest⟩
    rw [pair] at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    dsimp only at h
    generalize (if o.mark == 42 then (95 : UInt16) else 42) = other at h
    split at h
    · exact next h (by dsimp only; omega) opened
    · split at h
      · obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
        split at h
        · rename_i mid
          have less : (d.length : Int) ≤ p.opened := by
            have := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp mid).1).1
            simpa using this
          exact next h pos ⟨by dsimp only; omega, by dsimp only; omega⟩
        · split at h
          · exact next h pos ⟨by dsimp only; omega, by dsimp only; omega⟩
          · exact next h pos ⟨opened.1, by dsimp only; omega⟩
      · split at h
        · rename_i mid
          have less : (d.length : Int) ≤ p.opened := by
            have := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp mid).1).1).1
            simpa using this
          obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
          exact next h pos ⟨Int.le_refl _, by dsimp only; omega⟩
        · split at h
          · rename_i more
            refine next h more ?_
            dsimp only
            split
            · exact ⟨Int.le_refl _, by omega⟩
            · exact opened
          · cases h
            exact ⟨d, mem_cons_self, rfl, by omega, by omega⟩

/-- A delimiter that is as long as the opening run closes the span. -/
def closesFirst (o : Opener) (k : Nat) (role : Role) : Bool :=
  role != .opens && !((role == .either || o.canClose) && o.whole % 3 != 0 && (o.whole + k) % 3 == 0)

theorem pair_first {o : Opener} {k : Nat} {limit : Int} {d : Delimiter} (more : List Delimiter) (len : d.length = k)
    (pos : 0 < k) (same : o.length = k) (within : (d.place : Int) ≤ limit) :
    (closesFirst o k d.role = true →
      pair o { total := k, limit } (d :: more) = some (((d.place + d.width : Nat) : Int), (k : Int))) ∧
    (closesFirst o k d.role = false → ∀ r, pair o { total := k, limit } (d :: more) = some r →
      ∃ p : Pairing, 0 < p.total ∧ (0 ≤ p.opened ∧ p.opened ≤ p.mid) ∧ pair o p more = some r) := by
  have run : decide ((k : Int) - k < k) = true := by simp; omega
  have no : decide ((k : Int) ≤ 0) = false := by simp; omega
  have total : ¬(0 : Int) < k - k := by omega
  rw [pair, ite_eq_right (by dsimp only; omega)]
  dsimp only
  simp only [len, same, run, no, Bool.false_and, Bool.and_true, Bool.false_eq_true, ↓reduceIte, total]
  unfold closesFirst
  constructor
  · intro closes
    obtain ⟨open', other⟩ := Bool.and_eq_true_iff.mp closes
    have open' : ¬(d.role == .opens) = true := by simpa using open'
    have other : ¬((d.role == .either || o.canClose) && o.whole % 3 != 0 && (o.whole + k) % 3 == 0) = true := by
      rw [(Bool.not_eq_true' _).mp other]; exact Bool.false_ne_true
    rw [ite_eq_right open', ite_eq_right other]
    congr 2
    omega
  · intro no r h
    split at h
    · exact ⟨_, by dsimp only; omega, ⟨Int.le_refl _, Int.le_refl _⟩, h⟩
    · rename_i open'
      split at h
      · obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
        split at h
        · exact ⟨_, by dsimp only; omega, ⟨by dsimp only; omega, by dsimp only; omega⟩, h⟩
        · exact ⟨_, by dsimp only; omega, ⟨by dsimp only; omega, by dsimp only; omega⟩, h⟩
      · rename_i other
        have one : (d.role != .opens) = true := by simpa using open'
        have two : (!((d.role == .either || o.canClose) && o.whole % 3 != 0 && (o.whole + k) % 3 == 0)) = true := by
          exact (Bool.not_eq_true' _).mpr (Bool.eq_false_iff.mpr other)
        rw [one, two] at no
        exact absurd no (by decide)

/-! ## The loop for deleted text -/

theorem pairDel_some {length size : Nat} {limit total : Int} {ds : List Delimiter}
    (h : pairDel length limit total ds = some size) : ∃ d ∈ ds, size = d.place + d.width ∧ d.length = length := by
  induction ds generalizing total with
  | nil => contradiction
  | cons d more ih =>
    have next {total : Int} (h : pairDel length limit total more = some size) :
        ∃ d' ∈ d :: more, size = d'.place + d'.width ∧ d'.length = length := by
      obtain ⟨d', isIn, rest⟩ := ih h
      exact ⟨d', mem_cons_of_mem _ isIn, rest⟩
    rw [pairDel] at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    split at h
    · exact next h
    · rename_i same
      split at h
      · exact next h
      · split at h
        · exact next h
        · cases h; exact ⟨d, mem_cons_self, rfl, by simpa using same⟩

theorem pairDel_first {k : Nat} {limit : Int} {d : Delimiter} (more : List Delimiter) (len : d.length = k)
    (within : (d.place : Int) ≤ limit) :
    (d.role ≠ .opens → pairDel k limit k (d :: more) = some (d.place + d.width)) ∧
    (d.role = .opens → pairDel k limit k (d :: more) = pairDel k limit (k + k) more) := by
  rw [pairDel, ite_eq_right (by omega), ite_eq_right (by simp [len])]
  constructor
  · intro other
    rw [ite_eq_right (by simpa using other), ite_eq_right (by omega)]
  · intro same
    rw [ite_eq_left (by simpa using same)]

/-! ## The last closing run -/

/-- Closing runs stand at the place or later. -/
theorem closers_from {u : UInt16} {n place : Nat} {spaced : Bool} {s : Text} : ∀ r ∈ closers u n place spaced s, place ≤ r.1 := by
  induction n generalizing place spaced s with
  | zero => intro r h; contradiction
  | succ n ih =>
    intro r h
    cases s with
    | nil => contradiction
    | cons v s =>
      rw [closers] at h
      dsimp only at h
      split at h
      · rcases mem_append.mp h with h | h
        · split at h
          · contradiction
          · rw [mem_singleton.mp h]; exact Nat.le_refl _
        · have := ih r h; omega
      · have := ih r h; omega

/-- A run behind a character that is no space can close. -/
theorem closers_run {u : UInt16} {p y : Text} {j : Nat} (ends : ∀ v, p.getLast? = some v → v ≠ u ∧ asciiSpace v = false)
    (pos : 0 < j) (other : y.head? ≠ some u) {n place : Nat} {spaced : Bool} (start : p = [] → spaced = false)
    (enough : (p ++ (replicate j u ++ y)).length ≤ n) : ∃ front more, closers u n place spaced (p ++ (replicate j u ++ y)) =
      front ++ (place + p.length, j) :: more ∧ ∀ r ∈ more, place + p.length ≤ r.1 := by
  generalize size : p.length = k
  induction k using Nat.strongRecOn generalizing p place spaced n with
  | ind k ih =>
    subst size
    cases p with
    | nil =>
      obtain rfl := start rfl
      rw [nil_append] at enough ⊢
      obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by rw [length_append, length_replicate] at enough; omega⟩
      have run : runOf u (replicate j u ++ y) = j := runOf_of other
      obtain ⟨t, shape⟩ : ∃ t, replicate j u ++ y = u :: t := by
        obtain ⟨j, rfl⟩ : ∃ i, j = i + 1 := ⟨j - 1, by omega⟩
        exact ⟨_, rfl⟩
      rw [shape] at run ⊢
      rw [closers]
      dsimp only
      rw [ite_eq_left (beq_self_eq_true u), run]
      refine ⟨[], _, rfl, fun r h => ?_⟩
      have := closers_from r h
      rw [length_nil]; omega
    | cons w p =>
      rw [cons_append, length_cons] at enough
      obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by omega⟩
      rw [cons_append, closers]
      dsimp only
      split
      · rename_i same
        obtain rfl : w = u := by simpa using same
        have last : (w :: p).getLast? ≠ some w := fun eq => (ends w eq).1 rfl
        have run : runOf w (w :: (p ++ (replicate j w ++ y))) = runOf w (w :: p) :=
          runOf_append (x := w :: p) (by simp) _ (.inl last)
        have full : 0 < runOf w (w :: p) := by rw [runOf_cons]; omega
        have le := runOf_le w (w :: p)
        have left : (w :: (p ++ (replicate j w ++ y))).drop (runOf w (w :: p)) =
            (w :: p).drop (runOf w (w :: p)) ++ (replicate j w ++ y) := drop_append_of_le_length (l₁ := w :: p) le
        have more : (w :: p).drop (runOf w (w :: p)) ≠ [] := by
          intro none
          obtain ⟨t, eq, _⟩ := runOf_split w (w :: p)
          have := congrArg (List.drop (runOf w (w :: p))) eq
          rw [none, drop_left' (by simp)] at this
          rw [← this, append_nil] at eq
          rw [eq, getLast?_replicate, ite_eq_right (by omega)] at last
          exact last rfl
        have size : place + runOf w (w :: p) + ((w :: p).drop (runOf w (w :: p))).length = place + (w :: p).length := by
          rw [length_drop]; omega
        obtain ⟨front, rest, eq, later⟩ := ih ((w :: p).drop (runOf w (w :: p))).length (by rw [length_drop, length_cons]; omega)
          (p := (w :: p).drop (runOf w (w :: p))) (fun v h => ends v (by
            rw [← h]
            conv => lhs; rw [← take_append_drop (runOf w (w :: p)) (w :: p)]
            exact getLast?_right more))
          (n := n) (place := place + runOf w (w :: p)) (spaced := false) (fun _ => rfl)
          (by rw [length_append, length_drop, length_cons]; rw [length_append] at enough; omega) rfl
        rw [size] at eq later
        rw [run, left, eq, ← append_assoc]
        exact ⟨_, rest, rfl, later⟩
      · rename_i same
        have size : place + 1 + p.length = place + (w :: p).length := by rw [length_cons]; omega
        obtain ⟨front, rest, eq, later⟩ := ih p.length (by rw [length_cons]; omega) (p := p) (fun v h => ends v (by
            rw [← h]; exact getLast?_right (a := [w]) (by rintro rfl; contradiction)))
          (n := n) (place := place + 1) (spaced := asciiSpace w) (fun none => by subst none; exact (ends w rfl).2)
          (by omega) rfl
        rw [size] at eq later
        exact ⟨front, rest, eq, later⟩

theorem lastCloser_run {u : UInt16} {p y : Text} {j : Nat} (ends : ∀ v, p.getLast? = some v → v ≠ u ∧ asciiSpace v = false)
    (full : p ≠ []) (pos : 0 < j) (other : y.head? ≠ some u) :
    (p.length : Int) ≤ lastCloser u (p ++ (replicate j u ++ y)) := by
  obtain ⟨front, more, eq, later⟩ := closers_run ends pos other (place := 0) (spaced := true) (fun h => absurd h full)
    (Nat.le_refl (p ++ (replicate j u ++ y)).length)
  unfold lastCloser
  rw [eq, getLast?_append, Nat.zero_add]
  cases last : ((p.length, j) :: more).getLast? with
  | none => rw [getLast?_eq_none_iff] at last; contradiction
  | some r =>
    rw [Option.some_or]
    dsimp only
    rcases mem_cons.mp (mem_of_getLast? last) with rfl | h
    · exact Int.le_refl _
    · have := later r h; omega

theorem partners_run {u : UInt16} {p y : Text} {i j : Nat} (ends : ∀ v, p.getLast? = some v → v ≠ u ∧ asciiSpace v = false)
    (full : p ≠ []) (pos : 0 < j) (other : y.head? ≠ some u) (before : i ≤ p.length) :
    j ≤ (((closers u (p ++ (replicate j u ++ y)).length 0 true (p ++ (replicate j u ++ y))).filter
      fun (start, _) => i ≤ start).map (·.2)).sum := by
  obtain ⟨front, more, eq, _⟩ := closers_run ends pos other (place := 0) (spaced := true) (fun h => absurd h full)
    (Nat.le_refl (p ++ (replicate j u ++ y)).length)
  rw [eq, Nat.zero_add, filter_append, filter_cons_of_pos (by simpa using before), map_append, map_cons, sum_append, sum_cons]
  omega

end Incremental.Marked
