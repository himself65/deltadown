import Incremental.Marked.Quiet

/-!
# The size of plain text

Plain text goes on to the first place where it halts, or to the next address. No mark that
halts it goes over the start of an address, so the two do not depend on each other. Before
units that decide, the size is the same with more text.
-/
namespace Incremental.Marked
open List

/-! ## The start of an address -/

theorem prefix_cut {mark : Text} {a : UInt16} (other : a ∉ mark) (r y : Text) :
    mark.isPrefixOf (r ++ a :: y) = mark.isPrefixOf r := by
  rw [Bool.eq_iff_iff, isPrefixOf_iff_prefix, isPrefixOf_iff_prefix]
  refine ⟨fun h => ?_, fun h => h.trans (prefix_append _ _)⟩
  by_cases long : mark.length ≤ r.length
  · exact prefix_of_prefix_length_le h (prefix_append _ _) long
  · have part : r ++ [a] <+: mark := prefix_of_prefix_length_le ⟨y, by simp⟩ h (by simp; omega)
    exact absurd (part.subset (by simp)) other

theorem letter_word {u : UInt16} (no : alphanumeric u = false) : letter u = false := by
  rw [Bool.eq_false_iff] at no ⊢
  exact fun h => no (alphanumeric_iff.mpr (.inr (letter_iff.mp h)))

/-- Plain text halts at the same places if the text ends before an address. -/
theorem halts_cut {w : Text} {a l : UInt16} (last : w.getLast? = some l) (word : alphanumeric l = false)
    (first : a ≠ 32 ∧ a ≠ 10 ∧ a ≠ 58 ∧ a ≠ 47) (b : UInt16) (y : Text) :
    halts b (w ++ a :: y) = halts b w := by
  have isIn : l ∈ w := mem_of_getLast? last
  have noLetter := letter_word word
  have protocol : protocolSize (w ++ a :: y) = protocolSize w := by
    have name : (w ++ a :: y).takeWhile letter = w.takeWhile letter :=
      takeWhile_append_not fun all => by rw [all l isIn] at noLetter; contradiction
    have le := (takeWhile_sublist (l := w) letter).length_le
    unfold protocolSize
    simp only [name, length_map]
    rw [drop_append_of_le_length le, prefix_cut (by simp [units, HtmlOpener.units, first])]
  have www : (units "www.").isPrefixOf (w ++ a :: y) = (units "www.").isPrefixOf w :=
    isPrefixOf_keep isIn (mark_letters (by decide) noLetter)
  have mail : mailStart (w ++ a :: y) = mailStart w := by
    unfold mailStart
    rw [isPrefixOf_keep isIn (mark_letters (by decide) noLetter), isPrefixOf_keep isIn (mark_letters (by decide) noLetter)]
  have line : hardBreak (w ++ a :: y) = hardBreak w := by
    by_cases blank : ∃ u ∈ w, u ≠ 32
    · exact hardBreak_keep blank _
    · have all : ∀ u ∈ w, (u == 32) = true := fun u h => by
        by_cases eq : u = 32
        · simpa using eq
        · exact absurd ⟨u, h, eq⟩ blank
      have one : indent w = w.length := by unfold indent; rw [takeWhile_all all]
      have two : indent (w ++ a :: y) = w.length := by
        unfold indent
        rw [takeWhile_append_all all, takeWhile_cons_of_neg (by simpa using first.1), append_nil]
      unfold hardBreak
      rw [one, two, drop_left, drop_length]
      simp [first]
  cases w with
  | nil => contradiction
  | cons u w =>
    rw [cons_append] at protocol www mail line ⊢
    rw [halts, halts, protocol, www, mail, line]

theorem stretch_cut {w : Text} {a : UInt16} (last : ∀ l, w.getLast? = some l → alphanumeric l = false)
    (first : a ≠ 32 ∧ a ≠ 10 ∧ a ≠ 58 ∧ a ≠ 47) (b : UInt16) (y : Text) :
    stretch b w = min (stretch b (w ++ a :: y)) w.length := by
  induction w generalizing b with
  | nil => simp [stretch]
  | cons u w ih =>
    obtain ⟨l, eq⟩ : ∃ l, (u :: w).getLast? = some l := ⟨_, getLast?_eq_some_getLast (by simp)⟩
    have same := halts_cut eq (last l eq) first b y
    rw [cons_append] at same ⊢
    rw [stretch, stretch, same]
    split
    · simp
    · have := ih (fun l h => last l (by rw [← h]; exact getLast?_right (a := [u]) (by rintro rfl; contradiction))) u
      rw [length_cons]; omega

