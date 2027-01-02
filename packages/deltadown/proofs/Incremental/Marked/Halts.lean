import Incremental.Marked.Deep
import Incremental.Marked.Veil

/-!
# Where plain text stops

The rule for plain text looks at one unit before a place and at the text after it. So its
size is the distance to the first place where it stops, and a place in between is as good a
start as the real one. Whether it stops at a place is decided by a few units, and it does
not matter what comes after them.
-/
namespace Incremental.Marked
open List

/-- These units stop plain text. -/
def special (u : UInt16) : Bool := (units "\\<![`*~_").contains u

/-- Plain text stops before this place. `before` is the unit before it. -/
def halts (before : UInt16) : Text → Bool
  | [] => true
  | u :: s => special u || (!letter before && protocolSize (u :: s) != 0) ||
      ((white before || (units "*_~(").contains before) && (units "www.").isPrefixOf (u :: s)) ||
      (!alphanumeric before && mailStart (u :: s)) || hardBreak (u :: s)

/-- How far plain text goes on after the unit `before`. -/
def stretch (before : UInt16) : Text → Nat
  | [] => 0
  | u :: s => if halts before (u :: s) then 0 else 1 + stretch u s

theorem stretch_halts {b : UInt16} {s : Text} (h : halts b s = true) : stretch b s = 0 := by
  cases s with
  | nil => rfl
  | cons u s => rw [stretch, ite_eq_left h]

theorem stretch_le (b : UInt16) (s : Text) : stretch b s ≤ s.length := by
  induction s generalizing b with
  | nil => exact Nat.le_refl _
  | cons u s ih =>
    have := ih u
    unfold stretch
    split <;> simp <;> omega

theorem hardBreak_space {s : Text} (h : hardBreak s = true) : hardBreak (32 :: s) = true := by
  unfold hardBreak at h ⊢
  have size : indent (32 :: s) = indent s + 1 := by simp [indent]
  rw [size, drop_succ_cons]
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h ⊢
  exact ⟨by omega, h.2⟩

theorem hardBreak_more {s : Text} (h : hardBreak s = true) : s ≠ [] := by
  rintro rfl; exact absurd h (by decide)

theorem mailStart_more {s : Text} (h : mailStart s = true) : s ≠ [] := by
  rintro rfl; exact absurd h (by decide)

theorem wordsRest_stretch {b : UInt16} {s : Text} (mail : (!alphanumeric b && mailStart s) = false)
    (line : hardBreak s = false) : wordsRest b s = stretch b s := by
  induction s generalizing b with
  | nil => rfl
  | cons u s ih =>
    have same : halts b (u :: s) = ((units "\\<![`*~_").contains u || (!letter b && protocolSize (u :: s) != 0) ||
        ((white b || (units "*_~(").contains b) && (units "www.").isPrefixOf (u :: s))) := by
      rw [halts, mail, line, Bool.or_false, Bool.or_false]; rfl
    rw [wordsRest, stretch, same]
    split
    · rfl
    · split
      · rename_i stop
        have : halts u s = true := by
          have more : s ≠ [] := by
            rcases Bool.or_eq_true_iff.mp stop with h | h
            · exact hardBreak_more (Bool.and_eq_true_iff.mp h).2
            · exact mailStart_more (Bool.and_eq_true_iff.mp h).2
          obtain ⟨v, s, rfl⟩ := exists_cons_of_ne_nil more
          rw [halts]
          rcases Bool.or_eq_true_iff.mp stop with h | h
          · rw [(Bool.and_eq_true_iff.mp h).2, Bool.or_true]
          · rw [h, Bool.or_true, Bool.true_or]
        rw [stretch_halts this]
      · rename_i go
        simp only [Bool.or_eq_true, not_or, Bool.not_eq_true] at go
        congr 1
        refine ih go.2 ?_
        cases h : hardBreak s with
        | false => rfl
        | true =>
          rw [h, Bool.and_true] at go
          obtain rfl : u = 32 := by simpa using go.1
          rw [hardBreak_space h] at line
          contradiction

theorem wordsSize_one {u : UInt16} {s : Text} (tick : u ≠ 96) (tilde : u ≠ 126) :
    wordsSize (u :: s) = 1 + stretch u s := by
  have one : (if u == 96 || u == 126 then runOf u (u :: s) else 1) = 1 :=
    ite_eq_right (by simp [tick, tilde])
  unfold wordsSize
  dsimp only
  rw [one, drop_one, tail_cons]
  split
  · rename_i mail
    obtain ⟨v, s, rfl⟩ := exists_cons_of_ne_nil (mailStart_more (Bool.and_eq_true_iff.mp mail).2)
    rw [stretch_halts]
    rw [halts]
    rw [mail, Bool.or_true, Bool.true_or]
  · rename_i mail
    split
    · rename_i stop
      rw [stretch_halts]
      cases s with
      | nil => rfl
      | cons v s =>
        rw [halts]
        rcases Bool.or_eq_true_iff.mp stop with h | h
        · have : special v = true := by
            rcases (by simpa using h : v = 96 ∨ v = 126) with rfl | rfl <;> decide
          simp only [this, Bool.true_or]
        · rw [h, Bool.or_true]
    · rename_i stop
      simp only [Bool.or_eq_true, not_or, Bool.not_eq_true] at stop mail
      rw [wordsRest_stretch mail stop.2]

