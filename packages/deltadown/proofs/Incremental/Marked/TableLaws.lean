import Incremental.Marked.TableRead

/-!
# The laws for a table

The stream reads new rows alone and puts them below the ones it knows. The table rule of Marked
does the same: it goes from line to line, and a row depends only on its line and the header.
-/
namespace Incremental.Marked
open List

/-! ## Rows that the stream reads alone -/

/-- No block ends the table at a line that starts with a pipe. -/
theorem rowEnds_pipe {s : Text} (first : s.head? = some 124) : rowEnds s = false := by
  cases s with
  | nil => simp at first
  | cons u t =>
    obtain rfl : u = 124 := by simpa using first
    simp [rowEnds, line, blank, HtmlGap.horizontal, hr, headingStart, quoteStart, codeLine, codeStart, fenceStart,
      listStart, htmlStart, within, indent, bullet, BlockCuts.bullet, digit, HtmlOpener.digit, isPrefixOf, tildes, ticks]

theorem tableRows_line {l x : Text} (one : 10 ∉ l) (goes : rowEnds (l ++ 10 :: x) = false) :
    tableRows (l ++ 10 :: x) = l ++ 10 :: tableRows x := by
  rw [tableRows, goes, line_line one, rest_line one, next_line one]
  simp

theorem tableRows_last {l : Text} (one : 10 ∉ l) (some : l ≠ []) (goes : rowEnds l = false) : tableRows l = l := by
  rw [tableRows, goes, (line_whole one).1, (line_whole one).2]
  simp [some]

/-- All lines of the body are rows, and none is blank. -/
structure Taken (body : Text) (rows : List Text) (p : Text) : Prop where
  eq : body = packed rows ++ p
  single : ∀ l ∈ rows, 10 ∉ l ∧ l.all cellPad = false
  last : 10 ∉ p
  full : p = [] ∨ p.all cellPad = false
  whole : tableRows body = body

theorem pipe_shown {l : Text} (first : l.head? = some 124) : l.all cellPad = false := by
  cases l with
  | nil => simp at first
  | cons u l =>
    obtain rfl : u = 124 := by simpa using first
    rw [all_cons, show cellPad 124 = false from rfl, Bool.false_and]

theorem taken_pipes {body : Text} (h : Pipes.skipProbe body = true) : ∃ rows p, Taken body rows p := by
  obtain ⟨rows, p, rfl, single, last⟩ := parted body
  refine ⟨rows, p, ?_⟩
  suffices all : (∀ l ∈ rows, l.all cellPad = false) ∧ (p = [] ∨ p.all cellPad = false) ∧
      tableRows (packed rows ++ p) = packed rows ++ p from
    ⟨rfl, fun l h => ⟨single l h, all.1 l h⟩, last, all.2.1, all.2.2⟩
  induction rows with
  | nil =>
    rw [show packed [] ++ p = p from rfl] at h ⊢
    rw [Pipes.skipProbe_last last, Bool.and_eq_true, beq_iff_eq] at h
    have some : p ≠ [] := by rintro rfl; simp at h
    exact ⟨by simp, .inr (pipe_shown h.1), tableRows_last last some (rowEnds_pipe h.1)⟩
  | cons l rows ih =>
    have one := single l mem_cons_self
    rw [packed_cons] at h ⊢
    rw [Pipes.skipProbe_line one, Bool.and_eq_true, Bool.and_eq_true, beq_iff_eq, Bool.or_eq_true] at h
    obtain ⟨⟨pipe, _⟩, more⟩ := h
    have first : (l ++ 10 :: (packed rows ++ p)).head? = some 124 := by rw [head?_append, pipe]; rfl
    rw [tableRows_line one (rowEnds_pipe first)]
    rcases more with none | more
    · have none := isEmpty_iff.mp none
      obtain ⟨noRows, rfl⟩ := append_eq_nil_iff.mp none
      obtain rfl : rows = [] := by cases rows <;> simp [packed] at noRows ⊢
      exact ⟨by simpa using pipe_shown pipe, .inl rfl, by
        rw [show packed [] ++ [] = ([] : Text) from rfl, tableRows]; rfl⟩
    · obtain ⟨a, b, c⟩ := ih more fun m h => single m (mem_cons_of_mem _ h)
      refine ⟨fun m h => ?_, b, by rw [c]⟩
      rcases mem_cons.mp h with rfl | h
      · exact pipe_shown pipe
      · exact a m h

