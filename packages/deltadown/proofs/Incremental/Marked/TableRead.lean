import Incremental.Marked.Grid
import Incremental.Table
import Incremental.Stream

/-!
# The rows of a table

The stream reads the lines of a table with `Table.scan`, and Marked splits the text that its
rule takes. Both find the same rows.
-/
namespace Incremental.Marked
open List

/-! ## Complete lines and the last one -/

/-- Complete lines. -/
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

theorem parted (s : Text) : ∃ rows p, s = packed rows ++ p ∧ (∀ l ∈ rows, 10 ∉ l) ∧ 10 ∉ p := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing s with
  | ind n ih =>
    by_cases has : 10 ∈ s
    · obtain ⟨l, b, rfl, single⟩ := rows_iff.append_of_mem_left has
      obtain ⟨rows, p, rfl, each, last⟩ := ih b.length (by simp at size; omega) b rfl
      exact ⟨l :: rows, p, (packed_cons ..).symm, by simpa using ⟨single, each⟩, last⟩
    · exact ⟨[], s, rfl, by simp, has⟩

section
variable {rows : List Text} {p : Text}

theorem lines_packed (single : ∀ l ∈ rows, 10 ∉ l) (last : 10 ∉ p) : lines (packed rows ++ p) = rows ++ [p] := by
  induction rows with
  | nil => exact splitOn_eq_singleton last
  | cons l rows ih =>
    rw [packed_cons, lines, splitOn_append_cons_self_of_not_mem (single l mem_cons_self)]
    exact congrArg (l :: ·) (ih fun m h => single m (mem_cons_of_mem _ h))

theorem stream_line {l : Text} (single : 10 ∉ l) (x : Text) :
    Stream.lines (l ++ x) = l.map some ++ Stream.lines x := by
  unfold Stream.lines
  rw [map_append]
  congr 1
  refine map_congr_left fun u m => ?_
  have : u ≠ 10 := by rintro rfl; exact single m
  simp [Normalize.lf, this]

theorem scan_packed (single : ∀ l ∈ rows, 10 ∉ l) (last : 10 ∉ p) :
    Table.scan [] (Stream.lines (packed rows ++ p)) = ⟨rows, p⟩ := by
  induction rows with
  | nil =>
    have := stream_line last []
    rw [append_nil] at this
    rw [show packed [] ++ p = p from rfl, this, Table.scan_prefix]
    rfl
  | cons l rows ih =>
    have later := ih fun m h => single m (mem_cons_of_mem _ h)
    rw [packed_cons, stream_line (single l mem_cons_self), Table.scan_prefix]
    have : Stream.lines (10 :: (packed rows ++ p)) = none :: Stream.lines (packed rows ++ p) := rfl
    rw [this, Table.scan, later]
    rfl

/-- The rows that the stream shows. -/
theorem full_rows {Row : Type} (cellRow : Text → Row) (header : Table.Text UInt16)
    (single : ∀ l ∈ rows, 10 ∉ l) (last : 10 ∉ p) :
    (Table.full cellRow header (Stream.lines (packed rows ++ p))).rows =
      (rows ++ if p.isEmpty then [] else [p]).map cellRow := by
  unfold Table.full Table.renderRows
  dsimp only
  rw [scan_packed single last, map_append]
  split <;> rfl