/-- A run of tildes starts plain text together. -/
theorem wordsSize_tildes {n : Nat} {t : Text} (run : t.head? ≠ some 126) (mail : mailStart t = false) :
    wordsSize (replicate (n + 1) 126 ++ t) = n + 1 + stretch 126 t := by
  have size : runOf 126 (126 :: (replicate n 126 ++ t)) = n + 1 := runOf_of (n := n + 1) run
  have left : (126 :: (replicate n 126 ++ t)).drop (n + 1) = t := by
    rw [drop_succ_cons]; exact drop_left' (by simp)
  have shape : replicate (n + 1) 126 ++ t = 126 :: (replicate n 126 ++ t) := rfl
  have noMail : mailStart (replicate n 126 ++ t) = false := by
    cases n with
    | zero => exact mail
    | succ n => rfl
  rw [shape]
  unfold wordsSize
  simp only [noMail, Bool.and_false, Bool.false_eq_true, ↓reduceIte, beq_self_eq_true, Bool.or_true, size, left]
  split
  · rename_i stop
    have : halts 126 t = true := by
      cases t with
      | nil => rfl
      | cons v t =>
        rw [halts]
        rcases Bool.or_eq_true_iff.mp stop with h | h
        · have : special v = true := by
            rcases (by simpa using h : v = 96 ∨ v = 126) with rfl | rfl <;> decide
          simp only [this, Bool.true_or]
        · rw [h, Bool.or_true]
    rw [stretch_halts this]
  · rename_i stop
    simp only [Bool.or_eq_true, not_or, Bool.not_eq_true] at stop
    rw [wordsRest_stretch (by rw [mail, Bool.and_false]) stop.2]

/-! ## A place in between -/

/-- The unit before the text after `x`. -/
def lastOf (before : UInt16) (x : Text) : UInt16 := x.getLast?.getD before

theorem lastOf_cons (b u : UInt16) (x : Text) : lastOf b (u :: x) = lastOf u x := by
  unfold lastOf; rw [getLast?_cons]; rfl

theorem stretch_split {b : UInt16} {x y : Text} (h : x.length ≤ stretch b (x ++ y)) :
    stretch b (x ++ y) = x.length + stretch (lastOf b x) y := by
  induction x generalizing b with
  | nil => rw [nil_append, length_nil, Nat.zero_add]; rfl
  | cons u x ih =>
    rw [cons_append, stretch] at h ⊢
    split at h
    · simp at h
    · rename_i go
      rw [length_cons] at h ⊢
      rw [ite_eq_right go, ih (by omega), lastOf_cons]
      omega

theorem stretch_units {b u : UInt16} {s : Text} (h : u ∈ s.take (stretch b s)) : special u = false := by
  induction s generalizing b with
  | nil => simp at h
  | cons v s ih =>
    unfold stretch at h
    split at h
    · simp at h
    · rename_i go
      rw [Nat.add_comm, take_succ_cons] at h
      rcases mem_cons.mp h with rfl | h
      · unfold halts at go
        simp only [Bool.or_eq_true, not_or, Bool.not_eq_true] at go
        exact go.1.1.1.1
      · exact ih h

/-! ## What decides -/

/-- These units decide whether plain text stops before them, whatever follows. -/
def Decisive (s : Text) : Prop := (∃ u ∈ s, letter u = false ∧ u ≠ 58 ∧ u ≠ 47) ∧ ∃ u ∈ s, u ≠ 32

theorem Decisive.before {s : Text} (h : Decisive s) (x : Text) : Decisive (x ++ s) :=
  ⟨h.1.imp fun _ h => ⟨mem_append_right _ h.1, h.2⟩, h.2.imp fun _ h => ⟨mem_append_right _ h.1, h.2⟩⟩

theorem isPrefixOf_keep {mark s z : Text} {u : UInt16} (isIn : u ∈ s) (no : u ∉ mark.dropLast) :
    mark.isPrefixOf (s ++ z) = mark.isPrefixOf s := by
  rw [Bool.eq_iff_iff, isPrefixOf_iff_prefix, isPrefixOf_iff_prefix]
  refine ⟨fun h => ?_, fun h => h.trans (prefix_append _ _)⟩
  by_cases long : mark.length ≤ s.length
  · exact prefix_of_prefix_length_le h (prefix_append _ _) long
  · have part : s <+: mark := prefix_of_prefix_length_le (prefix_append _ _) h (by omega)
    have := prefix_iff_eq_take.mp part
    refine absurd (this ▸ isIn) fun h => no ?_
    rw [dropLast_eq_take]
    exact (take_prefix_take_left (by omega)).subset h