/-- The bodies in the law for rows. -/
theorem taken {body : Text} (h : body = [] ∨ Pipes.skipProbe body = true ∨ isRows body = true) :
    ∃ rows p, Taken body rows p := by
  rcases h with rfl | h | h
  · exact ⟨[], [], rfl, by simp, by simp, .inl rfl, by rw [tableRows]; rfl⟩
  · exact taken_pipes h
  · simp only [isRows, Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨whole, each⟩ := h
    obtain ⟨rows, p, eq, single, last, _⟩ := tableRows_parts body
    rw [whole] at eq
    rw [eq, lines_packed (fun l h => (single l h).1) last, all_append, Bool.and_eq_true] at each
    have shown (l : Text) (h : (l.isEmpty || !l.all cellPad) = true) : l = [] ∨ l.all cellPad = false := by
      simpa using h
    refine ⟨rows, p, eq, fun l h => ⟨(single l h).1, ?_⟩, last, shown p (by simpa using each.2), whole⟩
    refine (shown l (all_eq_true.mp each.1 l h)).resolve_left ?_
    rintro rfl
    have := (single [] h).2
    simp [blank] at this

/-! ## The raw of the table -/

theorem trimLF_line {a l lf : Text} (one : 10 ∉ l) (some : l ≠ []) (ends : lf = [] ∨ lf = [10]) :
    trimEnd (· == 10) (a ++ l ++ lf) = a ++ l := by
  have keep : trimEnd (· == 10) (a ++ l) = a ++ l := trimEnd_self fun u h => by
    rw [getLast?_append, getLast?_eq_some_getLast some, Option.some_or, Option.some.injEq] at h
    have : u ∈ l := h ▸ getLast_mem some
    rw [beq_eq_false_iff_ne]
    rintro rfl
    exact one this
  rcases ends with rfl | rfl
  · rw [append_nil, keep]
  · rw [trimEnd_all (by simp), keep]

/-- The delimiter row is not empty. -/
theorem isHeader_ends {header : Text} (ok : isHeader header = true) :
    ∃ a l, header = a ++ l ++ [10] ∧ 10 ∉ l ∧ l ≠ [] := by
  obtain ⟨l, m, rfl, one, two, _, read⟩ := isHeader_lines ok
  refine ⟨l ++ [10], m, by simp, two, ?_⟩
  rintro rfl
  have : tableHeader (l ++ 10 :: ([] ++ [10])) = none := tableHeader_none one (by
    simp [delimited, line, within, indent, delimiter, delimiterCell])
  rw [columnsOf, this] at read
  simp at read

/-- Two lines and some rows end with a line of text. -/
theorem rows_ends {header p : Text} {rows : List Text} (ok : isHeader header = true)
    (single : ∀ l ∈ rows, 10 ∉ l ∧ l ≠ []) (last : 10 ∉ p) :
    ∃ a l, header ++ (packed rows ++ p) = a ++ l ++ (if p = [] then [10] else []) ∧ 10 ∉ l ∧ l ≠ [] := by
  by_cases none : p = []
  · subst none
    rw [ite_eq_left rfl, append_nil]
    rcases eq_nil_or_concat rows with rfl | ⟨init, final, rfl⟩
    · obtain ⟨a, l, eq, one, some⟩ := isHeader_ends ok
      exact ⟨a, l, by simpa [packed] using eq, one, some⟩
    · rw [concat_eq_append] at single ⊢
      obtain ⟨one, some⟩ := single final (by simp)
      exact ⟨header ++ packed init, final, by simp [packed], one, some⟩
  · rw [ite_eq_right none]
    exact ⟨header ++ packed rows, p, by simp, last, none⟩

section
variable {unicode : Unicode} {header body : Text}

theorem table_fill (links : Links) (raw : Text) (rows : List Text) :
    fill (inline unicode links) (.node raw (.table (alignsOf header)) (headRow header :: rows.map (bodyRow header))) =
      tableToken unicode links header (rows.map (cellsToken unicode links header)) raw := by
  rw [fill, fillAll_eq]
  simp [Info.job, tableToken, cellsToken]

theorem not_pad {l : Text} (shown : l.all cellPad = false) : l ≠ [] := by rintro rfl; simp at shown

/-- New rows below the header. -/
theorem rows_law (links : Links) (ok : isHeader header = true) (angle : 60 ∉ header ++ body)
    (free : Quick.unlabelled (header ++ body) = true)
    (h : body = [] ∨ Pipes.skipProbe body = true ∨ isRows body = true) :
    parse {} unicode links (header ++ body) = [tableToken unicode links header
      (Table.full (cellsToken unicode links header) (Stream.lines header) (Stream.lines body)).rows (header ++ body)] ∧
    definitions {} unicode (header ++ body) = [] := by
  obtain ⟨rows, p, taken⟩ := taken h
  have first := grid_step (unicode := unicode) (lexer := level unicode (header ++ body).length) (context := {})
    (last := none) (x := body) ok (fun m => angle (mem_append_left _ m)) rfl (definition_unlabelled free)
  obtain ⟨a, l, eq, one, some⟩ := rows_ends ok (fun l h => ⟨(taken.single l h).1, not_pad (taken.single l h).2⟩) taken.last
  rw [← taken.eq] at eq
  have shown : rowLines body = rows ++ if p.isEmpty then [] else [p] := by
    rw [taken.eq, rowLines_packed taken.single taken.last]
    · rcases taken.full with rfl | full
      · rfl
      · simp [full, not_pad full]
    · rcases taken.full with rfl | full
      · exact fun _ => rfl
      · simp [full]
  have stream : (Table.full (cellsToken unicode links header) (Stream.lines header) (Stream.lines body)).rows =
      (rowLines body).map (cellsToken unicode links header) := by
    rw [shown, taken.eq, full_rows _ _ (fun l h => (taken.single l h).1) taken.last]
  rw [taken.whole, eq, trimLF_line one some (by split <;> simp)] at first
  have more : a ++ l ≠ [] := by simp [some]
  have read : blocks {} unicode (header ++ body) = ([.node (header ++ body) (.table (alignsOf header))
      (headRow header :: (rowLines body).map (bodyRow header))], []) := by
    rw [eq]
    by_cases none : p = []
    · rw [ite_eq_left none] at first ⊢
      rw [blocks_lf more first rfl]
      rfl
    · rw [ite_eq_right none, append_nil] at first ⊢
      rw [blocks_single more first rfl]
      rfl
  refine ⟨?_, by rw [definitions, read]⟩
  rw [parse, read, stream, map_singleton, table_fill]

/-! ## A blank line below the table -/

theorem skipProbe_lf {body : Text} (h : Pipes.skipProbe body = true) (last : body.getLast? ≠ some 10) :
    Pipes.skipProbe (body ++ [10]) = true := by
  obtain ⟨rows, p, rfl, single, one⟩ := parted body
  have some : p ≠ [] := by
    rintro rfl
    rw [append_nil] at last h
    rcases rows_iff.mp (packed_rows single) with none | lf
    · rw [none] at h; simp [Pipes.skipProbe] at h
    · exact last lf
  clear last
  induction rows with
  | nil =>
    rw [show packed [] ++ p = p from rfl] at h ⊢
    rw [Pipes.skipProbe_line one, ← Pipes.skipProbe_last one, h]
    rfl
  | cons l rows ih =>
    have first := single l mem_cons_self
    rw [packed_cons] at h
    rw [append_assoc, packed_cons, Pipes.skipProbe_line first]
    rw [Pipes.skipProbe_line first, Bool.and_eq_true, Bool.or_eq_true] at h
    have more := h.2.resolve_left (by simp [some])
    rw [h.1, ← append_assoc, ih more fun m h => single m (mem_cons_of_mem _ h)]
    simp

/-- A table ends at a blank line. -/
theorem tableRows_gap {body rest : Text} (rows : Rows body) (whole : tableRows body = body) :
    tableRows (body ++ 10 :: rest) = body ∨ rest = [] := by
  by_cases none : rest = []
  · exact .inr none
  have stop : tableRows (10 :: rest) = [] := tableRows_none (by simp [rowEnds, line, blank, Marked.rest])
  rcases tableRows_rows rows with ⟨r, all, short⟩ | through
  · have := all []
    rw [append_nil, whole] at this
    rw [← this] at short
    exact (Nat.lt_irrefl _ short).elim
  · left
    rw [through, stop, append_nil]

/-- New rows, a blank line and another block. -/
theorem rows_gap_law (links : Links) {rest : Text} (ok : isHeader header = true) (angle : 60 ∉ header ++ body)
    (free : Quick.unlabelled (header ++ body ++ ([10, 10] ++ rest)) = true) (pipes : Pipes.skipProbe body = true)
    (last : body.getLast? ≠ some 10) (next : Quick.visible rest) (none : definitions {} unicode rest = []) :
    parse {} unicode links (header ++ body ++ ([10, 10] ++ rest)) = tableToken unicode links header
      (Table.full (cellsToken unicode links header) (Stream.lines header) (Stream.lines body)).rows (header ++ body) ::
        spaceToken [10, 10] :: parse {} unicode links rest ∧
    definitions {} unicode (header ++ body ++ ([10, 10] ++ rest)) = [] := by
  obtain ⟨rows, p, now⟩ := taken_pipes pipes
  have some : p ≠ [] := by
    rintro rfl
    have eq := now.eq
    rw [append_nil] at eq
    have rows := packed_rows fun l h => (now.single l h).1
    rw [← eq, rows_iff] at rows
    rcases rows with rfl | lf
    · simp [Pipes.skipProbe] at pipes
    · exact last lf
  have full := now.full.resolve_left some
  obtain ⟨_, _, later⟩ := taken_pipes (skipProbe_lf pipes last)
  have src : header ++ body ++ ([10, 10] ++ rest) = header ++ (body ++ [10] ++ 10 :: rest) := by simp
  have below : tableRows (body ++ [10] ++ 10 :: rest) = body ++ [10] := by
    refine (tableRows_gap (rows_iff.mpr (.inr (by simp))) later.whole).resolve_right ?_
    rintro rfl
    obtain ⟨_, _, eq, _⟩ := next
    contradiction
  have first := grid_step (unicode := unicode) (lexer := level unicode (header ++ body ++ ([10, 10] ++ rest)).length)
    (context := {}) (last := Option.none) (x := body ++ [10] ++ 10 :: rest) ok
    (fun m => angle (mem_append_left _ m)) rfl (definition_unlabelled (by rw [← src]; exact free))
  have trim : trimEnd (· == 10) (header ++ (body ++ [10])) = header ++ body := by
    have := trimLF_line (a := header ++ packed rows) (lf := [10]) now.last some (.inr rfl)
    simpa [now.eq] using this
  have shown : rowLines (body ++ [10]) = rows ++ [p] := by
    have eq : body ++ [10] = packed (rows ++ [p]) ++ [] := by rw [now.eq, packed_append]; simp [packed]
    rw [eq, rowLines_packed (p := [])]
    · simp
    · intro l h
      rcases mem_append.mp h with h | h
      · exact now.single l h
      · rw [mem_singleton] at h; subst h; exact ⟨now.last, full⟩
    · simp
    · simp
  have stream : (Table.full (cellsToken unicode links header) (Stream.lines header) (Stream.lines body)).rows =
      (rows ++ [p]).map (cellsToken unicode links header) := by
    rw [now.eq, full_rows _ _ (fun l h => (now.single l h).1) now.last]
    simp [some]
  rw [below, trim, shown, ← src] at first
  have more : header ++ body ≠ [] := by
    obtain ⟨a, l, rfl, _⟩ := isHeader_ends ok
    simp
  have read := blocks_gap more (anew_visible (.inr next)) first rfl
  refine ⟨?_, by rw [definitions, read]; exact none⟩
  rw [parse, read, stream, map_cons, map_cons]
  congr 1
  exact table_fill links _ _

/-! ## Complete rows before other text -/

/-- The table takes its rows and leaves `z`. What follows depends on `z` alone. -/
theorem table_blocks {x : Text} (ok : isHeader header = true) (angle : 60 ∉ header)
    (free : Quick.unlabelled (header ++ x) = true) :
    ∃ z, header ++ x = trimEnd (· == 10) (header ++ tableRows x) ++ z ∧ AtLF z ∧ blocks {} unicode (header ++ x) =
      (.node (trimEnd (· == 10) (header ++ tableRows x) ++ (behind {} unicode z).1) (.table (alignsOf header))
        (headRow header :: (rowLines (tableRows x)).map (bodyRow header)) :: (behind {} unicode z).2.1,
        (behind {} unicode z).2.2) := by
  have first := grid_step (unicode := unicode) (lexer := level unicode (header ++ x).length) (context := {})
    (last := none) (x := x) ok angle rfl (definition_unlabelled free)
  have more : header ++ x ≠ [] := by
    obtain ⟨a, l, rfl, _⟩ := isHeader_ends ok
    simp
  have took := step_took (fun _ h => by simp at h) more first
  have pre := took.raw rfl
  have whole : header ++ x = trimEnd (· == 10) (header ++ tableRows x) ++
      (header ++ x).drop (trimEnd (· == 10) (header ++ tableRows x)).length := by
    conv => lhs; rw [← take_append_drop (trimEnd (· == 10) (header ++ tableRows x)).length (header ++ x)]
    congr 1
    exact pre.symm
  have start : AtLF ((header ++ x).drop (trimEnd (· == 10) (header ++ tableRows x)).length) := by
    obtain ⟨l, m, rfl, one, two, _, read⟩ := isHeader_lines ok
    obtain ⟨columns, found⟩ := Option.isSome_iff_exists.mp read
    obtain ⟨pair, lines, _⟩ := Option.bind_eq_some_iff.mp found
    have := (table_raw (s := l ++ 10 :: (m ++ 10 :: x)) (by rw [tableHeader_two (y := []) one two]; exact lines)).2.2
    rw [line_line one, next_line one, line_line two, rest_line two, next_line two] at this
    simpa using this
  refine ⟨_, whole, start, ?_⟩
  unfold blocks
  rw [run_step (fun _ h => by simp at h) more first]
  have := run_behind (context := {}) (unicode := unicode) (n := (header ++ x).length)
    (t := .node (trimEnd (· == 10) (header ++ tableRows x)) (.table (alignsOf header))
      (headRow header :: (rowLines (tableRows x)).map (bodyRow header))) rfl start.blank (by rw [length_drop]; omega)
  exact congrArg (fun r => (r.1, [] ++ r.2)) this

theorem behind_lf {z : Text} (start : AtLF z) : (behind {} unicode z).1 = [] ∨ (behind {} unicode z).1 = [10] := by
  unfold behind
  dsimp only
  split
  · rename_i short
    obtain ⟨t, whole⟩ := space_prefix z
    cases gap : space z with
    | nil => exact .inl rfl
    | cons u more =>
      rw [gap] at short whole
      obtain rfl : more = [] := by simpa using short
      obtain rfl : u = 10 := by rw [← whole] at start; simpa [AtLF] using start
      exact .inr rfl
  · exact .inl rfl

theorem trimEnd_behind {p : UInt16 → Bool} {a b : Text} (h : ∃ u ∈ b, p u = false) :
    trimEnd p (a ++ b) = a ++ trimEnd p b := by
  obtain ⟨u, member, keep⟩ := h
  have some : b.reverse.dropWhile p ≠ [] := fun none => by
    have all := takeWhile_append_dropWhile (p := p) (l := b.reverse)
    rw [none, append_nil] at all
    have inside : u ∈ b.reverse.takeWhile p := by rw [all]; exact mem_reverse.mpr member
    have := all_eq_true.mp all_takeWhile u inside
    rw [keep] at this; contradiction
  unfold trimEnd
  rw [reverse_append, dropWhile_append, ite_eq_right (by rwa [isEmpty_iff])]
  simp

/-- If the table is the only token, its rule takes each of the lines. -/
theorem done_rows {done lf : Text} (ok : isHeader header = true) (last : done.getLast? = some 10)
    (eq : trimEnd (· == 10) (header ++ tableRows done) ++ lf = header ++ done) (small : lf = [] ∨ lf = [10]) :
    tableRows done = done ∧ ∃ rows, done = packed rows ∧ (∀ l ∈ rows, 10 ∉ l ∧ blank l = false) ∧
      trimEnd (· == 10) (header ++ done) ++ [10] = header ++ done := by
  obtain ⟨rows, p, whole, single, one, rest⟩ := tableRows_parts done
  obtain rfl : p = [] := by
    by_cases none : p = []
    · exact none
    · have := rest none
      rw [whole] at this
      rw [← this, getLast?_append, getLast?_eq_some_getLast none, Option.some_or, Option.some.injEq] at last
      exact (one (last ▸ getLast_mem none)).elim
  rw [append_nil] at whole
  obtain ⟨a, l, parts, noLF, some⟩ := rows_ends (p := []) ok
    (fun l h => ⟨(single l h).1, by rintro rfl; have := (single _ h).2; simp [blank] at this⟩) (by simp)
  rw [append_nil, ite_eq_left rfl, ← whole] at parts
  have trim : trimEnd (· == 10) (header ++ tableRows done) ++ [10] = header ++ tableRows done := by
    rw [parts, trimLF_line noLF some (.inr rfl)]
  have same : tableRows done = done := by
    rcases small with rfl | rfl
    · exfalso
      rw [append_nil] at eq
      have : (header ++ done).getLast? = Option.some 10 := by rw [getLast?_append, last]; rfl
      rw [← eq] at this
      have := trimEnd_last this
      simp at this
    · exact append_cancel_left (trim.symm.trans eq)
  exact ⟨same, rows, by rw [← whole, same], single, by rw [same] at trim; exact trim⟩

/-- Another text below the same header. -/
theorem unlabelled_below {x y : Text} (ok : isHeader header = true) (free : Quick.unlabelled (header ++ x) = true)
    (less : Cut.Quiet (header ++ x) → Cut.Quiet (header ++ y)) : Quick.unlabelled (header ++ y) = true := by
  have first (z : Text) : ((header ++ z).dropWhile Quick.blank).head? = (header.dropWhile Quick.blank).head? := by
    obtain ⟨l, m, rfl, one, _, opens, _⟩ := isHeader_lines ok
    rw [opensTable, line_line one] at opens
    have shown : blank l = false := by
      cases h : blank l with
      | false => rfl
      | true => simp [h] at opens
    have some : (l ++ 10 :: (m ++ [10])).dropWhile Quick.blank ≠ [] := fun none => by
      have all := takeWhile_append_dropWhile (p := Quick.blank) (l := l ++ 10 :: (m ++ [10]))
      rw [none, append_nil] at all
      have inside : 10 ∈ (l ++ 10 :: (m ++ [10])).takeWhile Quick.blank := by rw [all]; simp
      exact absurd (all_eq_true.mp all_takeWhile 10 inside) (by decide)
    rw [dropWhile_append, ite_eq_right (by rwa [isEmpty_iff])]
    obtain ⟨u, more, eq⟩ := exists_cons_of_ne_nil some
    rw [eq]
    rfl
  unfold Quick.unlabelled at free ⊢
  rw [first] at free ⊢
  simp only [Bool.or_eq_true, decide_eq_true_eq] at free ⊢
  exact free.imp_right less

/-- Complete rows change nothing in the text after them, and it changes nothing in them. -/
theorem rows_split_law (links : Links) {done tail : Text} {before found : List Token} {raw : Option Text}
    {rest : List Token} (ok : isHeader header = true) (angle : 60 ∉ header ++ done) (clean : 13 ∉ done ++ tail)
    (last : done.getLast? = some 10) (free : Quick.unlabelled (header ++ done ++ tail) = true)
    (above : parse {} unicode links (header ++ done) = [tableToken unicode links header before (header ++ done)])
    (below : parse {} unicode links (header ++ tail) =
      tableToken unicode links header found (Quick.tableRaw header raw) :: rest)
    (quiet : definitions {} unicode (header ++ tail) = []) :
    parse {} unicode links (header ++ done ++ tail) =
      tableToken unicode links header (before ++ found) (Quick.tableRaw (header ++ done) raw) :: rest ∧
    definitions {} unicode (header ++ done ++ tail) = [] := by
  have inHeader : 60 ∉ header := fun m => angle (mem_append_left _ m)
  rw [append_assoc] at free ⊢
  have freeDone : Quick.unlabelled (header ++ done) = true :=
    unlabelled_below ok free fun h => inert_sub (k := true) h ⟨[], tail, by simp⟩
  have freeTail : Quick.unlabelled (header ++ tail) = true := unlabelled_below ok free fun h => by
    obtain ⟨a, l, rfl, _⟩ := isHeader_ends ok
    rw [append_assoc (a ++ l), singleton_append] at h ⊢
    exact inert_lf (k := true) (inert_sub (k := true) h ⟨[], _, rfl⟩)
      (inert_sub (k := true) h ⟨a ++ l ++ 10 :: done, [], by simp⟩)
  obtain ⟨z₁, _, lf₁, read₁⟩ := table_blocks (unicode := unicode) ok inHeader freeDone
  obtain ⟨z₂, src₂, lf₂, read₂⟩ := table_blocks (unicode := unicode) ok inHeader freeTail
  obtain ⟨z₃, src₃, lf₃, read₃⟩ := table_blocks (unicode := unicode) ok inHeader free
  have tokens (x : Text) (out) (h : blocks {} unicode x = out) : parse {} unicode links x = out.1.map (fill (inline unicode links)) :=
    by rw [parse, h]
  rw [tokens _ _ read₁, map_cons, table_fill] at above
  rw [tokens _ _ read₂, map_cons, table_fill] at below
  rw [tokens _ _ read₃, map_cons, table_fill]
  rw [definitions, read₂] at quiet
  rw [definitions, read₃]
  simp only [tableToken, cons.injEq, Token.node.injEq, true_and] at above below
  obtain ⟨⟨raw₁, rows₁⟩, _⟩ := above
  obtain ⟨⟨raw₂, rows₂⟩, rest₂⟩ := below
  obtain ⟨whole, rows, packedDone, single, trim⟩ := done_rows ok last raw₁ (behind_lf lf₁)
  have through : tableRows (done ++ tail) = done ++ tableRows tail := by
    rcases tableRows_rows (rows_iff.mpr (.inr last)) with ⟨r, all, short⟩ | through
    · have := all []
      rw [append_nil, whole] at this
      rw [← this] at short
      exact (Nat.lt_irrefl _ short).elim
    · exact through tail
  obtain ⟨others, p, parts, each, one, _⟩ := tableRows_parts tail
  have split : rowLines (done ++ tableRows tail) = rowLines done ++ rowLines (tableRows tail) := by
    rw [parts, packedDone]
    refine rowLines_append single each one fun h => clean ?_
    rw [← packedDone, ← parts] at h
    exact (mem_append.mp h).elim (mem_append_left _) fun h => mem_append_right _ ((tableRows_prefix tail).subset h)
  rw [through, split, map_append, map_append, ← rows₂, ← rows₁, whole]
  rw [through] at src₃
  -- The same text follows the table.
  have trimHeader : trimEnd (· == 10) header ++ [10] = header := by
    obtain ⟨a, l, rfl, one, some⟩ := isHeader_ends ok
    rw [trimLF_line one some (.inr rfl)]
  have drop {a : Text} (h : trimEnd (· == 10) a ++ [10] = a) : a.dropLast = trimEnd (· == 10) a := by
    conv => lhs; rw [← h, dropLast_concat]
  suffices same : z₃ = z₂ ∧ trimEnd (· == 10) (header ++ (done ++ tableRows tail)) ++ (behind {} unicode z₂).1 =
      Quick.tableRaw (header ++ done) raw by
    obtain ⟨rfl, raws⟩ := same
    exact ⟨by rw [raws, rest₂], quiet⟩
  by_cases none : tableRows tail = []
  · rw [none, append_nil] at src₂ src₃ raw₂ ⊢
    have a : trimEnd (· == 10) header ++ 10 :: tail = header ++ tail := by
      conv => rhs; rw [← trimHeader]
      simp
    have b : trimEnd (· == 10) (header ++ done) ++ 10 :: tail = header ++ (done ++ tail) := by
      conv => rhs; rw [← append_assoc, ← trim]
      simp
    rw [← a] at src₂
    rw [← b] at src₃
    refine ⟨(append_cancel_left src₃).symm.trans (append_cancel_left src₂), ?_⟩
    cases raw with
    | none =>
      have : (behind {} unicode z₂).1 = [] := by
        rw [Quick.tableRaw, drop trimHeader] at raw₂
        exact append_right_eq_self.mp raw₂
      rw [this, append_nil, Quick.tableRaw, drop trim]
    | some r =>
      have : (behind {} unicode z₂).1 = [10] ++ r := by
        refine append_cancel_left (as := trimEnd (· == 10) header) ?_
        rw [raw₂, ← append_assoc, trimHeader, Quick.tableRaw]
      rw [this, ← append_assoc, trim, Quick.tableRaw]
  · have shown : ∃ u ∈ tableRows tail, (u == 10) = false := by
      have some {l : Text} (clean : 10 ∉ l) (more : l ≠ []) : ∃ u ∈ l, (u == 10) = false := by
        obtain ⟨u, t, rfl⟩ := exists_cons_of_ne_nil more
        refine ⟨u, mem_cons_self, beq_eq_false_iff_ne.mpr ?_⟩
        rintro rfl
        exact clean mem_cons_self
      rw [parts] at none ⊢
      by_cases last : p = []
      · subst last
        obtain ⟨l, others, rfl⟩ := exists_cons_of_ne_nil (show others ≠ [] by rintro rfl; exact none rfl)
        obtain ⟨clean, text⟩ := each l mem_cons_self
        obtain ⟨u, inside, other⟩ := some clean (by rintro rfl; simp [blank] at text)
        exact ⟨u, by simp [packed, inside], other⟩
      · obtain ⟨u, inside, other⟩ := some one last
        exact ⟨u, mem_append_right _ inside, other⟩
    rw [trimEnd_behind shown, append_assoc] at src₂ raw₂
    rw [← append_assoc, ← append_assoc, trimEnd_behind shown, append_assoc (header ++ done)] at src₃
    rw [← append_assoc, trimEnd_behind shown, append_assoc (header ++ done)]
    refine ⟨append_cancel_left ((append_cancel_left src₃).symm.trans (append_cancel_left src₂)), ?_⟩
    cases raw with
    | none =>
      have size := congrArg length raw₂
      rw [Quick.tableRaw, length_append, length_dropLast] at size
      have : 0 < header.length := by rw [← trimHeader, length_append]; exact Nat.succ_pos _
      omega
    | some r => rw [append_cancel_left raw₂, Quick.tableRaw]

end

/-! ## The table in the tokens -/

mutual
/-- Two tokens are equal. -/
def alike : Token → Token → Bool
  | .node a i s, .node b j t => a == b && decide (i = j) && allAlike s t

def allAlike : List Token → List Token → Bool
  | [], [] => true
  | s :: more, t :: others => alike s t && allAlike more others
  | _, _ => false
end

mutual
theorem alike_eq : (s t : Token) → alike s t = true → s = t
  | .node _ _ s, .node _ _ t, h => by
    simp only [alike, Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at h
    rw [h.1.1, h.1.2, allAlike_eq s t h.2]

theorem allAlike_eq : (s t : List Token) → allAlike s t = true → s = t
  | [], [], _ => rfl
  | s :: more, t :: others, h => by
    simp only [allAlike, Bool.and_eq_true] at h
    rw [alike_eq s t h.1, allAlike_eq more others h.2]
end

/-- The rows of the first token, its raw after the header and the other tokens. -/
def tableFirst (unicode : Unicode) (links : Links) (header : Text) :
    List Token → Option (List Token × Option Text × List Token)
  | token@(.node raw _ (_ :: rows)) :: rest =>
    let found := if header.isPrefixOf raw then some (raw.drop header.length) else none
    if alike token (tableToken unicode links header rows (Quick.tableRaw header found)) then
      some (rows, found, rest)
    else none
  | _ => none

theorem tableFirst_law {unicode : Unicode} {links : Links} {header : Text} {tokens rows rest : List Token}
    {raw : Option Text} (h : tableFirst unicode links header tokens = some (rows, raw, rest)) :
    tokens = tableToken unicode links header rows (Quick.tableRaw header raw) :: rest := by
  unfold tableFirst at h
  split at h
  · obtain ⟨same, h⟩ := Option.ite_none_right_eq_some.mp h
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl, rfl⟩ := h
    rw [alike_eq _ _ same]
  · contradiction

end Incremental.Marked
