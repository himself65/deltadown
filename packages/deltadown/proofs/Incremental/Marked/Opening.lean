import Incremental.Cut
import Incremental.Marked.SameList

/-!
# What can start behind a cut

`Interrupt` looks for a short text at the start of the next block. Here we read that
text with the rules of the model: it starts a heading, a fence or a list item, and
everything that depends on the first line follows from that.
-/
namespace Incremental.Marked
open List

/-- At most three spaces, and then a visible unit. -/
structure Lead (i : Nat) (u : UInt16) (Y : Text) : Prop where
  near : i ≤ 3
  text : ∃ t, Y = replicate i 32 ++ u :: t
  shown : blankUnit u = false

theorem indent_spaces' {i : Nat} {u : UInt16} {t : Text} (h : u ≠ 32) :
    indent (replicate i 32 ++ u :: t) = i := by
  unfold indent
  rw [takeWhile_append_of_pos (fun v m => by rw [eq_of_mem_replicate m]; rfl)]
  simp [h]

section
variable {i : Nat} {u : UInt16} {Y : Text}

theorem Lead.pad (lead : Lead i u Y) : indent Y = i ∧ ∃ t, Y.drop i = u :: t := by
  obtain ⟨t, rfl⟩ := lead.text
  have other : u ≠ 32 := by rintro rfl; have := lead.shown; revert this; decide
  exact ⟨indent_spaces' other, t, by rw [drop_left' (length_replicate ..)]⟩

theorem Lead.start (lead : Lead i u Y) : Start Y := by
  obtain ⟨pad, t, rest⟩ := lead.pad
  exact .inr ⟨by rw [pad]; exact lead.near, by rw [pad, rest]; simp [lead.shown]⟩

theorem Lead.full (lead : Lead i u Y) : Y ≠ [] := by
  obtain ⟨t, rfl⟩ := lead.text; simp

theorem Lead.within {most : Nat} {test : Text → Bool} (lead : Lead i u Y) (short : i ≤ most) :
    within most test Y = test (Y.drop i) := by
  unfold Marked.within
  rw [lead.pad.1]
  simp [short]

/-- The first line of the text, if a rule reads the rest of it from the first visible unit. -/
theorem Lead.line (lead : Lead i u Y) : ∃ t, Marked.line Y = replicate i 32 ++ u :: Marked.line t ∧
    Y = replicate i 32 ++ u :: t := by
  obtain ⟨t, rfl⟩ := lead.text
  have lf : u ≠ 10 := by rintro rfl; have := lead.shown; revert this; decide
  refine ⟨t, ?_, rfl⟩
  unfold Marked.line
  rw [takeWhile_append_of_pos (fun v m => by rw [eq_of_mem_replicate m]; rfl),
    takeWhile_cons_of_pos (by simpa using lf)]

/-! ## Headings and fences -/

/-- `i` spaces and then a heading or a fence. -/
structure Block (i : Nat) (Y : Text) : Prop where
  lead : ∃ u, Lead i u Y ∧ (u = 35 ∨ u = 96 ∨ u = 126)
  starts : ∀ most, i ≤ most → (headingStart most Y || fenceStart most Y) = true

/-! ## List items -/

/-- The label of a list item: a bullet, or up to nine digits with a point or a parenthesis. -/
def Label (label : Text) : Prop :=
  (∃ u, label = [u] ∧ BlockCuts.bullet u = true) ∨
    ∃ ds p, label = ds ++ [p] ∧ BlockCuts.stop p = true ∧ ds ≠ [] ∧ ds.length ≤ 9 ∧ ∀ d ∈ ds, digit d = true

theorem stop_digit {p : UInt16} (h : BlockCuts.stop p = true) : digit p = false := by
  simp only [BlockCuts.stop, Bool.or_eq_true, beq_iff_eq] at h
  rcases h with rfl | rfl <;> decide

theorem digit_visible {d : UInt16} (h : digit d = true) :
    blankUnit d = false ∧ BlockCuts.bullet d = false ∧ d ≠ 62 := by
  simp only [HtmlOpener.digit, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le] at h
  have low : 48 ≤ d.toNat := h.1
  have high : d.toNat ≤ 57 := h.2
  have other (v : UInt16) (less : v.toNat < 48) : d ≠ v := by rintro rfl; omega
  refine ⟨?_, ?_, by rintro rfl; revert high; decide⟩
  · simp [blankUnit, other 32 (by decide), other 9 (by decide), other 10 (by decide)]
  · simp [BlockCuts.bullet, other 42 (by decide), other 43 (by decide), other 45 (by decide)]

theorem bullet_visible' {u : UInt16} (h : BlockCuts.bullet u = true) :
    blankUnit u = false ∧ digit u = false ∧ u ≠ 62 := by
  simp only [BlockCuts.bullet, Bool.or_eq_true, beq_iff_eq] at h
  rcases h with (rfl | rfl) | rfl <;> decide

theorem Label.first {label : Text} (h : Label label) : ∃ u t, label = u :: t ∧ blankUnit u = false ∧
    u ≠ 62 := by
  rcases h with ⟨u, rfl, hit⟩ | ⟨ds, p, rfl, _, more, _, all⟩
  · exact ⟨u, [], rfl, (bullet_visible' hit).1, (bullet_visible' hit).2.2⟩
  · obtain ⟨d, ds, rfl⟩ := exists_cons_of_ne_nil more
    have := digit_visible (all d mem_cons_self)
    exact ⟨d, ds ++ [p], rfl, this.1, this.2.2⟩