theorem protocolSize_keep {s : Text} (h : ∃ u ∈ s, letter u = false ∧ u ≠ 58 ∧ u ≠ 47) (z : Text) :
    protocolSize (s ++ z) = protocolSize s := by
  obtain ⟨u, isIn, no, colon, slash⟩ := h
  have name : (s ++ z).takeWhile letter = s.takeWhile letter :=
    takeWhile_append_not fun all => by rw [all u isIn] at no; contradiction
  have mark : (units "://").isPrefixOf ((s ++ z).drop (s.takeWhile letter).length) =
      (units "://").isPrefixOf (s.drop (s.takeWhile letter).length) := by
    have le := (takeWhile_sublist (l := s) letter).length_le
    rw [drop_append_of_le_length le]
    have split := takeWhile_append_dropWhile (p := letter) (l := s)
    have left : s.drop (s.takeWhile letter).length = s.dropWhile letter :=
      (congrArg (List.drop (s.takeWhile letter).length) split).symm.trans drop_left
    rw [left]
    refine isPrefixOf_keep (u := u) ?_ (by simp [units, HtmlOpener.units, colon, slash])
    rw [← split] at isIn
    refine (mem_append.mp isIn).resolve_left fun h => ?_
    rw [all_eq_true.mp all_takeWhile u h] at no; contradiction
  unfold protocolSize
  simp only [name, length_map, mark]

theorem hardBreak_keep {s : Text} (h : ∃ u ∈ s, u ≠ 32) (z : Text) : hardBreak (s ++ z) = hardBreak s := by
  obtain ⟨u, isIn, no⟩ := h
  have all : ¬∀ u ∈ s, (u == 32) = true := fun all => no (by simpa using all u isIn)
  have same : indent (s ++ z) = indent s := by unfold indent; rw [takeWhile_append_not all]
  have less : indent s < s.length := by
    have le := (takeWhile_sublist (l := s) (· == 32)).length_le
    refine Nat.lt_of_le_of_ne le fun eq => all ?_
    have := (takeWhile_prefix (l := s) (· == 32)).eq_of_length eq
    exact fun u isIn => all_eq_true.mp all_takeWhile u (this.symm ▸ isIn)
  have more : s.drop (indent s) ≠ [] := by rw [← length_pos_iff, length_drop]; omega
  obtain ⟨v, t, eq⟩ := exists_cons_of_ne_nil more
  unfold hardBreak
  rw [same, drop_append_of_le_length (by omega), eq]
  rfl

theorem mark_letters {mark : Text} {u : UInt16} (all : mark.all letter = true) (no : letter u = false) : u ∉ mark :=
  fun h => by rw [all_eq_true.mp all u h] at no; contradiction

theorem mailStart_keep {s : Text} (h : ∃ u ∈ s, letter u = false ∧ u ≠ 58 ∧ u ≠ 47) (z : Text) :
    mailStart (s ++ z) = mailStart s := by
  obtain ⟨u, isIn, no, _⟩ := h
  unfold mailStart
  rw [isPrefixOf_keep isIn (mark_letters (by decide) no), isPrefixOf_keep isIn (mark_letters (by decide) no)]

theorem www_keep {s : Text} (h : ∃ u ∈ s, letter u = false ∧ u ≠ 58 ∧ u ≠ 47) (z : Text) :
    (units "www.").isPrefixOf (s ++ z) = (units "www.").isPrefixOf s := by
  obtain ⟨u, isIn, no, _⟩ := h
  exact isPrefixOf_keep isIn (mark_letters (by decide) no)

theorem halts_keep {s : Text} (h : Decisive s) (b : UInt16) (z : Text) : halts b (s ++ z) = halts b s := by
  cases s with
  | nil => exact absurd h.1.choose_spec.1 not_mem_nil
  | cons u s =>
    have one := protocolSize_keep h.1 z
    have two := www_keep h.1 z
    have three := mailStart_keep h.1 z
    have four := hardBreak_keep h.2 z
    rw [cons_append] at one two three four ⊢
    rw [halts, halts, one, two, three, four]

/-- Plain text goes as far with more text, if it ends before the units that decide. -/
theorem stretch_keep {x s : Text} (h : Decisive s) (b : UInt16) (z : Text) :
    min (stretch b (x ++ s ++ z)) (x.length + 1) = min (stretch b (x ++ s)) (x.length + 1) := by
  induction x generalizing b with
  | nil =>
    simp only [nil_append, length_nil]
    cases s with
    | nil => exact absurd h.1.choose_spec.1 not_mem_nil
    | cons u s =>
      have := halts_keep h b z
      rw [cons_append] at this ⊢
      rw [stretch, stretch, this]
      split <;> omega
  | cons u x ih =>
    have := halts_keep (h.before (u :: x)) b z
    simp only [cons_append] at this ⊢
    rw [stretch, stretch, this]
    split
    · rfl
    · have := ih u
      rw [length_cons]; omega

end Incremental.Marked
