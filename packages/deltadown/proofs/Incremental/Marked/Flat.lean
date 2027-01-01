import Incremental.Marked.Ascii
import Incremental.Marked.Inline

/-!
# Text without inline syntax

A text is one token of plain text if no unit in it can start or end anything. It may have
one backtick, `*` and `~` after a space, and `_` after a letter or a digit: they open or
close nothing, because the text has no partner for them.
-/
namespace Incremental.Marked
open List

/-- The units that start something without a partner. -/
abbrev loud : Text := units "\n<@[\\"

/-- A unit can follow the unit `prev` in flat text. -/
def flatUnit (prev u : UInt16) : Bool :=
  !loud.contains u && ((u != 42 && u != 126) || prev == 32 || prev == u) && (u != 95 || alphanumeric prev)

def flatScan : (prev : UInt16) → Text → Bool
  | _, [] => true
  | prev, u :: s => flatUnit prev u && flatScan u s

structure Flat (s : Text) : Prop where
  scan : flatScan 0 s = true
  ticks : s.count 96 ≤ 1
  link : ¬ units "www." <:+: s
  scheme : ¬ units "://" <:+: s
  number : ¬ units "&#" <:+: s

theorem flatScan_append (prev : UInt16) (a b : Text) :
    flatScan prev (a ++ b) = (flatScan prev a && flatScan (a.getLast?.getD prev) b) := by
  induction a generalizing prev with
  | nil => simp [flatScan]
  | cons u a ih => simp [flatScan, ih, getLast?_cons, Bool.and_assoc]

/-- No unit in the text is one of `loud`. -/
def Soft (s : Text) : Prop := ∀ u ∈ s, u ∉ loud

