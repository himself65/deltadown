import Incremental.LastItem
import Incremental.Marked.ListRows
import Incremental.Marked.ProseLaws

/-!
# The lines of an item

Marked adds a line to an item if it has the indentation of its text. Tabs count up to the next
multiple of four. Here is what such a line does, and what stays of an item if its last line gets
longer.
-/
namespace Incremental.Marked
open List

theorem drop_pad (p : UInt16 → Bool) (l : Text) : l.drop (l.takeWhile p).length = l.dropWhile p := by
  have whole := takeWhile_append_dropWhile (p := p) (l := l)
  generalize l.takeWhile p = a at whole
  generalize l.dropWhile p = b at whole
  subst whole
  exact drop_left

theorem expandIndent_eq (c : Nat) (l : Text) :
    expandIndent c l = expandTabs c (l.takeWhile spaceTab) ++ l.dropWhile spaceTab := by
  unfold expandIndent
  dsimp only
  rw [drop_pad]

/-- The white space at the start of a line goes up to this column. -/
theorem expand_column (c : Nat) (l : Text) : c ≤ LastItem.column c l ∧
    expandIndent c l = spaces (LastItem.column c l - c) ++ l.dropWhile spaceTab := by
  rw [expandIndent_eq]
  induction l generalizing c with
  | nil => simp [LastItem.column, expandTabs, spaces]
  | cons u l ih =>
    unfold LastItem.column
    by_cases space : u = 32
    · subst space
      obtain ⟨le, eq⟩ := ih (c + 1)
      refine ⟨by simpa using Nat.le_of_succ_le le, ?_⟩
      rw [takeWhile_cons_of_pos (by decide), dropWhile_cons_of_pos (by decide),
        expandTabs_next _ (by decide) (by decide), cons_append, eq, ite_eq_left (by decide)]
      obtain ⟨k, known⟩ := Nat.exists_eq_add_of_le le
      rw [known, show c + 1 + k - (c + 1) = k by omega, show c + 1 + k - c = k + 1 by omega]
      rfl
    · by_cases tab : u = 9
      · subst tab
        obtain ⟨le, eq⟩ := ih (c + (4 - c % 4))
        refine ⟨by simpa using Nat.le_trans (Nat.le_add_right _ _) le, ?_⟩
        rw [takeWhile_cons_of_pos (by decide), dropWhile_cons_of_pos (by decide), expandTabs,
          ite_eq_left (by decide), append_assoc, eq, ite_eq_right (by decide), ite_eq_left (by decide),
          ← append_assoc]
        obtain ⟨k, known⟩ := Nat.exists_eq_add_of_le le
        rw [known, show c + (4 - c % 4) + k - (c + (4 - c % 4)) = k by omega,
          show c + (4 - c % 4) + k - c = (4 - c % 4) + k by omega]
        unfold spaces
        rw [← replicate_append_replicate]
      · have no : spaceTab u = false := by simp [HtmlGap.horizontal, space, tab]
        rw [takeWhile_cons_of_neg (by simp [no]), dropWhile_cons_of_neg (by simp [no])]
        simp [space, tab, expandTabs, spaces]

/-- Behind a unit that is not blank more text changes nothing. -/
theorem expand_more (c : Nat) {l : Text} (seen : blank l = false) (x : Text) :
    expandIndent c (l ++ x) = expandIndent c l ++ x ∧ LastItem.column c (l ++ x) = LastItem.column c l := by
  have no : ¬ ∀ u ∈ l, spaceTab u = true := fun all => by
    rw [show blank l = true from all_eq_true.mpr all] at seen; contradiction
  constructor
  · rw [expandIndent_eq, expandIndent_eq, takeWhile_append_not no, append_assoc]
    congr 1
    have whole := takeWhile_append_dropWhile (p := spaceTab) (l := l ++ x)
    rw [takeWhile_append_not no] at whole
    conv at whole => rhs; rw [← takeWhile_append_dropWhile (p := spaceTab) (l := l), append_assoc]
    exact append_cancel_left whole
  · clear seen
    induction l generalizing c with
    | nil => simp at no
    | cons u l ih =>
      rw [cons_append]
      unfold LastItem.column
      by_cases space : u = 32
      · simp only [space, beq_self_eq_true, ↓reduceIte]
        exact ih (c := c + 1) fun all => no fun v member => by
          rcases mem_cons.mp member with rfl | member
          · rw [space]; decide
          · exact all v member
      · by_cases tab : u = 9
        · simp only [tab, show ((9 : UInt16) == 32) = false by decide, Bool.false_eq_true, ↓reduceIte,
            beq_self_eq_true]
          exact ih (c := _) fun all => no fun v member => by
            rcases mem_cons.mp member with rfl | member
            · rw [tab]; decide
            · exact all v member
        · simp [space, tab]

