import Incremental.Marked.Blocks

/-!
# What the rules read of a line

Text before a cut is a number of complete lines. The rules for the start of a
block read one line, and they do not look behind its LF.
-/
namespace Incremental.Marked
open List

theorem first_line {a : Text} (h : 10 ∈ a) : ∃ l b, a = l ++ 10 :: b ∧ 10 ∉ l := by
  induction a with
  | nil => simp at h
  | cons u a ih =>
    by_cases lf : u = 10
    · exact ⟨[], a, by simp [lf], by simp⟩
    · obtain ⟨l, b, rfl, single⟩ := ih (by simpa [Ne.symm lf] using h)
      exact ⟨u :: l, b, rfl, by simp [Ne.symm lf, single]⟩

/-- Complete lines: each one ends with LF. -/
inductive Rows : Text → Prop
  | nil : Rows []
  | cons {l a : Text} (single : 10 ∉ l) (more : Rows a) : Rows (l ++ 10 :: a)

theorem rows_iff {a : Text} : Rows a ↔ a = [] ∨ a.getLast? = some 10 := by
  constructor
  · intro h
    induction h with
    | nil => exact .inl rfl
    | cons single more ih =>
      refine .inr ?_
      rcases ih with rfl | ih
      · simp
      · simp [getLast?_append, getLast?_cons, ih]
  · intro h
    generalize size : a.length = n
    induction n using Nat.strongRecOn generalizing a with
    | ind n ih =>
      rcases h with rfl | h
      · exact .nil
      · by_cases has : 10 ∈ a
        · obtain ⟨l, b, rfl, single⟩ := first_line has
          refine .cons single (ih b.length (by simp at size; omega) ?_ rfl)
          cases b with
          | nil => exact .inl rfl
          | cons u b => exact .inr (by simpa [getLast?_append, getLast?_cons] using h)
        · exact (has (mem_of_getLast? h)).elim

theorem Rows.append {a b : Text} (ha : Rows a) (hb : Rows b) : Rows (a ++ b) := by
  induction ha with
  | nil => exact hb
  | cons single _ ih => simpa [append_assoc] using Rows.cons single ih

/-- Lines, each with its LF. -/
def packed (rows : List Text) : Text := (rows.map (· ++ [10])).flatten

theorem packed_cons (l : Text) (rows : List Text) (p : Text) :
    packed (l :: rows) ++ p = l ++ 10 :: (packed rows ++ p) := by simp [packed]

theorem packed_append (a b : List Text) : packed (a ++ b) = packed a ++ packed b := by simp [packed]

theorem packed_rows {rows : List Text} (single : ∀ l ∈ rows, 10 ∉ l) : Rows (packed rows) := by
  induction rows with
  | nil => exact .nil
  | cons l rows ih =>
    have := packed_cons l rows []
    simp only [append_nil] at this
    rw [this]
    exact .cons (single l mem_cons_self) (ih fun m h => single m (mem_cons_of_mem _ h))

theorem takeWhile_stop {α : Type} {p : α → Bool} {u : α} (no : p u = false) (x w : List α) :
    (x ++ u :: w).takeWhile p = x.takeWhile p ∧
      (x ++ u :: w).drop (x.takeWhile p).length = x.dropWhile p ++ u :: w ∧
      (x ++ u :: w).dropWhile p = x.dropWhile p ++ u :: w := by
  induction x with
  | nil => simp [no]
  | cons a x ih =>
    rw [cons_append, takeWhile_cons, takeWhile_cons, dropWhile_cons, dropWhile_cons]
    split
    · rw [ih.1, length_cons, drop_succ_cons, ih.2.1, ih.2.2]; exact ⟨rfl, rfl, rfl⟩
    · exact ⟨rfl, rfl, rfl⟩

theorem takeWhile_all {p : UInt16 → Bool} {s : Text} (h : ∀ u ∈ s, p u = true) :
    s.takeWhile p = s := by
  induction s with
  | nil => rfl
  | cons u s ih => simp_all

theorem dropWhile_all {p : UInt16 → Bool} {s : Text} (h : ∀ u ∈ s, p u = true) :
    s.dropWhile p = [] := by
  induction s with
  | nil => rfl
  | cons u s ih => simp_all

/-! ## One line and its LF -/