theorem flatScan_soft {prev : UInt16} {s : Text} (h : flatScan prev s = true) : Soft s := by
  induction s generalizing prev with
  | nil => intro u member; simp at member
  | cons v s ih =>
    simp only [flatScan, flatUnit, Bool.and_eq_true, Bool.not_eq_true'] at h
    intro u member
    rcases mem_cons.mp member with rfl | member
    · exact fun isLoud => by rw [contains_iff_mem.mpr isLoud] at h; exact absurd h.1.1.1 (by decide)
    · exact ih h.2 u member

theorem Soft.part {s t : Text} (soft : Soft s) (sub : t <:+: s) : Soft t :=
  fun u member => soft u (sub.subset member)

theorem Soft.no {s : Text} (soft : Soft s) {u : UInt16} (isLoud : u ∈ loud) : u ∉ s :=
  fun member => soft u member isLoud

/-! ## The mask hides nothing -/

theorem codeCloser_none {n place run : Nat} {s : Text} (fewer : run < n) (no : 96 ∉ s) :
    codeCloser n place run s = none := by
  induction s generalizing place run with
  | nil => unfold codeCloser; rw [ite_eq_right (by simp; omega)]
  | cons u s ih =>
    have other : (u == 96) = false := by simpa using fun h : u = 96 => no (by simp [h])
    have short : (run == n) = false := by simp; omega
    unfold codeCloser
    rw [other, short]
    exact ih (by omega) (fun h => no (mem_cons_of_mem _ h))

/-- The text starts with its only backtick, or with no backtick. -/
theorem ticks_cases {u : UInt16} {s : Text} (ticks : (u :: s).count 96 ≤ 1) :
    (u = 96 ∧ 96 ∉ s ∧ runOf 96 (u :: s) = 1) ∨ (u ≠ 96 ∧ runOf 96 (u :: s) = 0 ∧ s.count 96 ≤ 1) := by
  by_cases h : u = 96
  · subst h
    have none : 96 ∉ s := count_eq_zero.mp (by rw [count_cons_self] at ticks; omega)
    refine .inl ⟨rfl, none, ?_⟩
    cases s with
    | nil => rfl
    | cons v s =>
      have : (v == 96) = false := by simpa using fun h : v = 96 => none (by simp [h])
      simp [runOf, this]
  · exact .inr ⟨h, by simp [runOf, h], by rwa [count_cons_of_ne h] at ticks⟩

theorem codeSpan_none {s : Text} (ticks : s.count 96 ≤ 1) : codeSpan s = none := by
  cases s with
  | nil => rfl
  | cons u s =>
    unfold codeSpan
    dsimp only
    rcases ticks_cases ticks with ⟨rfl, no, run⟩ | ⟨_, run, _⟩
    · rw [run, drop_one, tail_cons, codeCloser_none (by omega) no]; rfl
    · rw [run]; rfl

theorem simpleCode_none {s : Text} (ticks : s.count 96 ≤ 1) : simpleCode s = none := by
  cases s with
  | nil => rfl
  | cons u s =>
    unfold simpleCode
    dsimp only
    rcases ticks_cases ticks with ⟨rfl, no, run⟩ | ⟨_, run, _⟩
    · have inner : s.takeWhile (· != 96) = s := by
        have := takeWhile_append_of_pos (p := (· != 96)) (l₁ := s) (l₂ := []) fun v member => by
          simpa using fun h : v = 96 => no (h ▸ member)
        simpa using this
      have after : (96 :: s).drop (1 + s.length) = [] := drop_eq_nil_of_le (by simp; omega)
      rw [run, drop_one, tail_cons, inner, after]
      simp [runOf]
    · rw [run]; rfl

theorem maskEscapes_soft {unicode : Unicode} {n : Nat} {s : Text} (soft : Soft s) (ticks : s.count 96 ≤ 1) :
    maskEscapes unicode n s = s := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    cases s with
    | nil => rfl
    | cons u s =>
      have rest := soft.part (suffix_cons u s).isInfix
      have slash : (u == 92) = false := by simpa using fun h : u = 92 => soft u mem_cons_self (by rw [h]; decide)
      unfold maskEscapes
      dsimp only
      rw [slash]
      rcases ticks_cases ticks with ⟨rfl, no, run⟩ | ⟨other, _, ticks⟩
      · rw [codeSpan_none ticks, run]
        have := ih rest (by rw [count_eq_zero.mpr no]; omega)
        simpa using this
      · rw [show (u == 96) = false by simpa using other, ih rest ticks]
        rfl

theorem skip_none {tick : Bool} {u : UInt16} {s : Text} (soft : Soft (u :: s)) (ticks : (u :: s).count 96 ≤ 1) :
    skip tick (u :: s) = none := by
  have no {v : UInt16} (isLoud : v ∈ loud) : u ≠ v := fun h => soft u mem_cons_self (h ▸ isLoud)
  unfold skip
  split
  · rename_i eq; exact absurd (cons.inj eq).1 (no (by decide))
  · rename_i eq
    rw [simpleCode_none ticks]
    cases tick <;> rfl
  · rename_i eq; exact absurd (cons.inj eq).1 (no (by decide))
  · rfl

theorem maskBlocks_soft {n : Nat} {tick : Bool} {s original : Text} (soft : Soft s) (ticks : s.count 96 ≤ 1) :
    maskBlocks n tick s original = s := by
  induction n generalizing tick s original with
  | zero => rfl
  | succ n ih =>
    cases s with
    | nil => rfl
    | cons u s =>
      unfold maskBlocks
      dsimp only
      rw [skip_none soft ticks]
      have fewer : s.count 96 ≤ 1 := by rw [count_cons] at ticks; omega
      dsimp only
      rw [ih (soft.part (suffix_cons u s).isInfix) fewer]

theorem mask_soft {unicode : Unicode} {has : Text → Bool} {s : Text} (soft : Soft s) (ticks : s.count 96 ≤ 1) :
    mask unicode has s = s := by
  have bracket : s.contains 91 = false := by simpa using soft.no (u := 91) (by decide)
  unfold mask
  dsimp only
  rw [bracket]
  simp only [Bool.false_eq_true, ↓reduceIte]
  rw [maskEscapes_soft soft ticks, maskBlocks_soft soft ticks]

/-! ## No address and no closing run -/

theorem emailSize_none {s : Text} (no : 64 ∉ s) : emailSize s = none := by
  unfold emailSize
  dsimp only
  split
  · rename_i eq
    exact absurd ((drop_suffix _ _).subset (by rw [eq]; exact mem_cons_self)) no
  · rfl

theorem emails_none {n place : Nat} {first : Bool} {s : Text} (no : 64 ∉ s) : emails n place first s = [] := by
  induction n generalizing place first s with
  | zero => rfl
  | succ n ih =>
    cases s with
    | nil => rfl
    | cons u s =>
      have sub (k : Nat) : 64 ∉ (u :: s).drop k := fun h => no ((drop_suffix _ _).subset h)
      unfold emails
      simp only [emailSize_none (sub _), Option.map_none, ite_self]
      exact ih (fun h => no (mem_cons_of_mem _ h))

theorem closers_none {u : UInt16} (known : u = 42 ∨ u = 126) {n place : Nat} {spaced : Bool} {prev : UInt16} {s : Text}
    (scan : flatScan prev s = true) (first : ∀ t, s = u :: t → spaced = true) : closers u n place spaced s = [] := by
  induction n generalizing place spaced prev s with
  | zero => rfl
  | succ n ih =>
    cases s with
    | nil => rfl
    | cons v s =>
      unfold closers
      dsimp only
      split
      · rename_i same
        obtain rfl : v = u := by simpa using same
        obtain ⟨k, run⟩ : ∃ k, runOf v (v :: s) = k + 1 := ⟨(s.takeWhile (· == v)).length, by simp [runOf]⟩
        have split : flatScan prev ((v :: s).takeWhile (· == v) ++ (v :: s).dropWhile (· == v)) = true := by
          rw [takeWhile_append_dropWhile]; exact scan
        rw [flatScan_append, Bool.and_eq_true] at split
        have tail : (v :: s).drop (runOf v (v :: s)) = (v :: s).dropWhile (· == v) := by
          have := drop_left (l₁ := (v :: s).takeWhile (· == v)) (l₂ := (v :: s).dropWhile (· == v))
          rwa [takeWhile_append_dropWhile] at this
        rw [first s rfl, tail, ih split.2 fun t eq => ?_]
        · rfl
        · have := head?_dropWhile_not (· == v) (v :: s)
          rw [eq] at this
          simp at this
      · simp only [flatScan, Bool.and_eq_true] at scan
        refine ih scan.2 fun t eq => ?_
        subst eq
        rename_i other
        have unit := (Bool.and_eq_true_iff.mp scan.2).1
        have noMark : ((u != 42 && u != 126) = false) := by rcases known with rfl | rfl <;> rfl
        simp only [flatUnit, noMark, Bool.false_or, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at unit
        rcases unit.1.2 with rfl | rfl
        · rfl
        · simp at other

theorem lastCloser_none {u : UInt16} (known : u = 42 ∨ u = 126) {s : Text} (scan : flatScan 0 s = true) :
    lastCloser u s = -1 := by
  unfold lastCloser
  rw [closers_none known scan fun _ _ => rfl]
  rfl

/-! ## Letters and digits of ASCII -/

theorem letter_iff {u : UInt16} : letter u = true ↔
    (65 ≤ u.toNat ∧ u.toNat ≤ 90) ∨ (97 ≤ u.toNat ∧ u.toNat ≤ 122) := by
  simp only [letter, HtmlOpener.letter, HtmlOpener.lower, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le]
  split
  · rename_i big; simp at big ⊢; omega
  · rename_i other; simp at other ⊢; omega

theorem digit_iff {u : UInt16} : digit u = true ↔ 48 ≤ u.toNat ∧ u.toNat ≤ 57 := by
  simp [digit, HtmlOpener.digit, UInt16.le_iff_toNat_le]

theorem alphanumeric_iff {u : UInt16} : alphanumeric u = true ↔ (48 ≤ u.toNat ∧ u.toNat ≤ 57) ∨
    (65 ≤ u.toNat ∧ u.toNat ≤ 90) ∨ (97 ≤ u.toNat ∧ u.toNat ≤ 122) := by
  rw [alphanumeric, Bool.or_eq_true, letter_iff, digit_iff]
  exact Or.comm

theorem Unicode.Sound.known {unicode : Unicode} (sound : unicode.Sound) {u : UInt16} (h : alphanumeric u = true) :
    (unicode.letter u.toNat || unicode.number u.toNat) = true ∧ unicode.isMark u.toNat = false := by
  have small := alphanumeric_iff.mp h
  have either : unicode.letter u.toNat = true ∨ unicode.number u.toNat = true := by
    rcases small with digit | letter
    · exact .inr ((sound.number _ (by omega)).mpr digit)
    · exact .inl ((sound.letter _ (by omega)).mpr letter)
  obtain ⟨one, two⟩ := sound.word _ (by omega) either
  exact ⟨Bool.or_eq_true_iff.mpr either, by rw [Unicode.isMark, one, two]; rfl⟩

theorem whitePoint_word {u : UInt16} (h : alphanumeric u = true) : whitePoint u.toNat = false := by
  rw [Bool.eq_false_iff]
  intro isWhite
  simp only [whitePoint, Bool.and_eq_true] at isWhite
  have same : u.toNat.toUInt16 = u := by simp
  rw [same] at isWhite
  have small := alphanumeric_iff.mp h
  simp only [white, HtmlOpener.space, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le,
    contains_iff_mem, mem_cons, not_mem_nil, or_false] at isWhite
  rcases isWhite.2 with (h | h) | h
  · simp at h; omega
  · simp at h; omega
  · rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> revert small <;> decide

/-! ## An underscore in a word -/

/-- The unit before this place is a letter or a digit. -/
theorem before_score {a t : Text} (scan : flatScan 0 (a ++ 95 :: t) = true) :
    ∃ c, a.getLast? = some c ∧ alphanumeric c = true ∧ t.head? ≠ some 95 := by
  rw [flatScan_append] at scan
  have rest := (Bool.and_eq_true_iff.mp scan).2
  simp only [flatScan, flatUnit, Bool.and_eq_true, Bool.or_eq_true] at rest
  have word : alphanumeric (a.getLast?.getD 0) = true := by
    rcases rest.1.2 with h | h
    · exact absurd h (by decide)
    · exact h
  have single : t.head? ≠ some 95 := by
    intro first
    obtain ⟨more, rfl⟩ := head?_eq_some_iff.mp first
    simp only [flatScan, flatUnit, Bool.and_eq_true, Bool.or_eq_true] at rest
    rcases rest.2.1.2 with h | h <;> exact absurd h (by decide)
  cases last : a.getLast? with
  | none => rw [last] at word; exact absurd word (by decide)
  | some c => rw [last] at word; exact ⟨c, rfl, word, single⟩

theorem emphasis_word {unicode : Unicode} (sound : unicode.Sound) {a t : Text} {before : Option Nat}
    (scan : flatScan 0 (a ++ 95 :: t) = true) (ready : before = a.getLast?.map UInt16.toNat) :
    emphasis unicode (a ++ 95 :: t) before (95 :: t) = none := by
  obtain ⟨c, last, word, single⟩ := before_score scan
  rw [last, Option.map_some] at ready
  subst ready
  have run : runOf 95 (95 :: t) = 1 := by
    cases t with
    | nil => rfl
    | cons v t =>
      have : (v == 95) = false := by simpa using single
      simp [runOf, this]
  have place : (a ++ 95 :: t).length - (95 :: t).length = a.length := by simp
  obtain ⟨front, rfl⟩ := getLast?_eq_some_iff.mp last
  have not95 : (c == 95) = false := by
    simpa using fun h : c = 95 => absurd (h ▸ word) (by decide)
  have not42 : (c == 42) = false := by
    simpa using fun h : c = 42 => absurd (h ▸ word) (by decide)
  have earlier : runOf 95 (front ++ [c]).reverse = 0 := by simp [runOf, not95]
  obtain ⟨known, noMark⟩ := sound.known word
  unfold emphasis
  dsimp only [headD_cons]
  rw [run, place, take_left, earlier]
  cases point ((95 :: t).drop 1) with
  | none => rfl
  | some next =>
    obtain ⟨n, size⟩ := next
    rw [Option.bind_some]
    dsimp only
    have isWord : ((some c.toNat).any fun c =>
        unicode.letter c || unicode.number c || unicode.mark c || unicode.format c) = true := by
      rw [Option.any_some, known]; rfl
    have noBorder : ((some c.toNat).any fun c => c == 42 || c == 95 || unicode.isBorder c) = false := by
      have one : (c.toNat == 42) = false := by
        simpa [← UInt16.toNat_inj] using not42
      have two : (c.toNat == 95) = false := by
        simpa [← UInt16.toNat_inj] using not95
      rw [Option.any_some, one, two, Unicode.isBorder, whitePoint_word word, noMark]
      simp
    simp only [bne_self_eq_false, Bool.false_eq_true, ↓reduceIte, isWord, noBorder]
    cases unicode.side true n <;> simp

/-! ## Nothing else matches -/

theorem prefix_none {mark s : Text} {u : UInt16} (isIn : u ∈ mark) (no : u ∉ s) : mark.isPrefixOf s = false := by
  rw [Bool.eq_false_iff]
  exact fun h => no ((isPrefixOf_iff_prefix.mp h).subset isIn)

theorem breakSize_soft {s : Text} (soft : Soft s) : breakSize s = 0 := by
  unfold breakSize
  dsimp only
  split
  · rename_i eq
    exact absurd ((drop_suffix _ _).subset (by rw [eq]; exact mem_cons_self)) (soft.no (u := 10) (by decide))
  · rfl

theorem protocolSize_none {s : Text} (scheme : ¬ units "://" <:+: s) : protocolSize s = 0 := by
  unfold protocolSize
  dsimp only
  split
  · rename_i known
    have sub := (isPrefixOf_iff_prefix.mp (Bool.and_eq_true_iff.mp known).2).isInfix
    exact absurd (sub.trans (drop_suffix _ _).isInfix) scheme
  · rfl

/-- `mailto:` alone is no address. -/
theorem urlSize_soft {s : Text} (soft : Soft s) (link : ¬ units "www." <:+: s) (scheme : ¬ units "://" <:+: s) :
    urlSize s = none := by
  have www : (units "www.").isPrefixOf s = false := by
    rw [Bool.eq_false_iff]
    exact fun h => link (isPrefixOf_iff_prefix.mp h).isInfix
  have mail (k : Nat) : emailSize (s.drop k) = none :=
    emailSize_none fun h => soft.no (u := 64) (by decide) ((drop_suffix _ _).subset h)
  unfold urlSize
  dsimp only
  rw [www, protocolSize_none scheme, mail, mail, show emailSize s = none from mail 0]
  simp

theorem decode_plain {s : Text} (number : ¬ units "&#" <:+: s) : decode s = s := by
  have no : hasReference s = false := by
    induction s with
    | nil => rfl
    | cons u s ih =>
      unfold hasReference
      rw [ih (fun h => number (h.trans (suffix_cons u s).isInfix)), Bool.or_false]
      unfold reference
      split
      · rename_i eq
        rw [eq] at number
        exact absurd (prefix_append [38, 35] _).isInfix number
      · rfl
  unfold decode
  rw [no]
  rfl

theorem escapePiece_soft {state : State} {s : Text} (soft : Soft s) : escapePiece state s = none := by
  unfold escapePiece
  split
  · exact absurd mem_cons_self (soft.no (u := 92) (by decide))
  · rfl

theorem tagSize_soft {s : Text} (soft : Soft s) : tagSize s = none := by
  unfold tagSize
  dsimp only
  split
  all_goals first
    | rfl
    | exact absurd mem_cons_self (soft.no (u := 60) (by decide))

theorem autolinkSize_soft {s : Text} (soft : Soft s) : autolinkSize s = none := by
  unfold autolinkSize
  split
  · exact absurd mem_cons_self (soft.no (u := 60) (by decide))
  · rfl

theorem bracketStart_soft {s : Text} (soft : Soft s) : bracketStart s = none := by
  unfold bracketStart
  split
  · exact absurd (by simp) (soft.no (u := 91) (by decide))
  · exact absurd mem_cons_self (soft.no (u := 91) (by decide))
  · rfl

theorem runOf_le (u : UInt16) (s : Text) : runOf u s ≤ s.length := (takeWhile_sublist _).length_le

theorem wordsRest_le (before : UInt16) (s : Text) : wordsRest before s ≤ s.length := by
  induction s generalizing before with
  | nil => exact Nat.le_refl _
  | cons u s ih =>
    have := ih u
    unfold wordsRest
    split
    · omega
    · split
      · simp
      · simp; omega

theorem wordsSize_bounds {s : Text} (more : s ≠ []) : 0 < wordsSize s ∧ wordsSize s ≤ s.length := by
  obtain ⟨u, s, rfl⟩ := exists_cons_of_ne_nil more
  unfold wordsSize
  dsimp only
  have small : 0 < (if u == 96 || u == 126 then runOf u (u :: s) else 1) ∧
      (if u == 96 || u == 126 then runOf u (u :: s) else 1) ≤ (u :: s).length := by
    split
    · exact ⟨by simp [runOf], runOf_le _ _⟩
    · simp
  generalize (if u == 96 || u == 126 then runOf u (u :: s) else 1) = n at small
  have := wordsRest_le u ((u :: s).drop n)
  rw [length_drop] at this
  split
  · simp
  · split <;> omega

/-- The last unit of a text, if it is a letter or a digit. -/
theorem lastPoint_word {s : Text} {c : UInt16} (last : s.getLast? = some c) (word : alphanumeric c = true) :
    lastPoint s = some c.toNat := by
  obtain ⟨front, rfl⟩ := getLast?_eq_some_iff.mp last
  have small := alphanumeric_iff.mp word
  have noLow : Plain.low c = false := by
    simp only [Plain.low, Bool.and_eq_false_iff, decide_eq_false_iff_not, UInt16.le_iff_toNat_le]
    left; simp; omega
  unfold lastPoint
  rw [reverse_append, reverse_singleton, singleton_append]
  cases front.reverse with
  | nil => rfl
  | cons v more => simp [noLow]

/-- Plain text with this size. -/
def wordsOf (s : Text) (size : Nat) (before : Option Nat) : Piece :=
  { token := .node (s.take size) (.words (s.take size) (some false)) [], size, state := {}, before }

theorem wordsPiece_plain {s : Text} {before : Option Nat} (number : ¬ units "&#" <:+: s) : wordsPiece {} s before =
    wordsOf s (wordsSize s) (if (s.take (wordsSize s)).getLast? == some 95 then before else
      lastPoint (s.take (wordsSize s))) := by
  unfold wordsPiece wordsOf
  dsimp only
  rw [decode_plain fun h => number (h.trans (take_prefix _ _).isInfix)]
  rfl

/-! ## One token -/

/-- If an underscore comes next, `prevChar` is the unit before it. -/
def Seen (before : Option Nat) (a s : Text) : Prop :=
  s.head? = some 95 → before = a.getLast?.map UInt16.toNat

theorem getLast?_right {a b : Text} (more : b ≠ []) : (a ++ b).getLast? = b.getLast? := by
  obtain ⟨b, u, rfl⟩ := (eq_nil_or_concat b).resolve_left more
  rw [concat_eq_append, ← append_assoc, getLast?_concat, getLast?_concat]

theorem seen_run {u : UInt16} (mark : alphanumeric u = false) {a s : Text} {before : Option Nat}
    (long : 0 < runOf u s) (scan : flatScan 0 (a ++ s) = true) :
    Seen before (a ++ s.take (runOf u s)) (s.drop (runOf u s)) := by
  intro first
  obtain ⟨t, eq⟩ := head?_eq_some_iff.mp first
  rw [← take_append_drop (runOf u s) s, eq, ← append_assoc] at scan
  obtain ⟨c, last, word, _⟩ := before_score scan
  have run : s.take (runOf u s) = s.takeWhile (· == u) := (prefix_iff_eq_take.mp (takeWhile_prefix _)).symm
  have more : s.takeWhile (· == u) ≠ [] := by
    intro empty; simp [runOf, empty] at long
  rw [run, getLast?_right more] at last
  have := all_eq_true.mp all_takeWhile c (mem_of_getLast? last)
  obtain rfl : c = u := by simpa using this
  rw [mark] at word
  contradiction

theorem seen_words {a s : Text} {size : Nat} {before : Option Nat} (nonempty : s.take size ≠ [])
    (scan : flatScan 0 (a ++ s) = true) :
    Seen (if (s.take size).getLast? == some 95 then before else lastPoint (s.take size))
      (a ++ s.take size) (s.drop size) := by
  intro first
  obtain ⟨t, eq⟩ := head?_eq_some_iff.mp first
  rw [← take_append_drop size s, eq, ← append_assoc] at scan
  obtain ⟨c, last, word, _⟩ := before_score scan
  rw [last]
  rw [getLast?_right nonempty] at last
  have other : (Option.some c == Option.some 95) = false := by
    simpa using fun h : c = 95 => absurd (h ▸ word) (by decide)
  rw [last, other, lastPoint_word last word]
  rfl

theorem Flat.soft {s : Text} (flat : Flat s) : Soft s := flatScan_soft flat.scan

theorem piece_flat {unicode : Unicode} (sound : unicode.Sound) {find : Text → Option Affected.Target} {nested : Nested}
    {a s : Text} (more : s ≠ []) (flat : Flat (a ++ s)) {before : Option Nat} (ready : Seen before a s) :
    ∃ size before', 0 < size ∧ size ≤ s.length ∧
      piece unicode find nested {} s (a ++ s) [] before = wordsOf s size before' ∧
      Seen before' (a ++ s.take size) (s.drop size) := by
  have sub : s <:+: a ++ s := (suffix_append _ _).isInfix
  have soft := flat.soft.part sub
  have ticks : s.count 96 ≤ 1 := Nat.le_trans (by rw [count_append]; omega) flat.ticks
  have link : ¬ units "www." <:+: s := fun h => flat.link (h.trans sub)
  have place : (a ++ s).length - s.length = a.length := by simp
  obtain ⟨u, t, eq⟩ := exists_cons_of_ne_nil more
  have head : s.headD 0 = u := by rw [eq]; rfl
  have escape := escapePiece_soft (state := {}) soft
  have tag : tagPiece {} s = none := by rw [tagPiece, tagSize_soft soft]; rfl
  have isLink : linkPiece nested {} s = none := by rw [linkPiece, linkRule, bracketStart_soft soft]; rfl
  have isRef : refPiece find nested {} s = none := by rw [refPiece, refRule, bracketStart_soft soft]; rfl
  have code : codePiece {} s = none := by rw [codePiece, codeSpan_none ticks]; rfl
  have isBreak : breakPiece {} s = none := by rw [breakPiece, breakSize_soft soft]; rfl
  have autolink : autolinkPiece {} s = none := by rw [autolinkPiece, autolinkSize_soft soft]; rfl
  have words : plainPiece {} s (a ++ s).length [] before = wordsPiece {} s before := by
    have url : urlPiece {} s = none := by
      rw [urlPiece, urlSize_soft soft link fun h => flat.scheme (h.trans sub)]
      rfl
    unfold plainPiece
    rw [url]
    simp
  unfold piece
  rw [escape, tag, isLink, isRef, code, isBreak, autolink, words, wordsPiece_plain fun h => flat.number (h.trans sub)]
  -- Plain text, if no rule for emphasis matches.
  have plain (one : surplusPiece {} s (a ++ s) [] before = none)
      (two : emphasisPiece unicode nested {} s (a ++ s) before = none) : ∃ size before', 0 < size ∧ size ≤ s.length ∧
      (none <|> none <|> none <|> none <|> surplusPiece {} s (a ++ s) [] before <|>
        emphasisPiece unicode nested {} s (a ++ s) before <|> none <|> none <|> none).getD
          (wordsOf s (wordsSize s) (if (s.take (wordsSize s)).getLast? == some 95 then before else
            lastPoint (s.take (wordsSize s)))) = wordsOf s size before' ∧
      Seen before' (a ++ s.take size) (s.drop size) := by
    have bounds := wordsSize_bounds more
    refine ⟨_, _, bounds.1, bounds.2, by rw [one, two]; rfl, seen_words ?_ flat.scan⟩
    intro none
    have := congrArg length none
    rw [length_take, length_nil] at this
    omega
  have run : 0 < runOf u s := by rw [eq]; simp [runOf]
  have skip (mark : alphanumeric u = false) (one : surplusPiece {} s (a ++ s) [] before =
      some (wordsOf s (runOf u s) (some u.toNat))) : ∃ size before', 0 < size ∧ size ≤ s.length ∧
      (none <|> none <|> none <|> none <|> surplusPiece {} s (a ++ s) [] before <|>
        emphasisPiece unicode nested {} s (a ++ s) before <|> none <|> none <|> none).getD
          (wordsOf s (wordsSize s) (if (s.take (wordsSize s)).getLast? == some 95 then before else
            lastPoint (s.take (wordsSize s)))) = wordsOf s size before' ∧
      Seen before' (a ++ s.take size) (s.drop size) :=
    ⟨_, _, run, runOf_le _ _, by rw [one]; rfl, seen_run mark run flat.scan⟩
  by_cases star : u = 42 ∨ u = 126
  · have mark : alphanumeric u = false := by rcases star with rfl | rfl <;> decide
    refine skip mark ?_
    have known : (u != 42 && u != 95 && u != 126) = false := by rcases star with rfl | rfl <;> rfl
    unfold surplusPiece
    dsimp only
    rw [head, known, lastCloser_none star flat.scan, place]
    simp [plainRun, wordsOf]
  by_cases score : u = 95
  · subst score
    subst eq
    have single := (before_score flat.scan).choose_spec.2.2
    have one : runOf 95 (95 :: t) = 1 := by
      cases t with
      | nil => rfl
      | cons v t =>
        have : (v == 95) = false := by simpa using single
        simp [runOf, this]
    by_cases late : lastCloser 95 (a ++ 95 :: t) ≤ a.length
    · refine skip (by decide) ?_
      unfold surplusPiece
      dsimp only [headD_cons]
      rw [place, ite_eq_left late]
      rfl
    · refine plain ?_ ?_
      · unfold surplusPiece
        dsimp only [headD_cons]
        rw [place, ite_eq_right late, one]
        rfl
      · unfold emphasisPiece
        dsimp only [headD_cons]
        rw [emphasis_word sound flat.scan (ready rfl)]
        rfl
  · have not42 : (u == 42) = false := by simpa using fun h => star (.inl h)
    have not126 : (u == 126) = false := by simpa using fun h => star (.inr h)
    have not95 : (u == 95) = false := by simpa using score
    refine plain ?_ ?_
    · unfold surplusPiece
      dsimp only
      rw [head, bne, bne, bne, not42, not95, not126]
      rfl
    · unfold emphasisPiece
      dsimp only
      rw [head, not42, not95, not126]
      rfl

/-- One token of plain text. -/
def wordsToken (s : Text) : Token := .node s (.words s (some false)) []

theorem pass_flat {unicode : Unicode} (sound : unicode.Sound) {find : Text → Option Affected.Target} {nested : Nested}
    {a s : Text} (flat : Flat (a ++ s)) (more : a ++ s ≠ []) {before : Option Nat} (ready : Seen before a s) :
    pass unicode find nested (a ++ s) [] {} before (if a = [] then none else some (wordsToken a)) s =
      ([wordsToken (a ++ s)], {}) := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing a s before with
  | ind n ih =>
    unfold pass
    by_cases empty : s = []
    · subst empty
      rw [append_nil] at more ⊢
      simp [more]
    · obtain ⟨k, before', some, short, eq, ready'⟩ := piece_flat (find := find) (nested := nested) sound empty flat ready
      have whole : a ++ s.take k ++ s.drop k = a ++ s := by rw [append_assoc, take_append_drop]
      have later := ih (s.drop k).length (by rw [length_drop]; omega) (a := a ++ s.take k) (s := s.drop k)
        (by rw [whole]; exact flat) (by rw [whole]; exact more) ready' rfl
      have nonempty : a ++ s.take k ≠ [] := by
        intro none
        have := congrArg length (append_eq_nil_iff.mp none).2
        rw [length_take, length_nil] at this
        have := length_pos_iff.mpr empty
        omega
      rw [whole, ite_eq_right nonempty] at later
      have size : k - 1 + 1 = k := by omega
      dsimp only
      rw [dite_eq_right empty, eq]
      dsimp only [wordsOf]
      rw [size]
      by_cases first : a = []
      · subst first
        rw [nil_append] at later ⊢
        simp only [↓reduceIte, Option.bind_none, Option.toList_none, nil_append]
        exact congrArg (fun r => (r.1, r.2)) later
      · have join : (wordsToken a).join (.node (s.take k) (.words (s.take k) (Option.some false)) []) =
            Option.some (wordsToken (a ++ s.take k)) := rfl
        rw [ite_eq_right first, Option.bind_some, join]
        exact later

/-- Flat text is one token, whatever links there are. -/
theorem inline_flat {unicode : Unicode} (sound : unicode.Sound) {links : Links} {s : Text} (flat : Flat s)
    (more : s ≠ []) : inline unicode links s = [wordsToken s] := by
  obtain ⟨n, size⟩ : ∃ n, s.length = n + 1 := ⟨s.length - 1, by have := length_pos_iff.mpr more; omega⟩
  unfold inline
  rw [size]
  unfold inlineAt
  rw [mask_soft flat.soft flat.ticks, emails_none (flat.soft.no (by decide))]
  have ready : Seen none [] s := by
    intro first
    obtain ⟨t, rfl⟩ := head?_eq_some_iff.mp first
    exact absurd (before_score (a := []) flat.scan) (by simp)
  have := pass_flat (find := links.find unicode) (nested := inlineAt unicode (links.find unicode) n) sound
    (a := []) flat more ready
  exact congrArg Prod.fst this

end Incremental.Marked