/-- Without a tab the column is the number of spaces. -/
theorem column_indent (c : Nat) (l : Text) :
    (l.drop (indent l)).head? = some 9 ∨ LastItem.column c l = c + indent l := by
  induction l generalizing c with
  | nil => right; rfl
  | cons u l ih =>
    unfold LastItem.column
    by_cases space : u = 32
    · subst space
      have size : indent (32 :: l) = indent l + 1 := by simp [indent]
      rw [size, drop_succ_cons]
      rcases ih (c + 1) with tab | eq
      · exact .inl tab
      · right; simp only [beq_self_eq_true, ↓reduceIte]; rw [eq]; omega
    · have size : indent (u :: l) = 0 := by simp [indent, space]
      rw [size, drop_zero]
      by_cases tab : u = 9
      · left; rw [tab]; rfl
      · right; simp [space, tab]

/-! ## A line with the indentation of the text -/

/-- No block starts with a tab. -/
theorem stops_tab {shape : Shape} {l : Text} (h : (l.drop (indent l)).head? = some 9 ∨ l.drop (indent l) = []) :
    shape.stops l = false := by
  have no {test : Text → Bool} (tab : ∀ r, test (9 :: r) = false) (none : test [] = false) :
      within shape.most test l = false := by
    unfold within
    rcases h with first | empty
    · cases eq : l.drop (indent l) with
      | nil => rw [eq] at first; simp at first
      | cons u r =>
        rw [eq, head?_cons, Option.some.injEq] at first
        rw [first, tab, Bool.and_false]
    · rw [empty, none, Bool.and_false]
  have marker (r : Text) : bullet (9 :: r) = 0 := by
    simp [bullet, BlockCuts.bullet, HtmlOpener.digit]
  unfold Shape.stops listStart quoteStart fenceStart headingStart htmlStart hr
  rw [no (fun r => by rw [marker]; rfl) (by decide), no (fun _ => rfl) (by decide),
    no (fun _ => rfl) (by decide), no (fun _ => by simp) (by decide),
    no (fun _ => rfl) (by decide), no (fun _ => by simp) (by decide)]
  rfl

theorem stops_deep {shape : Shape} {l : Text} (width : 0 < shape.width)
    (deep : LastItem.deep shape.width l = true) : shape.stops l = false := by
  simp only [LastItem.deep, Bool.or_eq_true, decide_eq_true_eq] at deep
  rcases deep with white | far
  · refine stops_tab ?_
    cases eq : l.drop (indent l) with
    | nil => exact .inr rfl
    | cons u r =>
      left
      have member : u ∈ l := (drop_sublist (indent l) l).subset (by rw [eq]; simp)
      have white := all_eq_true.mp white u member
      have other := head?_dropWhile_not (· == 32) l
      rw [← drop_pad] at other
      unfold indent at eq
      rw [eq] at other
      simp only [LastItem.blank, Bool.or_eq_true, beq_iff_eq] at white
      simp only [head?_cons, beq_eq_false_iff_ne] at other
      rw [head?_cons, white.resolve_left other]
  · rcases column_indent 0 l with tab | eq
    · exact stops_tab (.inl tab)
    · exact stops_far (by unfold Shape.most; omega)

theorem blank_eq (l : Text) : l.all LastItem.blank = blank l := rfl