theorem Label.bullet {label : Text} (h : Label label) (r : Text) :
    Marked.bullet (label ++ 32 :: r) = label.length := by
  unfold Marked.bullet
  rcases h with ⟨u, rfl, hit⟩ | ⟨ds, p, rfl, hit, more, short, all⟩
  · simp [hit]
  · have first : (ds ++ [p] ++ 32 :: r).head?.any BlockCuts.bullet = false := by
      obtain ⟨d, ds, rfl⟩ := exists_cons_of_ne_nil more
      simpa using (digit_visible (all d mem_cons_self)).2.1
    have run : (ds ++ [p] ++ 32 :: r).takeWhile digit = ds := by
      rw [append_assoc, takeWhile_append_of_pos all]
      simp [stop_digit hit]
    have pos := length_pos_iff.mpr more
    rw [first, run]
    dsimp only
    rw [append_assoc, drop_left]
    simp only [Bool.false_eq_true, ↓reduceIte, singleton_append, head?_cons, Option.any_some, hit,
      Bool.and_true, Bool.and_eq_true, decide_eq_true_eq, length_append, length_cons, length_nil]
    rw [ite_eq_left ⟨pos, short⟩]

/-- `i` spaces, a label, a space and some text in the same line that makes no rule. -/
structure Entry (i : Nat) (label : Text) (Y : Text) : Prop where
  near : i ≤ 3
  valid : Label label
  text : ∃ r, Y = replicate i 32 ++ (label ++ 32 :: r) ∧
    ∃ u ∈ line r, blankUnit u = false ∧ (label.length = 1 → u ∉ ([42, 45, 95] : Text))

variable {label : Text}

theorem Entry.lead (entry : Entry i label Y) : ∃ u, Lead i u Y ∧ u ≠ 62 := by
  obtain ⟨r, rfl, _⟩ := entry.text
  obtain ⟨u, t, rfl, shown, other⟩ := entry.valid.first
  exact ⟨u, ⟨entry.near, ⟨t ++ 32 :: r, by simp⟩, shown⟩, other⟩

theorem Entry.drop (entry : Entry i label Y) : ∃ r, Y.drop i = label ++ 32 :: r := by
  obtain ⟨r, rfl, _⟩ := entry.text
  exact ⟨r, drop_left' (length_replicate ..)⟩

theorem Entry.indent (entry : Entry i label Y) : indent Y = i := by
  obtain ⟨u, lead, _⟩ := entry.lead
  exact lead.pad.1

theorem Entry.listStart (entry : Entry i label Y) {most : Nat} (short : i ≤ most) :
    listStart most Y = true := by
  obtain ⟨u, lead, _⟩ := entry.lead
  obtain ⟨r, rest⟩ := entry.drop
  unfold Marked.listStart
  rw [lead.within short, rest, entry.valid.bullet, drop_left]
  have := entry.valid.first
  obtain ⟨_, _, rfl, _⟩ := this
  simp [breaks, blankUnit]

theorem Entry.markOf (entry : Entry i label Y) : markOf Y = label.getLast? := by
  obtain ⟨r, rest⟩ := entry.drop
  obtain ⟨_, _, rfl, _⟩ := entry.valid.first
  unfold Marked.markOf
  rw [entry.indent, rest, entry.valid.bullet, getLast?_eq_getElem?, getElem?_append_left]
  simp

theorem blank_tab {u : UInt16} (shown : blankUnit u = false) : spaceTab u = false := by
  cases tab : spaceTab u with
  | false => rfl
  | true =>
    simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at tab
    rcases tab with rfl | rfl <;> revert shown <;> decide

