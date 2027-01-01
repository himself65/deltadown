import Incremental.Marked.BlockLaws

/-!
# Lists of tasks

Each task has one line of literal text, and a blank line can follow it. The stream reads such a
list without Marked. Here the model reads the same items, in both modes of the list.
-/
namespace Incremental.Marked
open List

/-! ## An item with one line -/

/-- The item of one line with the line end and the blank line below it. -/
def oneItem (b : UInt16) (text gap : Text) : Item := ⟨[b, 32] ++ text ++ gap, text ++ gap.drop 1, ⟨2, 0⟩, none⟩

/-- No line below continues the item. -/
def Leaves (context : Context) (isBlank : Bool) (X : Text) : Prop :=
  ∀ opens (s : Loop), s.blank = isBlank → scanLines (Loop.next ⟨2, 0⟩ opens context.ahead) s X = (s, X)

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer} {b u : UInt16} {t X : Text}

theorem leaves_end (isBlank : Bool) : Leaves context isBlank [] := fun _ _ _ => by rw [scanLines]; rfl

theorem leaves_item {mark : Option UInt16} (isBlank : Bool) (start : itemStart mark X = true) (near : indent X ≤ 1) :
    Leaves context isBlank X := by
  intro opens s _
  have full : X ≠ [] := by rintro rfl; rw [itemStart_nil] at start; contradiction
  have ends : Loop.next ⟨2, 0⟩ opens context.ahead s (line X) = (s, false) := by
    rcases itemStart_next (shape := ⟨2, 0⟩) (opens := opens) (ahead := context.ahead) (s := s) start (by decide)
      with ⟨_, eq⟩ | ⟨far, _⟩
    · exact eq
    · simp only [Shape.most] at far; omega
  rw [scanLines, ite_eq_right full, ends]
  simp

/-- A letter without indentation ends the item if the line above is blank. -/
theorem leaves_letter (leads : Leads u) : Leaves context true (u :: t) := by
  intro opens s isBlank
  have lf : u ≠ 10 := leads.not (by decide)
  have first : line (u :: t) = u :: line t := by
    unfold line
    rw [takeWhile_cons_of_pos (by simpa using lf)]
  have tab := blank_tab leads.seen
  have flat : expandIndent 0 (u :: line t) = u :: line t := by
    unfold expandIndent
    rw [takeWhile_cons_of_neg (by simp [tab])]
    rfl
  have pad : search (u :: line t) = 0 := by
    have : indent (u :: line t) = 0 := by simp [indent, leads.not (v := 32) (by decide)]
    unfold search
    rw [this]
    simp
  have full : blank (u :: line t) = false := by simp [blank, tab]
  have ends : Loop.next ⟨2, 0⟩ opens context.ahead s (line (u :: t)) = (s, false) := by
    rw [first]
    unfold Loop.next
    split
    · rfl
    · rw [flat]
      dsimp only
      rw [pad, full]
      simp
  rw [scanLines, ite_eq_right (by simp), ends]
  simp