/-- Where the text of a line starts. -/
theorem search_column {l : Text} (seen : blank l = false) :
    search (expandIndent 0 l) = LastItem.column 0 l := by
  rw [(expand_column 0 l).2, Nat.sub_zero]
  have whole := takeWhile_append_dropWhile (p := spaceTab) (l := l)
  cases eq : l.dropWhile spaceTab with
  | nil =>
    rw [eq, append_nil] at whole
    have : blank l = true := by
      refine all_eq_true.mpr fun u member => ?_
      rw [← whole] at member
      exact all_eq_true.mp all_takeWhile u member
    rw [this] at seen; contradiction
  | cons u r =>
    have other := head?_dropWhile_not spaceTab l
    rw [eq, head?_cons] at other
    have space : u ≠ 32 := by rintro rfl; exact absurd other (by decide)
    have size : indent (spaces (LastItem.column 0 l) ++ u :: r) = LastItem.column 0 l := indent_spaces' space
    unfold search
    rw [size]
    have : LastItem.column 0 l ≠ (spaces (LastItem.column 0 l) ++ u :: r).length := by simp [spaces]
    rw [ite_eq_right (by simpa using this)]

/-- A line with the indentation of the text goes into the item. So does a blank one. -/
theorem next_inner {shape : Shape} {opens : CanContinue} {s : Loop}
    {l : Text} (width : 0 < shape.width) (deep : LastItem.deep shape.width l = true) :
    Loop.next shape opens s l = ({ s with
      contents := s.contents ++ 10 :: (expandIndent 0 l).drop shape.width, isLazy := false
      blank := blank l, line := (expandIndent 0 l).drop shape.width }, true) := by
  have take : (decide (shape.width ≤ search (expandIndent 0 l)) || blank l) = true := by
    cases h : blank l with
    | true => simp
    | false =>
      simp only [LastItem.deep, blank_eq, h, Bool.false_or, decide_eq_true_eq] at deep
      rw [search_column h]
      simp [deep]
  unfold Loop.next
  rw [stops_deep width deep]
  dsimp only
  rw [take]
  rfl

/-! ## Lines that look like a delimiter row -/

private def cellUnit (u : UInt16) : Bool := spaceTab u || u == 45 || u == 58 || u == 124

theorem delimiterCell_units {s r : Text} (h : delimiterCell s = some r) :
    ∃ p, s = p ++ r ∧ ∀ u ∈ p, cellUnit u = true := by
  have colon (s : Text) : ∃ p, s = p ++ (if s.head? == some 58 then s.drop 1 else s) ∧ ∀ u ∈ p, cellUnit u = true := by
    cases s with
    | nil => exact ⟨[], rfl, by simp⟩
    | cons u s =>
      by_cases h : u = 58
      · subst h; exact ⟨[58], rfl, by simp [cellUnit]⟩
      · exact ⟨[], by simp [h], by simp⟩
  have run (p : UInt16 → Bool) (units : ∀ u, p u = true → cellUnit u = true) (s : Text) :
      ∃ a, s = a ++ s.dropWhile p ∧ ∀ u ∈ a, cellUnit u = true :=
    ⟨s.takeWhile p, takeWhile_append_dropWhile.symm, fun u member => units u (all_eq_true.mp all_takeWhile u member)⟩
  unfold delimiterCell at h
  dsimp only at h
  obtain ⟨a, one, first⟩ := colon s
  generalize (if s.head? == some 58 then s.drop 1 else s) = s₁ at h one
  split at h
  · contradiction
  obtain ⟨b, two, second⟩ := run (· == 45) (by simp [cellUnit]) s₁
  generalize s₁.dropWhile (· == 45) = s₂ at h two
  obtain ⟨c, three, third⟩ := colon s₂
  generalize (if s₂.head? == some 58 then s₂.drop 1 else s₂) = s₃ at h three
  obtain ⟨d, four, fourth⟩ := run spaceTab (fun u h => by simp [cellUnit, h]) s₃
  obtain rfl := Option.some.inj h
  refine ⟨a ++ b ++ c ++ d, by rw [one, two, three]; conv => lhs; rw [four]
                               simp, fun u member => ?_⟩
  simp only [mem_append] at member
  rcases member with ((member | member) | member) | member
  · exact first u member
  · exact second u member
  · exact third u member
  · exact fourth u member