theorem Entry.hr (entry : Entry i label Y) (most : Nat) : hr most Y = false := by
  have pad := entry.indent
  obtain ⟨r, rfl, v, member, shown, outside⟩ := entry.text
  unfold Marked.hr Marked.within
  rw [pad, drop_left' (length_replicate ..)]
  dsimp only
  rcases entry.valid with ⟨m, rfl, _⟩ | ⟨ds, p, rfl, _, more, _, all⟩
  · rw [cons_append, nil_append]
    by_cases rule : m = 45 ∨ m = 95 ∨ m = 42
    · have lf : m ≠ 10 := by rcases rule with rfl | rfl | rfl <;> decide
      have inside : v ∈ Marked.line (m :: 32 :: r) := by
        unfold Marked.line
        rw [takeWhile_cons_of_pos (by simpa using lf), takeWhile_cons_of_pos (by decide)]
        exact mem_cons_of_mem _ (mem_cons_of_mem _ member)
      have other : v ≠ m := by
        have := outside rfl
        simp only [mem_cons, not_mem_nil, or_false, not_or] at this
        rcases rule with rfl | rfl | rfl
        · exact this.2.1
        · exact this.2.2
        · exact this.1
      have no : (Marked.line (m :: 32 :: r)).all (fun u => u == m || spaceTab u) = false :=
        all_eq_false.mpr ⟨v, inside, by simp [blank_tab shown, other]⟩
      simp only [head?_cons, Option.any_some, no, Bool.and_false, Bool.false_and]
    · simp only [not_or] at rule
      simp [rule]
  · obtain ⟨d, ds, rfl⟩ := exists_cons_of_ne_nil more
    have := digit_visible (all d mem_cons_self)
    have bullet := this.2.1
    have under : d ≠ 95 := by rintro rfl; have := all 95 mem_cons_self; revert this; decide
    simp only [BlockCuts.bullet, Bool.or_eq_false_iff, beq_eq_false_iff_ne] at bullet
    simp [bullet, under]

theorem Entry.itemStart (entry : Entry i label Y) (mark : Option UInt16) :
    itemStart mark Y = (label.getLast? == mark) := by
  unfold Marked.itemStart
  rw [entry.listStart entry.near, entry.hr, entry.markOf]
  simp

/-! ## Both of them stop every scan -/

theorem setextLines_none {Y : Text} (line : underline (Marked.line Y) = false) (ends : setextEnds Y = true) :
    setextLines (10 :: Y) = none := by
  rw [setextLines_cons, line, ends]; rfl

theorem tableRows_none {Y : Text} (ends : rowEnds Y = true) : tableRows Y = [] := by
  unfold tableRows; simp [ends]

/-- The first visible unit of a line that is no second line of a table. -/
theorem Lead.single (lead : Lead i u Y) (other : u ≠ 124 ∧ u ≠ 58)
    (dash : u = 45 → ∃ t, Y = replicate i 32 ++ 45 :: 32 :: t) : delimited Y = false := by
  obtain ⟨t, first, text⟩ := lead.line
  have line' : Lead i u (Marked.line Y) := ⟨lead.near, ⟨_, first⟩, lead.shown⟩
  obtain ⟨_, rest⟩ := line'.pad.2
  unfold delimited
  rw [line'.within lead.near, first, drop_left' (length_replicate ..)]
  unfold delimiter
  by_cases d : u = 45
  · subst d
    obtain ⟨t', eq⟩ := dash rfl
    rw [text] at eq
    have := cons.inj (append_cancel_left eq)
    rw [this.2]
    have : Marked.line (32 :: t') = 32 :: Marked.line t' := by
      unfold Marked.line; exact takeWhile_cons_of_pos (by decide)
    simp [this, spaceTab, HtmlGap.horizontal]
  · simp [delimiterCell, other, d]

theorem Lead.noQuote (lead : Lead i u Y) (other : u ≠ 62) : quoteStart 3 Y = false := by
  unfold quoteStart
  obtain ⟨t, rest⟩ := lead.pad.2
  rw [lead.within lead.near, rest]
  simp [other]

theorem Block.halt (block : Block i Y) : Halt Y := by
  obtain ⟨u, lead, kind⟩ := block.lead
  have near := lead.near
  have starts := block.starts 3 near
  rw [Bool.or_eq_true] at starts
  have other : u ≠ 62 ∧ u ≠ 124 ∧ u ≠ 58 ∧ u ≠ 45 ∧ u ≠ 61 := by
    rcases kind with rfl | rfl | rfl <;> decide
  have noLine : underline (Marked.line Y) = false := by
    obtain ⟨t, first, _⟩ := lead.line
    have line' : Lead i u (Marked.line Y) := ⟨near, ⟨_, first⟩, lead.shown⟩
    unfold underline
    rw [line'.within near, first, drop_left' (length_replicate ..)]
    simp [other]
  refine ⟨fun quoted table => ?_, setextLines_none noLine ?_, tableRows_none ?_,
    lead.single ⟨other.2.1, other.2.2.1⟩ (fun h => (other.2.2.2.1 h).elim), lead.noQuote other.1,
    lead.start.code⟩
  · rcases starts with h | h <;> simp [paragraphEnds, h]
  · rcases starts with h | h <;> simp [setextEnds, h]
  · rcases starts with h | h <;> simp [rowEnds, h]

/-- An item with this label can follow a paragraph. -/
def Interrupts (label : Text) : Prop := label.length = 1 ∨ ∃ p, label = [49, p]

theorem Entry.interrupts (entry : Entry i label Y) (one : Interrupts label) : listInterrupts Y = true := by
  obtain ⟨u, lead, _⟩ := entry.lead
  have near := entry.near
  obtain ⟨r, rfl, v, member, shown, _⟩ := entry.text
  unfold listInterrupts
  rw [lead.within near, drop_left' (length_replicate ..)]
  dsimp only
  rw [entry.valid.bullet, drop_left]
  have some : label ≠ [] := by obtain ⟨_, _, rfl, _⟩ := entry.valid.first; simp
  have starts : startsAtOne (label ++ 32 :: r) = true := by
    unfold startsAtOne
    rw [entry.valid.bullet]
    rcases one with h | ⟨p, rfl⟩
    · simp [h]
    · simp
  have text : ((32 :: r).dropWhile spaceTab).head?.any (· != 10) = true := by
    obtain ⟨c, d, eq⟩ := append_of_mem member
    have whole : r = c ++ v :: (d ++ rest r) := by
      conv => lhs; rw [← line_rest r, eq]
      simp
    have lines : ∀ w ∈ c, w ≠ 10 := fun w m => by
      have : w ∈ Marked.line r := by rw [eq]; exact mem_append_left _ m
      simpa using all_eq_true.mp all_takeWhile w this
    have lf : v ≠ 10 := by rintro rfl; revert shown; decide
    rw [dropWhile_cons_of_pos (by decide), whole]
    clear whole eq
    induction c with
    | nil => rw [nil_append, dropWhile_cons_of_neg (by simp [blank_tab shown])]; simpa using lf
    | cons w c ih =>
      rw [cons_append]
      cases pad : spaceTab w with
      | true => rw [dropWhile_cons_of_pos pad]; exact ih fun w m => lines w (mem_cons_of_mem _ m)
      | false =>
        rw [dropWhile_cons_of_neg (by simp [pad])]
        simpa using lines w mem_cons_self
  rw [starts, text]
  simp [spaceTab, HtmlGap.horizontal, some]

theorem Entry.halt (entry : Entry i label Y) (one : Interrupts label) : Halt Y := by
  obtain ⟨u, lead, quote⟩ := entry.lead
  have near := entry.near
  have item := entry.interrupts one
  have start := entry.listStart near
  obtain ⟨first, t, valid, _, _⟩ := entry.valid.first
  have head : ∃ t, Y = replicate i 32 ++ first :: t := by
    obtain ⟨r, eq, _⟩ := entry.text
    exact ⟨t ++ 32 :: r, by rw [eq, valid]; simp⟩
  have same : u = first := by
    obtain ⟨t, one⟩ := lead.text
    obtain ⟨t', two⟩ := head
    rw [one] at two
    exact (cons.inj (append_cancel_left two)).1
  subst same
  have other : u ≠ 124 ∧ u ≠ 58 ∧ u ≠ 61 := by
    rcases entry.valid with ⟨m, rfl, mark⟩ | ⟨ds, p, rfl, _, more, _, all⟩
    · obtain rfl : m = u := (cons.inj valid).1
      simp only [BlockCuts.bullet, Bool.or_eq_true, beq_iff_eq] at mark
      rcases mark with (rfl | rfl) | rfl <;> decide
    · obtain ⟨d, ds, rfl⟩ := exists_cons_of_ne_nil more
      obtain rfl : d = u := (cons.inj valid).1
      have := all d mem_cons_self
      refine ⟨?_, ?_, ?_⟩ <;> rintro rfl <;> revert this <;> decide
  -- After a hyphen stands a space.
  have dash : u = 45 → label = [45] := by
    rintro rfl
    rcases entry.valid with ⟨m, rfl, mark⟩ | ⟨ds, p, rfl, _, more, _, all⟩
    · rw [(cons.inj valid).1]
    · obtain ⟨d, ds, rfl⟩ := exists_cons_of_ne_nil more
      obtain rfl : d = 45 := (cons.inj valid).1
      exact absurd (all 45 mem_cons_self) (by decide)
  have noLine : underline (Marked.line Y) = false := by
    obtain ⟨r, text, v, member, shown, _⟩ := entry.text
    obtain ⟨t', first, whole⟩ := lead.line
    have line' : Lead i u (Marked.line Y) := ⟨near, ⟨_, first⟩, lead.shown⟩
    unfold underline
    rw [line'.within near, first, drop_left' (length_replicate ..)]
    by_cases d : u = 45
    · subst d
      have : t' = 32 :: r := by
        rw [text, dash rfl] at whole
        exact (cons.inj (append_cancel_left whole)).2.symm
      have inside : v ∈ Marked.line t' := by
        rw [this]; unfold Marked.line
        rw [takeWhile_cons_of_pos (by decide)]
        exact mem_cons_of_mem _ member
      have start : Marked.line t' = 32 :: Marked.line r := by
        rw [this]; unfold Marked.line; exact takeWhile_cons_of_pos (by decide)
      have no : blank ((45 :: Marked.line t').dropWhile (· == 45)) = false := by
        rw [dropWhile_cons_of_pos (by decide), start, dropWhile_cons_of_neg (by decide), ← start]
        exact all_eq_false.mpr ⟨v, inside, by simp [blank_tab shown]⟩
      simp only [head?_cons, Option.any_some, no, Bool.and_false]
    · simp [other, d]
  refine ⟨fun quoted table => ?_, setextLines_none noLine ?_, tableRows_none ?_, lead.single ⟨other.1, other.2.1⟩
    (fun h => ?_), lead.noQuote quote, lead.start.code⟩
  · cases quoted <;> simp [paragraphEnds, item, start]
  · simp [setextEnds, item]
  · simp [rowEnds, start]
  · obtain ⟨r, text, _⟩ := entry.text
    exact ⟨r, by rw [text, dash h]; rfl⟩

/-! ## The short texts of `Interrupt` -/

open Interrupt (indented atx headingLine fence item blockWitness itemWitness numberWitness)

theorem indented_split {test : Text → Bool} {w : Text} (h : indented test w = true) :
    ∃ i v, i ≤ 3 ∧ w = replicate i 32 ++ v ∧ v.head? ≠ some 32 ∧ test v = true := by
  simp only [indented, Bool.and_eq_true, decide_eq_true_eq] at h
  have pad : w.takeWhile Interrupt.blank = replicate (w.takeWhile Interrupt.blank).length 32 :=
    eq_replicate_iff.mpr ⟨rfl, fun v m => by
      have := all_eq_true.mp all_takeWhile v m
      simpa [Interrupt.blank] using this⟩
  refine ⟨_, w.dropWhile Interrupt.blank, h.1, ?_, ?_, h.2⟩
  · rw [← pad, takeWhile_append_dropWhile]
  · intro first
    have := head?_dropWhile_not Interrupt.blank w
    rw [first] at this
    simp [Interrupt.blank] at this

/-- The hashes of a heading and the unit after them. -/
theorem hashes {v : Text} {n : Nat} (size : (v.takeWhile (· == 35)).length = n) (some : 1 ≤ n) (most : n ≤ 6)
    {t : Text} (after : (v.drop n ++ t).head?.all blankUnit = true) (ends : v.drop n ≠ []) :
    ∃ r, v ++ t = 35 :: r ∧ (1 ≤ ((v ++ t).takeWhile (· == 35)).length &&
      ((v ++ t).takeWhile (· == 35)).length ≤ 6 &&
      breaks ((v ++ t).drop ((v ++ t).takeWhile (· == 35)).length)) = true := by
  have run : (v ++ t).takeWhile (· == 35) = v.takeWhile (· == 35) := by
    refine takeWhile_append_not fun all => ends ?_
    have : v.takeWhile (· == 35) = v := takeWhile_all all
    rw [← size, this, drop_length]
  have inside : n ≤ v.length := by rw [← size]; exact (takeWhile_prefix _).length_le
  refine ⟨(v ++ t).drop 1, ?_, ?_⟩
  · cases v with
    | nil => simp at size; omega
    | cons u v =>
      by_cases hash : u = 35
      · simp [hash]
      · rw [takeWhile_cons_of_neg (by simpa using hash)] at size
        simp at size; omega
  · rw [run, size, drop_append_of_le_length inside]
    unfold breaks
    rw [after]
    simp [some, most]

theorem Block.of_heading {v t : Text} (near : i ≤ 3) (h : atx v = true ∨ headingLine v = true) :
    Block i (replicate i 32 ++ (v ++ t)) := by
  obtain ⟨n, size, some, most, after, ends⟩ : ∃ n, (v.takeWhile (· == 35)).length = n ∧ 1 ≤ n ∧ n ≤ 6 ∧
      (v.drop n ++ t).head?.all blankUnit = true ∧ v.drop n ≠ [] := by
    refine ⟨_, rfl, ?_⟩
    rcases h with h | h
    · simp only [atx, Bool.and_eq_true, decide_eq_true_eq] at h
      refine ⟨h.1.1, h.1.2, ?_⟩
      have unit := h.2
      split at unit
      · rename_i u eq
        rw [eq]
        refine ⟨?_, by simp⟩
        simp only [contains_eq_mem, mem_cons, not_mem_nil, or_false, decide_eq_true_eq] at unit
        rcases unit with rfl | rfl | rfl <;> rfl
      · contradiction
    · simp only [headingLine, Bool.and_eq_true, decide_eq_true_eq] at h
      refine ⟨h.1.1, h.1.2, ?_⟩
      have unit := h.2
      split at unit
      · rename_i title parts
        have join := intercalate_splitOn (xs := v.drop (v.takeWhile (· == 35)).length) (10 : UInt16)
        rw [parts] at join
        have join : title ++ [10] = v.drop (v.takeWhile (· == 35)).length := by simpa using join
        rw [← join]
        refine ⟨?_, by simp⟩
        simp only [Bool.and_eq_true] at unit
        cases title with
        | nil => rfl
        | cons u title =>
          have := unit.1
          simp only [head?_cons, Option.all_some, contains_eq_mem, mem_cons, not_mem_nil, or_false,
            decide_eq_true_eq] at this
          rcases this with rfl | rfl <;> rfl
      · contradiction
  obtain ⟨r, first, test⟩ := hashes size some most after ends
  have lead : Lead i 35 (replicate i 32 ++ (v ++ t)) := ⟨near, ⟨r, by rw [first]⟩, rfl⟩
  refine ⟨⟨35, lead, .inl rfl⟩, fun most short => ?_⟩
  have : headingStart most (replicate i 32 ++ (v ++ t)) = true := by
    unfold headingStart
    rw [lead.within short, drop_left' (length_replicate ..)]
    exact test
  simp [this]

/-- A text that is one line with its LF. -/
theorem two_parts {v l : Text} (h : v.splitOn 10 = [l, []]) : v = l ++ [10] ∧ 10 ∉ l := by
  have join := intercalate_splitOn (xs := v) (10 : UInt16)
  rw [h] at join
  have join : l ++ [10] = v := by simpa using join
  refine ⟨join.symm, fun inside => ?_⟩
  obtain ⟨p, r, rfl⟩ := append_of_mem inside
  have size := congrArg length h
  rw [← join, append_assoc, cons_append, splitOn_append_cons_self, splitOn_append_cons_self] at size
  have one := length_pos_iff.mpr (splitOn_ne_nil (10 : UInt16) p)
  have two := length_pos_iff.mpr (splitOn_ne_nil (10 : UInt16) r)
  simp at size
  omega

theorem Block.of_fence {v t : Text} (near : i ≤ 3) (h : Interrupt.fence v = true) :
    Block i (replicate i 32 ++ (v ++ t)) := by
  unfold Interrupt.fence at h
  split at h
  · rename_i l parts
    obtain ⟨rfl, single⟩ := two_parts parts
    simp only [Bool.or_eq_true, Bool.and_eq_true, isPrefixOf_iff_prefix] at h
    obtain ⟨u, rest, first, kind⟩ : ∃ u r, l = u :: r ∧ (u = 96 ∨ u = 126) := by
      rcases h with ⟨r, rfl⟩ | ⟨⟨r, rfl⟩, _⟩
      · exact ⟨126, _, rfl, .inr rfl⟩
      · exact ⟨96, _, rfl, .inl rfl⟩
    have lead : Lead i u (replicate i 32 ++ (l ++ [10] ++ t)) :=
      ⟨near, ⟨rest ++ [10] ++ t, by rw [first]; simp⟩, by rcases kind with rfl | rfl <;> rfl⟩
    refine ⟨⟨u, lead, .inr kind⟩, fun most short => ?_⟩
    have : fenceStart most (replicate i 32 ++ (l ++ [10] ++ t)) = true := by
      unfold fenceStart
      rw [lead.within short, drop_left' (length_replicate ..), append_assoc]
      simp only [singleton_append, line_line single, Bool.or_eq_true, Bool.and_eq_true,
        isPrefixOf_iff_prefix]
      exact h.imp (·.trans (prefix_append ..)) (And.imp_left (·.trans (prefix_append ..)))
    rw [this, Bool.or_true]
  · contradiction

/-- A list item up to its first visible unit that is no mark of emphasis. -/
structure Mark (i : Nat) (label w : Text) : Prop where
  near : i ≤ 3
  valid : Label label
  text : ∃ r u, w = replicate i 32 ++ (label ++ 32 :: (r ++ [u])) ∧ (∀ v ∈ r, v = 32 ∨ v = 42 ∨ v = 95) ∧
    blankUnit u = false ∧ (label.length = 1 → u ∉ ([42, 45, 95] : Text))

theorem Mark.entry {w : Text} (mark : Mark i label w) (pre : w <+: Y) : Entry i label Y := by
  obtain ⟨t, rfl⟩ := pre
  obtain ⟨r, u, rfl, marks, shown, other⟩ := mark.text
  refine ⟨mark.near, mark.valid, r ++ [u] ++ t, by simp, u, ?_, shown, other⟩
  have single : ∀ v ∈ r ++ [u], (v != 10) = true := by
    intro v member
    simp only [bne_iff_ne]
    rintro rfl
    rcases mem_append.mp member with m | m
    · have := marks 10 m; revert this; decide
    · obtain rfl : 10 = u := by simpa using m
      revert shown; decide
  unfold Marked.line
  rw [takeWhile_append_of_pos single]
  simp

theorem space_shown {u : UInt16} (h : BlockCuts.space u = false) : blankUnit u = false := by
  cases b : blankUnit u with
  | false => rfl
  | true =>
    rcases blankUnit_cases b with tab | rfl
    · simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at tab
      rcases tab with rfl | rfl <;> revert h <;> decide
    · revert h; decide

theorem item_cases {v : Text} (h : Interrupt.item v = true) :
    (∃ p rest, v = 49 :: p :: rest ∧ BlockCuts.stop p = true ∧ Interrupt.body rest = true) ∨
      ∃ u rest, v = u :: rest ∧ BlockCuts.bullet u = true ∧ Interrupt.body rest = true := by
  unfold Interrupt.item at h
  split at h
  · rename_i p rest
    exact .inl ⟨p, rest, rfl, by simpa using h⟩
  · rename_i u rest _
    exact .inr ⟨u, rest, rfl, by simpa using h⟩
  · contradiction

theorem label_one {p : UInt16} (h : BlockCuts.stop p = true) : Label [49, p] := by
  refine .inr ⟨[49], p, rfl, h, by simp, by simp, fun d member => ?_⟩
  obtain rfl : d = 49 := by simpa using member
  decide

theorem dropWhile_snoc {p : UInt16 → Bool} {r : Text} {u : UInt16} (h : p u = false) :
    (r ++ [u]).dropWhile p = r.dropWhile p ++ [u] := by
  rw [dropWhile_append]
  cases r.dropWhile p <;> simp [h]

theorem Mark.of_item {w : Text} (h : itemWitness w = true) :
    ∃ i label, Mark i label w ∧ Interrupts label := by
  simp only [itemWitness, Bool.and_eq_true] at h
  obtain ⟨inner, last⟩ := h
  obtain ⟨i, v, near, rfl, _, test⟩ := indented_split inner
  obtain ⟨label, rest, rfl, valid, one, body⟩ : ∃ label rest, v = label ++ rest ∧ Label label ∧
      Interrupts label ∧ Interrupt.body rest = true := by
    rcases item_cases test with ⟨p, rest, rfl, stop, body⟩ | ⟨u, rest, rfl, mark, body⟩
    · exact ⟨[49, p], rest, by simp, label_one stop, .inr ⟨p, rfl⟩, body⟩
    · exact ⟨[u], rest, by simp, .inl ⟨u, rfl, mark⟩, .inl rfl, body⟩
  refine ⟨i, label, ⟨near, valid, ?_⟩, one⟩
  simp only [Interrupt.body, Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at body
  obtain ⟨⟨first, _⟩, marks⟩ := body
  cases rest with
  | nil => simp at first
  | cons v rest =>
    obtain rfl : v = 32 := by simpa using first
    obtain ⟨u, last, hit⟩ := Option.any_eq_true _ _ |>.mp last
    have some : rest ≠ [] := by
      rintro rfl
      have : (32 : UInt16) = u := by simpa [getLast?_append] using last
      subst this
      revert hit; decide
    obtain ⟨r, rfl⟩ : ∃ r, rest = r ++ [u] := by
      refine getLast?_eq_some_iff.mp ?_
      have : (replicate i (32 : UInt16) ++ (label ++ 32 :: rest)).getLast? = rest.getLast? := by
        rw [last_append _ (by simp), last_append _ (by simp)]
        obtain ⟨_, _, rfl⟩ := exists_cons_of_ne_nil some
        simp
      rw [← this]; exact last
    have other : BlockCuts.space u = false ∧ u ∉ ([124, 58, 42, 95, 61, 45] : Text) := by
      simpa only [Interrupt.delimiterUnit, Bool.not_eq_true', Bool.or_eq_false_iff, contains_eq_mem,
        decide_eq_false_iff_not] using hit
    have pad : Interrupt.blank u = false := by
      cases b : Interrupt.blank u with
      | false => rfl
      | true =>
        obtain rfl : u = 32 := by simpa [Interrupt.blank] using b
        exact absurd other.1 (by decide)
    refine ⟨r, u, rfl, fun v member => ?_, space_shown other.1, fun _ inside => other.2 ?_⟩
    · have run : ((32 :: (r ++ [u])).dropWhile Interrupt.blank).dropLast = r.dropWhile Interrupt.blank := by
        rw [dropWhile_cons_of_pos (by decide), dropWhile_snoc pad, dropLast_concat]
      rw [run] at marks
      rw [← takeWhile_append_dropWhile (p := Interrupt.blank) (l := r)] at member
      rcases mem_append.mp member with m | m
      · left
        simpa [Interrupt.blank] using all_eq_true.mp all_takeWhile v m
      · right
        simpa using all_eq_true.mp marks v m
    · simp only [mem_cons, not_mem_nil, or_false] at inside ⊢
      rcases inside with rfl | rfl | rfl <;> simp

theorem number_cases {t : Text} (h : (match t with
      | p :: 32 :: rest => BlockCuts.stop p && match rest.dropWhile Interrupt.blank with
        | [u] => !BlockCuts.space u
        | _ => false
      | _ => false) = true) :
    ∃ p rest u, t = p :: 32 :: rest ∧ BlockCuts.stop p = true ∧
      rest.dropWhile Interrupt.blank = [u] ∧ BlockCuts.space u = false := by
  split at h
  · rename_i p rest
    rw [Bool.and_eq_true] at h
    obtain ⟨stop, h⟩ := h
    split at h
    · rename_i u one
      exact ⟨p, rest, u, rfl, stop, one, by simpa using h⟩
    · contradiction
  · contradiction

theorem digits_label {s ds t : Text} {p : UInt16} (run : s.takeWhile digit = ds) (rest : s.drop ds.length = p :: t)
    (some : 1 ≤ ds.length) (most : ds.length ≤ 9) (stop : BlockCuts.stop p = true) :
    Label (ds ++ [p]) ∧ s = ds ++ [p] ++ t ∧ (ds ++ [p]).length ≠ 1 := by
  refine ⟨.inr ⟨ds, p, rfl, stop, length_pos_iff.mp some, most, fun d member => ?_⟩, ?_, fun one => ?_⟩
  · rw [← run] at member; exact all_eq_true.mp all_takeWhile d member
  · have := drop_prefix (takeWhile_prefix (l := s) digit)
    rw [run, rest] at this
    rw [append_assoc]; exact this.symm
  · simp only [length_append, length_cons, length_nil] at one; omega

theorem Mark.of_number {w : Text} (h : numberWitness w = true) :
    ∃ i label, Mark i label w ∧ label.length ≠ 1 := by
  obtain ⟨i, t, near, rfl, _, test⟩ := indented_split h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at test
  obtain ⟨⟨some, most⟩, test⟩ := test
  obtain ⟨p, rest, u, split, stop, one, hit⟩ := number_cases test
  obtain ⟨valid, eq, two⟩ := digits_label rfl split some most stop
  refine ⟨i, _, ⟨near, valid, rest.takeWhile Interrupt.blank, u, ?_, fun v member => .inl ?_, space_shown hit,
    fun no => (two no).elim⟩, two⟩
  · rw [← one, takeWhile_append_dropWhile]
    exact congrArg _ eq
  · simpa [Interrupt.blank] using all_eq_true.mp all_takeWhile v member

/-- The label of a list item ends like this. -/
def Ordered (ordered : Bool) (label : Text) : Prop :=
  ∃ p, label.getLast? = some p ∧ (if ordered then BlockCuts.stop p else BlockCuts.bullet p) = true

theorem text_cases {ordered : Bool} {t : Text} (h : (match t with
      | p :: 32 :: rest => (if ordered then BlockCuts.stop p else BlockCuts.bullet p) &&
          match rest.dropWhile (· == 32) with
          | u :: _ => !BlockCuts.space u && (ordered || !([42, 95, 45] : Text).contains u)
          | [] => false
      | _ => false) = true) :
    ∃ p rest u more, t = p :: 32 :: rest ∧
      (if ordered then BlockCuts.stop p else BlockCuts.bullet p) = true ∧
      rest.dropWhile (· == 32) = u :: more ∧ BlockCuts.space u = false ∧
      (ordered = false → u ∉ ([42, 45, 95] : Text)) := by
  split at h
  · rename_i p rest
    rw [Bool.and_eq_true] at h
    obtain ⟨stop, h⟩ := h
    split at h
    · rename_i u more one
      simp only [Bool.and_eq_true, Bool.not_eq_true', Bool.or_eq_true, contains_eq_mem,
        decide_eq_false_iff_not] at h
      refine ⟨p, rest, u, more, rfl, stop, one, h.1, fun no inside => ?_⟩
      have := h.2.resolve_left (by simp [no])
      simp only [mem_cons, not_mem_nil, or_false] at this inside
      exact this (by rcases inside with rfl | rfl | rfl <;> simp)
    · contradiction
  · contradiction

/-- `itemText` finds the short text too. -/
theorem Mark.of_text {ordered : Bool} {X : Text} (h : Cut.itemText ordered X = true) :
    ∃ i label w, w <+: X ∧ Mark i label w ∧ Ordered ordered label := by
  unfold Cut.itemText at h
  dsimp only at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨near, count⟩, test⟩ := h
  have pad : X.takeWhile (· == 32) = replicate (X.takeWhile (· == 32)).length 32 :=
    eq_replicate_iff.mpr ⟨rfl, fun v m => by simpa using all_eq_true.mp all_takeWhile v m⟩
  have split : X = replicate (X.takeWhile (· == 32)).length 32 ++ X.dropWhile (· == 32) := by
    rw [← pad, takeWhile_append_dropWhile]
  generalize (X.takeWhile (· == 32)).length = i at near split
  generalize X.dropWhile (· == 32) = s at count test split
  subst split
  obtain ⟨p, rest, u, more, eq, stop, one, shown, other⟩ := text_cases test
  have text : ∀ v ∈ rest.takeWhile (· == 32), v = 32 ∨ v = 42 ∨ v = 95 := fun v m =>
    .inl (by simpa using all_eq_true.mp all_takeWhile v m)
  have body : rest = rest.takeWhile (· == 32) ++ [u] ++ more := by
    rw [append_assoc, singleton_append, ← one, takeWhile_append_dropWhile]
  cases ordered with
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte] at eq stop
    refine ⟨i, [p], replicate i 32 ++ ([p] ++ 32 :: (rest.takeWhile (· == 32) ++ [u])), ?_,
      ⟨near, .inl ⟨p, rfl, stop⟩, _, u, rfl, text, space_shown shown, fun _ => other rfl⟩, p, rfl, stop⟩
    refine (prefix_append_right_inj _).mpr ⟨more, ?_⟩
    rw [eq]
    conv => rhs; rw [body]
    simp
  | true =>
    simp only [↓reduceIte, Bool.not_true, Bool.false_or] at eq stop count
    have whole := takeWhile_append_dropWhile (p := digit) (l := s)
    have size : s.length - (s.dropWhile digit).length = (s.takeWhile digit).length := by
      have := congrArg length whole
      rw [length_append] at this; omega
    have rest' : s.drop (s.takeWhile digit).length = p :: 32 :: rest := by
      refine append_cancel_left (as := s.takeWhile digit) ?_
      rw [drop_prefix (takeWhile_prefix digit), ← eq]
      exact whole.symm
    have count : 1 ≤ (s.takeWhile digit).length ∧ (s.takeWhile digit).length ≤ 9 := by
      rw [← size]
      rw [Bool.and_eq_true, decide_eq_true_eq, decide_eq_true_eq] at count
      exact count
    obtain ⟨valid, eq', two⟩ := digits_label rfl rest' count.1 count.2 stop
    refine ⟨i, _, replicate i 32 ++ ((s.takeWhile digit ++ [p]) ++ 32 :: (rest.takeWhile (· == 32) ++ [u])),
      ?_, ⟨near, valid, _, u, rfl, text, space_shown shown, fun no => (two no).elim⟩, p, by simp, stop⟩
    refine (prefix_append_right_inj _).mpr ⟨more, ?_⟩
    conv => rhs; rw [eq', body]
    simp

/-- This holds for every letter and every number of Unicode, and for other texts. -/
def letterLike (text : Text) : Bool :=
  text.head?.any fun u => !BlockCuts.space u && !([42, 45, 95] : Text).contains u

theorem letterLike_first {text : Text} (h : letterLike text = true) :
    ∃ u more, text = u :: more ∧ BlockCuts.space u = false ∧ u ∉ ([42, 45, 95] : Text) := by
  cases text with
  | nil => simp [letterLike] at h
  | cons u more =>
    simp only [letterLike, head?_cons, Option.any_some, Bool.and_eq_true, Bool.not_eq_true',
      contains_eq_mem, decide_eq_false_iff_not] at h
    exact ⟨u, more, rfl, h⟩

theorem label_of_marker {mark : Text} (h : ListEdit.validMarker mark = true) : Label mark := by
  unfold ListEdit.validMarker at h
  split at h
  · contradiction
  · rename_i u eq
    exact .inl ⟨u, by rw [← reverse_reverse mark, eq]; rfl, h⟩
  · rename_i p ds more eq
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    refine .inr ⟨ds.reverse, p, by rw [← reverse_reverse mark, eq]; simp, h.1.1, ?_, by simpa using h.1.2,
      fun d member => all_eq_true.mp h.2 d (mem_reverse.mp member)⟩
    intro none
    exact more (reverse_eq_nil_iff.mp none)

/-- The first letter of a list item or of strong text, after a blank line. -/
theorem head_cases {c : Text} (h : Cut.listHead letterLike c = true) :
    (∃ label w, w <+: c ∧ Mark 0 label w) ∨ ∃ u, [42, 42, u] <+: c := by
  simp only [Cut.listHead, any_eq_true] at h
  obtain ⟨n, _, h⟩ := h
  have pre := take_prefix n c
  generalize c.take n = text at h pre
  simp only [Cut.head, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at h
  rcases h.1.1 with ⟨raw, valid⟩ | strong
  · left
    simp only [ListEdit.Head.valid, Bool.and_eq_true] at valid
    obtain ⟨u, more, first, shown, other⟩ := letterLike_first valid.2
    have label := label_of_marker valid.1.1
    refine ⟨(ListEdit.read text).marker, (ListEdit.read text).marker ++ 32 ::
      ((if (ListEdit.read text).bold then [42, 42] else []) ++ [u]), ?_, by decide, label,
      _, u, rfl, fun v member => ?_, space_shown shown, fun _ => other⟩
    · refine IsPrefix.trans ⟨more, ?_⟩ pre
      conv => rhs; rw [← raw]
      simp [ListEdit.Head.raw, first]
    · split at member
      · right; left; simpa using member
      · simp at member
  · right
    simp only [Rewind.strong, Bool.and_eq_true, beq_iff_eq] at strong
    obtain ⟨u, more, first, _⟩ := letterLike_first strong.2
    refine ⟨u, IsPrefix.trans ?_ pre⟩
    have two : [42, 42] <+: text := by
      rw [strong.1.1]; exact prefix_append ..
    obtain ⟨r, rfl⟩ := two
    have : r = u :: more := by simpa using first
    exact ⟨more, by rw [this]; rfl⟩

end

end Incremental.Marked