section
variable {l x : Text}

theorem takeWhile_line {p : UInt16 → Bool} (stop : p 10 = false) :
    (l ++ 10 :: x).takeWhile p = l.takeWhile p := by
  induction l with
  | nil => simp [stop]
  | cons u l ih => simp only [cons_append, takeWhile_cons, ih]

theorem dropWhile_line {p : UInt16 → Bool} (stop : p 10 = false) :
    (l ++ 10 :: x).dropWhile p = l.dropWhile p ++ 10 :: x := by
  induction l with
  | nil => simp [stop]
  | cons u l ih =>
    simp only [cons_append, dropWhile_cons, ih]
    split <;> rfl

theorem line_line (single : 10 ∉ l) : line (l ++ 10 :: x) = l := by
  unfold line
  rw [takeWhile_line (by simp)]
  exact takeWhile_all fun u member => by
    simp only [bne_iff_ne]; rintro rfl; exact single member

/-- The first line, whatever `l` is. -/
theorem line_eq : line (l ++ 10 :: x) = line l := takeWhile_line (by decide)

theorem rest_line (single : 10 ∉ l) : rest (l ++ 10 :: x) = 10 :: x := by
  unfold rest
  rw [dropWhile_line (by simp), dropWhile_all]
  · rfl
  · intro u member
    simp only [bne_iff_ne]; rintro rfl; exact single member

theorem next_line (single : 10 ∉ l) : next (l ++ 10 :: x) = x := by
  simp [next, rest_line single]

theorem drop_line {n : Nat} (short : n ≤ l.length) :
    (l ++ 10 :: x).drop n = l.drop n ++ 10 :: x := by
  rw [drop_append, Nat.sub_eq_zero_of_le short, drop_zero]

theorem indent_line : indent (l ++ 10 :: x) = indent l := by
  simp [indent, takeWhile_line]

theorem indent_le (s : Text) : indent s ≤ s.length := (takeWhile_sublist _).length_le

theorem isPrefixOf_line {mark : Text} (single : 10 ∉ mark) :
    mark.isPrefixOf (l ++ 10 :: x) = mark.isPrefixOf l := by
  induction l generalizing mark with
  | nil =>
    cases mark with
    | nil => rfl
    | cons u mark =>
      have : u ≠ 10 := by rintro rfl; simp at single
      simp [isPrefixOf, this]
  | cons v l ih =>
    cases mark with
    | nil => rfl
    | cons u mark =>
      simp only [cons_append, isPrefixOf]
      rw [ih (by simp at single; exact single.2)]
theorem head?_line : (l ++ 10 :: x).head? = some (l.head?.getD 10) := by
  cases l <;> rfl

theorem notMem_drop {n : Nat} (single : 10 ∉ l) : 10 ∉ l.drop n :=
  fun h => single (mem_of_mem_drop h)

theorem within_line {most : Nat} {test : Text → Bool}
    (same : ∀ l y : Text, test (l ++ 10 :: y) = test (l ++ [10])) :
    within most test (l ++ 10 :: x) = within most test (l ++ [10]) := by
  simp only [within, indent_line, drop_line (indent_le l)]
  rw [same]

/-! ## The rules that read one line -/

theorem any_line {p : UInt16 → Bool} (stop : p 10 = false) :
    (l ++ 10 :: x).head?.any p = l.head?.any p := by
  cases l <;> simp [stop]

theorem all_line {p : UInt16 → Bool} (stop : p 10 = true) :
    (l ++ 10 :: x).head?.all p = l.head?.all p := by
  cases l <;> simp [stop]

theorem head_line {u : UInt16} (other : u ≠ 10) :
    ((l ++ 10 :: x).head? == some u) = (l.head? == some u) := by
  cases l <;> simp [Ne.symm other]

theorem bullet_le (s : Text) : bullet s ≤ s.length := by
  unfold bullet
  split
  · rename_i h; cases s <;> simp at h ⊢
  · dsimp only
    split
    · rename_i h
      simp only [Bool.and_eq_true, decide_eq_true_eq] at h
      have := h.2
      cases more : s.drop (s.takeWhile digit).length with
      | nil => simp [more] at this
      | cons u t =>
        have := congrArg length more
        simp only [length_drop, length_cons] at this
        omega
    · exact Nat.zero_le _

