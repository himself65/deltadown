import Incremental.Marked.SamePass
import Incremental.Marked.Closers

/-!
# A pass that starts at a cut

From a cut on the pass over the whole text gives the same tokens as a pass over the rest
alone. The cut stands after a space, or the rest starts with a unit that is no delimiter.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## Emphasis as a function of what it reads -/

/-- `emphasis` with the run, the text before it and the next character -/
def emphasisAt (unicode : Unicode) (u : UInt16) (start last : Int) (length earlier : Nat)
    (runBefore before : Option Nat) (inRun : Bool) (window : Text) (c : Nat) : Option (Nat × Nat) :=
  let isMark (c : Option Nat) := c.any fun c => c == 42 || c == 95 || unicode.isBorder c
  let next := unicode.side true c
  let isWord := before.any fun c => unicode.letter c || unicode.number c || unicode.mark c || unicode.format c
  if last ≤ start || next == .space || (u == 95 && next == .other && isWord) ||
      !(next != .mark || before.isNone || isMark before) || last < start + length then none
  else
    let o : Opener := {
      mark := u, length, whole := earlier + length, inRun, window
      canClose := runBefore.any (fun c => !whitePoint c) && (next == .mark || (u == 42 && !isMark runBefore)) }
    let skipped := orphan u (if u == 42 then 95 else 42) window
    (pair o { total := length, limit := last - (start + length) }
      (delimiters unicode u window.length skipped none (window.drop skipped))).map fun (size, close) =>
        ((length + size + close).toNat, if min (length : Int) close % 2 != 0 then 1 else 2)

theorem emphasis_at (masked : Text) (before : Option Nat) (s : Text) : emphasis unicode masked before s =
    let u := s.headD 0
    let start := masked.length - s.length
    let prior := masked.take start
    let earlier := runOf u prior.reverse
    let runBefore := lastPoint (prior.take (prior.length - earlier))
    (point (s.drop (runOf u s))).bind fun (c, _) => emphasisAt unicode u start (lastCloser u masked) (runOf u s)
      earlier runBefore (if earlier != 0 then runBefore else before) (before == some u.toNat)
      (masked.drop (start + runOf u s)) c := rfl

/-- `deleted` with the run, the text before it and the next character -/
def deletedAt (unicode : Unicode) (start last : Int) (length : Nat) (before : Option Nat) (line : Bool)
    (window : Text) (c : Nat) : Option (Nat × Nat) :=
  let next := unicode.side false c
  if last ≤ start || length == 0 || 2 < length || next == .space ||
      !(next != .mark || before.isNone || before.any (fun c => c == 42 || c == 95 || unicode.isBorder c) || line) ||
      last < start + length then none
  else
    (pairDel length (last - (start + length)) length (delimiters unicode 126 window.length 0 none window)).map
      fun size => (length + size + length, length)

theorem deleted_at (masked : Text) (before : Option Nat) (s : Text) : deleted unicode masked before s =
    let start := masked.length - s.length
    (point (s.drop (runOf 126 s))).bind fun (c, _) => deletedAt unicode start (lastCloser 126 masked) (runOf 126 s)
      before ((masked.take start).getLast? == some 95) (masked.drop (start + runOf 126 s)) c := rfl

/-! ## The character before a place -/

