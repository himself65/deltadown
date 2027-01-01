import Incremental.Marked.Took

/-!
# Lines that stop every scan

Paragraphs, headings with an underline, tables and quotes go on over the lines below
them. A blank line stops all of them, and so does a line that starts a block. If there
is such a line before a cut or just behind it, then the rule reads the same for every
text that has one there.
-/
namespace Incremental.Marked
open List

/-- What can follow a cut: nothing, or at most three spaces and a visible unit. -/
def Start (Z : Text) : Prop :=
  Z = [] ∨ indent Z ≤ 3 ∧ (Z.drop (indent Z)).head?.any (fun u => !blankUnit u) = true

/-- The text after the cut stops every scan. -/
structure Halt (Z : Text) : Prop where
  prose : ∀ quoted table, paragraphEnds quoted table Z = true
  heading : setextLines (10 :: Z) = none
  rows : tableRows Z = []
  second : delimited Z = false
  quote : quoteStart 3 Z = false
  text : codeStart Z = false

/-- This line stops every scan too: a blank one, a rule, a heading or the start of a fence. -/
def wall (m : Text) : Bool :=
  blank m || hr 3 (m ++ [10]) || headingStart 3 (m ++ [10]) || fenceStart 3 (m ++ [10])

structure Wall (m : Text) : Prop where
  prose : ∀ quoted, paragraphEnds quoted false (m ++ [10]) = true
  heading : setextEnds (m ++ [10]) = true
  rows : rowEnds (m ++ [10]) = true
  quote : quoteStart 3 (m ++ [10]) = false
  text : codeStart (m ++ [10]) = false ∨ blank m = true

/-- What a rule within three spaces finds at its first unit. -/
theorem within_head {most : Nat} {test : Text → Bool} {s : Text} {p : UInt16 → Prop}
    (h : within most test s = true) (first : ∀ t, test t = true → ∃ u, t.head? = some u ∧ p u) :
    indent s ≤ most ∧ ∃ u, (s.drop (indent s)).head? = some u ∧ p u := by
  simp only [within, Bool.and_eq_true, decide_eq_true_eq] at h
  exact ⟨h.1, first _ h.2⟩