theorem delimiterCells_units {n : Nat} {s : Text} (h : delimiterCells n s = true) : ∀ u ∈ s, cellUnit u = true := by
  induction n generalizing s with
  | zero => cases s with
    | nil => simp
    | cons u s => simp [delimiterCells] at h
  | succ n ih => cases s with
    | nil => simp
    | cons u s =>
      unfold delimiterCells at h
      simp only [Bool.and_eq_true, beq_iff_eq, Bool.or_eq_true] at h
      obtain ⟨rfl, h⟩ := h
      have whole := takeWhile_append_dropWhile (p := spaceTab) (l := s)
      have pad : ∀ u ∈ s.takeWhile spaceTab, cellUnit u = true := fun u member => by
        have := all_eq_true.mp all_takeWhile u member
        simp [cellUnit, this]
      have later : ∀ u ∈ s.dropWhile spaceTab, cellUnit u = true := by
        rcases h with none | some
        · rw [isEmpty_iff.mp none]; simp
        · obtain ⟨r, cell, more⟩ := (Option.any_eq_true ..).mp some
          obtain ⟨p, eq, units⟩ := delimiterCell_units cell
          rw [eq]
          intro u member
          rcases mem_append.mp member with member | member
          · exact units u member
          · exact ih more u member
      intro u member
      rcases mem_cons.mp member with rfl | member
      · decide
      · rw [← whole] at member
        rcases mem_append.mp member with member | member
        · exact pad u member
        · exact later u member

theorem delimiter_units {s : Text} (h : delimiter s = true) : ∀ u ∈ s, cellUnit u = true := by
  unfold delimiter at h
  simp only [Bool.and_eq_true] at h
  obtain ⟨r, cell, more⟩ := (Option.any_eq_true ..).mp h.2
  obtain ⟨p, eq, units⟩ := delimiterCell_units cell
  have rest : ∀ u ∈ (if s.head? == some 124 then (s.drop 1).dropWhile spaceTab else s), cellUnit u = true := by
    rw [eq]
    intro u member
    rcases mem_append.mp member with member | member
    · exact units u member
    · exact delimiterCells_units more u member
  cases s with
  | nil => simp
  | cons v s =>
    by_cases pipe : v = 124
    · subst pipe
      simp only [head?_cons, beq_self_eq_true, ↓reduceIte, drop_succ_cons, drop_zero] at rest
      intro u member
      rcases mem_cons.mp member with rfl | member
      · decide
      · rw [← takeWhile_append_dropWhile (p := spaceTab) (l := s)] at member
        rcases mem_append.mp member with member | member
        · have := all_eq_true.mp all_takeWhile u member
          simp [cellUnit, this]
        · exact rest u member
    · simpa [pipe] using rest

private def markUnit (u : UInt16) : Bool :=
  spaceTab u || digit u || BlockCuts.bullet u || BlockCuts.stop u || u == 62

theorem bullet_units (s : Text) : ∀ u ∈ s.take (bullet s), markUnit u = true := by
  intro u member
  by_cases none : bullet s = 0
  · rw [none] at member; simp at member
  · obtain ⟨label, rest, eq, valid⟩ := bullet_label none
    rw [eq, valid.bullet, take_left] at member
    rcases valid with ⟨v, rfl, hit⟩ | ⟨ds, p, rfl, hit, _, _, all⟩
    · obtain rfl := mem_singleton.mp member; simp [markUnit, hit]
    · rcases mem_append.mp member with member | member
      · simp [markUnit, all u member]
      · obtain rfl := mem_singleton.mp member; simp [markUnit, hit]