theorem bullet_line : bullet (l ++ 10 :: x) = bullet l := by
  simp only [bullet, any_line (p := BlockCuts.bullet) (by decide),
    takeWhile_line (p := digit) (by decide), drop_line (takeWhile_sublist _).length_le,
    any_line (p := BlockCuts.stop) (by decide)]

theorem breaks_line : breaks (l ++ 10 :: x) = breaks l := all_line (by decide)

theorem listStart_line (most : Nat) : listStart most (l ++ 10 :: x) = listStart most (l ++ [10]) :=
  within_line fun l y => by
    simp only [bullet_line, drop_line (bullet_le l), breaks_line]

theorem startsAtOne_line : startsAtOne (l ++ 10 :: x) = startsAtOne l := by
  have := bullet_le l
  simp only [startsAtOne, bullet_line]
  rw [take_append_of_le_length (by omega)]

theorem listInterrupts_line : listInterrupts (l ++ 10 :: x) = listInterrupts (l ++ [10]) :=
  within_line fun l y => by
    simp only [bullet_line, drop_line (bullet_le l), startsAtOne_line,
      any_line (p := spaceTab) (by decide), dropWhile_line (p := spaceTab) (by decide),
      any_line (p := (· != 10)) (by decide)]

theorem headingStart_line (most : Nat) :
    headingStart most (l ++ 10 :: x) = headingStart most (l ++ [10]) :=
  within_line fun l y => by
    simp only [takeWhile_line (p := (· == 35)) (by decide),
      drop_line (takeWhile_sublist _).length_le, breaks_line]

theorem fenceStart_line (most : Nat) :
    fenceStart most (l ++ 10 :: x) = fenceStart most (l ++ [10]) :=
  within_line fun l y => by
    simp only [isPrefixOf_line (mark := units "~~~") (by decide),
      isPrefixOf_line (mark := units "```") (by decide), line_eq]

theorem quoteStart_line (most : Nat) :
    quoteStart most (l ++ 10 :: x) = quoteStart most (l ++ [10]) :=
  within_line fun l y => by simp only [head_line (u := 62) (by decide)]

theorem codeStart_line : codeStart (l ++ 10 :: x) = codeStart (l ++ [10]) := by
  simp only [codeStart, indent_line, drop_line (indent_le l), head_line (u := 9) (by decide)]

theorem drop_one_line {u : UInt16} (has : l.head? = some u) :
    (l ++ 10 :: x).drop 1 = l.drop 1 ++ 10 :: x :=
  drop_line (by cases l <;> simp at has ⊢)

theorem codeLine_line : codeLine (l ++ 10 :: x) = codeLine (l ++ [10]) := by
  simp only [codeLine, codeStart_line, indent_line]
  cases start : codeStart (l ++ [10]) with
  | false => rfl
  | true =>
    have : (if 4 ≤ indent l then 4 else indent l + 1) ≤ l.length := by
      have := indent_le l
      split
      · omega
      · simp only [codeStart, indent_line, drop_line this, head_line (u := 9) (by decide),
          Bool.or_eq_true, decide_eq_true_eq, beq_iff_eq] at start
        have := congrArg Option.isSome (start.resolve_left ‹_›)
        have : indent l < l.length := by simpa [head?_drop] using this
        omega
    rw [drop_line this, drop_line this, any_line (p := (· != 10)) (by decide),
      any_line (p := (· != 10)) (by decide)]

theorem hr_line (most : Nat) : hr most (l ++ 10 :: x) = hr most (l ++ [10]) :=
  within_line fun l y => by
    simp only [line_eq]
    rw [any_line (by simp), any_line (by simp)]

/-! ## Tags -/

theorem tagEnds_line (atEnd : Bool) : tagEnds atEnd (l ++ 10 :: x) = tagEnds true l := by
  cases l with
  | nil => rfl
  | cons u l => simp only [cons_append, tagEnds, head_line (u := 62) (by decide)]