theorem hr_head {most : Nat} {s : Text} (h : hr most s = true) :
    indent s ≤ most ∧ ∃ u, (s.drop (indent s)).head? = some u ∧ (u = 45 ∨ u = 95 ∨ u = 42) :=
  within_head h fun t ok => by
    cases t with
    | nil => simp at ok
    | cons u t =>
      simp only [head?_cons, Option.any_some, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at ok
      exact ⟨u, rfl, by rcases ok.1.1 with (h | h) | h <;> simp [h]⟩

theorem heading_head {most : Nat} {s : Text} (h : headingStart most s = true) :
    indent s ≤ most ∧ ∃ u, (s.drop (indent s)).head? = some u ∧ u = 35 :=
  within_head h fun t ok => by
    cases t with
    | nil => simp at ok
    | cons u t =>
      by_cases hash : u = 35
      · exact ⟨u, rfl, hash⟩
      · simp [hash] at ok

theorem fence_head {most : Nat} {s : Text} (h : fenceStart most s = true) :
    indent s ≤ most ∧ ∃ u, (s.drop (indent s)).head? = some u ∧ (u = 126 ∨ u = 96) :=
  within_head h fun t ok => by
    simp only [Bool.or_eq_true, Bool.and_eq_true, isPrefixOf_iff_prefix] at ok
    rcases ok with ⟨r, rfl⟩ | ⟨⟨r, rfl⟩, _⟩
    · exact ⟨126, rfl, .inl rfl⟩
    · exact ⟨96, rfl, .inr rfl⟩

theorem not_quote {s : Text} {u : UInt16} (h : (s.drop (indent s)).head? = some u) (other : u ≠ 62) :
    quoteStart 3 s = false := by
  simp [quoteStart, within, h, other]

theorem not_code {s : Text} {u : UInt16} (near : indent s ≤ 3)
    (h : (s.drop (indent s)).head? = some u) (other : u ≠ 9) : codeStart s = false := by
  simp only [codeStart, h, Bool.or_eq_false_iff, decide_eq_false_iff_not, beq_eq_false_iff_ne, ne_eq,
    Option.some.injEq]
  exact ⟨by omega, other⟩

theorem wall_facts {m : Text} (h : wall m = true) : Wall m := by
  simp only [wall, Bool.or_eq_true] at h
  rcases h with ((h | h) | h) | h
  · have pad : blank (line (m ++ [10])) = true ∧ (rest (m ++ [10])).isEmpty = false :=
      ⟨all_eq_true.mpr fun u member => by
        have := (line_prefix (m ++ [10])).subset member
        have lf : u ≠ 10 := by simpa using all_eq_true.mp all_takeWhile u member
        exact all_eq_true.mp h u (by simpa [lf] using this), rest_isEmpty_line⟩
    refine ⟨fun quoted => ?_, ?_, ?_, ?_, .inr h⟩
    · simp [paragraphEnds, pad]
    · simp [setextEnds, pad]
    · simp [rowEnds, pad]
    · rw [Bool.eq_false_iff]
      intro quote
      obtain ⟨_, u, first, rfl⟩ := within_head (p := (· = 62)) quote fun t ok =>
        ⟨62, by simpa using ok, rfl⟩
      have member := mem_of_mem_drop (mem_of_mem_head? first)
      have := all_eq_true.mp h 62 (by simpa using member)
      simp [spaceTab, HtmlGap.horizontal] at this
  · obtain ⟨near, u, first, kind⟩ := hr_head h
    refine ⟨fun quoted => by simp [paragraphEnds, h], by simp [setextEnds, h], by simp [rowEnds, h],
      not_quote first ?_, .inl (not_code near first ?_)⟩ <;> rcases kind with rfl | rfl | rfl <;> decide
  · obtain ⟨near, u, first, rfl⟩ := heading_head h
    exact ⟨fun quoted => by simp [paragraphEnds, h], by simp [setextEnds, h], by simp [rowEnds, h],
      not_quote first (by decide), .inl (not_code near first (by decide))⟩
  · obtain ⟨near, u, first, kind⟩ := fence_head h
    refine ⟨fun quoted => by simp [paragraphEnds, h], by simp [setextEnds, h], by simp [rowEnds, h],
      not_quote first ?_, .inl (not_code near first ?_)⟩ <;> rcases kind with rfl | rfl <;> decide

/-- A scan that starts at these lines does not get behind the cut, whether `X` or `Z`
stands there. -/
inductive Halts (X Z : Text) : Text → Prop
  | cut (x : Halt X) (z : Halt Z) : Halts X Z []
  | wall {m a : Text} (single : 10 ∉ m) (stop : wall m = true) (rows : Rows a) :
      Halts X Z (m ++ 10 :: a)
  | more {l a : Text} (single : 10 ∉ l) (later : Halts X Z a) : Halts X Z (l ++ 10 :: a)

theorem Start.pad {Z : Text} (start : Start Z) (more : Z ≠ []) :
    ∃ u t, Z = replicate (indent Z) 32 ++ u :: t ∧ blankUnit u = false := by
  obtain ⟨_, first⟩ := start.resolve_left more
  cases h : Z.drop (indent Z) with
  | nil => rw [h] at first; simp at first
  | cons u t =>
    rw [h] at first
    refine ⟨u, t, ?_, by simpa using first⟩
    conv => lhs; rw [← take_append_drop (indent Z) Z, h]
    congr 1
    refine eq_replicate_iff.mpr ⟨by rw [length_take]; exact Nat.min_eq_left (indent_le Z), ?_⟩
    intro v member
    have : Z.take (indent Z) = Z.takeWhile (· == 32) :=
      (prefix_iff_eq_take.mp (takeWhile_prefix _)).symm
    rw [this] at member
    simpa using all_eq_true.mp all_takeWhile v member

theorem Start.fresh {Z : Text} (start : Start Z) : Fresh Z := by
  by_cases more : Z = []
  · exact .inl more
  · obtain ⟨u, t, eq, hit⟩ := start.pad more
    right
    rw [eq, dropWhile_append_of_pos]
    · have pad : spaceTab u = false := by
        cases p : spaceTab u with
        | false => rfl
        | true =>
          simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at p
          rcases p with rfl | rfl <;> simp [blankUnit] at hit
      have lf : u ≠ 10 := by rintro rfl; simp [blankUnit] at hit
      simp [pad, lf]
    · intro v member
      rw [eq_of_mem_replicate member]; decide

theorem Start.code {Z : Text} (start : Start Z) : codeStart Z = false := by
  rcases start with rfl | ⟨near, first⟩
  · decide
  · have tab : (Z.drop (indent Z)).head? ≠ some 9 := by
      intro h; rw [h] at first; simp [blankUnit] at first
    simp only [codeStart, Bool.or_eq_false_iff, decide_eq_false_iff_not, beq_eq_false_iff_ne]
    exact ⟨by omega, tab⟩

theorem codeLine_of_start {Z : Text} (h : codeStart Z = false) : codeLine Z = false := by
  simp [codeLine, h]

section
variable {X Z : Text}

theorem Halts.rows {a : Text} (halts : Halts X Z a) : Rows a := by
  induction halts with
  | cut => exact .nil
  | wall single _ rows => exact .cons single rows
  | more single _ ih => exact .cons single ih

/-- The line that could be the second one of a table. -/
theorem Halts.second {a : Text} (halts : Halts X Z a) : delimited (a ++ X) = delimited (a ++ Z) := by
  cases halts with
  | cut x z => rw [nil_append, nil_append, x.second, z.second]
  | wall single => simp [delimited, line_line single]
  | more single => simp [delimited, line_line single]

theorem Halts.moreLines {a : Text} (halts : Halts X Z a) (quoted table : Bool) :
    ∃ m c, 10 :: a = m ++ 10 :: c ∧ Halts X Z c ∧
      moreLines (paragraphEnds quoted table) (10 :: (a ++ X)) = m ∧
      moreLines (paragraphEnds quoted table) (10 :: (a ++ Z)) = m := by
  induction halts with
  | cut x z =>
    refine ⟨[], [], rfl, .cut x z, ?_, ?_⟩
    · rw [nil_append, moreLines_cons, x.prose]; rfl
    · rw [nil_append, moreLines_cons, z.prose]; rfl
  | @wall m a single stop rows =>
    have ends (Y : Text) : Marked.moreLines (paragraphEnds quoted table) (10 :: (m ++ 10 :: a ++ Y)) = [] := by
      rw [append_assoc, cons_append, moreLines_cons, paragraphEnds_line _ _ single,
        (wall_facts stop).prose]
      rfl
    exact ⟨[], _, rfl, .wall single stop rows, ends X, ends Z⟩
  | @more l a single later ih =>
    obtain ⟨m, c, split, halts, x, z⟩ := ih
    have step (Y : Text) (eq : Marked.moreLines (paragraphEnds quoted table) (10 :: (a ++ Y)) = m)
        (same : delimited (a ++ Y) = delimited (a ++ X)) :
        Marked.moreLines (paragraphEnds quoted table) (10 :: (l ++ 10 :: a ++ Y)) =
          if (paragraphEnds quoted false (l ++ [10]) || (table && !quoted &&
            !(l.dropWhile (· == 32)).isEmpty && delimited (a ++ X))) = true then [] else 10 :: l ++ m := by
      rw [append_assoc, cons_append, moreLines_cons, paragraphEnds_line _ _ single, line_line single,
        rest_line single, eq, same]
    rw [step X x rfl, step Z z later.second.symm]
    split
    · exact ⟨[], _, rfl, .more single later, rfl, rfl⟩
    · exact ⟨10 :: l ++ m, c, by simp [split], halts, rfl, rfl⟩

theorem Halts.setextLines {a : Text} (halts : Halts X Z a) :
    setextLines (10 :: (a ++ X)) = setextLines (10 :: (a ++ Z)) := by
  induction halts with
  | cut x z => rw [nil_append, nil_append, x.heading, z.heading]
  | @wall m a single stop rows =>
    have ends (Y : Text) : Marked.setextLines (10 :: (m ++ 10 :: a ++ Y)) =
        if underline m then some ([], m) else none := by
      rw [append_assoc, cons_append, setextLines_cons, line_line single, setextEnds_line,
        (wall_facts stop).heading]
      rfl
    rw [ends, ends]
  | @more l a single later ih =>
    have step (Y : Text) : Marked.setextLines (10 :: (l ++ 10 :: a ++ Y)) =
        if underline l then some ([], l) else if setextEnds (l ++ [10]) then none
        else (Marked.setextLines (10 :: (a ++ Y))).map fun (text, last) => (10 :: l ++ text, last) := by
      rw [append_assoc, cons_append, setextLines_cons, line_line single, rest_line single, setextEnds_line]
    rw [step, step, ih]

theorem Halts.tableRows {a : Text} (halts : Halts X Z a) :
    tableRows (a ++ X) = tableRows (a ++ Z) := by
  have step (l y : Text) (single : 10 ∉ l) : Marked.tableRows (l ++ 10 :: y) =
      if rowEnds (l ++ [10]) then [] else l ++ 10 :: Marked.tableRows y := by
    rw [Marked.tableRows, rowEnds_line, line_line single, rest_line single, next_line single]
    simp
  induction halts with
  | cut x z => rw [nil_append, nil_append, x.rows, z.rows]
  | @wall m a single stop rows =>
    simp only [append_assoc, cons_append, step m _ single, (wall_facts stop).rows, ↓reduceIte]
  | @more l a single later ih =>
    simp only [append_assoc, cons_append, step l _ single, ih]

/-- Text in an item goes on with more indentation. This gives its last line and what is
below it. -/
theorem Halts.indented {a : Text} (halts : Halts X Z a) :
    (indentedLines (10 :: (a ++ X)) = [] ∧ indentedLines (10 :: (a ++ Z)) = []) ∨
    ∃ p m c, a = p ++ (m ++ 10 :: c) ∧ 10 ∉ m ∧ Rows p ∧ Halts X Z c ∧
      indentedLines (10 :: (a ++ X)) = 10 :: (p ++ m) ∧
      indentedLines (10 :: (a ++ Z)) = 10 :: (p ++ m) := by
  induction halts with
  | cut x z => left; simp [indentedLines_cons, x.text, z.text]
  | @wall m a single stop rows =>
    left
    have ends (Y : Text) : indentedLines (10 :: (m ++ 10 :: a ++ Y)) = [] := by
      rw [append_assoc, cons_append, indentedLines_cons, codeStart_line, line_line single]
      rcases (wall_facts stop).text with h | h <;> simp [h]
    exact ⟨ends X, ends Z⟩
  | @more l a single later ih =>
    have step (Y : Text) : indentedLines (10 :: (l ++ 10 :: a ++ Y)) =
        if codeStart (l ++ [10]) && !blank l then 10 :: l ++ indentedLines (10 :: (a ++ Y)) else [] := by
      rw [append_assoc, cons_append, indentedLines_cons, codeStart_line, line_line single,
        rest_line single]
    rw [step, step]
    split
    · right
      rcases ih with ⟨x, z⟩ | ⟨p, m, c, split, one, rows, halts, x, z⟩
      · exact ⟨[], l, a, rfl, single, .nil, later, by simp [x], by simp [z]⟩
      · exact ⟨l ++ 10 :: p, m, c, by simp [split], one, .cons single rows, halts, by simp [x],
          by simp [z]⟩
    · exact .inl ⟨rfl, rfl⟩

end

end Incremental.Marked