theorem readItem_one (plain : context.column = none) (isBullet : BlockCuts.bullet b = true) (single : 10 ∉ u :: t)
    (h : Textual u t) (tab : 9 ∉ u :: t) {gap : Text} (below : gap = [] ∧ X = [] ∨ gap = [10] ∨ gap = [10, 10])
    (leaves : Leaves context (decide (gap = [10, 10])) X) :
    readItem lexer context ([b, 32] ++ (u :: t) ++ gap ++ X) = (oneItem b (u :: t) gap, X) := by
  have other : b ≠ 10 := by rintro rfl; revert isBullet; decide
  have single' : 10 ∉ b :: 32 :: u :: t := by
    simp only [mem_cons, not_or] at single ⊢
    exact ⟨Ne.symm other, by decide, single⟩
  have column : context.columnAt ([b, 32] ++ (u :: t) ++ gap ++ X).length = 0 := by simp [Context.columnAt, plain]
  have tabs (x : Text) (none : 9 ∉ x) : hasTabbedTable ((u :: t) ++ x) = false := by
    have : ((u :: t) ++ x).contains 9 = false := by
      simp only [contains_eq_mem, decide_eq_false_iff_not, mem_append, not_or]; exact ⟨tab, none⟩
    unfold hasTabbedTable
    rw [this]; rfl
  have first : line ([b, 32] ++ (u :: t) ++ gap ++ X) = b :: 32 :: u :: t := by
    rcases below with ⟨rfl, rfl⟩ | rfl | rfl
    · rw [append_nil, append_nil]; exact (line_whole single').1
    · rw [append_assoc]; exact line_line single'
    · rw [append_assoc]; exact line_line single'
  have size : ([b, 32] ++ (u :: t) ++ gap ++ X).take (([b, 32] ++ (u :: t) ++ gap ++ X).length - X.length) =
      [b, 32] ++ (u :: t) ++ gap := by
    rw [length_append, Nat.add_sub_cancel, take_left]
  unfold readItem
  rw [column, first, openItem_line context isBullet h]
  dsimp only
  rw [Bool.false_and, ite_eq_right (by simp)]
  generalize hfirst : (⟨u :: t, u :: t, false, false, {}, [], false⟩ : Loop) = s
  suffices scan : ∀ opens, ∃ s', scanLines (Loop.next ⟨2, 0⟩ opens context.ahead) s
      (next ([b, 32] ++ (u :: t) ++ gap ++ X)) = (s', X) ∧ s'.contents = (u :: t) ++ gap.drop 1 ∧
        s'.rows = [] ∧ s'.ended = false by
    obtain ⟨s', eq, contents, rows, ended⟩ := scan fun column text => endsInParagraph false
      (lexer.run { context with top := false, column, ahead := context.ahead + 1 } [] text).1
    rw [eq]
    dsimp only
    rw [contents, rows, ended, tabs _ (by rcases below with ⟨rfl, _⟩ | rfl | rfl <;> simp), size]
    rfl
  intro opens
  rcases below with ⟨rfl, rfl⟩ | rfl | rfl
  · refine ⟨s, ?_, by rw [← hfirst]; simp, by rw [← hfirst], by rw [← hfirst]⟩
    rw [append_nil, append_nil, next, show rest ([b, 32] ++ (u :: t)) = [] from (line_whole single').2, drop_nil,
      scanLines, ite_eq_left rfl]
  · refine ⟨s, ?_, by rw [← hfirst]; simp, by rw [← hfirst], by rw [← hfirst]⟩
    rw [append_assoc, show next ([b, 32] ++ (u :: t) ++ ([10] ++ X)) = X from next_line single']
    exact leaves opens s (by rw [← hfirst]; rfl)
  · rw [append_assoc, show next ([b, 32] ++ (u :: t) ++ ([10, 10] ++ X)) = [] ++ 10 :: X from next_line single',
      scanLines_cons _ _ (by simp), next_deep (by simp) (by decide) (.inl rfl)]
    dsimp only
    rw [ite_eq_left rfl]
    refine ⟨_, leaves opens _ rfl, ?_, ?_, ?_⟩ <;> rw [← hfirst]
    rfl

/-- The blocks of the item: one token of text, which also has the blank line. -/
theorem oneItem_blocks (plain : context.column = none) (single : 10 ∉ u :: t) (h : ∀ x, Textual u (t ++ x))
    (quiet : Cut.Quiet (u :: t)) {gap : Text} (below : gap = [] ∨ gap = [10] ∨ gap = [10, 10]) :
    (oneItem b (u :: t) gap).blocks context unicode =
      ([.node (u :: t ++ gap.drop 1) (.textBlock (u :: t) (u :: t)) []], []) := by
  have ends : gap.drop 1 = [] ∨ gap.drop 1 = [10] := by rcases below with rfl | rfl | rfl <;> simp
  have free : Quick.unlabelled (u :: t ++ gap.drop 1) = true := by
    have label : Quick.unlabelled (u :: t) = true := by
      unfold Quick.unlabelled
      have : Cut.Quiet ((u :: t).dropWhile Quick.blank).tail := fun found =>
        quiet (found.trans ((tail_suffix _).trans (dropWhile_suffix _)).isInfix)
      dsimp only
      rw [Cut.quiet_fits _ this, Bool.or_true]
    exact unlabelled_append label (by rcases ends with eq | eq <;> rw [eq] <;> decide)
      (by rcases ends with eq | eq <;> rw [eq] <;> decide)
  have first : First { context with top := false } unicode (u :: t) (gap.drop 1) (.textBlock (u :: t) (u :: t)) [] :=
    .of_step (by simp) (by
      have made := prose_text (unicode := unicode) (lexer := level unicode (u :: t ++ gap.drop 1).length)
        (context := { context with top := false }) (more := []) rfl plain single (by simpa [under] using h _) trivial
        (ends.imp_right .inl) (by simp) (by simpa [under] using free)
      simpa [under] using made)
  have read := first.blocks ends
  obtain ⟨top, inQuote, column, ahead⟩ := context
  obtain rfl : column = Option.none := plain
  unfold Item.blocks oneItem
  dsimp only [Option.map_none] at read ⊢
  rw [read]
  dsimp only
  split
  · simp [restoreTabs, Token.raw]
  · rfl

/-- The blank line is what makes a row blank. -/
theorem oneItem_row (plain : context.column = none) (single : 10 ∉ u :: t)
    (h : ∀ x, Textual u (t ++ x)) (quiet : Cut.Quiet (u :: t))
    (last : ∀ v, (u :: t).getLast? = some v → blankUnit v = false) {gap : Text}
    (below : gap = [] ∨ gap = [10] ∨ gap = [10, 10]) :
    (oneItem b (u :: t) gap).row context unicode = ⟨[b, 32] ++ (u :: t) ++ gap, decide (gap = [10, 10])⟩ := by
  have trimmed : trimEnd blankUnit ([b, 32] ++ (u :: t) ++ gap) = [b, 32] ++ (u :: t) := by
    rw [trimEnd_all (by rcases below with rfl | rfl | rfl <;> simp [blankUnit])]
    refine trimEnd_self fun v eq => last v ?_
    rw [getLast?_append] at eq
    cases final : (u :: t).getLast? with
    | none => simp at final
    | some w => rwa [final] at eq
  have double : doubleBlank ([b, 32] ++ (u :: t) ++ gap) = decide (gap = [10, 10]) := by
    unfold doubleBlank
    rw [trimmed, drop_left]
    rcases below with rfl | rfl | rfl <;> rfl
  unfold Item.row
  rw [oneItem_blocks plain single h quiet below, show (oneItem b (u :: t) gap).raw = [b, 32] ++ (u :: t) ++ gap from rfl,
    double]
  rfl

end

/-! ## Tasks -/

/-- The text of an item with a checkbox. -/
def boxed (r : Tasks.Row) : Text := [91, r.mark.unit, 93, 32] ++ r.text

/-- What is between a row and the next one. -/
def between (p : Loose.Followed) : Text := if p.blank then [10, 10] else [10]

/-- The item with these fields. -/
def taskItem (f : Loose.Fields) : Token :=
  let box := .node f.checkbox (.checkbox f.checked) []
  .node f.raw (.item f.text true (some f.checked) f.paragraph) (if f.paragraph
    then [.node f.childRaw (.paragraph f.childText f.literal) [box, wordsToken f.literal]]
    else [box, .node f.childRaw (.textBlock f.childText f.literal) [wordsToken f.literal]])

def taskList (loose : Bool) (fields : List Loose.Fields) (raw : Text) : Token :=
  .node raw (.list none loose) (fields.map taskItem)

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer} {b : UInt16} {r : Tasks.Row}

/-- The text of a task has none of the units that matter here. -/
structure Worded (r : Tasks.Row) : Prop where
  first : ∃ u t, r.text = u :: t ∧ Leads u ∧ white u = false
  last : ∀ v, r.text.getLast? = some v → blankUnit v = false
  clean : ∀ v ∈ r.text, v ∉ marks
  flat : Flat r.text

theorem worded (sound : unicode.Sound) (h : Blocks.literal unicode.toUnicode r.text = true) : Worded r := by
  simp only [Blocks.literal, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨⟨⟨letter, literal⟩, www⟩, last⟩ := h
  have clean := sound.literal_plain literal
  obtain ⟨u, t, eq, leads⟩ := letter_first sound letter
  exact ⟨⟨u, t, eq, leads, letter_seen sound (eq ▸ letter)⟩, fun v h => space_shown (by rw [h] at last; simpa using last), clean,
    .of_scan (flatScan_plain clean) (by rw [plain_count clean]; omega) (www_lower www)
      (fun h => clean 35 h (by decide)) fun h => clean 58 h (by decide)⟩

theorem mark_units (m : Tasks.Mark) : m.unit = 32 ∨ m.unit = 120 ∨ m.unit = 88 := by cases m <;> simp [Tasks.Mark.unit]

theorem Worded.missing (h : Worded r) {v : UInt16} (known : v ∈ marks) (other : v ∉ ([91, 93, 32, 120, 88] : Text)) :
    v ∉ boxed r := by
  intro member
  rcases mem_append.mp member with member | member
  · simp only [mem_cons, not_mem_nil, or_false] at member other
    have := mark_units r.mark
    simp only [not_or] at other
    rcases member with rfl | rfl | rfl | rfl
    · exact other.1 rfl
    · rcases this with eq | eq | eq <;> simp [eq] at other
    · exact other.2.1 rfl
    · exact other.2.2.1 rfl
  · exact h.clean v member known

theorem Worded.single (h : Worded r) : 10 ∉ boxed r := h.missing (by decide) (by decide)
theorem Worded.tab (h : Worded r) : 9 ∉ boxed r := h.missing (by decide) (by decide)

theorem Worded.quiet (h : Worded r) : Cut.Quiet (boxed r) := fun found =>
  h.missing (v := 58) (by decide) (by decide) (found.subset (by simp))

theorem boxed_textual (t : Text) : Textual 91 t := .other (by decide) (by decide) (by decide)

theorem Worded.ends (h : Worded r) : ∀ v, (boxed r).getLast? = some v → blankUnit v = false := by
  intro v last
  obtain ⟨u, t, eq, _⟩ := h.first
  refine h.last v ?_
  rw [boxed, eq, getLast?_append] at last
  rw [eq]
  cases final : (u :: t).getLast? with
  | none => simp at final
  | some w => rwa [final] at last

theorem Worded.read (word : Worded r) (plain : context.column = none) (isBullet : BlockCuts.bullet b = true)
    {gap X : Text} (below : gap = [] ∧ X = [] ∨ gap = [10] ∨ gap = [10, 10])
    (leaves : Leaves context (decide (gap = [10, 10])) X) :
    readItem lexer context ([b, 32] ++ boxed r ++ gap ++ X) = (oneItem b (boxed r) gap, X) :=
  readItem_one (u := 91) (t := r.mark.unit :: 93 :: 32 :: r.text) plain isBullet word.single (boxed_textual _)
    word.tab below leaves

theorem Worded.blocks (word : Worded r) (plain : context.column = none) {gap : Text}
    (below : gap = [] ∨ gap = [10] ∨ gap = [10, 10]) : (oneItem b (boxed r) gap).blocks context unicode =
      ([.node (boxed r ++ gap.drop 1) (.textBlock (boxed r) (boxed r)) []], []) :=
  oneItem_blocks (u := 91) (t := r.mark.unit :: 93 :: 32 :: r.text) plain word.single (fun _ => boxed_textual _)
    word.quiet below

theorem Worded.row (word : Worded r) (plain : context.column = none) {gap : Text}
    (below : gap = [] ∨ gap = [10] ∨ gap = [10, 10]) : (oneItem b (boxed r) gap).row context unicode =
      ⟨[b, 32] ++ boxed r ++ gap, decide (gap = [10, 10])⟩ :=
  oneItem_row (u := 91) (t := r.mark.unit :: 93 :: 32 :: r.text) plain word.single (fun _ => boxed_textual _)
    word.quiet word.ends below

/-! ### The rows -/

theorem source_cons (b : UInt16) (p : Loose.Followed) (ps : List Loose.Followed) (last : Tasks.Row) :
    Loose.source b (p :: ps) last = [b, 32] ++ boxed p.row ++ between p ++ Loose.source b ps last := by
  have more : Loose.lines b ps last ≠ [] := by cases ps <;> simp [Loose.lines]
  obtain ⟨l, rows, eq⟩ := exists_cons_of_ne_nil more
  unfold Loose.source
  rw [Loose.lines, eq]
  have one : Tasks.line b p.row = [b, 32] ++ boxed p.row := rfl
  rw [one]
  unfold between
  cases p.blank <;> simp [intercalate_cons_cons]

theorem source_nil (b : UInt16) (last : Tasks.Row) : Loose.source b [] last = [b, 32] ++ boxed last := by
  simp [Loose.source, Loose.lines, Tasks.line, boxed]

theorem between_cases (p : Loose.Followed) : (between p = [10] ∨ between p = [10, 10]) ∧
    decide (between p = [10, 10]) = p.blank := by
  unfold between; cases p.blank <;> simp

theorem source_start (isBullet : BlockCuts.bullet b = true) {before : List Loose.Followed} {last : Tasks.Row}
    (good : ∀ r ∈ before.map Loose.Followed.row ++ [last], Worded r) {z : Text} (ends : z = [] ∨ ∃ X, z = 10 :: X) :
    itemStart (some b) (Loose.source b before last ++ z) = true ∧ indent (Loose.source b before last ++ z) = 0 := by
  have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
  cases before with
  | nil =>
    rw [source_nil]
    exact ⟨start_line isBullet (good last (by simp)).single (boxed_textual _) ends, by simp [indent, other]⟩
  | cons p ps =>
    rw [source_cons, append_assoc, append_assoc]
    refine ⟨start_line isBullet (good p.row (by simp)).single (boxed_textual _) (.inr ?_), by simp [indent, other]⟩
    rcases (between_cases p).1 with eq | eq <;> rw [eq] <;> exact ⟨_, rfl⟩

/-- The items of the list, and what is left behind it. -/
theorem readItems_tasks (plain : context.column = none) (isBullet : BlockCuts.bullet b = true)
    {before : List Loose.Followed} {last : Tasks.Row}
    (good : ∀ r ∈ before.map Loose.Followed.row ++ [last], Worded r) {gap X : Text}
    (below : gap = [] ∧ X = [] ∨ gap = [10] ∨ gap = [10, 10]) (leaves : Leaves context (decide (gap = [10, 10])) X)
    (stop : X = [] ∨ itemStart (some b) X = false) :
    readItems lexer context (some b) (Loose.source b before last ++ (gap ++ X)) =
      (before.map (fun p => oneItem b (boxed p.row) (between p)) ++ [oneItem b (boxed last) gap], X) := by
  have ends : gap ++ X = [] ∨ ∃ Y, gap ++ X = 10 :: Y := by
    rcases below with ⟨rfl, rfl⟩ | rfl | rfl
    · exact .inl rfl
    · exact .inr ⟨X, rfl⟩
    · exact .inr ⟨10 :: X, rfl⟩
  induction before with
  | nil =>
    have start := (source_start isBullet good ends).1
    have word := good last (by simp)
    rw [source_nil] at start ⊢
    rw [readItems_cons, ite_eq_left ⟨by simp, start⟩, ← append_assoc, word.read plain isBullet below leaves]
    dsimp only
    rw [readItems_cons, ite_eq_right]
    · rfl
    · rintro ⟨full, more⟩
      rcases stop with none | no
      · exact full none
      · rw [no] at more; contradiction
  | cons p ps ih =>
    have start := (source_start isBullet good ends).1
    have word := good p.row (by simp)
    have rest : ∀ r ∈ ps.map Loose.Followed.row ++ [last], Worded r := fun r member => good r (by simp at member ⊢; exact .inr member)
    obtain ⟨next, near⟩ := source_start isBullet rest ends
    rw [source_cons, append_assoc] at start ⊢
    rw [readItems_cons, ite_eq_left ⟨by simp, start⟩, word.read plain isBullet (.inr (between_cases p).1)
      (leaves_item _ next (by omega))]
    dsimp only
    rw [ih rest]
    rfl

theorem Worded.alone (word : Worded r) (plain : context.column = none) (isBullet : BlockCuts.bullet b = true)
    {gap : Text} (below : gap = [] ∨ gap = [10] ∨ gap = [10, 10]) :
    itemAt context unicode ([b, 32] ++ boxed r ++ gap) = oneItem b (boxed r) gap := by
  have read := word.read (lexer := level unicode ([b, 32] ++ boxed r ++ gap).length) (X := []) plain isBullet
    (below.imp_left fun none => ⟨none, rfl⟩) (leaves_end _)
  rw [append_nil] at read
  unfold itemAt
  rw [read]

theorem Worded.trimmed (word : Worded r) {gap : Text} (below : gap = [] ∨ gap = [10] ∨ gap = [10, 10]) :
    (oneItem b (boxed r) gap).trimmed = oneItem b (boxed r) [] := by
  have trim (a more : Text) (all : ∀ u ∈ more, blankUnit u = true) :
      trimEnd blankUnit (a ++ boxed r ++ more) = a ++ boxed r := by
    rw [trimEnd_all all]
    refine trimEnd_self fun v eq => word.ends v ?_
    rw [getLast?_append] at eq
    cases final : (boxed r).getLast? with
    | none => simp [boxed] at final
    | some w => rwa [final] at eq
  have one := trim [b, 32] gap (by rcases below with rfl | rfl | rfl <;> simp [blankUnit])
  have two := trim [] (gap.drop 1) (by rcases below with rfl | rfl | rfl <;> simp [blankUnit])
  rw [nil_append] at two
  unfold Item.trimmed oneItem
  dsimp only
  rw [one, two]
  simp

/-- The row of a task before another one. -/
def taskRow (b : UInt16) (p : Loose.Followed) : Siblings.Row := ⟨[b, 32] ++ boxed p.row ++ between p, p.blank⟩

theorem findList_tasks (plain : context.column = none) (isBullet : BlockCuts.bullet b = true)
    {before : List Loose.Followed} {last : Tasks.Row}
    (good : ∀ r ∈ before.map Loose.Followed.row ++ [last], Worded r) {gap X : Text}
    (below : gap = [] ∧ X = [] ∨ gap = [10] ∨ gap = [10, 10]) (leaves : Leaves context (decide (gap = [10, 10])) X)
    (stop : X = [] ∨ itemStart (some b) X = false) :
    findList context unicode (Loose.source b before last ++ (gap ++ X)) =
      some (foundList context unicode (Loose.source b before last ++ (gap ++ X))
        (before.map (taskRow b) ++ [⟨[b, 32] ++ boxed last, false⟩])) := by
  have ends : gap ++ X = [] ∨ ∃ Y, gap ++ X = 10 :: Y := by
    rcases below with ⟨rfl, rfl⟩ | rfl | rfl
    · exact .inl rfl
    · exact .inr ⟨X, rfl⟩
    · exact .inr ⟨10 :: X, rfl⟩
  have gaps : gap = [] ∨ gap = [10] ∨ gap = [10, 10] := below.imp_left And.left
  have start := (source_start isBullet good ends).1
  have mark : markOf (Loose.source b before last ++ (gap ++ X)) = some b := by
    simp only [itemStart, Bool.and_eq_true, beq_iff_eq] at start; exact start.1.2
  have word := good last (by simp)
  refine findList_some.mpr ⟨by rw [mark]; exact start, _, _, X, by rw [mark]; exact readItems_tasks plain isBullet good below leaves stop, ?_, ?_⟩
  · have := word.alone (unicode := unicode) plain isBullet (gap := []) (.inl rfl)
    rw [append_nil] at this
    rw [word.trimmed gaps, show (oneItem b (boxed last) []).raw = [b, 32] ++ boxed last by simp [oneItem], this]
  · rw [word.trimmed gaps, map_append, map_singleton, word.row plain (.inl rfl), append_nil, map_map]
    congr 2
    exact map_congr_left fun p member => by
      have word := good p.row (by simp; exact .inl ⟨p, member, rfl⟩)
      rw [Function.comp_apply, word.row plain (.inr (between_cases p).1), (between_cases p).2]
      rfl

/-! ### The tokens -/

theorem Worded.drops (word : Worded r) (x : Text) : dropTask (boxed r ++ x) = r.text ++ x ∧ isTask (boxed r ++ x) = true := by
  obtain ⟨u, t, eq, leads, seen⟩ := word.first
  have tab := blank_tab leads.seen
  have marker : taskMarker (boxed r ++ x) = true := by
    change BlockCuts.taskUnit r.mark.unit = true
    cases r.mark <;> decide
  have behind : (boxed r ++ x).drop 3 = 32 :: u :: (t ++ x) := by
    rw [boxed, eq]; rfl
  have drop : dropTask (boxed r ++ x) = r.text ++ x := by
    unfold dropTask
    rw [marker, behind, ite_eq_left (by rfl), eq]
    rw [dropWhile_cons_of_pos (show spaceTab 32 = true from rfl), dropWhile_cons_of_neg (by simp [tab])]
    rfl
  refine ⟨drop, ?_⟩
  unfold isTask
  rw [marker, behind, drop, eq]
  simp [seen, HtmlGap.horizontal]

theorem emit_task (word : Worded r) (plain : context.column = none) (isBullet : BlockCuts.bullet b = true)
    {gap : Text} (below : gap = [] ∨ gap = [10] ∨ gap = [10, 10]) (sound : unicode.Sound) (links : Links)
    (loose isBlank : Bool) :
    let box := if loose then [91, r.mark.unit, 93, 32] else []
    emitItem context unicode links loose ⟨[b, 32] ++ boxed r ++ gap, isBlank⟩ =
      taskItem ⟨[b, 32] ++ boxed r ++ gap, r.text ++ gap.drop 1, loose, box ++ r.text ++ gap.drop 1, box ++ r.text,
        [91, r.mark.unit, 93, 32], r.mark != .blank, r.text⟩ := by
  have marker : findTask ([b, 32] ++ boxed r ++ gap) = some [91, r.mark.unit, 93] := by
    have here : taskMarker (91 :: r.mark.unit :: 93 :: ([32] ++ r.text ++ gap)) = true := by
      change BlockCuts.taskUnit r.mark.unit = true
      cases r.mark <;> decide
    have skip (v : UInt16) (x : Text) (other : v ≠ 91) : findTask (v :: x) = findTask x := by
      rw [findTask, ite_eq_right]
      unfold taskMarker
      split
      · rename_i eq; cases eq; exact absurd rfl other
      · simp
    change findTask (b :: 32 :: 91 :: r.mark.unit :: 93 :: ([32] ++ r.text ++ gap)) = _
    rw [skip b _ (by rintro rfl; revert isBullet; decide), skip 32 _ (by decide), findTask, here]
    rfl
  have some : r.text ≠ [] := by obtain ⟨u, t, eq, _⟩ := word.first; rw [eq]; simp
  have words := inline_flat (links := links) sound word.flat some
  have checked : (([91, r.mark.unit, 93] : Text)[1]?.any fun u => u == 120 || u == 88) = (r.mark != .blank) := by
    cases r.mark <;> decide
  unfold emitItem
  dsimp only
  rw [word.alone plain isBullet below, word.blocks plain below]
  unfold itemToken
  have task := (word.drops (gap.drop 1)).2
  rw [show (oneItem b (boxed r) gap).text = boxed r ++ gap.drop 1 from rfl, task,
    show (oneItem b (boxed r) gap).raw = [b, 32] ++ boxed r ++ gap from rfl, marker]
  dsimp only
  have whole := (word.drops []).1
  rw [append_nil, append_nil] at whole
  rw [(word.drops (gap.drop 1)).1, whole, checked]
  cases loose
  · simp [fill, fillAll, promote, Info.job, taskItem, words]
  · simp [fill, fillAll, promote, Info.job, taskItem, words]

/-! ### The law -/

theorem taskRows_raw (b : UInt16) (before : List Loose.Followed) (last : Tasks.Row) :
    Siblings.raw (before.map (taskRow b) ++ [⟨[b, 32] ++ boxed last, false⟩]) = Loose.source b before last := by
  induction before with
  | nil => rw [source_nil]; simp [Siblings.raw]
  | cons p ps ih =>
    rw [source_cons, ← ih]
    simp [Siblings.raw, taskRow]

theorem Worded.noWitness (word : Worded r) {gap : Text} (below : gap = [] ∨ gap = [10]) (a : Text) (isBlank : Bool) :
    Siblings.witness ⟨a ++ boxed r ++ gap, isBlank⟩ = false := by
  simp only [Siblings.witness, decide_eq_false_iff_not]
  rintro ⟨p, eq⟩
  have last : (a ++ boxed r).getLast? = some 10 := by
    rcases below with rfl | rfl
    · rw [append_nil] at eq; rw [← eq]; simp
    · rw [show p ++ [10, 10] = (p ++ [10]) ++ [10] by simp] at eq
      rw [← append_cancel_right eq]; simp
  rw [getLast?_append] at last
  cases final : (boxed r).getLast? with
  | none => simp [boxed] at final
  | some v =>
    rw [final] at last
    have := word.ends v final
    cases last
    exact absurd this (by decide)

theorem taskRows_loose (b : UInt16) {before : List Loose.Followed} {last : Tasks.Row}
    (good : ∀ r ∈ before.map Loose.Followed.row ++ [last], Worded r) :
    Siblings.loose (before.map (taskRow b) ++ [⟨[b, 32] ++ boxed last, false⟩]) = Loose.mode before := by
  have final := (good last (by simp)).noWitness (gap := []) (.inl rfl) [b, 32] false
  rw [append_nil] at final
  unfold Siblings.loose Loose.mode
  rw [any_append, any_cons, any_nil, final, any_map]
  simp only [Bool.or_false]
  rw [Bool.eq_iff_iff, any_eq_true, any_eq_true]
  refine exists_congr fun p => and_congr_right fun member => ?_
  have word := good p.row (by simp; exact .inl ⟨p, member, rfl⟩)
  rw [Function.comp_apply]
  unfold taskRow between
  cases h : p.blank with
  | true => simp
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte]
    rw [word.noWitness (.inr rfl)]
    simp

/-- The list of tasks at the start of a text, and the tokens below it. -/
theorem tasks_read (plain : context.column = none) (isBullet : BlockCuts.bullet b = true) (sound : unicode.Sound)
    {before : List Loose.Followed} {last : Tasks.Row}
    (good : ∀ r ∈ before.map Loose.Followed.row ++ [last], Worded r) {gap X : Text}
    (below : gap = [] ∧ X = [] ∨ gap = [10] ∨ gap = [10, 10]) (leaves : Leaves context (decide (gap = [10, 10])) X)
    (stop : X = [] ∨ itemStart (some b) X = false) (links : Links) :
    parse context unicode links (Loose.source b before last ++ (gap ++ X)) =
      taskList (Loose.mode before) (Loose.render b (Loose.mode before) before last)
        (Loose.source b before last ++ (behind context unicode (gap ++ X)).1) ::
        (behind context unicode (gap ++ X)).2.1.map (fill (inline unicode links)) ∧
    definitions context unicode (Loose.source b before last ++ (gap ++ X)) = (behind context unicode (gap ++ X)).2.2 := by
  have found := findList_tasks (unicode := unicode) plain isBullet good below leaves stop
  have drop : (Loose.source b before last ++ (gap ++ X)).drop
      (Siblings.raw (before.map (taskRow b) ++ [⟨[b, 32] ++ boxed last, false⟩])).length = gap ++ X := by
    rw [taskRows_raw, drop_left]
  have number : numberOf (Loose.source b before last ++ (gap ++ X)) = none := by
    obtain ⟨x, eq⟩ : ∃ x, Loose.source b before last ++ (gap ++ X) = b :: 32 :: x := by
      cases before with
      | nil => exact ⟨_, by rw [source_nil]; rfl⟩
      | cons p ps => exact ⟨_, by rw [source_cons]; rfl⟩
    have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
    have pad : indent (b :: 32 :: x) = 0 := by simp [indent, other]
    have marker : bullet (b :: 32 :: x) = 1 := Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: x)
    unfold numberOf
    rw [eq, pad, drop_zero]
    dsimp only
    rw [marker]
    rfl
  have loose := taskRows_loose b good
  have word := good last (by simp)
  have words (p : Loose.Followed) (member : p ∈ before) : Worded p.row := good p.row (by simp; exact .inl ⟨p, member, rfl⟩)
  constructor
  · rw [list_shown plain found links]
    unfold foundList
    dsimp only
    rw [drop, number]
    congr 1
    unfold listBlock Siblings.render taskList
    dsimp only
    rw [taskRows_raw, loose]
    congr 1
    unfold Loose.render
    rw [map_append, map_append, map_singleton, map_singleton, map_map, map_map]
    congr 1
    · refine map_congr_left fun p member => ?_
      rw [Function.comp_apply, Function.comp_apply, taskRow,
        emit_task (words p member) plain isBullet (.inr (between_cases p).1) sound]
      unfold Loose.completed Loose.fields between
      cases p.blank <;> simp [Tasks.line, boxed]
    · have := emit_task (unicode := unicode) word plain isBullet (gap := []) (.inl rfl) sound links (Loose.mode before) false
      rw [append_nil] at this
      rw [this]
      unfold Loose.fields
      simp [Tasks.line, boxed]
  · rw [list_defs plain found]
    unfold foundList
    dsimp only
    rw [drop, append_left_eq_self]
    refine flatMap_eq_nil_iff.mpr fun row member => ?_
    rcases mem_append.mp member with member | member
    · obtain ⟨p, inside, rfl⟩ := mem_map.mp member
      rw [taskRow, (words p inside).alone plain isBullet (.inr (between_cases p).1),
        (words p inside).blocks plain (.inr (between_cases p).1)]
    · obtain rfl := mem_singleton.mp member
      have := word.alone (unicode := unicode) plain isBullet (gap := []) (.inl rfl)
      rw [append_nil] at this
      rw [this, word.blocks plain (.inl rfl)]

theorem task_words (sound : unicode.Sound) {before : List Loose.Followed} {last : Tasks.Row}
    (literal : ∀ r ∈ before.map Loose.Followed.row ++ [last], Blocks.literal unicode.toUnicode r.text = true) :
    ∀ r ∈ before.map Loose.Followed.row ++ [last], Worded r := fun r member => worded sound (literal r member)

theorem task_rows_law (plain : context.column = none) (sound : unicode.Sound) (links : Links)
    {before : List Loose.Followed} {last : Tasks.Row} {ending : Text} (isBullet : BlockCuts.bullet b = true)
    (literal : ∀ r ∈ before.map Loose.Followed.row ++ [last], Blocks.literal unicode.toUnicode r.text = true)
    (ends : ending = [] ∨ ending = [10]) :
    parse context unicode links (Loose.source b before last ++ ending) =
      [taskList (Loose.mode before) (Loose.render b (Loose.mode before) before last)
        (Loose.source b before last ++ ending)] ∧
    definitions context unicode (Loose.source b before last ++ ending) = [] := by
  have made := tasks_read (gap := ending) (X := []) plain isBullet sound (task_words sound literal)
    (ends.elim (fun none => .inl ⟨none, rfl⟩) fun lf => .inr (.inl lf)) (leaves_end _) (.inl rfl) links
  have behind : behind context unicode ending = (ending, [], []) := by
    rw [behind_blank (by rcases ends with rfl | rfl <;> simp [blankUnit]),
      ite_eq_left (by rcases ends with rfl | rfl <;> simp)]
  rwa [append_nil, behind] at made

theorem behind_gap {rest : Text} (anew : Anew rest) : behind context unicode ([10, 10] ++ rest) =
    ([], spaceToken [10, 10] :: (blocks context unicode rest).1, (blocks context unicode rest).2) := by
  unfold behind
  rw [show [10, 10] ++ rest = 10 :: 10 :: rest from rfl, space_gap anew]
  rfl

/-- A blank line below the last task, and no text or a letter below it. -/
theorem task_gap_law (plain : context.column = none) (sound : unicode.Sound) (links : Links)
    {before : List Loose.Followed} {last : Tasks.Row} {token : Token} {rest : Text}
    (isBullet : BlockCuts.bullet b = true)
    (literal : ∀ r ∈ before.map Loose.Followed.row ++ [last], Blocks.literal unicode.toUnicode r.text = true)
    (read : parse context unicode links (Loose.source b before last) = [token])
    (next : rest = [] ∨ Plain.startsWithLetter unicode.toUnicode rest = true)
    (none : definitions context unicode rest = []) :
    parse context unicode links (Loose.source b before last ++ ([10, 10] ++ rest)) =
      token :: spaceToken [10, 10] :: parse context unicode links rest ∧
    definitions context unicode (Loose.source b before last ++ ([10, 10] ++ rest)) = [] := by
  obtain ⟨leaves, stop, anew⟩ : Leaves context true rest ∧ (rest = [] ∨ itemStart (some b) rest = false) ∧ Anew rest := by
    rcases next with rfl | letter
    · exact ⟨leaves_end _, .inl rfl, by simp [Anew]⟩
    · obtain ⟨u, t, rfl, leads⟩ := letter_first sound letter
      refine ⟨leaves_letter leads, .inr (by simp [itemStart, leads.noList]), fun v first => ?_⟩
      cases first
      exact leads.seen
  have alone := (task_rows_law plain sound links isBullet literal (.inl rfl)).1
  rw [append_nil, read, cons.injEq] at alone
  have made := tasks_read (gap := [10, 10]) (X := rest) plain isBullet sound (task_words sound literal)
    (.inr (.inr rfl)) leaves stop links
  rw [behind_gap anew, append_nil, ← alone.1] at made
  exact ⟨made.1, made.2.trans none⟩

end

/-! ## All laws of `Blocks` -/

/-- What the paths for simple blocks assume about Marked, for the model. The laws use only the
inline lexer and the space token of `Quick.Parts`. -/
def blockLaws {Row : Type} (context : Context) (plain : context.column = none) {unicode : Unicode} (sound : unicode.Sound) (fenced : Token → Nat)
    (parts : Quick.Parts (grammarIn context plain sound fenced) Row)
    (spans : parts.inline = inline unicode) (gaps : parts.space = spaceToken) (lines : parts.admits = context.admits) :
    Blocks.Laws (grammarIn context plain sound fenced) parts (listLaws context plain sound fenced) where
  heading := titleToken
  quoteLine := quotedToken
  taskList _ := taskList
  headings links _ _ h ends := by
    rw [spans]
    exact heading_law links h ends
  quotes links _ _ h ends := by
    rw [spans]
    exact quote_law sound plain links h ends
  pipes links _ h := pipe_law plain sound links h
  taskRows links _ _ _ _ isBullet literal ends := task_rows_law plain sound links isBullet literal ends
  gap links _ _ _ h read free next none := by
    rw [gaps]
    rw [lines] at h
    exact block_gap_law plain sound links h read (fun _ => free) (anew_visible (.inr next)) none
  taskGap links _ _ _ _ _ isBullet literal read next none := by
    rw [gaps]
    exact task_gap_law plain sound links isBullet literal read (.inr next) none
  gapEnd links _ _ h read := by
    rw [gaps]
    rw [lines] at h
    rcases h with h | h | h | ⟨b, before, last, isBullet, rfl, literal⟩
    · exact block_end_law plain sound links (.inl h) read
    · exact block_end_law plain sound links (.inr (.inl h)) read
    · exact block_end_law plain sound links (.inr (.inr h)) read
    · have none : definitions context unicode [] = [] := by rw [definitions, blocks_nil]
      have made := task_gap_law plain sound links isBullet literal read (.inl rfl) none
      rw [append_nil, show parse context unicode links [] = [] by rw [parse, blocks_nil]; rfl] at made
      exact made
  split _ _ _ _ _ _ _ one rows some pre _ two _ startOne startTwo _ none₁ none₂ := by
    have made := findList_split plain one rows some pre two
    rw [startOne] at made
    refine ⟨made.trans ?_, split_defs plain one rows some pre two none₁ none₂⟩
    rw [← startTwo]

end Incremental.Marked