theorem blockTag_line (fold atEnd : Bool) :
    blockTag fold atEnd (l ++ 10 :: x) = blockTag fold true l := by
  simp only [blockTag, head_line (u := 47) (by decide)]
  by_cases slash : l.head? = some 47
  · simp only [slash, beq_self_eq_true, ↓reduceIte, drop_one_line slash,
      takeWhile_line (p := alphanumeric) (by decide), drop_line (takeWhile_sublist _).length_le,
      tagEnds_line]
  · simp only [beq_eq_false_iff_ne.mpr slash, Bool.false_eq_true, ↓reduceIte,
      takeWhile_line (p := alphanumeric) (by decide), drop_line (takeWhile_sublist _).length_le,
      tagEnds_line]

theorem rawTag_line (fold : Bool) : rawTag fold (l ++ 10 :: x) = rawTag fold l := by
  simp only [rawTag, takeWhile_line (p := letter) (by decide),
    drop_line (takeWhile_sublist _).length_le]
  rw [all_line (by decide)]

theorem cdata_line (fold : Bool) : cdata fold (l ++ 10 :: x) = cdata fold l := by
  have : lower 10 = 10 := by decide
  simp only [cdata, map_append, map_cons, this, isPrefixOf_line (mark := units "![cdata[") (by decide),
    isPrefixOf_line (mark := units "![CDATA[") (by decide)]

theorem declaration_line : declaration (l ++ 10 :: x) = declaration l := by
  match l with
  | [] => rfl
  | [u] => by_cases h : u = 33 <;> simp [declaration, h]; decide
  | u :: v :: l => by_cases h : u = 33 <;> simp [declaration, h]

theorem htmlStart_line (most : Nat) (fold atEnd : Bool) :
    htmlStart most fold atEnd (l ++ 10 :: x) = htmlStart most fold atEnd (l ++ [10]) :=
  within_line fun l y => by
    cases l with
    | nil => rfl
    | cons u l =>
      by_cases lt : u = 60
      · subst lt
        simp only [cons_append, blockTag_line, rawTag_line, cdata_line, declaration_line,
          isPrefixOf_line (mark := units "!--") (by decide), head_line (u := 63) (by decide)]
      · simp [lt]

theorem tagAttribute_line : tagAttribute spaceTab (l ++ 10 :: x) =
    (tagAttribute spaceTab l).map (· ++ 10 :: x) := by
  cases l with
  | nil => rfl
  | cons u l =>
    simp only [cons_append, tagAttribute]
    split
    · rfl
    · rw [dropWhile_line (by decide), dropWhile_line (p := spaceTab) (by decide)]
      generalize l.dropWhile _ = after
      cases after.dropWhile spaceTab with
      | nil => rfl
      | cons u v =>
        by_cases eq : u = 61
        · subst eq
          simp only [cons_append, dropWhile_line (p := spaceTab) (by decide)]
          cases v.dropWhile spaceTab with
          | nil => simp [white, HtmlOpener.space]
          | cons q inner =>
            simp only [cons_append]
            split
            · rename_i quote
              rw [dropWhile_line (by simp [spaceTab, HtmlGap.horizontal])]
              cases inner.dropWhile _ with
              | nil =>
                have : (10 == q) = false := by
                  simp only [Bool.or_eq_true, beq_iff_eq] at quote
                  rcases quote with rfl | rfl <;> decide
                simp [this]
              | cons v rest => simp only [cons_append]; split <;> rfl
            · rw [← cons_append, dropWhile_line (by decide)]
              simp only [length_append, Nat.add_right_cancel_iff, beq_iff_eq]
              split <;> rfl
        · simp [eq]

theorem attributes_line (n : Nat) : attributes spaceTab n (l ++ 10 :: x) =
    (attributes spaceTab n l).map (· ++ 10 :: x) := by
  induction n generalizing l with
  | zero => rfl
  | succ n ih =>
    simp only [attributes, dropWhile_line (p := spaceTab) (by decide)]
    have bind (k : Text) : (tagAttribute spaceTab (k ++ 10 :: x)).bind (attributes spaceTab n) =
        ((tagAttribute spaceTab k).bind (attributes spaceTab n)).map (· ++ 10 :: x) := by
      rw [tagAttribute_line]
      cases tagAttribute spaceTab k with
      | none => rfl
      | some k => exact ih
    have third (k : Text) : (if ((k ++ 10 :: x).length == (l ++ 10 :: x).length) = true then none
        else (tagAttribute spaceTab (k ++ 10 :: x)).bind (attributes spaceTab n)) =
        (if (k.length == l.length) = true then none
          else (tagAttribute spaceTab k).bind (attributes spaceTab n)).map (· ++ 10 :: x) := by
      simp only [length_append, Nat.add_right_cancel_iff, beq_iff_eq, bind]
      split <;> rfl
    generalize l.dropWhile spaceTab = k at *
    match k with
    | [] => exact third []
    | [u] =>
      by_cases gt : u = 62
      · subst gt; rfl
      · by_cases slash : u = 47
        · subst slash; exact third [47]
        · have := third [u]
          simpa [gt, slash] using this
    | u :: v :: k =>
      by_cases gt : u = 62
      · subst gt; rfl
      · by_cases slash : u = 47
        · subst slash
          by_cases gt : v = 62
          · subst gt; rfl
          · have := third (47 :: v :: k)
            simpa [gt] using this
        · have := third (u :: v :: k)
          simpa [gt, slash] using this