/-- The rows that Marked splits. -/
theorem rowLines_packed (single : ∀ l ∈ rows, 10 ∉ l ∧ l.all cellPad = false) (last : 10 ∉ p)
    (pad : p.all cellPad = true → p.all spaceTab = true) :
    rowLines (packed rows ++ p) = rows ++ if p.all cellPad then [] else [p] := by
  have each : ∀ l ∈ rows, 10 ∉ l := fun l h => (single l h).1
  have noLF {s : Text} (suffix : p <:+ s) (shown : p.all spaceTab = false) :
      (trimEnd spaceTab s).getLast? ≠ some 10 := by
    intro lf
    obtain ⟨t, split, blanks⟩ := trimEnd_split spaceTab s
    obtain ⟨k, eq⟩ := getLast?_eq_some_iff.mp lf
    rw [eq, append_assoc] at split
    have below : (10 :: t) <:+ s := ⟨k, by rw [split]; rfl⟩
    rcases Nat.le_total (10 :: t).length p.length with short | long
    · exact last ((suffix_of_suffix_length_le below suffix short).subset mem_cons_self)
    · obtain ⟨r, whole⟩ := suffix_of_suffix_length_le suffix below long
      cases r with
      | nil =>
        rw [nil_append] at whole
        exact last (by rw [whole]; exact mem_cons_self)
      | cons v r =>
        have inside : ∀ u ∈ p, spaceTab u = true := fun u h =>
          blanks u (by rw [← (cons.inj whole).2]; exact mem_append_right _ h)
        rw [all_eq_true.mpr inside] at shown
        contradiction
  have tabs (shown : p.all cellPad = false) : p.all spaceTab = false := by
    rw [Bool.eq_false_iff] at shown ⊢
    refine fun all => shown (all_eq_true.mpr fun u m => ?_)
    have := all_eq_true.mp all u m
    simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
    rcases this with rfl | rfl <;> rfl
  unfold rowLines
  rcases eq_nil_or_concat rows with rfl | ⟨init, final, rfl⟩
  · rw [show packed [] ++ p = p from rfl]
    cases shown : p.all cellPad with
    | true => rfl
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte, beq_eq_false_iff_ne.mpr (noLF suffix_rfl (tabs shown))]
      exact splitOn_eq_singleton last
  · rw [concat_eq_append] at single each ⊢
    have some : (packed (init ++ [final]) ++ p).all cellPad = false := by
      have := (single final (by simp)).2
      simp [packed, this]
    rw [some]
    simp only [Bool.false_eq_true, ↓reduceIte]
    cases shown : p.all cellPad with
    | true =>
      rw [trimEnd_all (all_eq_true.mp (pad shown)), trimEnd_rows (packed_rows each), packed_append]
      have : packed init ++ packed [final] = (packed init ++ final) ++ [10] := by simp [packed]
      rw [this, getLast?_concat, dropLast_concat]
      simp only [BEq.rfl, ↓reduceIte, append_nil]
      exact lines_packed (fun l h => each l (by simp [h])) (each final (by simp))
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte, beq_eq_false_iff_ne.mpr (noLF (suffix_append _ _) (tabs shown))]
      exact lines_packed each last

end

/-! ## The rows that the rule takes -/

/-- No line but the last one is blank, and the last one is the end of the text. -/
theorem tableRows_parts (s : Text) : ∃ rows p, tableRows s = packed rows ++ p ∧
    (∀ l ∈ rows, 10 ∉ l ∧ blank l = false) ∧ 10 ∉ p ∧ (p ≠ [] → tableRows s = s) := by
  fun_induction tableRows s with
  | case1 => exact ⟨[], [], rfl, by simp, by simp, by simp⟩
  | case2 s _ last =>
    refine ⟨[], line s, rfl, by simp, line_single s, fun _ => ?_⟩
    have := line_rest s
    rwa [last, append_nil] at this
  | case3 s ends more ih =>
    obtain ⟨rows, p, eq, single, last, whole⟩ := ih
    have shown : blank (line s) = false := by
      rw [Bool.eq_false_iff]
      intro isBlank
      refine ends ?_
      simp [rowEnds, isBlank, more]
    refine ⟨line s :: rows, p, by rw [packed_cons, eq], ?_, last, fun h => ?_⟩
    · intro l member
      rcases mem_cons.mp member with rfl | member
      · exact ⟨line_single s, shown⟩
      · exact single l member
    · rw [whole h]
      conv => rhs; rw [← line_rest s, next_eq more]
where
  line_single (s : Text) : 10 ∉ line s := fun h => by
    have := all_eq_true.mp (all_takeWhile (p := (· != 10)) (l := s)) 10 h
    simp at this

theorem cellPad_blank {l : Text} (one : 10 ∉ l) (two : 13 ∉ l) : l.all cellPad = blank l := by
  rw [Bool.eq_iff_iff, blank, all_eq_true, all_eq_true]
  refine forall_congr' fun u => imp_congr_right fun m => ?_
  have a : u ≠ 10 := by rintro rfl; exact one m
  have b : u ≠ 13 := by rintro rfl; exact two m
  simp [cellPad, blankUnit, HtmlGap.horizontal, a, b]

/-- The rows in the text that the rule takes. -/
theorem rowLines_parts {rows : List Text} {p : Text} (single : ∀ l ∈ rows, 10 ∉ l ∧ blank l = false)
    (last : 10 ∉ p) (clean : 13 ∉ packed rows ++ p) :
    rowLines (packed rows ++ p) = rows ++ if blank p then [] else [p] := by
  have inP : 13 ∉ p := fun h => clean (mem_append_right _ h)
  rw [← cellPad_blank last inP]
  refine rowLines_packed (fun l h => ⟨(single l h).1, ?_⟩) last fun all => by
    rw [cellPad_blank last inP] at all; exact all
  rw [cellPad_blank (single l h).1, (single l h).2]
  exact fun m => clean (mem_append_left _ (mem_flatten.mpr ⟨l ++ [10], mem_map_of_mem h, by simp [m]⟩))

