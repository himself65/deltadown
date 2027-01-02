import Incremental.Marked.Walls

/-!
# Where the addresses are

`emails` goes from one address to the next. Here the same list is described by what
stands at each place: an address starts after a unit that separates it from the text
before. The lexer only asks how far the next address is.
-/
namespace Incremental.Marked
open List

/-- An address can start after the first unit of this text. -/
def separates : Text → Bool
  | [] => false
  | u :: after => !(alphanumeric u || (units "._+-").contains u || u == 92) ||
      (u == 92 && !after.head?.any (units "._+-").contains)

/-- An address starts at this place. -/
def mailAt (t : Text) (i : Nat) : Bool := (i == 0 || separates (t.drop (i - 1))) && (emailSize (t.drop i)).isSome

/-- The local part of an address at the place `i` ends after the place `p`. -/
def covers (t : Text) (p i : Nat) : Prop := mailAt t i = true ∧ p < i + localSize (t.drop i)

/-- How far the next address is. Zero if the place is in an address. -/
def ahead (mails : List (Nat × Nat)) (place : Nat) : Option Nat :=
  (mails.find? fun (_, stop) => place < stop).map fun (start, _) => start - place

/-- No address starts in the local part of another one, or right after it. -/
theorem local_apart {s : Text} {j : Nat} (some : 0 < j) (within : j ≤ localSize s) :
    separates (s.drop (j - 1)) = false := by
  generalize size : s.length = k
  induction k using Nat.strongRecOn generalizing s j with
  | ind k ih =>
    match s with
    | [] => rw [localSize] at within; omega
    | [u] =>
      rw [localSize] at within
      split at within
      · rename_i isLocal
        obtain rfl : j = 1 := by omega
        simp only [Nat.sub_self, drop_zero, separates, isLocal, Bool.true_or, Bool.not_true, Bool.false_or, head?_nil,
          Option.any_none, Bool.not_false, Bool.and_true]
        rw [beq_eq_false_iff_ne]; rintro rfl; exact absurd isLocal (by decide)
      · omega
    | u :: v :: s =>
      rw [localSize] at within
      simp only [length_cons] at size
      split at within
      · rename_i isLocal
        by_cases one : j = 1
        · subst one
          simp only [Nat.sub_self, drop_zero, separates, isLocal, Bool.true_or, Bool.not_true, Bool.false_or]
          have : (u == 92) = false := by
            rw [beq_eq_false_iff_ne]; rintro rfl; exact absurd isLocal (by decide)
          rw [this, Bool.false_and]
        · have := ih (s.length + 1) (by omega) (s := v :: s) (j := j - 1) (by omega) (by omega) rfl
          rw [show j - 1 = j - 1 - 1 + 1 by omega, drop_succ_cons]; exact this
      · split at within
        · rename_i slash
          obtain ⟨slash, mark⟩ := Bool.and_eq_true_iff.mp slash
          obtain rfl : u = 92 := by simpa using slash
          by_cases one : j = 1
          · subst one
            simp only [Nat.sub_self, drop_zero, separates, head?_cons, Option.any_some, mark]; decide
          · by_cases two : j = 2
            · subst two
              have : (v == 92) = false := by
                rw [beq_eq_false_iff_ne]; rintro rfl; exact absurd mark (by decide)
              simp only [Nat.reduceSub, drop_succ_cons, drop_zero, separates, mark, this, Bool.or_true,
                Bool.not_true, Bool.false_and, Bool.or_false]
            · have := ih s.length (by omega) (s := s) (j := j - 2) (by omega) (by omega) rfl
              rw [show j - 1 = j - 2 - 1 + 1 + 1 by omega, drop_succ_cons, drop_succ_cons]; exact this
        · omega