end

theorem dropWhile_length (p : UInt16 → Bool) (s : Text) : (s.dropWhile p).length ≤ s.length :=
  (dropWhile_sublist _).length_le

theorem tagAttribute_length {space : UInt16 → Bool} {s after : Text}
    (h : tagAttribute space s = some after) : after.length < s.length := by
  cases s with
  | nil => simp [tagAttribute] at h
  | cons u s =>
    simp only [tagAttribute] at h
    split at h
    · contradiction
    · have a := dropWhile_length (fun u => wordUnit u || u == 46 || u == 58 || u == 45) s
      generalize s.dropWhile _ = t at h a
      have b := dropWhile_length space t
      generalize t.dropWhile space = k at h b
      have plain {k : Text} (h : some t = some k) : k.length < (u :: s).length := by
        cases h; simp only [length_cons]; omega
      split at h
      · rename_i value
        have c := dropWhile_length space value
        generalize value.dropWhile space = v at h c
        simp only [length_cons] at b ⊢
        split at h
        · exact plain h
        · rename_i q inner
          split at h
          · split at h
            · rename_i w rest found
              have d := dropWhile_length (fun u => u != q && (space 10 || u != 10)) inner
              rw [found] at d
              simp only [length_cons] at c d
              split at h
              · cases h; omega
              · exact plain h
            · exact plain h
          · split at h
            · exact plain h
            · have d := dropWhile_length
                (fun u => !white u && !(units "\"'=<>`").contains u) (q :: inner)
              cases h; omega
      · exact plain h

/-- Enough steps give the same result. -/
theorem attributes_more {space : UInt16 → Bool} (n k : Nat) {s : Text} (enough : s.length < n) :
    attributes space (n + k) s = attributes space n s := by
  induction n generalizing s with
  | zero => contradiction
  | succ n ih =>
    rw [Nat.add_right_comm]
    simp only [attributes]
    have a := dropWhile_length space s
    generalize s.dropWhile space = t at a
    have third : (if (t.length == s.length) = true then none
        else (tagAttribute space t).bind (attributes space (n + k))) =
        if (t.length == s.length) = true then none
          else (tagAttribute space t).bind (attributes space n) := by
      split
      · rfl
      · cases found : tagAttribute space t with
        | none => rfl
        | some after =>
          have := tagAttribute_length found
          exact ih (by omega)
    split
    · rfl
    · rfl
    · exact third

section
variable {l x : Text}

theorem any_blank_line (after : Option Text) :
    ((after.map (· ++ 10 :: x)).any fun after => blank (line after)) =
      after.any fun after => blank (line after) := by
  cases after with
  | none => rfl
  | some after => simp only [Option.map_some, Option.any_some, line_eq]