theorem local_first {s : Text} (h : 0 < localSize s) : ∃ a t, s = a :: t ∧
    (alphanumeric a = true ∨ (units "._+-").contains a = true ∨ a = 92) := by
  match s with
  | [] => simp [localSize] at h
  | [u] =>
    rw [localSize] at h
    split at h
    · rename_i one; exact ⟨u, [], rfl, (Bool.or_eq_true_iff.mp one).imp_right .inl⟩
    · contradiction
  | u :: v :: s =>
    rw [localSize] at h
    split at h
    · rename_i one; exact ⟨u, _, rfl, (Bool.or_eq_true_iff.mp one).imp_right .inl⟩
    · split at h
      · rename_i both; exact ⟨u, _, rfl, .inr (.inr (by simpa using (Bool.and_eq_true_iff.mp both).1))⟩
      · contradiction

/-- An address starts after a unit that is no letter and no digit. -/
theorem mail_border {t : Text} {m : Nat} (h : mailAt t m = true) (some : 0 < m) :
    (∀ l, t[m - 1]? = Option.some l → alphanumeric l = false) ∧
      ∃ a y, t.drop m = a :: y ∧ a ≠ 32 ∧ a ≠ 10 ∧ a ≠ 58 ∧ a ≠ 47 ∧ a ≠ 126 := by
  obtain ⟨before, mail⟩ := Bool.and_eq_true_iff.mp h
  constructor
  · intro l eq
    have before : separates (t.drop (m - 1)) = true := by
      rcases Bool.or_eq_true_iff.mp before with h | h
      · simp at h; omega
      · exact h
    obtain ⟨less, eq⟩ := List.getElem?_eq_some_iff.mp eq
    rw [drop_eq_getElem_cons less, eq, separates] at before
    rw [Bool.eq_false_iff]
    intro word
    rw [word] at before
    have : l = 92 := by
      simp only [Bool.true_or, Bool.not_true, Bool.false_or] at before
      simpa using (Bool.and_eq_true_iff.mp before).1
    rw [this] at word
    exact absurd word (by decide)
  · obtain ⟨a, y, eq, h⟩ := local_first (emailSize_local mail).1
    refine ⟨a, y, eq, ?_⟩
    refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> rintro rfl <;> rcases h with h | h | h <;> exact absurd h (by decide)

/-! ## Inside of an address -/

theorem localSize_inside {s : Text} {k : Nat} (le : k ≤ localSize s) : localSize (s.drop k) = localSize s - k := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing s k with
  | ind n ih =>
    cases k with
    | zero => rfl
    | succ k =>
      match s with
      | [] => simp [localSize] at le
      | [u] =>
        have := localSize_le [u]
        have : k = 0 := by simp at this; omega
        subst this
        rw [localSize] at le ⊢
        split at le
        · rw [ite_eq_left (by assumption)]; rfl
        · contradiction
      | u :: v :: s =>
        rw [localSize] at le ⊢
        split at le
        · rw [ite_eq_left (by assumption), drop_succ_cons, ih _ (by simp at size ⊢; omega) (by omega) rfl]; omega
        · rw [ite_eq_right (by assumption)]
          split at le
          · rename_i both
            rw [ite_eq_left both, drop_succ_cons]
            have mark := (Bool.and_eq_true_iff.mp both).2
            have one : localSize (v :: s) = 1 + localSize s := by
              have ok : (alphanumeric v || (units "._+-").contains v) = true := by rw [mark, Bool.or_true]
              cases s with
              | nil => rw [localSize]; exact ite_eq_left ok
              | cons w s => rw [localSize, ite_eq_left ok]
            cases k with
            | zero => rw [drop_zero, one]; omega
            | succ k => rw [drop_succ_cons, ih _ (by simp at size ⊢; omega) (by omega) rfl]; omega
          · contradiction

