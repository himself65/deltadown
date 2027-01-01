import Incremental.Marked.Modes

/-!
# A table right below a paragraph

Here the line behind the cut stops no scan by itself. The paragraph ends there because
two lines look like the start of a table. Further up there can be such lines too, with
the wrong number of cells. So this looks at all steps that read the paragraph.
-/
namespace Incremental.Marked
open List
open Cut (raws)

/-- Two lines that start a table, and nothing else. -/
structure TableAt (X h r x : Text) : Prop where
  eq : X = h ++ 10 :: (r ++ 10 :: x)
  one : 10 ∉ h
  two : 10 ∉ r
  pipe : 124 ∈ r
  head : ∃ header, tableHeader X = some header ∧ (tableColumns header).isSome = true
  ends : paragraphEnds false false X = false

section
variable {X Z h r x b : Text}

theorem TableAt.line (table : TableAt X h r x) : Marked.line X = h := by
  rw [table.eq, line_line table.one]

theorem TableAt.some (table : TableAt X h r x) : Marked.line X ≠ [] := by
  intro none
  have := table.ends
  simp [paragraphEnds, none] at this

/-- A scan that is not too long ends before the cut. -/
theorem moreLines_cut (ends : Text → Bool) {c : Text} (rows : Rows c) (full : Marked.line X ≠ []) :
    (∃ b', moreLines ends (10 :: (c ++ X)) ++ 10 :: b' = 10 :: c ∧ Rows b') ∨
      c.length + 1 < (moreLines ends (10 :: (c ++ X))).length := by
  induction rows with
  | nil =>
    rw [nil_append, moreLines_cons]
    split
    · exact .inl ⟨[], rfl, .nil⟩
    · right
      have := length_pos_iff.mpr full
      simp only [length_append, length_cons, length_nil]; omega
  | @cons l a one rows ih =>
    rw [append_assoc, cons_append, moreLines_cons, line_line one, rest_line one]
    split
    · exact .inl ⟨_, rfl, .cons one rows⟩
    · rcases ih with ⟨b', eq, rows'⟩ | long
      · exact .inl ⟨b', by rw [append_assoc, eq]; rfl, rows'⟩
      · right; simp only [length_append, length_cons]; omega

theorem paragraph_line {l c : Text} (quoted table : Bool) (one : 10 ∉ l) :
    paragraph quoted table (l ++ 10 :: c) = l ++ moreLines (paragraphEnds quoted table) (10 :: c) := by
  unfold paragraph
  rw [line_line one, rest_line one]

theorem paragraph_split {flag : Bool} (rows : Rows b) (more : b ≠ []) (full : Marked.line X ≠ [])
    (short : (paragraph false flag (b ++ X)).length ≤ b.length) :
    ∃ b', b = paragraph false flag (b ++ X) ++ 10 :: b' ∧ Rows b' := by
  obtain ⟨l, c, rfl, one, rows⟩ := rows_line rows more
  rw [append_assoc, cons_append, paragraph_line _ _ one] at short ⊢
  rcases moreLines_cut (paragraphEnds false flag) rows full with ⟨b', eq, rows'⟩ | long
  · exact ⟨b', by rw [append_assoc, eq], rows'⟩
  · simp only [length_append, length_cons] at short long; omega

/-- All steps that read a paragraph, and the lines that they read. -/
inductive Chain (X : Text) : Text → Prop
  | read {p b : Text} (rows : Rows b) (text : blank (Marked.line (p ++ 10 :: b)) = false)
      (eq : paragraph false (tableHeader (p ++ 10 :: b ++ X)).isNone (p ++ 10 :: b ++ X) = p)
      (rest : b ≠ [] → Chain X b) : Chain X (p ++ 10 :: b)

theorem passed {ends : Text → Bool} {c : Text} (rows : Rows c)
    (all : moreLines ends (10 :: (c ++ X)) ++ [10] = 10 :: c) :
    ends X = true ∧ (c ≠ [] → ∃ m, 10 ∉ m ∧ ends (m ++ 10 :: X) = false) := by
  induction rows with
  | nil =>
    rw [nil_append, moreLines_cons] at all
    split at all
    · rename_i hit; exact ⟨hit, fun no => (no rfl).elim⟩
    · simp at all
  | @cons l a one rows ih =>
    rw [append_assoc, cons_append, moreLines_cons, line_line one, rest_line one] at all
    split at all
    · simp at all
    · rename_i on
      have : moreLines ends (10 :: (a ++ X)) ++ [10] = 10 :: a := by simpa using all
      obtain ⟨stop, last⟩ := ih this
      refine ⟨stop, fun _ => ?_⟩
      by_cases more : a = []
      · subst more; exact ⟨l, one, by simpa using on⟩
      · exact last more

theorem padded {m : Text} (h : blank m = false) : (m.dropWhile (· == 32)).isEmpty = false := by
  rw [Bool.eq_false_iff]
  intro none
  rw [isEmpty_iff] at none
  have := takeWhile_append_dropWhile (p := (· == (32 : UInt16))) (l := m)
  rw [none, append_nil] at this
  rw [Bool.eq_false_iff] at h
  refine h (all_eq_true.mpr fun u member => ?_)
  rw [← this] at member
  have := all_eq_true.mp all_takeWhile u member
  obtain rfl : u = 32 := by simpa using this
  decide

theorem ends_blank {m y : Text} (one : 10 ∉ m) (quoted table : Bool)
    (on : paragraphEnds quoted table (m ++ 10 :: y) = false) : blank m = false := by
  rw [Bool.eq_false_iff]
  intro isBlank
  simp [paragraphEnds, line_line one, rest_line one, isBlank] at on

/-- The first line behind the cut is no second line of a table. -/
theorem Chain.second (chain : Chain X b) (table : TableAt X h r x) : delimited X = false := by
  induction chain with
  | @read p b rows text eq rest ih =>
    by_cases more : b = []
    · subst more
      obtain ⟨l, c, parts, one, rows'⟩ := rows_line (a := p ++ [10])
        (rows_iff.mpr (.inr (by simp))) (by simp)
      rw [parts, append_assoc, cons_append, paragraph_line _ _ one] at eq
      rw [parts, line_line one] at text
      have all : moreLines (paragraphEnds false (tableHeader (l ++ 10 :: (c ++ X))).isNone)
          (10 :: (c ++ X)) ++ [10] = 10 :: c := by
        rw [← eq, append_assoc] at parts
        exact append_cancel_left parts
      obtain ⟨stop, last⟩ := passed rows' all
      have flag : tableHeader (l ++ 10 :: (c ++ X)) = none := by
        cases f : tableHeader (l ++ 10 :: (c ++ X)) with
        | none => rfl
        | some _ =>
          rw [f] at stop
          exact absurd table.ends (by simpa using stop)
      rw [flag] at last
      by_cases more : c = []
      · subst more
        have := tableHeader_line (x := X) one
        rw [nil_append] at flag
        rw [flag, padded text] at this
        simpa using this.symm
      · obtain ⟨m, one', on⟩ := last more
        have shown := ends_blank one' _ _ on
        rw [paragraphEnds_line _ _ one', padded shown] at on
        simpa using (Bool.or_eq_false_iff.mp on).2
    · exact ih more

/-! ## The scan for an underline -/

/-- No line of this text ends the text of a heading. -/
inductive Open : Text → Prop
  | nil : Open []
  | cons {l a : Text} (one : 10 ∉ l) (rows : Rows a) (on : setextEnds (l ++ [10]) = false) (rest : Open a) :
      Open (l ++ 10 :: a)

/-- No line of this text looks like the start of a table. -/
inductive Clear (X : Text) : Text → Prop
  | nil : Clear X []
  | cons {l a : Text} (one : 10 ∉ l) (rows : Rows a) (no : tableHeader (l ++ 10 :: (a ++ X)) = none)
      (rest : Clear X a) : Clear X (l ++ 10 :: a)

/-- The search for an underline ends above the cut, or all lines are open. -/
theorem setextLines_open {a : Text} (rows : Rows a) :
    (∃ r, ∀ Z, setextLines (10 :: (a ++ Z)) = r) ∨ Open a ∧ ∀ Z, setextLines (10 :: (a ++ Z)) =
      (setextLines (10 :: Z)).map fun (text, last) => ((10 :: a).dropLast ++ text, last) := by
  induction rows with
  | nil => refine .inr ⟨.nil, fun Z => ?_⟩; simp
  | @cons l a one rows ih =>
    have step (Z : Text) : setextLines (10 :: (l ++ 10 :: (a ++ Z))) =
        if underline l then some ([], l) else if setextEnds (l ++ [10]) then none
        else (setextLines (10 :: (a ++ Z))).map fun (text, last) => (10 :: l ++ text, last) := by
      rw [setextLines_cons, line_line one, rest_line one, setextEnds_line]
    simp only [append_assoc, cons_append, step]
    split
    · exact .inl ⟨_, fun _ => rfl⟩
    · split
      · exact .inl ⟨_, fun _ => rfl⟩
      · rename_i on
        rcases ih with ⟨r, all⟩ | ⟨rest, through⟩
        · exact .inl ⟨_, fun Z => by rw [all Z]⟩
        · refine .inr ⟨.cons one rows (by simpa using on) rest, fun Z => ?_⟩
          rw [through Z, dropLast_line]
          cases setextLines (10 :: Z) with
          | none => rfl
          | some r => simp

theorem Open.rows {a : Text} (h : Open a) : Rows a := by
  cases h with
  | nil => exact .nil
  | cons one rows _ _ => exact .cons one rows

/-- Above a line with an LF these two scans stop at the same lines. -/
theorem open_ends {l y : Text} (one : 10 ∉ l) (on : setextEnds (l ++ [10]) = false) :
    paragraphEnds false false (l ++ 10 :: y) = false := by
  have all : paragraphEnds false false (l ++ 10 :: y) =
      ((Marked.line (l ++ 10 :: y)).isEmpty || setextEnds (l ++ 10 :: y)) := by
    unfold paragraphEnds setextEnds
    simp only [Bool.false_eq_true, ↓reduceIte, Bool.false_and, Bool.or_false]
    generalize (Marked.line (l ++ 10 :: y)).isEmpty = a
    generalize (blank (Marked.line (l ++ 10 :: y)) && !(rest (l ++ 10 :: y)).isEmpty) = b
    generalize hr 3 _ = c
    generalize headingStart 3 _ = d
    generalize quoteStart 3 _ = e
    generalize fenceStart 3 _ = f
    generalize listInterrupts _ = g
    generalize htmlStart 3 false false _ = h
    cases a <;> cases b <;> cases c <;> cases d <;> cases e <;> cases f <;> cases g <;> cases h <;> rfl
  rw [all, setextEnds_line, on, Bool.or_false, line_line one]
  cases l with
  | nil => simp [setextEnds, blank, Marked.line, Marked.rest] at on
  | cons => rfl

/-- Without the test for a table, the paragraph goes on behind the cut. -/
theorem open_through {c : Text} (h : Open c) : moreLines (paragraphEnds false false) (10 :: (c ++ X)) =
    (10 :: c).dropLast ++ moreLines (paragraphEnds false false) (10 :: X) := by
  induction h with
  | nil => rfl
  | @cons l a one rows on _ ih =>
    rw [append_assoc, cons_append, moreLines_cons, open_ends one on, line_line one, rest_line one, ih,
      dropLast_line]
    simp

/-- With this test, it ends at a line that looks like the start of a table, or there is none. -/
theorem open_scan {c : Text} (h : Open c) :
    (∃ c₁, moreLines (paragraphEnds false true) (10 :: (c ++ X)) ++ 10 :: c₁ = 10 :: c ∧
      (∃ l c₂, c₁ = l ++ 10 :: c₂ ∧ 10 ∉ l ∧ Open c₂) ∧ tableHeader (c₁ ++ X) ≠ none) ∨ Clear X c := by
  induction h with
  | nil => exact .inr .nil
  | @cons l a one rows on rest ih =>
    have ends : paragraphEnds false true (l ++ 10 :: (a ++ X)) =
        (tableHeader (l ++ 10 :: (a ++ X))).isSome := by
      have := open_ends (y := a ++ X) one on
      unfold paragraphEnds at this ⊢
      simp only [Bool.false_and, Bool.or_false, Bool.true_and, Bool.not_false] at this ⊢
      rw [this, Bool.false_or]
    rw [append_assoc, cons_append, moreLines_cons, ends, line_line one, rest_line one]
    cases header : tableHeader (l ++ 10 :: (a ++ X)) with
    | some _ =>
      exact .inl ⟨_, rfl, ⟨l, a, rfl, one, rest⟩, by rw [append_assoc, cons_append, header]; simp⟩
    | none =>
      rcases ih with ⟨c₁, eq, parts, some⟩ | clear
      · refine .inl ⟨c₁, ?_, parts, some⟩
        simp only [Option.isSome_none, Bool.false_eq_true, ↓reduceIte, append_assoc, eq, cons_append]
      · exact .inr (.cons one rows header clear)

/-- If the search for an underline passes all lines, then none of them starts a table. -/
theorem Chain.clear (chain : Chain X b) (table : TableAt X h r x) :
    ∀ l c, b = l ++ 10 :: c → 10 ∉ l → Open c → Clear X b := by
  induction chain with
  | @read p b rows text eq rest ih =>
    intro l c parts one isOpen
    rw [parts, append_assoc, cons_append] at eq
    cases flag : tableHeader (l ++ 10 :: (c ++ X)) with
    | none =>
      rw [flag, paragraph_line _ _ one] at eq
      rcases open_scan (X := X) isOpen with ⟨c₁, scan, ⟨l₁, c₂, split, one', rest'⟩, some⟩ | clear
      · exfalso
        have same : b = c₁ := by
          have : p ++ 10 :: c₁ = p ++ 10 :: b := by
            rw [parts, ← eq]
            simp only [Option.isNone_none, append_assoc, scan]
          exact (cons.inj (append_cancel_left this)).2.symm
        subst same
        have done := ih (by rw [split]; simp) l₁ c₂ split one' rest'
        rw [split] at done some
        generalize whole : l₁ ++ 10 :: c₂ = w at done some
        cases done with
        | nil => simp at whole
        | @cons l' a' one'' rows'' no rest'' =>
          rw [append_assoc, cons_append] at some
          exact some no
      · rw [parts]; exact .cons one isOpen.rows flag clear
    | some header =>
      exfalso
      rw [flag, paragraph_line _ _ one] at eq
      simp only [Option.isNone_some] at eq
      rw [open_through isOpen, moreLines_cons, table.ends] at eq
      have := congrArg length eq
      have whole := congrArg length parts
      simp only [length_append, length_cons, length_dropLast, Bool.false_eq_true, ↓reduceIte] at this whole
      omega

/-! ## The steps before other text -/

/-- The same two lines again, or nothing. -/
def Again (Z h r : Text) : Prop := Z = [] ∨ ∃ z, Z = h ++ 10 :: (r ++ 10 :: z)

theorem Again.second (again : Again Z h r) (table : TableAt X h r x) (no : delimited X = false) :
    delimited Z = false := by
  rcases again with rfl | ⟨z, rfl⟩
  · decide
  · rw [table.eq] at no
    unfold delimited at no ⊢
    rw [line_line table.one] at no ⊢
    exact no

/-- A table head needs only two lines. -/
theorem header_same {l c : Text} (one : 10 ∉ l) (rows : Rows c) (x : delimited X = false)
    (z : delimited Z = false) :
    tableHeader (l ++ 10 :: (c ++ X)) = tableHeader (l ++ 10 :: (c ++ Z)) := by
  cases rows with
  | nil => rw [nil_append, nil_append, tableHeader_none one x, tableHeader_none one z]
  | @cons m a two rows =>
    simp only [append_assoc, cons_append]
    exact tableHeader_two one two

variable {context : Context} {last : Option Token} {s : Step}

theorem inside_clear {a Y : Text} (clear : Clear X a) (x : delimited X = false)
    (y : delimited Y = false)
    (found : ∀ n src, Y.length ≤ n → tableInside context n Y src = true) :
    ∀ n src, (a ++ Y).length ≤ n → tableInside context n (a ++ Y) src = true := by
  induction clear with
  | nil => exact found
  | @cons l a one rows no _ ih =>
    intro n src size
    cases n with
    | zero => simp at size
    | succ n =>
      rw [header_same one rows x y] at no
      rw [append_assoc, cons_append]
      unfold tableInside
      rw [rest_line one, no, next_line one]
      simp only [reduceCtorEq, ↓reduceIte]
      refine ih n _ ?_
      simp only [length_append, length_cons] at size ⊢; omega

theorem underline_units {m : Text} (h : underline m = true) : 124 ∉ m := by
  intro pipe
  unfold underline within at h
  simp only [Bool.and_eq_true] at h
  have split := take_append_drop (indent m) m
  have pad : m.take (indent m) = m.takeWhile (· == 32) :=
    (prefix_iff_eq_take.mp (takeWhile_prefix _)).symm
  rw [← split, mem_append] at pipe
  rcases pipe with pipe | pipe
  · rw [pad] at pipe
    exact absurd (all_eq_true.mp all_takeWhile 124 pipe) (by decide)
  · generalize m.drop (indent m) = t at h pipe
    cases t with
    | nil => simp at pipe
    | cons u t =>
      simp only [head?_cons, Option.any_some, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at h
      obtain ⟨_, mark, isBlank⟩ := h
      rw [← takeWhile_append_dropWhile (p := (· == u)) (l := u :: t), mem_append] at pipe
      rcases pipe with pipe | pipe
      · have := all_eq_true.mp all_takeWhile 124 pipe
        obtain rfl : 124 = u := by simpa using this
        rcases mark with h | h <;> revert h <;> decide
      · exact absurd (all_eq_true.mp isBlank 124 pipe) (by decide)

theorem TableAt.header (table : TableAt X h r x) {t : Text} (lf : t = [] ∨ ∃ y, t = 10 :: y) :
    tableHeader (h ++ 10 :: (r ++ t)) = tableHeader X := by
  have line : Marked.line (r ++ t) = r := by
    rcases lf with rfl | ⟨y, rfl⟩
    · rw [append_nil]; exact takeWhile_all fun u member => by
        simp only [bne_iff_ne]; rintro rfl; exact table.two member
    · exact line_line table.two
  rw [table.eq]
  simp only [tableHeader, line_line table.one, next_line table.one, line, line_line table.two,
    rest_line table.one, isEmpty_cons]

theorem setextLines_start {y text last : Text} (h : setextLines (10 :: y) = some (text, last)) :
    text = [] ∨ ∃ t, text = 10 :: t := by
  rw [setextLines_cons] at h
  split at h
  · cases h; exact .inl rfl
  · split at h
    · contradiction
    · simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
      obtain ⟨_, _, rfl, _⟩ := h
      exact .inr ⟨_, rfl⟩

theorem rows_close {c : Text} (rows : Rows c) : (10 :: c).dropLast ++ [10] = 10 :: c := by
  induction rows with
  | nil => rfl
  | @cons l a _ _ ih => rw [dropLast_line, append_assoc, ih]; rfl

/-- No underline further down makes a heading of the paragraph: the new text starts a
table, and no line above it looks like one. -/
theorem Chain.setext (chain : Chain X b) (plain : context.column = none) (rows : Rows b) (more : b ≠ [])
    (table : TableAt X h r x) (again : Again Z h r)
    (no : setextStep context last (b ++ X) = none) : setextStep context last (b ++ Z) = none := by
  have second := chain.second table
  have second' := again.second table second
  obtain ⟨l, c, parts, one, rows'⟩ := rows_line rows more
  have same (eq : setextLines (10 :: (c ++ X)) = setextLines (10 :: (c ++ Z))) :
      setextStep context last (b ++ Z) = none := by
    rw [← no]
    refine (setextStep_same plain fun afterDef => ?_).symm
    obtain ⟨stop, all⟩ := setext_line_eq afterDef one
    rw [parts, append_assoc, append_assoc, cons_append, cons_append, all, all, eq]
  rcases setextLines_open rows' with ⟨_, all⟩ | ⟨isOpen, through⟩
  · exact same (by rw [all, all])
  have clear := chain.clear table l c parts one isOpen
  obtain ⟨stop, all⟩ := setext_line_eq (last.any (·.isDefinition)) one
  have nothing (eq : setextLines (10 :: Z) = none) : setextStep context last (b ++ Z) = none := by
    unfold setextStep
    rw [parts, append_assoc, cons_append, all, through, eq]
    cases stop <;> rfl
  rcases again with rfl | ⟨z, rfl⟩
  · exact nothing halt_nil.heading
  have step (y : Text) : setextLines (10 :: (h ++ 10 :: (r ++ 10 :: y))) = if underline h then some ([], h)
      else if setextEnds (h ++ [10]) then none
      else (setextLines (10 :: (r ++ 10 :: y))).map fun (text, last) => (10 :: h ++ text, last) := by
    rw [setextLines_cons, line_line table.one, rest_line table.one, setextEnds_line]
  have step' (y : Text) : setextLines (10 :: (r ++ 10 :: y)) = if setextEnds (r ++ [10]) then none
      else (setextLines (10 :: y)).map fun (text, last) => (10 :: r ++ text, last) := by
    rw [setextLines_cons, line_line table.two, rest_line table.two, setextEnds_line]
    have : underline r = false := Bool.eq_false_iff.mpr fun h => underline_units h table.pipe
    rw [this]
    rfl
  by_cases under : underline h = true
  · refine same ?_
    rw [through, through, table.eq, step, step, under]
    rfl
  by_cases ends : setextEnds (h ++ [10]) = true
  · exact nothing (by rw [step, ite_eq_right under, ite_eq_left ends])
  by_cases ends' : setextEnds (r ++ [10]) = true
  · exact nothing (by rw [step, ite_eq_right under, ite_eq_right ends, step', ite_eq_left ends']; rfl)
  cases found : setextLines (10 :: z) with
  | none =>
    exact nothing (by
      rw [step, ite_eq_right under, ite_eq_right ends, step', ite_eq_right ends', found]; rfl)
  | some last' =>
    obtain ⟨t, below⟩ := last'
    have lf := setextLines_start found
    -- The whole text of the heading.
    have whole : l ++ ((10 :: c).dropLast ++ (10 :: h ++ (10 :: r ++ t))) = b ++ (h ++ 10 :: (r ++ t)) := by
      have := rows_close rows'
      rw [parts]
      calc l ++ ((10 :: c).dropLast ++ (10 :: h ++ (10 :: r ++ t)))
          = l ++ (((10 :: c).dropLast ++ [10]) ++ (h ++ 10 :: (r ++ t))) := by simp
        _ = _ := by rw [this]; simp
    unfold setextStep
    conv => lhs; arg 1; rw [parts, append_assoc, cons_append, all, through, step, ite_eq_right under,
      ite_eq_right ends, step', ite_eq_right ends', found]
    cases stop with
    | true => rfl
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte, Option.map_some, Option.bind_some, whole]
      obtain ⟨header, hit, columns⟩ := table.head
      have pipe : (b ++ (h ++ 10 :: (r ++ t))).any (fun u => u == 58 || u == 124) = true :=
        any_eq_true.mpr ⟨124, by simp [table.pipe], by decide⟩
      have inside : tableInside context (b ++ (h ++ 10 :: (r ++ t))).length (b ++ (h ++ 10 :: (r ++ t)))
          (b ++ (h ++ 10 :: (r ++ 10 :: z))) = true := by
        refine inside_clear clear second ?_ (fun n src size => ?_) _ _ (Nat.le_refl _)
        · unfold delimited at second' ⊢
          rw [line_line table.one] at second' ⊢
          exact second'
        · cases n with
          | zero => simp at size
          | succ n =>
            unfold tableInside
            rw [rest_line table.one, table.header lf, hit]
            simp [Context.isLazy, plain, columns]
      rw [pipe, inside]
      rfl

/-- The paragraph ends at the same place. -/
theorem Chain.paragraph (chain : Chain X b) (rows : Rows b) (more : b ≠ [])
    (table : TableAt X h r x) (again : Again Z h r)
    (short : (Marked.paragraph false (tableHeader (b ++ X)).isNone (b ++ X)).length ≤ b.length) :
    tableHeader (b ++ Z) = tableHeader (b ++ X) ∧
      Marked.paragraph false (tableHeader (b ++ X)).isNone (b ++ Z) =
        Marked.paragraph false (tableHeader (b ++ X)).isNone (b ++ X) := by
  have second := chain.second table
  have second' := again.second table second
  obtain ⟨l, c, rfl, one, rows⟩ := rows_line rows more
  simp only [append_assoc, cons_append] at short ⊢
  refine ⟨(header_same one rows second second').symm, ?_⟩
  generalize (tableHeader (l ++ 10 :: (c ++ X))).isNone = flag at short ⊢
  rw [paragraph_line _ _ one] at short ⊢
  rw [paragraph_line _ _ one]
  congr 1
  rcases moreLines_rows (paragraphEnds false flag) (X := X) (Y := Z) rows fun c' _ more rows => by
      obtain ⟨m, a, rfl, two, rows⟩ := rows_line rows more
      have same : delimited (a ++ X) = delimited (a ++ Z) := by
        cases rows with
        | nil => rw [nil_append, nil_append, second, second']
        | @cons n a three _ =>
          unfold delimited
          rw [append_assoc, append_assoc, cons_append, cons_append, line_line three, line_line three]
      rw [append_assoc, append_assoc, cons_append, cons_append, paragraphEnds_line (x := a ++ X) _ _ two,
        paragraphEnds_line (x := a ++ Z) _ _ two, same]
    with ⟨eq, _⟩ | ⟨old, new⟩
  · exact eq.symm
  · rw [old] at short ⊢
    rw [new]
    have stop : paragraphEnds false flag X = true := by
      cases on : paragraphEnds false flag X with
      | true => rfl
      | false =>
        rw [moreLines_cons, on] at short
        have := length_pos_iff.mpr table.some
        simp only [length_append, length_cons, length_dropLast, Bool.false_eq_true, ↓reduceIte] at short
        omega
    have stop' : paragraphEnds false flag Z = true := by
      rcases again with rfl | ⟨z, rfl⟩
      · simp [paragraphEnds, Marked.line]
      · have is : flag = true := by
          cases flag with
          | true => rfl
          | false => rw [table.ends] at stop; contradiction
        obtain ⟨header, hit, _⟩ := table.head
        unfold paragraphEnds
        rw [is, table.header (.inr ⟨z, rfl⟩), hit]
        simp
    rw [moreLines_cons, moreLines_cons, stop, stop']
    rfl

/-! ## The steps of the paragraph -/

variable {unicode : Unicode} {lexer : Lexer} {tokens rest : List Token} {q : Text} {s₁ : Step}
  {later : List Step} {above below : List Token} {t : Token} {fenced : Token → Nat}

/-- The next step goes into the same token, or it makes the next one. -/
theorem Point.after
    (point : Point unicode lexer context tokens X last q b s (s₁ :: later) above t below) :
    ∃ above' t' below', Point unicode lexer context tokens X (some s.token) (q ++ b.take s.size)
      (b.drop s.size) s₁ later above' t' below' ∧
      (s₁.amends = true ∧ t' = t ∧ below' = below ∨ s₁.amends = false ∧ below = t' :: below') := by
  have took := step_took point.ready (by simp [point.more]) point.step
  have left : (b ++ X).drop s.size = b.drop s.size ++ X := drop_append_of_le_length point.short
  have ready := took.ready
  rw [left] at ready
  obtain ⟨more, h, short, reads⟩ := point.reads
  have ready₁ := (step_took ready (by simp [more]) h).ready
  rw [drop_append_of_le_length short] at ready₁
  obtain ⟨t', below', eq, ⟨m, raw⟩, kind, defines⟩ := made_first ready₁ reads
  have sum := made_raws ready₁ reads
  rw [eq, raws_first, show rawOf (some s₁.token) = s₁.token.raw from rfl, ← raw, append_assoc] at sum
  have made' := point.made
  rw [made_cons, eq] at made'
  have own : q ++ b.take s.size = raws Token.raw above ++ s.token.raw := by
    have := took.rawOf
    rw [take_append_of_le_length point.short] at this
    rw [this, ← point.start]
    simp
  have parts (above' : List Token) (split : tokens = above' ++ t' :: below')
      (start : raws Token.raw above' ++ (if s₁.amends then s.token.raw else []) = q ++ b.take s.size) :
      Point unicode lexer context tokens X (some s.token) (q ++ b.take s.size) (b.drop s.size) s₁ later
        above' t' below' :=
    ⟨more, h, short, ready, reads, split, eq, start, kind, defines,
      ⟨m, raw.symm, (append_cancel_left sum).symm⟩,
      by rw [append_assoc, take_append_drop, point.whole], by simp, ⟨_, own⟩⟩
  cases amends : s₁.amends with
  | true =>
    rw [amends] at made'
    obtain ⟨rfl, rfl⟩ : t' = t ∧ below' = below := by simpa using made'
    exact ⟨above, t', below', parts above point.split (by rw [amends, own]; rfl), .inl ⟨rfl, rfl, rfl⟩⟩
  | false =>
    rw [amends] at made'
    obtain ⟨rfl, rfl⟩ : s.token = t ∧ t' :: below' = below := by simpa using made'
    refine ⟨above ++ [s.token], t', below', parts _ (by rw [point.split]; simp) ?_, .inr ⟨rfl, rfl⟩⟩
    rw [amends, own, raws_append]
    simp [raws]

theorem paragraphStep_size {src : Text} (h : paragraphStep context last src = some s) :
    s.size = (Marked.paragraph false (tableHeader src).isNone src).length := by
  unfold paragraphStep at h
  split at h
  · contradiction
  · dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h <;> · cases h; rfl
      · cases h; rfl

theorem blank_foot {c : Text} (h : c.all blankUnit = true) : blank (lastRow c) = true := by
  refine all_eq_true.mpr fun u member => ?_
  unfold lastRow at member
  rw [mem_reverse] at member
  have other := all_eq_true.mp all_takeWhile u member
  have inside : u ∈ c :=
    (dropLast_sublist c).subset (mem_reverse.mp ((takeWhile_prefix _).subset member))
  have := all_eq_true.mp h u inside
  simp only [blankUnit, spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq, bne_iff_ne] at other this ⊢
  simpa [other] using this

/-- If text stands right above the cut, then all steps of the paragraph are in `Chain`. -/
theorem Point.chain (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (labels : Cut.settled Token.kind Token.raw Token.isDefinition fenced [] tokens X = true)
    (rows : Rows (raws Token.raw tokens)) (here : blank (Marked.line X) = false)
    (kind : t.kind = .paragraph) (gaps : ∀ g ∈ below, Cut.blank g.raw = true ∧ g.kind = .other)
    (point : Point unicode lexer context tokens X last q b s later above t below)
    (h : paragraphStep context last (b ++ X) = some s) (text : blank (Marked.line (b ++ X)) = false)
    (foot : blank (lastRow b) = false) : Chain X b := by
  generalize size : b.length = n
  induction n using Nat.strongRecOn generalizing b last q s later above with
  | ind n ih =>
    have rowsB : Rows b := Rows.later (q := q) (by rw [point.whole]; exact rows)
    have full : Marked.line X ≠ [] := by intro none; rw [none] at here; simp [blank] at here
    have visible : ∃ v ∈ X, blankUnit v = false := (pads_line here).2
    have read := paragraphStep_size h
    obtain ⟨b', eq, rows'⟩ := paragraph_split rowsB point.more full (by rw [← read]; exact point.short)
    generalize raw : paragraph false (tableHeader (b ++ X)).isNone (b ++ X) = p at eq read
    subst eq
    have left : (p ++ 10 :: b').drop s.size = 10 :: b' := by rw [read]; exact drop_left
    have same : Marked.line (p ++ 10 :: b' ++ X) = Marked.line (p ++ 10 :: b') := by
      obtain ⟨l, c, eq, one, _⟩ := rows_line rowsB (by simp)
      rw [eq, append_assoc, cons_append, line_line one, line_line one]
    refine .read rows' (by rw [← same]; exact text) raw fun more' => ?_
    have foot' : blank (lastRow b') = false := by rwa [lastRow_cons rows' more'] at foot
    cases later with
    | nil =>
      have := point.reads
      rw [left] at this
      exact absurd this (by simp [Reads])
    | cons s₁ later =>
      obtain ⟨above₁, t₁, below₁, next, which⟩ := point.after
      rw [left] at next
      have shown' : ∃ v ∈ b' ++ X, blankUnit v = false := by
        obtain ⟨v, m, h⟩ := visible; exact ⟨v, by simp [m], h⟩
      -- No other block stands right below the paragraph.
      have none {last' : Option Token} {q' b'' : Text} {s' : Step} {later' : List Step}
          {above' below' : List Token} {t' : Token}
          (point' : Point unicode lexer context tokens X last' q' b'' s' later' above' t' below')
          (text' : blank (Marked.line (b'' ++ X)) = false) (alone : s'.amends = false)
          (member : t' ∈ below) : False := by
        obtain ⟨isBlank, other⟩ := gaps t' member
        have full := step_shown point'.step text' alone (by rw [← point'.kind]; exact other)
        obtain ⟨m, eq, _⟩ := point'.part
        unfold Cut.blank at isBlank full
        rw [eq, all_append, full] at isBlank
        contradiction
      rcases step_lf shown' next.step with ⟨_, alone, info, size₁⟩ | ⟨text', amends, size₁⟩
      · exfalso
        obtain ⟨amends, _⟩ | ⟨_, rfl⟩ := which
        · rw [alone] at amends; contradiction
        have white : space (10 :: (b' ++ X)) <+: 10 :: (b' ++ X) := space_prefix _
        cases later with
        | nil =>
          have done : (10 :: b').drop s₁.size = [] := next.reads
          have all : 10 :: b' <+: space (10 :: (b' ++ X)) :=
            prefix_of_prefix_length_le ⟨X, rfl⟩ white (by rw [← size₁]; exact drop_eq_nil_iff.mp done)
          have isBlank := blank_foot (c := b') (all_eq_true.mpr fun u m =>
            space_units _ u (all.subset (mem_cons_of_mem _ m)))
          rw [foot'] at isBlank; contradiction
        | cons s₂ later =>
          obtain ⟨above₂, t₂, below₂, next₂, which₂⟩ := next.after
          have left₁ : (10 :: (b' ++ X)).drop (space (10 :: (b' ++ X))).length =
              (10 :: b').drop s₁.size ++ X := by
            rw [← size₁]; exact drop_append_of_le_length (l₁ := 10 :: b') next.short
          have text' : blank (Marked.line ((10 :: b').drop s₁.size ++ X)) = false := by
            obtain ⟨v, m, h⟩ := shown'
            rw [← left₁]; exact space_rest ⟨v, mem_cons_of_mem _ m, h⟩
          have alone : s₂.amends = false := by
            cases amends : s₂.amends with
            | false => rfl
            | true =>
              obtain ⟨u, eq, ⟨_, _, one, _⟩ | prose⟩ :=
                (step_made (by simp [next₂.more]) next₂.step).1 amends
              · rw [space_empty text'] at one; contradiction
              · cases eq
                simp [Token.isParagraph, Token.isText, info] at prose
          rcases which₂ with ⟨amends, _⟩ | ⟨_, rfl⟩
          · rw [alone] at amends; contradiction
          · exact none next₂ text' alone (by simp)
      · obtain ⟨_, rfl, rfl⟩ | ⟨alone, _⟩ := which
        · cases later with
          | nil =>
            have := next.reads
            rw [size₁] at this
            exact (more' this).elim
          | cons s₂ later =>
            obtain ⟨above₂, t₂, below₂, next₂, which₂⟩ := next.after
            rw [size₁] at next₂
            simp only [drop_succ_cons, drop_zero] at next₂
            rcases which₂ with ⟨_, rfl, rfl⟩ | ⟨alone, rfl⟩
            · have is : s₂.token.kind = .paragraph := next₂.kind.symm.trans kind
              have no {k : Cut.Kind} (eq : s₂.token.kind = k) (other : k ≠ .paragraph) : Chain X b' :=
                (other (eq.symm.trans is)).elim
              rcases step_rule next₂.step with h | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ |
                ⟨_, ⟨_, k⟩, _⟩ | ⟨_, k, _⟩ | h | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨h, _⟩ | ⟨_, k, _⟩
              · simp [spaceStep, space_empty text'] at h
              · exact no k (by decide)
              · exact no k (by decide)
              · exact no k (by decide)
              · exact no k (by decide)
              · exact no k (by decide)
              · exact no k (by simp)
              · exact no k (by decide)
              · exfalso
                obtain ⟨d, hit, size₂, _⟩ := definitionStep_some h
                have plain : t₂.isDefinition = false := by
                  cases d : t₂.isDefinition with
                  | false => rfl
                  | true => rw [definition_kind d] at kind; contradiction
                exact (next₂.undefined shown labels (by rw [kind]; simp) plain text').inside hit
                  (by rw [← size₂]; exact next₂.short)
              · exact no k (by decide)
              · exact no k (by decide)
              · exact ih b'.length (by rw [← size]; simp only [length_append, length_cons]; omega) next₂ h
                  text' foot' rfl
              · exact no k (by decide)
            · exact (none next₂ text' alone (by simp)).elim
        · rw [amends] at alone; contradiction

/-! ## What the cut rule sees -/

/-- The first visible unit of a line that no other block can start with. -/
def Head (h : Text) : Prop :=
  ∃ n u t, n ≤ 3 ∧ h = replicate n 32 ++ u :: t ∧ blankUnit u = false ∧ u ≠ 60 ∧ u ≠ 91

theorem Head.start {h y : Text} (head : Head h) : Start (h ++ y) := by
  obtain ⟨n, u, t, near, rfl, visible, _⟩ := head
  rw [append_assoc, cons_append]
  exact start_at _ near visible

theorem Head.noHtml {h y : Text} {fold atEnd : Bool} (head : Head h) :
    htmlStart 3 fold atEnd (h ++ y) = false := by
  obtain ⟨n, u, t, near, rfl, visible, other, _⟩ := head
  have pad : u ≠ 32 := by rintro rfl; revert visible; decide
  have width : indent (replicate n 32 ++ u :: t ++ y) = n := by
    unfold indent
    rw [append_assoc, takeWhile_append_of_pos (by intro v m; rw [eq_of_mem_replicate m]; rfl), cons_append,
      takeWhile_cons_of_neg (by simpa using pad)]
    simp
  unfold htmlStart within
  rw [width, append_assoc, drop_left' (by simp), cons_append]
  simp only [Bool.and_eq_false_iff]
  right
  split
  · rename_i eq; exact (other (cons.inj eq).1).elim
  · rfl

theorem three_parts {v l m : Text} (h : v.splitOn 10 = [l, m, []]) :
    v = l ++ 10 :: (m ++ [10]) ∧ 10 ∉ l ∧ 10 ∉ m := by
  have join := intercalate_splitOn (xs := v) (10 : UInt16)
  rw [h] at join
  have join : l ++ 10 :: (m ++ [10]) = v := by simpa [intercalate_cons_cons] using join
  have size := congrArg length h
  rw [← join, splitOn_append_cons_self, splitOn_append_cons_self, length_append, length_append] at size
  have parts (w : Text) (inside : 10 ∈ w) : 2 ≤ (w.splitOn 10).length := by
    obtain ⟨p, r, rfl⟩ := append_of_mem inside
    rw [splitOn_append_cons_self, length_append]
    have one := length_pos_iff.mpr (splitOn_ne_nil (10 : UInt16) p)
    have two := length_pos_iff.mpr (splitOn_ne_nil (10 : UInt16) r)
    omega
  have some (w : Text) := length_pos_iff.mpr (splitOn_ne_nil (10 : UInt16) w)
  have a := some l
  have b := some m
  have c := some []
  simp only [length_cons, length_nil] at size
  exact ⟨join.symm, fun i => by have := parts l i; omega, fun i => by have := parts m i; omega⟩

/-- The two lines of the witness. -/
theorem table_witness {w : Text} (h : Interrupt.tableWitness w = true) :
    ∃ l m, w = l ++ 10 :: (m ++ [10]) ∧ 10 ∉ l ∧ 10 ∉ m ∧ 124 ∈ m ∧ (blank l = false → Head l) := by
  unfold Interrupt.tableWitness at h
  split at h
  · rename_i l m parts
    obtain ⟨eq, one, two⟩ := three_parts parts
    simp only [Bool.and_eq_true, Bool.not_eq_true', contains_eq_mem, decide_eq_true_eq] at h
    refine ⟨l, m, eq, one, two, h.1.1.2, fun text => ?_⟩
    have other := h.2
    have pad : l.takeWhile Interrupt.blank = replicate (l.takeWhile Interrupt.blank).length 32 :=
      eq_replicate_iff.mpr ⟨rfl, fun v m => by
        simpa [Interrupt.blank] using all_eq_true.mp all_takeWhile v m⟩
    have split := takeWhile_append_dropWhile (p := Interrupt.blank) (l := l)
    unfold Interrupt.opensOther at other
    rw [Bool.or_eq_false_iff] at other
    obtain ⟨four, inner⟩ := other
    have near : (l.takeWhile Interrupt.blank).length ≤ 3 := Nat.le_of_not_lt fun far => by
      have : [32, 32, 32, 32] <+: l := by
        rw [← split, pad]
        obtain ⟨k, more⟩ : ∃ k, (l.takeWhile Interrupt.blank).length = k + 4 := Nat.exists_eq_add_of_le' far
        rw [more]
        exact ⟨replicate k 32 ++ l.dropWhile Interrupt.blank, by simp [replicate_succ]⟩
      rw [isPrefixOf_iff_prefix.mpr this] at four; contradiction
    unfold Interrupt.indented at inner
    rw [decide_eq_true near, Bool.true_and] at inner
    cases rest : l.dropWhile Interrupt.blank with
    | nil =>
      rw [rest, append_nil] at split
      have : blank l = true := all_eq_true.mpr fun v m => by
        rw [← split, pad] at m
        rw [eq_of_mem_replicate m]; decide
      rw [text] at this; contradiction
    | cons u t =>
      rw [rest] at inner split
      dsimp only at inner
      rw [Bool.or_eq_false_iff] at inner
      have first := inner.1
      simp only [head?_cons, Option.any_some, contains_eq_mem, mem_cons, not_mem_nil, or_false,
        decide_eq_false_iff_not, not_or] at first
      have pad' : u ≠ 32 := by
        have := head?_dropWhile_not Interrupt.blank l
        rw [rest] at this
        simpa [Interrupt.blank] using this
      have lf : u ≠ 10 := by
        rintro rfl
        exact one (by rw [← split]; simp)
      exact ⟨_, u, t, near, by rw [← pad]; exact split.symm, by simp [blankUnit, pad', first.1, lf],
        first.2.2, first.2.1⟩
  · contradiction

/-- An item that can interrupt a paragraph is an item. -/
theorem listInterrupts_start {s : Text} (h : listInterrupts s = true) : listStart 3 s = true := by
  unfold listInterrupts within at h
  unfold listStart within
  simp only [Bool.and_eq_true] at h ⊢
  obtain ⟨near, ⟨⟨some, _⟩, tab⟩, _⟩ := h
  refine ⟨near, some, ?_⟩
  unfold breaks
  cases first : ((s.drop (indent s)).drop (bullet (s.drop (indent s)))).head? with
  | none => rfl
  | some u =>
    rw [first] at tab
    simp only [Option.any_some, spaceTab, HtmlGap.horizontal] at tab
    simp only [Option.all_some, blankUnit]
    rw [Bool.or_eq_true] at tab
    rcases tab with h | h <;> simp [h]

/-- A table of the run is a table behind the cut. -/
theorem tableAt_of {w : Text} (plain : context.column = none)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (isTable : rest.head?.map Token.kind = some .table) (pre : w <+: X)
    (h : Interrupt.tableWitness w = true) :
    ∃ l m x, TableAt X l m x ∧ Head l ∧ blank l = false ∧ w = l ++ 10 :: (m ++ [10]) := by
  obtain ⟨l, m, rfl, one, two, pipe, head⟩ := table_witness h
  obtain ⟨x, rfl⟩ := pre
  cases rest with
  | nil => simp at isTable
  | cons T rest =>
    have kind : T.kind = .table := by simpa using isTable
    have whole := rest_raws shown
    rcases run_opens (fun _ h => by simp at h) shown with ⟨_, _, no, _⟩ | ⟨last', s', h, alone, _, k, _⟩
    · contradiction
    rw [show T.raw ++ (rest.map Token.raw).flatten = raws Token.raw (T :: rest) from (raws_first ..).symm,
      whole] at h
    have full : l ++ 10 :: (m ++ [10]) ++ x ≠ [] := by simp
    obtain ⟨space, noFence, noHeading, noHr, noQuote, noList, table⟩ := step_table h alone
      (k.symm.trans kind)
    simp only [append_assoc, cons_append, nil_append] at *
    have text : blank l = false := by
      have := space_nil (spaceStep_none space) full
      rwa [line_line one] at this
    refine ⟨l, m, x, ⟨rfl, one, two, pipe, ?_, ?_⟩, head text, text, rfl⟩
    · simp only [tableStep, Option.map_eq_some_iff, tableAt_eq plain, Option.bind_eq_some_iff] at table
      obtain ⟨_, ⟨header, found, columns⟩, _⟩ := table
      exact ⟨header, found, by rw [columns]; rfl⟩
    · have some : l ≠ [] := by rintro rfl; simp [blank] at text
      have rule : hr 3 (l ++ 10 :: (m ++ 10 :: x)) = false := by
        unfold hrStep at noHr
        split at noHr
        · contradiction
        · rename_i no; simpa using no
      have title : headingStart 3 (l ++ 10 :: (m ++ 10 :: x)) = false := by
        unfold headingStep heading at noHeading
        split at noHeading
        · contradiction
        · rename_i no; simpa using no
      have code : fenceStart 3 (l ++ 10 :: (m ++ 10 :: x)) = false := by
        cases c : fenceStart 3 (l ++ 10 :: (m ++ 10 :: x)) with
        | false => rfl
        | true =>
          unfold fenceStep fence at noFence
          rw [c, ite_eq_left rfl, rest_line one] at noFence
          simp at noFence
      have item : listInterrupts (l ++ 10 :: (m ++ 10 :: x)) = false := by
        cases c : listInterrupts (l ++ 10 :: (m ++ 10 :: x)) with
        | false => rfl
        | true =>
          have start := listInterrupts_start c
          rcases (listStep_none (by simp)).mp noList with no | ⟨_, no⟩ | no
          · rw [start] at no; contradiction
          · rw [c] at no; contradiction
          · simp [itemStart, start, rule] at no
      unfold paragraphEnds
      rw [line_line one, rest_line one, text, rule, title, quoteStep_none.mp noQuote, code,
        (head text).noHtml, item]
      simp [some]

/-- A table right below a paragraph. -/
theorem mode_table {w : Text} (plain : context.column = none) (rows : Rows (raws Token.raw tokens))
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (labels : Cut.settled Token.kind Token.raw Token.isDefinition fenced [] tokens X = true)
    (is : Cut.above Token.kind Token.raw tokens = .paragraph)
    (alone : Cut.alone Token.kind Token.raw tokens = true)
    (isTable : rest.head?.map Token.kind = some .table) (pre : w <+: X)
    (h : Interrupt.tableWitness w = true) (next : Next (raws Token.raw tokens) X Z) :
    Mode unicode lexer context tokens X Z := by
  obtain ⟨l, m, x, table, head, text, eq⟩ := tableAt_of plain shown isTable pre h
  have here : blank (Marked.line X) = false := by rw [table.line]; exact text
  have again : Again Z l m ∨ [10, 10] <:+ raws Token.raw tokens ∧ Start Z := by
    rcases next with rfl | follows
    · exact .inl (.inl rfl)
    rcases follows_cases follows with shares | ⟨gap, next⟩
    · have parts : w = (l ++ 10 :: m) ++ [10] := by rw [eq]; simp
      obtain ⟨z, more⟩ := shares.lines pre (by rw [parts]; exact getLast?_concat) (by
        rw [eq]
        simp [count_append, count_eq_zero.mpr table.one, count_eq_zero.mpr table.two])
      exact .inl (.inr ⟨z, by rw [← more, eq]; simp⟩)
    · refine .inr ⟨gap, ?_⟩
      rcases gap_cases next with calm | ⟨_, _, entry⟩
      · exact calm.begins
      · obtain ⟨_, lead, _⟩ := entry.lead; exact lead.start
  obtain ⟨ts, P, gaps, last, full, _, paragraph⟩ := foot is (by simp) alone
  have kind := paragraph rfl
  refine ⟨by rw [table.eq]; exact head.start, by rw [table.eq]; simp, ?_, ?_, fun defines _ => ?_⟩
  · rcases again with (rfl | ⟨z, rfl⟩) | ⟨_, start⟩
    · exact .inl rfl
    · exact head.start
    · exact start
  · intro last' q b s later above t below point text'
    have rowsB : Rows b := Rows.later (q := q) (by rw [point.whole]; exact rows)
    have split := last.split
    rw [point.split] at split
    refine ⟨fun h => ?_, fun h all => ?_, ?_, fun noTable noHeading h => ?_⟩
    · exfalso
      have is := point.kind.trans (quoteStep_kind h).1
      rcases split_cases split with ⟨_, rfl, _⟩ | ⟨member, _⟩ | ⟨member, _⟩
      · rw [kind] at is; contradiction
      · exact (last.plain t member).2.2 is
      · rw [(last.gap t member).2] at is; contradiction
    · exfalso
      obtain ⟨⟨ordered, is⟩, _⟩ := listStep_kind h
      rw [← point.kind] at is
      rcases split_cases split with ⟨_, rfl, _⟩ | ⟨_, member⟩ | ⟨member, _⟩
      · rw [kind] at is; contradiction
      · obtain ⟨m', _, left⟩ := point.part
        rw [Bool.eq_false_iff] at full
        refine full (all_eq_true.mpr fun u inside => ?_)
        have : u ∈ b.drop s.size := by
          rw [left, mem_append]
          right
          unfold Cut.raws
          exact mem_flatten.mpr ⟨_, mem_map_of_mem member, inside⟩
        have := all_eq_true.mp all u this
        simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at this
        rcases this with (rfl | rfl) | rfl <;> decide
      · rw [(last.gap t member).2] at is; contradiction
    · exact point.table_ends shown rowsB last.split (fun g m => (last.gap g m).2) (by rw [kind]; simp)
    · have prose : t.kind = .paragraph ∨ t.kind = .text := by
        rw [point.kind]
        exact h.imp (fun h => (paragraphStep_kind h).1) fun h => (textStep_kind h.2).1
      obtain ⟨rfl, rfl⟩ : t = P ∧ below = gaps := by
        rcases split_cases split with ⟨_, rfl, rfl⟩ | ⟨member, _⟩ | ⟨member, _⟩
        · exact ⟨rfl, rfl⟩
        · have := last.plain t member
          exact (prose.elim this.1 this.2.1).elim
        · have := (last.gap t member).2
          rcases prose with h | h <;> · rw [h] at this; contradiction
      have read : paragraphStep context last' (b ++ X) = some s := by
        rcases h with h | ⟨_, h⟩
        · exact h
        · rw [point.kind, (textStep_kind h).1] at kind; contradiction
      cases foot' : blank (lastRow b) with
      | true =>
        exact (held_foot rowsB point.more text' foot').prose plain noTable noHeading (.inl read)
      | false =>
        have chain := Point.chain shown labels rows here kind last.gap point read text' foot'
        rcases again with again | ⟨gap, _⟩
        · obtain ⟨header, same⟩ := chain.paragraph rowsB point.more table again
            (by rw [← paragraphStep_size read]; exact point.short)
          refine ⟨?_, chain.setext plain rowsB point.more table again noHeading, .inl ?_⟩
          · simp only [tableStep, Option.map_eq_none_iff, tableAt_eq plain] at noTable ⊢
            rw [header]; exact noTable
          · rw [← read]
            unfold paragraphStep
            rw [header, same]
        · rw [point.last_blank rowsB text' gap] at foot'; contradiction
  · rw [above_definition shown defines] at is; contradiction

/-- The whole rule for a cut. -/
theorem mode_splits {leaks : Token → Bool} (plain : context.column = none)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (h : Cut.splits Token.kind Token.raw leaks Token.isDefinition fenced tokens
      (rest.head?.map Token.kind) X = true)
    (next : Next (raws Token.raw tokens) X Z) : Mode unicode lexer context tokens X Z := by
  simp only [Cut.splits, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at h
  obtain ⟨⟨⟨last, _⟩, labels⟩, (h | h) | h⟩ := h
  · exact mode_ends plain (rows_iff.mpr (.inr last)) shown h next
  · have rows : Rows (raws Token.raw tokens) := rows_iff.mpr (.inr last)
    simp only [Cut.stops, Bool.and_eq_true, Bool.or_eq_true] at h
    rcases h.2 with h | h
    · simp only [Interrupt.accept, Bool.and_eq_true] at h
      obtain ⟨n, _, h⟩ := any_eq_true.mp h.2
      have pre := take_prefix n X
      simp only [Interrupt.witness, Bool.or_eq_true, Bool.and_eq_true, bne_iff_ne, beq_iff_eq] at h
      rcases h with (⟨some, h⟩ | ⟨⟨alone, is⟩, h⟩) | ⟨⟨⟨alone, is⟩, table⟩, h⟩
      · exact mode_block plain rows shown some pre h next
      · exact mode_number rows shown is alone pre h next
      · exact mode_table plain rows shown labels is alone table pre h next
    · exact mode_other rows shown h next
  · exact mode_run h next

end

end Incremental.Marked