theorem tagLine_line : tagLine (l ++ 10 :: x) = tagLine l := by
  have name (l : Text) : (l ++ 10 :: x).takeWhile (fun u => letter u || digit u || u == 45) =
      l.takeWhile (fun u => letter u || digit u || u == 45) := takeWhile_line (by decide)
  have other (l : Text) (start : l.head? ≠ some 47) : tagLine l =
      (let name := l.takeWhile (fun u => letter u || digit u || u == 45)
      l.head?.any letter && !HtmlOpener.rawNames.contains (name.map lower) &&
        (attributes spaceTab l.length (l.drop name.length)).any fun after => blank (line after)) := by
    cases l with
    | nil => rfl
    | cons u l => simp at start; simp [tagLine, start]
  by_cases slash : l.head? = some 47
  · cases l with
    | nil => contradiction
    | cons u l =>
      obtain rfl : u = 47 := by simpa using slash
      simp only [cons_append, tagLine, any_line (p := letter) (by decide)]
      rw [dropWhile_line (by decide), dropWhile_line (p := spaceTab) (by decide)]
      cases (l.dropWhile fun u => letter u || digit u || u == 45).dropWhile spaceTab with
      | nil => rfl
      | cons u k =>
        by_cases gt : u = 62
        · subst gt; simp only [cons_append, Option.any_some, line_eq]
        · simp [gt]
  · rw [other l slash, other (l ++ 10 :: x) (by cases l <;> simp at slash ⊢; exact slash)]
    simp only [name, any_line (p := letter) (by decide), drop_line (takeWhile_sublist _).length_le,
      attributes_line, any_blank_line]
    cases start : l.head?.any letter with
    | false => simp
    | true =>
      have some : 0 < (l.takeWhile fun u => letter u || digit u || u == 45).length := by
        cases l with
        | nil => contradiction
        | cons u l =>
          have : letter u = true := by simpa using start
          simp [this]
      have short : (l.drop (l.takeWhile fun u => letter u || digit u || u == 45).length).length <
          l.length := by
        have := (takeWhile_sublist (l := l) fun u => letter u || digit u || u == 45).length_le
        simp only [length_drop]; omega
      rw [length_append, attributes_more _ _ short]

/-! ## The ends of paragraphs, headings and tables -/

theorem rest_isEmpty_line : (rest (l ++ 10 :: x)).isEmpty = false := by
  unfold rest
  rw [dropWhile_line (by decide)]
  simp

theorem setextEnds_line : setextEnds (l ++ 10 :: x) = setextEnds (l ++ [10]) := by
  simp only [setextEnds, line_eq, rest_isEmpty_line, listInterrupts_line (x := x),
    fenceStart_line (x := x), quoteStart_line (x := x), headingStart_line (x := x),
    hr_line (x := x), htmlStart_line (x := x)]

theorem rowEnds_line : rowEnds (l ++ 10 :: x) = rowEnds (l ++ [10]) := by
  have (most : Nat) : within most (fun s => s.head? == some 60 && tagLine (s.drop 1)) (l ++ 10 :: x) =
      within most (fun s => s.head? == some 60 && tagLine (s.drop 1)) (l ++ [10]) :=
    within_line fun l y => by
      simp only [head_line (u := 60) (by decide)]
      by_cases lt : l.head? = some 60
      · simp only [drop_one_line lt, tagLine_line]
      · simp only [beq_eq_false_iff_ne.mpr lt, Bool.false_and]
  simp only [rowEnds, line_eq, rest_isEmpty_line, listStart_line (x := x), codeLine_line (x := x),
    fenceStart_line (x := x), quoteStart_line (x := x), headingStart_line (x := x),
    hr_line (x := x), htmlStart_line (x := x), this]

/-- The line can be the second one of a table. -/
def delimited (s : Text) : Bool := within 3 delimiter (line s)

theorem tableHeader_line (single : 10 ∉ l) : (tableHeader (l ++ 10 :: x)).isSome =
    (!(l.dropWhile (· == 32)).isEmpty && delimited x) := by
  simp only [tableHeader, rest_isEmpty_line, next_line single, line_line single,
    delimited, Bool.not_false, Bool.and_true]
  split <;> simp_all

/-- Only a table needs the second line. -/
theorem paragraphEnds_line (quoted table : Bool) (single : 10 ∉ l) :
    paragraphEnds quoted table (l ++ 10 :: x) = (paragraphEnds quoted false (l ++ [10]) ||
      (table && !quoted && !(l.dropWhile (· == 32)).isEmpty && delimited x)) := by
  simp only [paragraphEnds, line_eq, rest_isEmpty_line, listInterrupts_line (x := x),
    fenceStart_line (x := x), quoteStart_line (x := x), headingStart_line (x := x),
    hr_line (x := x), htmlStart_line (x := x), listStart_line (x := x), tableHeader_line single,
    Bool.and_assoc, Bool.false_and, Bool.or_false]

end

end Incremental.Marked