/-- Complete rows stand before the other rows. -/
theorem rowLines_append {rows done : List Text} {p : Text} (first : ∀ l ∈ done, 10 ∉ l ∧ blank l = false)
    (single : ∀ l ∈ rows, 10 ∉ l ∧ blank l = false) (last : 10 ∉ p) (clean : 13 ∉ packed done ++ (packed rows ++ p)) :
    rowLines (packed done ++ (packed rows ++ p)) = rowLines (packed done) ++ rowLines (packed rows ++ p) := by
  have one := rowLines_parts (p := []) first (by simp) (by
    rw [append_nil]; exact fun h => clean (mem_append_left _ h))
  have two := rowLines_parts single last fun h => clean (mem_append_right _ h)
  have all := rowLines_parts (rows := done ++ rows) (fun l h => (mem_append.mp h).elim (first l) (single l)) last
    (by rwa [packed_append, append_assoc])
  rw [append_nil] at one
  rw [packed_append, append_assoc] at all
  rw [one, two, all]
  simp [blank]

/-! ## The first step -/

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token}

theorem isHeader_lines {header : Text} (ok : isHeader header = true) : ∃ l m, header = l ++ 10 :: (m ++ [10]) ∧
    10 ∉ l ∧ 10 ∉ m ∧ opensTable header = true ∧ (columnsOf header).isSome = true := by
  unfold isHeader at ok
  split at ok
  · rename_i l m split
    obtain ⟨eq, one, two⟩ := three_parts split
    exact ⟨l, m, eq, one, two, by simpa using ok⟩
  · contradiction

theorem grid_step {header x : Text} (ok : isHeader header = true) (angle : 60 ∉ header)
    (plain : context.column = none) (free : definition (header ++ x) = none) :
    step unicode lexer context last (header ++ x) = some (single (trimEnd (· == 10) (header ++ tableRows x))
      (.table (alignsOf header)) (headRow header :: (rowLines (tableRows x)).map (bodyRow header))) := by
  obtain ⟨l, m, rfl, one, two, opens, read⟩ := isHeader_lines ok
  have src : l ++ 10 :: (m ++ [10]) ++ x = l ++ 10 :: (m ++ 10 :: x) := by simp
  unfold opensTable at opens
  rw [line_line one, codeLine_line, fenceStart_line, headingStart_line, hr_line, quoteStart_line, listStart_line] at opens
  simp only [Bool.not_eq_true', Bool.or_eq_false_iff] at opens
  obtain ⟨⟨⟨⟨⟨⟨text, code⟩, fences⟩, headings⟩, rules⟩, quotes⟩, lists⟩ := opens
  rw [src] at free ⊢
  have noSpace : spaceStep last (l ++ 10 :: (m ++ 10 :: x)) = none := by
    unfold spaceStep
    rw [space_empty (by rw [line_line one]; exact text)]
    rfl
  have noHtml : htmlStep last (l ++ 10 :: (m ++ 10 :: x)) = none := by
    have : html (l ++ 10 :: (m ++ 10 :: x)) = none := by
      unfold html
      dsimp only
      rw [indent_line, drop_line (indent_le l), head?_line]
      refine ite_eq_right fun h => ?_
      simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, Option.some.injEq] at h
      cases first : (l.drop (indent l)).head? with
      | none => rw [first] at h; simp at h
      | some u =>
        rw [first] at h
        have inside : u ∈ l := mem_of_mem_drop (mem_of_mem_head? (by rw [first]; rfl))
        rw [show u = 60 from h.2] at inside
        exact angle (mem_append_left _ inside)
    simp [htmlStep, this]
  obtain ⟨⟨heads, aligns⟩, found⟩ := Option.isSome_iff_exists.mp read
  have header : tableAt context (l ++ 10 :: (m ++ 10 :: x)) = some (heads, aligns) := by
    rw [tableAt_eq plain, tableHeader_two (y := []) one two]
    exact found
  have table : tableStep context (l ++ 10 :: (m ++ 10 :: x)) = some (single
      (trimEnd (· == 10) (l ++ 10 :: (m ++ [10]) ++ tableRows x)) (.table (alignsOf (l ++ 10 :: (m ++ [10]))))
      (headRow (l ++ 10 :: (m ++ [10])) :: (rowLines (tableRows x)).map (bodyRow (l ++ 10 :: (m ++ [10]))))) := by
    unfold tableStep
    rw [header, Option.map_some, next_line one, line_line one]
    dsimp only
    rw [line_line two, rest_line two, next_line two]
    unfold headRow bodyRow alignsOf countOf
    rw [found]
    simp [rowToken, rowLines]
  rw [step_iff, noSpace, noHtml, table, definitionStep_none free, quoteStep_none.mpr (by rw [quoteStart_line]; exact quotes),
    (listStep_none (by simp)).mpr (.inl (by rw [listStart_line]; exact lists))]
  simp [codeStep, codeLine_line, code, fenceStep, fence, fenceStart_line, fences, headingStep, heading,
    headingStart_line, headings, hrStep, hr_line, rules]

end

end Incremental.Marked