theorem dropContainers_units (n : Nat) (s : Text) :
    ∃ p, s = p ++ dropContainers n s ∧ ∀ u ∈ p, markUnit u = true := by
  induction n generalizing s with
  | zero => exact ⟨[], rfl, by simp⟩
  | succ n ih =>
    unfold dropContainers
    dsimp only
    have pad : s = s.take (indent s) ++ s.drop (indent s) := (take_append_drop _ _).symm
    have white : ∀ u ∈ s.take (indent s), markUnit u = true := by
      have : s.take (indent s) = s.takeWhile (· == 32) := (prefix_iff_eq_take.mp (takeWhile_prefix _)).symm
      rw [this]
      intro u member
      have := all_eq_true.mp all_takeWhile u member
      simp only [beq_iff_eq] at this
      subst this; decide
    generalize s.drop (indent s) = t at pad
    split
    · exact ⟨[], rfl, by simp⟩
    · split
      · rename_i quote
        obtain ⟨r, rfl⟩ : ∃ r, t = 62 :: r := by
          cases t with
          | nil => simp at quote
          | cons u r => exact ⟨r, by rw [show u = 62 by simpa using quote]⟩
        simp only [drop_succ_cons, drop_zero]
        split
        · rename_i blank
          obtain ⟨v, r', rfl⟩ : ∃ v r', r = v :: r' := by
            cases r with
            | nil => simp at blank
            | cons v r' => exact ⟨v, r', rfl⟩
          obtain ⟨p, eq, units⟩ := ih r'
          refine ⟨s.take (indent s) ++ 62 :: v :: p, ?_, fun u member => ?_⟩
          · conv => lhs; rw [pad, eq]
            simp
          · rcases mem_append.mp member with member | member
            · exact white u member
            · simp only [mem_cons] at member
              rcases member with rfl | rfl | member
              · decide
              · have : spaceTab u = true := by simpa using blank
                simp [markUnit, this]
              · exact units u member
        · obtain ⟨p, eq, units⟩ := ih r
          refine ⟨s.take (indent s) ++ 62 :: p, ?_, fun u member => ?_⟩
          · conv => lhs; rw [pad, eq]
            simp
          · rcases mem_append.mp member with member | member
            · exact white u member
            · rcases mem_cons.mp member with rfl | member
              · decide
              · exact units u member
      · split
        · obtain ⟨p, eq, units⟩ := ih ((t.drop (bullet t)).dropWhile spaceTab)
          refine ⟨s.take (indent s) ++ t.take (bullet t) ++ (t.drop (bullet t)).takeWhile spaceTab ++ p, ?_,
            fun u member => ?_⟩
          · conv => lhs; rw [pad, ← take_append_drop (bullet t) t,
              ← takeWhile_append_dropWhile (p := spaceTab) (l := t.drop (bullet t)), eq]
            simp
          · simp only [mem_append] at member
            rcases member with ((member | member) | member) | member
            · exact white u member
            · exact bullet_units t u member
            · have := all_eq_true.mp all_takeWhile u member
              simp [markUnit, this]
            · exact units u member
        · exact ⟨[], rfl, by simp⟩