theorem mailAt_local {t : Text} {i j : Nat} (less : i < j) (within : j ≤ i + localSize (t.drop i)) :
    mailAt t j = false := by
  have := local_apart (s := t.drop i) (j := j - i) (by omega) (by omega)
  rw [drop_drop, show i + (j - i - 1) = j - 1 by omega] at this
  rw [mailAt, this, Bool.or_false, show (j == 0) = false by simp; omega, Bool.false_and]

/-- What `emails` finds from a place on, `none` if there is no address behind `p`. -/
def Finds (t : Text) (p from' : Nat) : Option (Nat × Nat) → Prop
  | some (i, e) => from' ≤ i ∧ e = i + localSize (t.drop i) ∧ covers t p i ∧ ∀ j, from' ≤ j → j < i → ¬covers t p j
  | none => ∀ j, from' ≤ j → ¬covers t p j

theorem Finds.skip {t : Text} {p a b : Nat} {found : Option (Nat × Nat)} (h : Finds t p b found) (le : a ≤ b)
    (no : ∀ j, a ≤ j → j < b → ¬covers t p j) : Finds t p a found := by
  match found with
  | some (i, e) =>
    obtain ⟨one, two, three, four⟩ := h
    refine ⟨by omega, two, three, fun j low high => ?_⟩
    by_cases before : j < b
    · exact no j low before
    · exact four j (by omega) high
  | none =>
    intro j low
    by_cases before : j < b
    · exact no j low before
    · exact h j (by omega)

/-- An address at a place, and the others after it -/
theorem Finds.cons {t : Text} {p i : Nat} {more : List (Nat × Nat)} (at' : mailAt t i = true)
    (h : Finds t p (i + localSize (t.drop i) + 1) (more.find? fun (_, stop) => p < stop)) :
    Finds t p i (((i, i + localSize (t.drop i)) :: more).find? fun (_, stop) => p < stop) := by
  rw [find?_cons]
  by_cases inside : p < i + localSize (t.drop i)
  · simp only [inside, decide_true]
    exact ⟨Nat.le_refl _, rfl, ⟨at', inside⟩, fun j low high => by omega⟩
  · simp only [inside, decide_false]
    refine h.skip (by omega) fun j low high => ?_
    by_cases same : j = i
    · subst same; exact fun h => inside h.2
    · intro h; rw [covers, mailAt_local (i := i) (by omega) (by omega)] at h; exact absurd h.1 (by decide)

theorem covers_end {t : Text} {p j : Nat} (h : t.length ≤ j) : ¬covers t p j := by
  rintro ⟨at', _⟩
  rw [mailAt, drop_eq_nil_of_le h] at at'
  simp [emailSize, localSize] at at'

theorem emails_finds (t : Text) (p : Nat) {n k : Nat} (enough : t.length - k ≤ n) :
    Finds t p (k + 1) ((emails n k false (t.drop k)).find? fun (_, stop) => p < stop) ∧
      (k = 0 → Finds t p 0 ((emails n 0 true t).find? fun (_, stop) => p < stop)) := by
  induction n generalizing k with
  | zero =>
    exact ⟨fun j low => covers_end (by omega), fun zero j _ => covers_end (by omega)⟩
  | succ n ih =>
    cases s : t.drop k with
    | nil =>
      have size : t.length ≤ k := drop_eq_nil_iff.mp s
      refine ⟨fun j low => covers_end (by omega), fun zero => ?_⟩
      subst zero
      rw [length_eq_zero_iff.mp (Nat.le_zero.mp size)]
      exact fun j _ => covers_end (Nat.zero_le _)
    | cons u after =>
      have rest : t.drop (k + 1) = after := by rw [← drop_drop, s]; rfl
      have less : k < t.length := by
        refine Nat.lt_of_not_le fun h => ?_
        rw [drop_eq_nil_of_le h] at s; contradiction
      -- After an address the next one is looked for from its end on.
      have found (i : Nat) (low : k ≤ i) (high : i ≤ k + 1) (at' : mailAt t i = true) :
          Finds t p i (((i, i + localSize (t.drop i)) ::
            emails n (i + localSize (t.drop i)) false (t.drop (i + localSize (t.drop i)))).find?
              fun (_, stop) => p < stop) := by
        refine .cons at' (ih ?_).1
        have : 0 < localSize (t.drop i) := by
          refine Nat.pos_of_ne_zero fun zero => ?_
          rw [mailAt, emailSize, zero] at at'
          dsimp only at at'
          split at at'
          · simp at at'
          · simp at at'
        omega
      have step : Finds t p (k + 1) ((emails (n + 1) k false (u :: after)).find? fun (_, stop) => p < stop) := by
        have at' : mailAt t (k + 1) = (separates (u :: after) && (emailSize after).isSome) := by
          rw [mailAt, Nat.add_sub_cancel, s, rest]; simp
        have go : emails (n + 1) k false (u :: after) = if separates (u :: after) && (emailSize after).isSome
            then (k + 1, k + (1 + localSize after)) :: emails n (k + (1 + localSize after)) false
              ((u :: after).drop (1 + localSize after))
            else emails n (k + 1) false after := by
          have key (b : Bool) : (match (if false then (none : Option (Nat × Nat)) else none) <|>
              (if b then (emailSize after).map fun _ => (1, 1 + localSize after) else none) with
              | some (start, stop) => (k + start, k + stop) :: emails n (k + stop) false ((u :: after).drop stop)
              | none => emails n (k + 1) false after) = if b && (emailSize after).isSome
              then (k + 1, k + (1 + localSize after)) :: emails n (k + (1 + localSize after)) false
                ((u :: after).drop (1 + localSize after))
              else emails n (k + 1) false after := by
            cases b
            · rfl
            · cases emailSize after <;> rfl
          exact key (separates (u :: after))
        rw [go, ← at']
        split
        · rename_i here
          have := found (k + 1) (by omega) (by omega) here
          rw [rest, Nat.add_assoc, ← drop_drop, s] at this
          exact this
        · rename_i here
          rw [← rest]
          refine ((ih (k := k + 1) (by omega)).1).skip (by omega) fun j low high => ?_
          obtain rfl : j = k + 1 := by omega
          exact fun h => here h.1
      refine ⟨step, fun zero => ?_⟩
      subst zero
      rw [drop_zero] at s
      subst s
      have at' : mailAt (u :: after) 0 = (emailSize (u :: after)).isSome := by
        rw [mailAt, drop_zero]; rfl
      have go : emails (n + 1) 0 true (u :: after) = if (emailSize (u :: after)).isSome
          then (0, 0 + localSize (u :: after)) :: emails n (0 + localSize (u :: after)) false
            ((u :: after).drop (0 + localSize (u :: after)))
          else emails (n + 1) 0 false (u :: after) := by
        rw [Nat.zero_add]
        have key (o : Option (Nat × Nat)) : (match ((emailSize (u :: after)).map fun _ =>
              (0, 0 + localSize (u :: after))) <|> o with
              | some (start, stop) => (0 + start, 0 + stop) :: emails n (0 + stop) false ((u :: after).drop stop)
              | none => emails n (0 + 1) false after) = if (emailSize (u :: after)).isSome
              then (0, localSize (u :: after)) :: emails n (localSize (u :: after)) false
                ((u :: after).drop (localSize (u :: after)))
              else match none <|> o with
                | some (start, stop) => (0 + start, 0 + stop) :: emails n (0 + stop) false ((u :: after).drop stop)
                | none => emails n (0 + 1) false after := by
          cases emailSize (u :: after) with
          | none => rfl
          | some => simp
        exact key _
      rw [go, ← at']
      split
      · rename_i here
        have := found 0 (Nat.le_refl _) (by omega) here
        rw [drop_zero] at this
        exact this
      · rename_i here
        refine step.skip (by omega) fun j low high => ?_
        obtain rfl : j = 0 := by omega
        exact fun h => here h.1

/-- The next address, described by what stands at each place -/
inductive Nearest (t : Text) (p : Nat) : Option Nat → Prop
  | inside {i : Nat} : i ≤ p → covers t p i → Nearest t p (some 0)
  | after {d : Nat} : 0 < d → covers t p (p + d) → (∀ j, j < p + d → ¬covers t p j) → Nearest t p (some d)
  | none : (∀ j, ¬covers t p j) → Nearest t p none

theorem next_ahead (t : Text) (p : Nat) : Nearest t p (ahead (emails t.length 0 true t) p) := by
  have h := (emails_finds t p (n := t.length) (k := 0) (Nat.le_refl _)).2 rfl
  unfold ahead
  generalize (emails t.length 0 true t).find? (fun (_, stop) => decide (p < stop)) = found at h
  match found with
  | none => exact .none fun j => h j (Nat.zero_le _)
  | some (i, e) =>
    obtain ⟨_, _, here, before⟩ := h
    by_cases le : i ≤ p
    · rw [Option.map_some]; dsimp only; rw [Nat.sub_eq_zero_of_le le]; exact .inside le here
    · rw [Option.map_some]
      dsimp only
      have eq : p + (i - p) = i := by omega
      exact .after (by omega) (by rw [eq]; exact here) fun j less => before j (Nat.zero_le _) (by omega)

theorem ahead_some {t : Text} {p d : Nat} : ahead (emails t.length 0 true t) p = some d ↔
    d = 0 ∧ (∃ i, i ≤ p ∧ covers t p i) ∨ 0 < d ∧ covers t p (p + d) ∧ ∀ j, j < p + d → ¬covers t p j := by
  have h := next_ahead t p
  generalize ahead (emails t.length 0 true t) p = found at h
  constructor
  · rintro rfl
    cases h with
    | inside le here => exact .inl ⟨rfl, _, le, here⟩
    | after more here before => exact .inr ⟨more, here, before⟩
  · intro other
    cases h with
    | inside le here =>
      rcases other with ⟨rfl, _⟩ | ⟨more, _, before⟩
      · rfl
      · exact absurd here (before _ (by omega))
    | @after e more here before =>
      rcases other with ⟨rfl, i, le, there⟩ | ⟨more', there, before'⟩
      · exact absurd there (before i (by omega))
      · have one : ¬p + e < p + d := fun less => before' _ less here
        have two : ¬p + d < p + e := fun less => before _ less there
        rw [show e = d by omega]
    | none no =>
      rcases other with ⟨_, i, _, there⟩ | ⟨_, there, _⟩
      · exact absurd there (no i)
      · exact absurd there (no _)

/-! ## More text -/

theorem covers_keep {u z : Text} {i : Nat} (h : Fenced (u.drop i)) (p : Nat) : covers (u ++ z) p i ↔ covers u p i := by
  have less : i < u.length := by
    refine Nat.lt_of_not_le fun le => ?_
    rw [drop_eq_nil_of_le le] at h
    obtain ⟨x, _, _, eq, _⟩ := h
    cases x <;> contradiction
  have rest : (u ++ z).drop i = u.drop i ++ z := drop_append_of_le_length (by omega)
  have size : localSize (u.drop i ++ z) = localSize (u.drop i) := by
    obtain ⟨x, v, y, eq, h⟩ := h
    rw [eq]; exact (localSize_keep h z).1
  have before : separates ((u ++ z).drop (i - 1)) = separates (u.drop (i - 1)) := by
    rw [drop_append_of_le_length (by omega)]
    match at' : u.drop (i - 1) with
    | [] => have := drop_eq_nil_iff.mp at'; omega
    | [a] =>
      by_cases zero : i = 0
      · subst zero
        obtain ⟨x, v, y, eq, h⟩ := h
        rw [drop_zero, show u.drop (0 - 1) = u from rfl] at *
        rw [at'] at eq
        cases x with
        | nil =>
          obtain ⟨rfl, rfl⟩ := cons.inj eq
          have other : a ≠ 92 := fun eq => by obtain ⟨_, _, no, _⟩ := (barrier_units h).2 eq; contradiction
          rw [cons_append, separates, separates, beq_eq_false_iff_ne.mpr other, Bool.false_and, Bool.false_and]
        | cons b x => cases x <;> simp at eq
      · have := congrArg length at'
        rw [length_drop, length_singleton] at this
        omega
    | a :: b :: t => rfl
  unfold covers mailAt
  rw [rest, size, before, emailSize_keep h]

theorem ahead_keep {u z : Text} {m p : Nat} (h : ∀ i, i < m → Fenced (u.drop i)) {d : Nat} (less : p + d < m) :
    ahead (emails (u ++ z).length 0 true (u ++ z)) p = some d ↔ ahead (emails u.length 0 true u) p = some d := by
  rw [ahead_some, ahead_some]
  refine or_congr (and_congr_right fun _ => exists_congr fun i => and_congr_right fun le => ?_)
    (and_congr_right fun _ => and_congr (covers_keep (h _ less) p) (forall_congr' fun j => ?_))
  · exact covers_keep (h i (by omega)) p
  · constructor
    · exact fun no lt c => no lt ((covers_keep (h j (by omega)) p).mpr c)
    · exact fun no lt c => no lt ((covers_keep (h j (by omega)) p).mp c)

/-! ## Two parts -/

/-- No address goes from one part to the other, except for a backslash at the end of an
escape: an address can start with it. -/
inductive Parted : Text → Text → Prop
  | start {b : Text} : Parted [] b
  | unit {a b : Text} {u : UInt16} : Settle.address u = false → u ≠ 92 → Parted (a ++ [u]) b
  | next {a b : Text} : (∀ u ∈ b.head?, Settle.address u = false ∧ u ≠ 92) → Parted a b
  | slashes {a b : Text} : Parted (a ++ [92, 92]) b

theorem localSize_le (s : Text) : localSize s ≤ s.length := by
  fun_induction localSize s <;> simp_all <;> omega

theorem emailSize_local {s : Text} (h : (emailSize s).isSome = true) : 0 < localSize s ∧ localSize s < s.length := by
  unfold emailSize at h
  dsimp only at h
  split at h
  · rename_i eq
    have := congrArg length eq
    rw [length_drop, length_cons] at this
    split at h
    · contradiction
    · rename_i zero; simp at zero; omega
  · contradiction

/-- A backslash before the first unit of an address -/
theorem emailSize_slash {v : UInt16} (mark : (units "._+-").contains v = true) (s : Text) :
    (emailSize (92 :: v :: s)).isSome = (emailSize (v :: s)).isSome ∧
      ((emailSize (v :: s)).isSome = true → localSize (92 :: v :: s) = localSize (v :: s) + 1) := by
  have one : localSize (92 :: v :: s) = 2 + localSize s := by
    rw [localSize, mark]; rfl
  cases s with
  | nil =>
    refine ⟨?_, fun h => ?_⟩
    · cases h : (emailSize [v]).isSome with
      | false =>
        cases h : (emailSize [92, v]).isSome with
        | false => rfl
        | true => have := emailSize_local h; rw [one] at this; simp [localSize] at this
      | true => have := emailSize_local h; simp at this; omega
    · have := emailSize_local h; simp at this; omega
  | cons w s =>
    have two : localSize (v :: w :: s) = 1 + localSize (w :: s) := by rw [localSize, mark, Bool.or_true]; rfl
    refine ⟨?_, fun _ => by omega⟩
    unfold emailSize
    dsimp only
    rw [one, two, show 2 + localSize (w :: s) = localSize (w :: s) + 1 + 1 by omega,
      show 1 + localSize (w :: s) = localSize (w :: s) + 1 by omega, drop_succ_cons, drop_succ_cons]
    split
    · simp
    · rfl

theorem covers_later {a b : Text} {i j : Nat} (some : 0 < j) :
    covers (a ++ b) (a.length + i) (a.length + j) ↔ covers b i j := by
  unfold covers mailAt
  rw [show a.length + j - 1 = a.length + (j - 1) by omega, drop_length_add_append, drop_length_add_append,
    show (a.length + j == 0) = false by simp; omega, show (j == 0) = false by simp; omega]
  exact and_congr_right fun _ => by omega

theorem covers_before {a b : Text} {i j : Nat} (h : Parted a b) (less : j < a.length)
    (here : covers (a ++ b) (a.length + i) j) : covers b i 0 := by
  have rest : (a ++ b).drop j = a.drop j ++ b := drop_append_of_le_length (by omega)
  have reach := here.2
  rw [rest] at reach
  cases h with
  | start => contradiction
  | @unit a _ u one two =>
    rw [length_append, length_singleton] at less reach
    rw [drop_append_of_le_length (by omega), append_assoc, singleton_append] at reach
    have := (localSize_keep (x := a.drop j) (u := u) (y := b) (by simp [barrier, one, two]) []).2
    rw [length_drop] at this
    omega
  | next free =>
    cases b with
    | nil => have := localSize_le (a.drop j ++ []); simp at this reach; omega
    | cons u b =>
      obtain ⟨one, two⟩ := free u rfl
      have := (localSize_keep (x := a.drop j) (u := u) (y := b) (by simp [barrier, one, two]) []).2
      rw [length_drop] at this
      omega
  | @slashes a _ =>
    rw [length_append, length_cons, length_singleton] at less reach
    by_cases early : j ≤ a.length
    · rw [drop_append_of_le_length early, append_assoc] at reach
      have := (localSize_keep (x := a.drop j) (u := 92) (y := 92 :: b) (by rfl) []).2
      rw [length_drop] at this
      have eq : a.drop j ++ ([92, 92] ++ b) = a.drop j ++ 92 :: 92 :: b := rfl
      rw [eq] at reach
      omega
    · have last : (a ++ [92, 92]).drop j ++ b = 92 :: b := by
        rw [show j = a.length + 1 by omega, drop_length_add_append]; rfl
      rw [last] at reach
      have whole := here.1
      rw [mailAt, rest, last, Bool.and_eq_true] at whole
      have big := emailSize_local whole.2
      cases b with
      | nil => exact absurd big.1 (by decide)
      | cons v b =>
        have mark : (units "._+-").contains v = true := by
          cases mark : (units "._+-").contains v with
          | true => rfl
          | false =>
            have zero : localSize (92 :: v :: b) = 0 := by rw [localSize, mark]; rfl
            rw [zero] at big; exact absurd big.1 (by decide)
        obtain ⟨same, size⟩ := emailSize_slash mark b
        rw [same] at whole
        refine ⟨by rw [mailAt, drop_zero, whole.2]; rfl, ?_⟩
        rw [drop_zero]
        have := size whole.2
        omega

theorem covers_first {a b : Text} {i : Nat} (h : Parted a b) (here : covers b i 0) :
    ∃ j, j ≤ a.length ∧ covers (a ++ b) (a.length + i) j := by
  obtain ⟨at', reach⟩ := here
  rw [mailAt, drop_zero, Bool.and_eq_true] at at'
  rw [drop_zero, Nat.zero_add] at reach
  have at' := at'.2
  have at'' (free : a.length = 0 ∨ separates ((a ++ b).drop (a.length - 1)) = true) :
      covers (a ++ b) (a.length + i) a.length := by
    refine ⟨?_, by rw [drop_left]; omega⟩
    rw [mailAt, drop_left, at', Bool.and_true, Bool.or_eq_true]
    exact free.imp_left fun zero => by simp [zero]
  cases h with
  | start => exact ⟨0, Nat.le_refl _, at'' (.inl rfl)⟩
  | @unit a _ u one two =>
    refine ⟨_, Nat.le_refl _, at'' (.inr ?_)⟩
    have no := address_units one
    rw [length_append, length_singleton, Nat.add_sub_cancel, append_assoc, drop_left, singleton_append, separates,
      no.1, no.2.1, beq_eq_false_iff_ne.mpr two]
    rfl
  | next free =>
    cases b with
    | nil => have := emailSize_local at'; simp [localSize] at this
    | cons u b =>
      obtain ⟨one, two⟩ := free u rfl
      have := (localSize_keep (x := []) (u := u) (y := b) (by simp [barrier, one, two]) []).2
      have := emailSize_local at'
      simp only [nil_append, length_nil] at *
      omega
  | @slashes a _ =>
    cases b with
    | nil => have := emailSize_local at'; simp [localSize] at this
    | cons v b =>
      have last : (a ++ [92, 92] ++ v :: b).drop (a.length + 1) = 92 :: v :: b := by
        rw [append_assoc, drop_length_add_append]; rfl
      have size : (a ++ [92, 92]).length = a.length + 2 := by simp
      cases mark : (units "._+-").contains v with
      | true =>
        obtain ⟨same, more⟩ := emailSize_slash mark b
        refine ⟨a.length + 1, by omega, ?_, ?_⟩
        · rw [mailAt, last, same, at', Nat.add_sub_cancel, append_assoc, drop_left]
          simp [separates]
          decide
        · rw [last, more at', size]; omega
      | false =>
        refine ⟨_, Nat.le_refl _, at'' (.inr ?_)⟩
        rw [size, show a.length + 2 - 1 = a.length + 1 by omega, last, separates, head?_cons, Option.any_some, mark]
        rfl

/-- Behind the border the next address of the whole text is the one of the second part. -/
theorem ahead_shift {a b : Text} (h : Parted a b) (i : Nat) :
    ahead (emails (a ++ b).length 0 true (a ++ b)) (a.length + i) = ahead (emails b.length 0 true b) i := by
  refine Option.ext fun d => ?_
  rw [ahead_some, ahead_some]
  have here : covers (a ++ b) (a.length + i) a.length → covers b i 0 := by
    rintro ⟨at', reach⟩
    rw [mailAt, drop_left, Bool.and_eq_true] at at'
    rw [drop_left] at reach
    exact ⟨by rw [mailAt, drop_zero, at'.2]; rfl, by rw [drop_zero]; omega⟩
  have early {j : Nat} (le : j ≤ a.length) (c : covers (a ++ b) (a.length + i) j) : covers b i 0 := by
    by_cases same : j = a.length
    · subst same; exact here c
    · exact covers_before h (by omega) c
  refine or_congr (and_congr_right fun _ => ?_) (and_congr_right fun more => and_congr ?_ ?_)
  · constructor
    · rintro ⟨j, le, c⟩
      by_cases before : j ≤ a.length
      · exact ⟨0, Nat.zero_le _, early before c⟩
      · refine ⟨j - a.length, by omega, (covers_later (a := a) (by omega)).mp ?_⟩
        rw [show a.length + (j - a.length) = j by omega]; exact c
    · rintro ⟨j, le, c⟩
      by_cases zero : j = 0
      · subst zero
        obtain ⟨j, le, c⟩ := covers_first h c
        exact ⟨j, by omega, c⟩
      · exact ⟨a.length + j, by omega, (covers_later (by omega)).mpr c⟩
  · rw [Nat.add_assoc]; exact covers_later (by omega)
  · constructor
    · intro no j less c
      by_cases zero : j = 0
      · subst zero
        obtain ⟨j, le, c⟩ := covers_first h c
        exact no j (by omega) c
      · exact no (a.length + j) (by omega) ((covers_later (by omega)).mpr c)
    · intro no j less c
      by_cases before : j ≤ a.length
      · exact no 0 (by omega) (early before c)
      · refine no (j - a.length) (by omega) ((covers_later (a := a) (by omega)).mp ?_)
        rw [show a.length + (j - a.length) = j by omega]; exact c

end Incremental.Marked