/-- No character before the place counts as much as a space. -/
def Alikes (b b' : Option Nat) : Prop := b = b' ∨ b' = none ∧ (b = some 32 ∨ b = some 10)

theorem space_reads (sound : unicode.Sound) {c : Nat} (h : c = 32 ∨ c = 10) :
    (unicode.letter c || unicode.number c || unicode.mark c || unicode.format c) = false ∧
      (c == 42 || c == 95 || unicode.isBorder c) = true ∧ whitePoint c = true := by
  have small : c < 128 := by omega
  have letter : unicode.letter c = false := by
    rw [Bool.eq_false_iff]; intro h; have := (sound.letter c small).mp h; omega
  have number : unicode.number c = false := by
    rw [Bool.eq_false_iff]; intro h; have := (sound.number c small).mp h; omega
  have isWhite : whitePoint c = true := by rcases h with rfl | rfl <;> decide
  refine ⟨by rw [letter, number, sound.mark c small, sound.format c small]; rfl, ?_, isWhite⟩
  rw [Unicode.isBorder, isWhite]
  rcases h with rfl | rfl <;> rfl

theorem Alikes.reads (sound : unicode.Sound) {b b' : Option Nat} (h : Alikes b b') :
    b.any (fun c => unicode.letter c || unicode.number c || unicode.mark c || unicode.format c) =
        b'.any (fun c => unicode.letter c || unicode.number c || unicode.mark c || unicode.format c) ∧
      (b.isNone || b.any fun c => c == 42 || c == 95 || unicode.isBorder c) =
        (b'.isNone || b'.any fun c => c == 42 || c == 95 || unicode.isBorder c) ∧
      (b = b' ∨ b.any (fun c => !whitePoint c) = false ∧ b'.any (fun c => !whitePoint c) = false) := by
  rcases h with rfl | ⟨rfl, h⟩
  · exact ⟨rfl, rfl, .inl rfl⟩
  · obtain ⟨c, rfl, space⟩ : ∃ c, b = some c ∧ (c = 32 ∨ c = 10) := by
      rcases h with rfl | rfl
      · exact ⟨_, rfl, .inl rfl⟩
      · exact ⟨_, rfl, .inr rfl⟩
    obtain ⟨one, two, three⟩ := space_reads sound space
    simp only [Option.any_some, one, two, three, Option.any_none, Option.isNone_some, Option.isNone_none]
    exact ⟨trivial, rfl, .inr ⟨rfl, trivial⟩⟩

theorem emphasisAt_shift (sound : unicode.Sound) {u : UInt16} {start start' last last' k : Int}
    {length earlier : Nat} {runBefore runBefore' before before' : Option Nat} {inRun : Bool} {window : Text} {c : Nat}
    (first : start = k + start') (pos : 0 ≤ k ∧ 0 ≤ start') (close : last' = -1 ∧ last < k ∨ last = k + last')
    (one : Alikes runBefore runBefore') (two : Alikes before before') :
    emphasisAt unicode u start last length earlier runBefore before inRun window c =
      emphasisAt unicode u start' last' length earlier runBefore' before' inRun window c := by
  obtain ⟨_, _, closes⟩ := one.reads sound
  obtain ⟨word, border, _⟩ := two.reads sound
  unfold emphasisAt
  dsimp only
  rcases close with ⟨rfl, less⟩ | rfl
  · have a : decide (last ≤ start) = true := by simp; omega
    have b : decide (-1 ≤ start') = true := by simp; omega
    rw [a, b]
    simp only [Bool.true_or, ↓reduceIte]
  · subst first
    have a : decide (k + last' ≤ k + start') = decide (last' ≤ start') := by rw [Bool.eq_iff_iff]; simp
    have b : decide (k + last' < k + start' + length) = decide (last' < start' + length) := by
      rw [Bool.eq_iff_iff]; simp; omega
    have c : k + last' - (k + start' + length) = last' - (start' + length) := by omega
    rw [a, b, c, word, Bool.or_assoc (_ != _), Bool.or_assoc (_ != _), border]
    rcases closes with rfl | ⟨h, h'⟩
    · rfl
    · rw [h, h', Bool.false_and, Bool.false_and]

theorem deletedAt_shift (sound : unicode.Sound) {start start' last last' k : Int}
    {length : Nat} {before before' : Option Nat} {line : Bool} {window : Text} {c : Nat}
    (first : start = k + start') (pos : 0 ≤ k ∧ 0 ≤ start') (close : last' = -1 ∧ last < k ∨ last = k + last')
    (two : Alikes before before') : deletedAt unicode start last length before line window c =
      deletedAt unicode start' last' length before' line window c := by
  obtain ⟨_, border, _⟩ := two.reads sound
  unfold deletedAt
  dsimp only
  rcases close with ⟨rfl, less⟩ | rfl
  · have a : decide (last ≤ start) = true := by simp; omega
    have b : decide (-1 ≤ start') = true := by simp; omega
    rw [a, b]
    simp only [Bool.true_or, ↓reduceIte]
  · subst first
    have a : decide (k + last' ≤ k + start') = decide (last' ≤ start') := by rw [Bool.eq_iff_iff]; simp
    have b : decide (k + last' < k + start' + length) = decide (last' < start' + length) := by
      rw [Bool.eq_iff_iff]; simp; omega
    have c : k + last' - (k + start' + length) = last' - (start' + length) := by omega
    simp only [a, b, c]
    have whole (x : Bool) : (x || before.isNone || before.any (fun c => c == 42 || c == 95 || unicode.isBorder c) || line) =
        (x || before'.isNone || before'.any (fun c => c == 42 || c == 95 || unicode.isBorder c) || line) := by
      have := congrArg (fun y => x || y || line) border
      simpa only [Bool.or_assoc] using this
    rw [whole]

/-! ## The border -/

/-- At the border between the mask of the first part and the second part no run and no
surrogate pair goes on. -/
structure Border (m b : Text) : Prop where
  edge : ∀ u ∈ ([42, 95, 126] : Text), Edge u m b
  pair : (m.getLast?.any Plain.high && b.head?.any Plain.low) = false

theorem lastPoint_single {s : Text} {c : UInt16} (last : s.getLast? = some c) (noLow : Plain.low c = false) :
    lastPoint s = some c.toNat := by
  obtain ⟨front, rfl⟩ := getLast?_eq_some_iff.mp last
  unfold lastPoint
  rw [reverse_append, reverse_singleton, singleton_append]
  cases front.reverse with
  | nil => rfl
  | cons v more => simp [noLow]

theorem lastPoint_append {m w : Text} (more : w ≠ []) (pair : (m.getLast?.any Plain.high && w.head?.any Plain.low) = false) :
    lastPoint (m ++ w) = lastPoint w := by
  unfold lastPoint
  rw [reverse_append]
  have back : w.head? = w.reverse.getLast? := by rw [getLast?_reverse]
  have front : m.getLast? = m.reverse.head? := by rw [head?_reverse]
  rw [back, front] at pair
  have more : w.reverse ≠ [] := by simpa using more
  generalize w.reverse = w at more pair
  generalize m.reverse = m at pair
  match w with
  | [] => contradiction
  | [v] =>
    cases m with
    | nil => rfl
    | cons u m =>
      have : (Plain.high u && Plain.low v) = false := pair
      dsimp only [singleton_append]
      rw [this]
      rfl
  | v :: u :: w => rfl

/-- The scan keeps the first unit, or a plus sign or a bracket takes its place. -/
theorem scan_first {tick : Bool} {u v : UInt16} {y : Text} (h : (scan unicode tick (u :: y)).head? = some v) :
    v = u ∨ v = 43 ∨ v = 91 := by
  have first := esc_head (unicode := unicode) u y
  obtain ⟨w, t, eq⟩ : ∃ w t, esc unicode (u :: y) = w :: t :=
    exists_cons_of_ne_nil (by rw [← length_pos_iff, esc_length]; simp)
  have unit : w = u ∨ w = 43 := by
    rw [eq] at first; rcases first with h | h <;> simp only [head?_cons, Option.some.injEq] at h <;> simp [h]
  have other : v = w ∨ v = 91 := by
    unfold scan at h
    rw [eq, length_cons, maskBlocks] at h
    dsimp only at h
    split at h
    · left; simpa using h.symm
    · right; simpa [cover] using h.symm
    · rename_i run size found
      split at h
      · have := (skip_size found).2.2.2
        obtain ⟨run, rfl⟩ : ∃ i, run = i + 1 := ⟨run - 1, by omega⟩
        left; simpa using h.symm
      · right; simpa [cover] using h.symm
    · split at h
      · right; simpa [cover] using h.symm
      · left; simpa using h.symm
  rcases other with rfl | rfl
  · exact unit.imp_right .inl
  · exact .inr (.inr rfl)

theorem Border.masked {m b : Text} (h : Border m b) (tick : Bool) : Border m (scan unicode tick b) := by
  cases b with
  | nil => exact h
  | cons u y =>
    have first (v : UInt16) := scan_first (unicode := unicode) (tick := tick) (u := u) (v := v) (y := y)
    constructor
    · intro v mark
      refine (h.edge v mark).imp_right (.imp_right (.imp_right fun other eq => ?_))
      rcases first v eq with rfl | rfl | rfl
      · exact other rfl
      · exact absurd mark (by decide)
      · exact absurd mark (by decide)
    · cases eq : (scan unicode tick (u :: y)).head? with
      | none => simp
      | some v =>
        rcases first v eq with rfl | rfl | rfl
        · exact h.pair
        · rw [Option.any_some, show Plain.low 43 = false from rfl, Bool.and_false]
        · rw [Option.any_some, show Plain.low 91 = false from rfl, Bool.and_false]

theorem take_first {s : Text} {k : Nat} (more : s.take k ≠ []) : (s.take k).head? = s.head? := by
  cases s with
  | nil => simp at more
  | cons v s => cases k with
    | zero => simp at more
    | succ k => rfl

/-- What `emphasis` reads before a place in the second part -/
theorem prior_parts {u : UInt16} (mark : u ∈ ([42, 95, 126] : Text)) {m n : Text} (h : Border m n) {i : Nat}
    (short : i ≤ n.length) (here : i = 0 → n.head? = some u) :
    runOf u (m ++ n.take i).reverse = runOf u (n.take i).reverse ∧
      Alikes (lastPoint ((m ++ n.take i).take ((m ++ n.take i).length - runOf u (n.take i).reverse)))
        (lastPoint ((n.take i).take ((n.take i).length - runOf u (n.take i).reverse))) := by
  have noSpace : u ≠ 32 ∧ u ≠ 10 := by
    constructor <;> rintro rfl <;> exact absurd mark (by decide)
  -- A run that reaches the border ends there, because a space stands before it.
  have ends (all : n.head? = some u) : m = [] ∨ m.getLast? = some 32 ∨ m.getLast? = some 10 := by
    rcases h.edge u mark with h | h | h | h
    · exact .inl h
    · exact .inr (.inl h)
    · exact .inr (.inr h)
    · exact absurd all h
  have point (edge : m = [] ∨ m.getLast? = some 32 ∨ m.getLast? = some 10) : Alikes (lastPoint m) none := by
    rcases edge with rfl | h | h
    · exact .inl rfl
    · exact .inr ⟨rfl, .inl (lastPoint_single h rfl)⟩
    · exact .inr ⟨rfl, .inr (lastPoint_single h rfl)⟩
  have le := runOf_le u (n.take i).reverse
  rw [length_reverse] at le
  have split : (m ++ n.take i).take ((m ++ n.take i).length - runOf u (n.take i).reverse) =
      m ++ (n.take i).take ((n.take i).length - runOf u (n.take i).reverse) := by
    rw [length_append, Nat.add_sub_assoc le, take_length_add_append]
  rw [split]
  by_cases empty : n.take i = []
  · have first : n.head? = some u := by
      by_cases zero : i = 0
      · exact here zero
      · rw [take_eq_nil_iff] at empty
        rcases empty with h | rfl
        · contradiction
        · exact absurd (Nat.le_zero.mp short) zero
    have edge := ends first
    rw [empty, append_nil, take_nil, append_nil]
    refine ⟨?_, point edge⟩
    cases last : m.reverse with
    | nil => rfl
    | cons v t =>
      have last : m.getLast? = some v := by rw [← head?_reverse, last]; rfl
      have other : v ≠ u := by
        rintro rfl
        rcases edge with h | h | h
        · subst h; contradiction
        · rw [h] at last; exact noSpace.1 (Option.some.inj last).symm
        · rw [h] at last; exact noSpace.2 (Option.some.inj last).symm
      simp [runOf, other]
  · have head := take_first empty
    refine ⟨?_, ?_⟩
    · rw [reverse_append]
      refine runOf_append (by simpa using empty) _ ?_
      rw [getLast?_reverse, head?_reverse, head]
      rcases h.edge u mark with h | h | h | h
      · rw [h]; exact .inr (by simp)
      · rw [h]; exact .inr (by simpa using Ne.symm noSpace.1)
      · rw [h]; exact .inr (by simpa using Ne.symm noSpace.2)
      · exact .inl h
    · by_cases rest : (n.take i).take ((n.take i).length - runOf u (n.take i).reverse) = []
      · rw [rest, append_nil]
        refine point (ends ?_)
        rw [take_eq_nil_iff] at rest
        have full : (n.take i).length = runOf u (n.take i).reverse := by
          have := length_pos_iff.mpr empty
          rcases rest with h | h
          · omega
          · contradiction
        obtain ⟨t, eq, _⟩ := runOf_split u (n.take i).reverse
        have size := congrArg length eq
        rw [length_append, length_replicate, length_reverse, ← full] at size
        have none : t = [] := length_eq_zero_iff.mp (by omega)
        rw [none, append_nil] at eq
        rw [← head, ← getLast?_reverse, eq, getLast?_replicate, ite_eq_right]
        have := length_pos_iff.mpr empty
        omega
      · refine .inl (lastPoint_append rest ?_)
        rw [take_first rest, head]; exact h.pair

/-- The unit before a place does not matter, or no unit there counts as a space. -/
def Near (b b' : Option Nat) (s : Text) : Prop := Alikes b b' ∨ s.headD 0 ∉ ([42, 95, 126] : Text)

/-- Behind the border a pass over the whole sees what a pass over the second part sees. -/
theorem sees_shift (sound : unicode.Sound) {m p s : Text} {mails mails' : List (Nat × Nat)}
    (border : Border m (p ++ s)) (next : ∀ i, ahead mails (m.length + i) = ahead mails' i) {b b' : Option Nat}
    (near : Near b b' s) (more : s ≠ []) :
    Sees unicode s (m ++ veil unicode (p ++ s)) mails b (veil unicode (p ++ s)) mails' b' := by
  have size : (veil unicode (p ++ s)).length = p.length + s.length := by rw [veil_scan, scan_length, length_append]
  have one : (m ++ veil unicode (p ++ s)).length - s.length = m.length + p.length := by
    rw [length_append, size]; omega
  have two : (veil unicode (p ++ s)).length - s.length = p.length := by rw [size]; omega
  have edges : Border m (veil unicode (p ++ s)) := by rw [veil_scan]; exact border.masked false
  have noSpace {u : UInt16} (mark : u ∈ ([42, 95, 126] : Text)) : u ≠ 32 ∧ u ≠ 10 := by
    constructor <;> rintro rfl <;> exact absurd mark (by decide)
  have close {u : UInt16} (mark : u ∈ ([42, 95, 126] : Text)) :=
    lastCloser_parts (noSpace mark) (edges.edge u mark)
  have first (u : UInt16) (mark : u ∈ ([42, 95, 126] : Text)) (head : s.headD 0 = u) :
      p.length = 0 → (veil unicode (p ++ s)).head? = some u := by
    intro zero
    obtain rfl := length_eq_zero_iff.mp zero
    obtain ⟨v, t, rfl⟩ := exists_cons_of_ne_nil more
    obtain rfl : v = u := head
    rw [nil_append, veil_scan, scan_unit]
    · rfl
    all_goals rintro rfl; exact absurd mark (by decide)
  have alike (u : UInt16) (mark : u ∈ ([42, 95, 126] : Text)) (head : s.headD 0 = u) : Alikes b b' :=
    near.resolve_right fun no => no (head ▸ mark)
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rw [one, two]; exact next _
  · intro u mark _
    rw [one, two]
    rcases close mark with ⟨h, h'⟩ | h <;> omega
  · intro u mark _
    rw [one, two]
    unfold partnersOf
    rw [Nat.add_assoc]
    exact partners_parts (noSpace mark) (edges.edge u mark) _
  · intro head
    have mark : s.headD 0 ∈ ([42, 95, 126] : Text) := by rcases head with h | h <;> rw [h] <;> decide
    obtain ⟨run, back⟩ := prior_parts mark edges (i := p.length) (by rw [size]; omega) (first _ mark rfl)
    rw [emphasis_at, emphasis_at]
    dsimp only
    rw [one, two]
    have left : (m ++ veil unicode (p ++ s)).take (m.length + p.length) =
        m ++ (veil unicode (p ++ s)).take p.length := take_length_add_append _
    have right (k : Nat) : (m ++ veil unicode (p ++ s)).drop (m.length + p.length + k) =
        (veil unicode (p ++ s)).drop (p.length + k) := by rw [Nat.add_assoc, drop_length_add_append]
    rw [left, right, run]
    have same := alike _ mark rfl
    have inRun : (b == some (s.headD 0).toNat) = (b' == some (s.headD 0).toNat) := by
      rcases same with rfl | ⟨rfl, h | h⟩
      · rfl
      · rw [h]
        have : some 32 ≠ some (s.headD 0).toNat := by rcases head with h | h <;> rw [h] <;> decide
        rw [beq_eq_false_iff_ne.mpr this]; rfl
      · rw [h]
        have : some 10 ≠ some (s.headD 0).toNat := by rcases head with h | h <;> rw [h] <;> decide
        rw [beq_eq_false_iff_ne.mpr this]; rfl
    rw [inRun]
    congr 1
    funext ⟨c, _⟩
    refine emphasisAt_shift sound (k := m.length) (by omega) (by omega) (close mark) back ?_
    split
    · exact back
    · exact same
  · intro head
    have mark : s.headD 0 ∈ ([42, 95, 126] : Text) := by rw [head]; decide
    rw [deleted_at, deleted_at]
    dsimp only
    rw [one, two]
    have left : (m ++ veil unicode (p ++ s)).take (m.length + p.length) =
        m ++ (veil unicode (p ++ s)).take p.length := take_length_add_append _
    have right (k : Nat) : (m ++ veil unicode (p ++ s)).drop (m.length + p.length + k) =
        (veil unicode (p ++ s)).drop (p.length + k) := by rw [Nat.add_assoc, drop_length_add_append]
    have line : ((m ++ (veil unicode (p ++ s)).take p.length).getLast? == some 95) =
        (((veil unicode (p ++ s)).take p.length).getLast? == some 95) := by
      by_cases empty : (veil unicode (p ++ s)).take p.length = []
      · have zero : p.length = 0 := by
          have := congrArg length empty
          rw [length_take, size] at this
          simpa using this
        rw [empty, append_nil]
        rcases edges.edge 126 (by decide) with h | h | h | h
        · rw [h]
        · rw [h]; rfl
        · rw [h]; rfl
        · exact absurd (first 126 (by decide) head zero) h
      · rw [getLast?_right empty]
    rw [left, right, line]
    congr 1
    funext ⟨c, _⟩
    exact deletedAt_shift sound (k := m.length) (by omega) (by omega) (close (by decide)) (alike 126 (by decide) head)

/-- From a border on the pass gives the tokens of the second part alone. -/
theorem out_shift (sound : unicode.Sound) {m b : Text} {mails mails' : List (Nat × Nat)}
    (border : Border m b) (next : ∀ i, ahead mails (m.length + i) = ahead mails' i) {o o' : Option Nat}
    (near : Near o o' b) {x y : State} (like : x.like y) :
    out unicode (m ++ veil unicode b) mails x o b = out unicode (veil unicode b) mails' y o' b := by
  unfold out
  refine (pass_agrees deep_respects (rel := fun s o o' => (∃ p, b = p ++ s) ∧ Near o o' s) ?_ ?_ none like
    ⟨⟨[], rfl⟩, near⟩).1
  · rintro s q q' more ⟨⟨p, rfl⟩, same⟩
    exact sees_shift sound border next same more
  · rintro s o o' k q q' ⟨⟨p, rfl⟩, same⟩ h
    refine ⟨⟨p ++ s.take k, by rw [append_assoc, take_append_drop]⟩, ?_⟩
    rcases h with rfl | ⟨head, rfl, rfl⟩
    · exact .inl (.inl rfl)
    · exact .inl (same.resolve_right fun no => no (by rw [head]; decide))

end Incremental.Marked