theorem emailSize_some {s : Text} : (emailSize s).isSome = true ↔ 0 < localSize s ∧
    ∃ domain, s.drop (localSize s) = 64 :: domain ∧
      (domainSize (domain.length + 1) false false true domain).isSome = true := by
  unfold emailSize
  dsimp only
  split
  · rename_i domain eq
    rw [eq]
    by_cases zero : localSize s = 0
    · simp [zero]
    · rw [ite_eq_right (by simpa using zero), Option.isSome_map]
      exact ⟨fun h => ⟨by omega, domain, rfl, h⟩, fun ⟨_, _, eq, h⟩ => (cons.inj eq).2 ▸ h⟩
  · rename_i other
    exact ⟨fun h => by contradiction, fun ⟨_, domain, eq, _⟩ => absurd eq (other domain)⟩

theorem emailSize_inside {s : Text} {k : Nat} (h : (emailSize s).isSome = true) (less : k < localSize s) :
    (emailSize (s.drop k)).isSome = true := by
  obtain ⟨_, h⟩ := emailSize_some.mp h
  refine emailSize_some.mpr ?_
  rw [localSize_inside (Nat.le_of_lt less), drop_drop, show k + (localSize s - k) = localSize s by omega]
  exact ⟨by omega, h⟩

/-- A place in an address starts an address. -/
theorem url_inside {t : Text} {p : Nat} (h : ahead (emails t.length 0 true t) p = some 0) : urlSize (t.drop p) ≠ none := by
  rcases ahead_some.mp h with ⟨_, i, le, at', reach⟩ | h
  · intro none
    have := emailSize_inside (k := p - i) (Bool.and_eq_true_iff.mp at').2 (by omega)
    rw [drop_drop, show i + (p - i) = p by omega, ((urlSize_none _).mp none).2.2] at this
    contradiction
  · omega

/-! ## The size -/

/-- These units decide where plain text before them halts, and that it holds no address. -/
structure Guard (u : Text) (e : Nat) : Prop where
  halt : Decisive (u.drop e)
  wall : Walled (u.drop e)
  full : ∃ v ∈ u.drop e, blankUnit v = false

theorem drop_split {u : Text} {p e : Nat} (le : p ≤ e) : u.drop p = (u.drop p).take (e - p) ++ u.drop e := by
  conv => lhs; rw [← take_append_drop (e - p) (u.drop p), drop_drop, show p + (e - p) = e by omega]

theorem Guard.less {u : Text} {e : Nat} (h : Guard u e) : e < u.length := by
  obtain ⟨v, isIn, _⟩ := h.full
  refine Nat.lt_of_not_le fun le => ?_
  rw [drop_eq_nil_of_le le] at isIn
  contradiction

theorem Guard.before {u : Text} {e p : Nat} (h : Guard u e) (le : p ≤ e) : Guard u p := by
  obtain ⟨v, isIn, no⟩ := h.full
  have := drop_split (u := u) le
  exact ⟨this ▸ h.halt.before _, this ▸ h.wall.before _, v, this ▸ mem_append_right _ isIn, no⟩

theorem Guard.ahead {u : Text} {e p d : Nat} (h : Guard u e) (le : p + d ≤ e) (z : Text) :
    ahead (emails (u ++ z).length 0 true (u ++ z)) p = some d ↔ ahead (emails u.length 0 true u) p = some d :=
  ahead_keep (m := e + 1) (fun _ less => (h.before (by omega)).wall.fenced) (by omega)

/-- Text of this size stops before the next address. -/
def cap (next : Option Nat) (n : Nat) : Nat :=
  match next with
  | some (d + 1) => min n d
  | _ => n

theorem cap_keep {a a' : Option Nat} {n n' k : Nat} (next : ∀ d, d + 1 ≤ k → (a = some (d + 1) ↔ a' = some (d + 1)))
    (same : min n k = min n' k) : min (cap a n) k = min (cap a' n') k := by
  have far {a : Option Nat} (n : Nat) (h : ∀ d, d + 1 ≤ k → a ≠ some (d + 1)) : min (cap a n) k = min n k := by
    unfold cap
    split
    · rename_i d
      have : ¬d + 1 ≤ k := fun le => h d le rfl
      omega
    · rfl
  by_cases near : ∃ d, d + 1 ≤ k ∧ a = some (d + 1)
  · obtain ⟨d, le, eq⟩ := near
    rw [eq, (next d le).mp eq]
    unfold cap
    dsimp only
    omega
  · rw [far n fun d le eq => near ⟨d, le, eq⟩, far n' fun d le eq => near ⟨d, le, (next d le).mpr eq⟩, same]

/-- The size of the plain text at a place. -/
def plainAt (t : Text) (p : Nat) : Nat := wordsSize (reach (ahead (emails t.length 0 true t) p) (t.drop p))

/-- Plain text goes on to the place where it halts or to the next address. -/
theorem plainAt_unit {t s : Text} {p : Nat} {v : UInt16} (here : t.drop p = v :: s) (tick : v ≠ 96) (tilde : v ≠ 126) :
    plainAt t p = 1 + cap (ahead (emails t.length 0 true t) p) (stretch v s) := by
  unfold plainAt reach cap
  rw [here]
  cases eq : ahead (emails t.length 0 true t) p with
  | none => exact wordsSize_one tick tilde
  | some d =>
    cases d with
    | zero => exact wordsSize_one tick tilde
    | succ d =>
      dsimp only
      rw [take_succ_cons, wordsSize_one tick tilde]
      congr 1
      rcases ahead_some.mp eq with h | ⟨_, covered, _⟩
      · omega
      · obtain ⟨before, a, y, at', no⟩ := mail_border covered.1 (by omega)
        have split : s = s.take d ++ a :: y := by
          have := take_append_drop d s
          rw [← at']
          conv => lhs; rw [← this]
          congr 1
          have := congrArg (List.drop (d + 1)) here
          rw [drop_drop, drop_succ_cons] at this
          exact this.symm
        have size : (s.take d).length = d := by
          have := congrArg length split
          have le : (t.drop (p + (d + 1))).length = t.length - (p + (d + 1)) := length_drop
          have whole := congrArg length here
          rw [length_drop, length_cons] at whole
          rw [at', length_cons] at le
          rw [length_take]; omega
        have last : ∀ l, (s.take d).getLast? = some l → alphanumeric l = false := by
          intro l eq
          refine before l ?_
          have pos : 0 < d := by rw [← size]; exact length_pos_of_mem (mem_of_getLast? eq)
          rw [getLast?_eq_getElem?, size, getElem?_take_of_lt (by omega)] at eq
          rw [show p + (d + 1) - 1 = p + (1 + (d - 1)) by omega, ← getElem?_drop, here, Nat.add_comm 1]
          exact eq
        rw [stretch_cut last ⟨no.1, no.2.1, no.2.2.1, no.2.2.2.1⟩ v y, ← split, size]

/-- Before the units that decide, plain text ends at the same place with more text. -/
theorem plain_keep {u s : Text} {e p : Nat} {v : UInt16} (guard : Guard u e) (le : p ≤ e) (here : u.drop p = v :: s)
    (tick : v ≠ 96) (tilde : v ≠ 126) :
    (∃ k, 0 < k ∧ p + k ≤ e ∧ ∀ z, plainAt (u ++ z) p = k) ∨ ∀ z, e < p + plainAt (u ++ z) p := by
  have less := guard.less
  have rest (z : Text) : (u ++ z).drop p = v :: (s ++ z) := by
    rw [drop_append_of_le_length (by omega), here]; rfl
  have size (z : Text) := plainAt_unit (rest z) tick tilde
  by_cases same : p = e
  · right
    intro z
    rw [size]
    omega
  -- The units before the place of the guard
  have split : s = (u.drop (p + 1)).take (e - (p + 1)) ++ u.drop e := by
    rw [← drop_split (by omega), ← drop_drop, here]; rfl
  have width : ((u.drop (p + 1)).take (e - (p + 1))).length + 1 = e - p := by
    rw [length_take, length_drop]; omega
  have goes (z : Text) : min (stretch v (s ++ z)) (e - p) = min (stretch v s) (e - p) := by
    have := stretch_keep guard.halt (x := (u.drop (p + 1)).take (e - (p + 1))) v z
    rw [← split, width] at this
    exact this
  have same (z : Text) := cap_keep (k := e - p) (a := ahead (emails (u ++ z).length 0 true (u ++ z)) p)
    (a' := ahead (emails u.length 0 true u) p) (fun d le => guard.ahead (by omega) z) (goes z)
  by_cases short : cap (ahead (emails u.length 0 true u) p) (stretch v s) < e - p
  · refine .inl ⟨1 + cap (ahead (emails u.length 0 true u) p) (stretch v s), by omega, by omega, fun z => ?_⟩
    have := same z
    rw [size]; omega
  · refine .inr fun z => ?_
    have := same z
    rw [size]; omega

end Incremental.Marked