/-- `delimiterRow` of Marked, behind white space and markers. -/
theorem row_like {p l : Text} (marks : ∀ u ∈ p, markUnit u = true ∨ white u = true) (row : delimiterRow l = true) :
    LastItem.rowLike (p ++ l) = true := by
  unfold delimiterRow at row
  simp only [Bool.and_eq_true] at row
  have units := delimiter_units row.2
  have whole := takeWhile_append_dropWhile (p := spaceTab) (l := l)
  have cells : ∀ u ∈ l, cellUnit u = true := by
    intro u member
    rw [← whole] at member
    rcases mem_append.mp member with member | member
    · simp [cellUnit, all_eq_true.mp all_takeWhile u member]
    · exact units u member
  have space {u : UInt16} (h : spaceTab u = true) : BlockCuts.space u = true := by
    simp only [HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at h
    rcases h with rfl | rfl <;> decide
  have skip : ∀ u ∈ p, LastItem.leads u = true := by
    intro u member
    unfold LastItem.leads
    rcases marks u member with mark | pad
    · simp only [markUnit, Bool.or_eq_true] at mark
      rcases mark with (((tab | one) | two) | three) | four
      · simp [space tab]
      · simp [show BlockCuts.digit u = true from one]
      · simp [two]
      · simp [three]
      · simp [four]
    · simp [show BlockCuts.space u = true from pad]
  -- In a delimiter row only white space and hyphens lead.
  have same : l.dropWhile LastItem.leads = l.dropWhile fun u => u == 45 || spaceTab u := by
    clear row units whole
    induction l with
    | nil => rfl
    | cons u l ih =>
      have here : LastItem.leads u = (u == 45 || spaceTab u) := by
        have cell := cells u mem_cons_self
        simp only [cellUnit, Bool.or_eq_true, beq_iff_eq] at cell
        rcases cell with ((tab | rfl) | rfl) | rfl
        · simp [LastItem.leads, space tab, tab]
        all_goals decide
      rw [dropWhile_cons, dropWhile_cons, here, ih fun u member => cells u (mem_cons_of_mem _ member)]
  unfold LastItem.rowLike
  rw [dropWhile_append_of_pos skip, same, Bool.and_eq_true]
  refine ⟨by simpa [Bool.or_comm] using row.1, all_eq_true.mpr fun u member => ?_⟩
  have cell := cells u ((dropWhile_sublist _).subset member)
  simp only [cellUnit, Bool.or_eq_true, beq_iff_eq] at cell
  rcases cell with ((tab | rfl) | rfl) | rfl
  · simp only [LastItem.blank, show (u == 32 || u == 9) = true from tab, Bool.true_or]
  all_goals decide

/-- Spaces at the end of a line change nothing. -/
theorem row_spaces (l : Text) (k : Nat) : LastItem.rowLike (l ++ spaces k) = LastItem.rowLike l := by
  have pad : (spaces k).dropWhile LastItem.leads = [] := by
    have := dropWhile_append_of_pos (p := LastItem.leads) (l₁ := spaces k) (l₂ := []) fun u inside => by
      rw [eq_of_mem_replicate inside]; decide
    rwa [append_nil] at this
  have cells : ((spaces k).all fun u => LastItem.blank u || u == 45 || u == 124 || u == 58) = true :=
    all_eq_true.mpr fun u inside => by rw [eq_of_mem_replicate inside]; decide
  unfold LastItem.rowLike
  rw [dropWhile_append, pad]
  cases l.dropWhile LastItem.leads with
  | nil => rfl
  | cons u r => simp [cells]

theorem row_plain {l : Text} (h : LastItem.rowLike l = false) : delimiterRow l = false :=
  Bool.eq_false_iff.mpr fun row => by
    have := row_like (p := []) (by simp) row
    rw [nil_append, h] at this; contradiction

theorem row_behind {l : Text} (h : LastItem.rowLike l = false) (n : Nat) :
    delimiterRow (dropContainers n (trimStart white l)) = false :=
  Bool.eq_false_iff.mpr fun row => by
    obtain ⟨p, eq, marks⟩ := dropContainers_units n (trimStart white l)
    have := row_like (p := l.takeWhile white ++ p) (fun u member => by
      rcases mem_append.mp member with member | member
      · exact .inr (all_eq_true.mp all_takeWhile u member)
      · exact .inl (marks u member)) row
    rw [append_assoc, ← eq, trimStart, takeWhile_append_dropWhile, h] at this
    contradiction

/-! ## The lines of a text -/

theorem lines_cons {l : Text} (single : 10 ∉ l) (x : Text) : lines (l ++ 10 :: x) = l :: lines x :=
  splitOn_append_cons_self_of_not_mem single _

theorem lines_whole {l : Text} (single : 10 ∉ l) : lines l = [l] := splitOn_eq_singleton single

theorem mem_lines {s l : Text} (member : l ∈ lines s) {u : UInt16} (inside : u ∈ l) : u ∈ s := by
  have := unlines_mem member inside
  rwa [unlines_lines] at this

/-- Spaces and blank lines below a text only make its last line longer. -/
theorem lines_blanks {text z : Text} (blanks : ∀ u ∈ z, u = 32 ∨ u = 10) {l : Text} (member : l ∈ lines (text ++ z)) :
    (∃ m ∈ lines text, ∃ k, l = m ++ spaces k) ∨ ∃ k, l = spaces k := by
  have only {s : Text} (single : 10 ∉ s) (h : ∀ u ∈ s, u = 32 ∨ u = 10) : s = spaces s.length :=
    eq_replicate_iff.mpr ⟨rfl, fun u member => (h u member).resolve_right fun lf => single (lf ▸ member)⟩
  have below {b : Text} (h : ∀ u ∈ b, u = 32 ∨ u = 10) {l : Text} (member : l ∈ lines b) : l = spaces l.length :=
    only (lines_single l member) fun u inside => h u (mem_lines member inside)
  generalize size : text.length = n
  induction n using Nat.strongRecOn generalizing text with
  | ind n ih =>
    by_cases has : 10 ∈ text
    · obtain ⟨a, b, rfl, single⟩ := first_line has
      rw [append_assoc, cons_append, lines_cons single] at member
      rw [lines_cons single]
      rcases mem_cons.mp member with rfl | member
      · exact .inl ⟨_, mem_cons_self, 0, by simp [spaces]⟩
      · refine (ih b.length (by simp at size; omega) member rfl).imp_left ?_
        rintro ⟨m, known, k, eq⟩
        exact ⟨m, mem_cons_of_mem _ known, k, eq⟩
    · rw [lines_whole has]
      by_cases more : 10 ∈ z
      · obtain ⟨a, b, rfl, single⟩ := first_line more
        have both : 10 ∉ text ++ a := by simp [has, single]
        rw [← append_assoc, lines_cons both] at member
        rcases mem_cons.mp member with rfl | member
        · exact .inl ⟨text, mem_cons_self, a.length, by
            conv => lhs; rw [only single fun u inside => blanks u (by simp [inside])]⟩
        · exact .inr ⟨_, below (fun u inside => blanks u (by simp [inside])) member⟩
      · have both : 10 ∉ text ++ z := by simp [has, more]
        rw [lines_whole both, mem_singleton] at member
        exact .inl ⟨text, mem_cons_self, z.length, by rw [member]; conv => lhs; rw [only more blanks]⟩

/-- No table in a quiet text has a tab. -/
theorem quiet_table {text z : Text} (blanks : ∀ u ∈ z, u = 32 ∨ u = 10)
    (quiet : (!text.contains 9 || (LastItem.lines text).all (!LastItem.rowLike ·)) = true) :
    hasTabbedTable (text ++ z) = false := by
  unfold hasTabbedTable
  simp only [Bool.or_eq_true, Bool.not_eq_true'] at quiet
  rcases quiet with tab | calm
  · have : (text ++ z).contains 9 = false := by
      simp only [contains_eq_mem, mem_append, decide_eq_false_iff_not, not_or] at tab ⊢
      exact ⟨tab, fun member => by rcases blanks 9 member with h | h <;> revert h <;> decide⟩
    rw [this]; rfl
  · rw [Bool.and_eq_false_iff]
    right
    refine any_eq_false.mpr fun l member => ?_
    have calm : LastItem.rowLike l = false := by
      rcases lines_blanks blanks member with ⟨m, known, k, rfl⟩ | ⟨k, rfl⟩
      · simpa [row_spaces] using all_eq_true.mp calm m known
      · exact row_spaces [] k
    rw [row_behind calm]; simp

/-! ## The scan over the lines of an item -/

section
variable {shape : Shape} {opens : CanContinue}

/-- Only a lazy line can be a delimiter row that stays text. -/
theorem next_rows {s : Loop} {l : Text} (width : 0 < shape.width) (more : (Loop.next shape opens s l).2 = true)
    (calm : (LastItem.deep shape.width l || !LastItem.rowLike l) = true) :
    (Loop.next shape opens s l).1.rows = s.rows ∧ (Loop.next shape opens s l).1.ended = s.ended := by
  by_cases deep : LastItem.deep shape.width l = true
  · rw [next_inner width deep]; exact ⟨rfl, rfl⟩
  · have row : delimiterRow l = false := row_plain (by simpa [deep] using calm)
    let same (r : Loop × Bool) : Prop := r.2 = true → r.1.rows = s.rows ∧ r.1.ended = s.ended
    have no (t : Loop) : same (t, false) := fun h => by simp at h
    suffices same (Loop.next shape opens s l) from this more
    unfold Loop.next
    rw [row]
    dsimp only
    refine iteInduction (fun _ => no _) fun _ => iteInduction (fun _ _ => ⟨rfl, rfl⟩) fun _ =>
      iteInduction (fun _ => no _) fun _ => iteInduction (fun _ => no _) fun _ =>
      iteInduction (fun _ => no _) fun _ => iteInduction (fun _ => no _) fun _ _ => ⟨rfl, rfl⟩

theorem scan_calm (width : 0 < shape.width) {src : Text} {s t : Loop}
    (scan : scanLines (Loop.next shape opens) s src = (t, []))
    (calm : ∀ l ∈ lines src, (LastItem.deep shape.width l || !LastItem.rowLike l) = true) :
    t.rows = s.rows ∧ t.ended = s.ended := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing src s with
  | ind n ih =>
    have single := line_single src
    have whole := line_rest src
    by_cases none : src = []
    · rw [none, scanLines, ite_eq_left rfl] at scan
      obtain rfl := (Prod.mk.inj scan).1
      exact ⟨rfl, rfl⟩
    rcases rest_cases src with last | ⟨x, eq⟩
    · rw [last, append_nil] at whole
      rw [whole] at single
      have here := next_rows (opens := opens) (s := s) (l := src) width
      rw [scanLines, ite_eq_right none, last, whole] at scan
      generalize Loop.next shape opens s src = r at scan here
      obtain ⟨r, more⟩ := r
      dsimp only at scan here
      cases more with
      | false => simp [none] at scan
      | true =>
        obtain rfl : r = t := by simpa using scan
        exact here rfl (calm src (by rw [lines_whole single]; simp))
    · rw [eq] at whole
      generalize line src = l at single whole
      subst whole
      rw [lines_cons single] at calm
      have here := next_rows (opens := opens) (s := s) (l := l) width
      rw [scanLines_cons _ _ single] at scan
      generalize Loop.next shape opens s l = r at scan here
      obtain ⟨r, more⟩ := r
      dsimp only at scan here
      cases more with
      | false => simp at scan
      | true =>
        have scan : scanLines (Loop.next shape opens) r x = (t, []) := by simpa using scan
        have ⟨one, two⟩ := ih x.length (by simp at size; omega) scan
          (fun l member => calm l (mem_cons_of_mem _ member)) rfl
        have ⟨one', two'⟩ := here rfl (calm l mem_cons_self)
        exact ⟨one.trans one', two.trans two'⟩

end

/-- The state before the last line of a text. -/
theorem scanLines_last {σ : Type} {step : σ → Text → σ × Bool} {a l : Text} {s t : σ} (rows : Rows a)
    (single : 10 ∉ l) (some : l ≠ []) (scan : scanLines step s (a ++ l) = (t, [])) :
    ∃ r, step r l = (t, true) ∧ ∀ y, scanLines step s (a ++ y) = scanLines step r y := by
  rcases scanLines_rows step rows s with ⟨r, p, b, _, _, _, more, all⟩ | ⟨r, all, _⟩
  · rw [all] at scan
    have := (Prod.mk.inj scan).2
    simp [more] at this
  · refine ⟨r, ?_, all⟩
    rw [all, scanLines, ite_eq_right some, (line_whole single).1, (line_whole single).2] at scan
    generalize step r l = q at scan
    obtain ⟨q, more⟩ := q
    cases more with
    | false => simp [some] at scan
    | true => simpa using scan

end Incremental.Marked
