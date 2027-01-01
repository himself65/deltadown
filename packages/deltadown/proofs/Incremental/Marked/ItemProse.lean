import Incremental.Marked.Prose

/-!
# Lines of text in an item

In an item each line starts like a block. If no block starts with it, it is a text, and the lexer
puts it behind the text above it. So here as well all lines are one token.
-/
namespace Incremental.Marked
open List

theorem stripLines_row {l : Text} (clean : ∀ u ∈ l, terminator u = false) (start : Bool) (x : Text) :
    stripLines start (l ++ x) =
      (if start then l.dropWhile spaceTab else l) ++ stripLines (start && l.all spaceTab) x := by
  induction l generalizing start with
  | nil => cases start <;> rfl
  | cons u l ih =>
    have here := clean u mem_cons_self
    have later := ih fun v m => clean v (mem_cons_of_mem _ m)
    rw [cons_append, stripLines]
    cases start with
    | false =>
      have := later false
      simp only [Bool.false_eq_true, ↓reduceIte, Bool.false_and] at this
      simp [here, this]
    | true =>
      cases pad : spaceTab u with
      | true => simp [later true, pad]
      | false =>
        have := later false
        simp only [Bool.false_eq_true, ↓reduceIte, Bool.false_and] at this
        simp [here, this, pad]

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {u : UInt16} {t raw text after : Text} {more : List Text}

/-- The line starts with a visible unit, no definition starts here, and no HTML. -/
structure Flush (l src : Text) : Prop where
  seen : ∃ u t, l = u :: t ∧ blankUnit u = false ∧ u ≠ 60
  label : Quick.unlabelled src = true
  clean : ∀ v ∈ l, terminator v = false

theorem codeStart_shown {s : Text} (seen : blankUnit u = false) : codeStart (u :: s) = false := by
  have tab := blank_tab seen
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, beq_eq_false_iff_ne] at tab
  simp [codeStart, indent, tab]

/-- No line below this one is indented code. -/
theorem flush_indented (stops : Stops after) (next : ∀ m ∈ more.head?, ∃ v r, m = v :: r ∧ blankUnit v = false) :
    indentedLines (under more after) = [] := by
  cases more with
  | nil =>
    rw [show under [] after = after by simp [under]]
    rcases stops with rfl | rfl | ⟨rest, rfl⟩ <;> rw [indentedLines]
    · rfl
    · rw [show codeStart (10 :: rest) = false from rfl]; rfl
  | cons m more =>
    obtain ⟨v, r, rfl, seen⟩ := next m rfl
    rw [under_cons, indentedLines, cons_append, codeStart_shown seen]
    rfl

/-- The first line is a text token. -/
theorem prose_text (item : context.top = false) (plain : context.column = none) (single : 10 ∉ u :: t)
    (h : Textual u (t ++ under more after)) (runs : Runs after more) (stops : Stops after)
    (next : ∀ m ∈ more.head?, ∃ v r, m = v :: r ∧ blankUnit v = false)
    (free : Quick.unlabelled (u :: t ++ under more after) = true) :
    step unicode lexer context none (u :: t ++ under more after) =
      some (Marked.single (u :: t) (.textBlock (u :: t) (u :: t))) := by
  refine prose_rules (n := 0) plain (by omega) single h runs stops free (.inr ⟨by unfold paragraphStep; rw [item]; rfl, ?_⟩)
  obtain ⟨first, left⟩ := line_whole_under (more := more) single stops
  change textStep context none (u :: t ++ under more after) = _
  unfold textStep
  rw [first, left, flush_indented stops next]
  simp [Context.isLazy, plain]

/-- A line below another one goes on with the text. -/
theorem text_goes (item : context.top = false) (plain : context.column = none) {l : Text} (single : 10 ∉ l)
    (flush : Flush l (l ++ under more after)) (run : Running (l ++ under more after)) (runs : Runs after more)
    (stops : Stops after) (next : ∀ m ∈ more.head?, ∃ v r, m = v :: r ∧ blankUnit v = false)
    (ended : raw.getLast? = some 10) :
    step unicode lexer context (some (.node raw (.textBlock text text) [])) (l ++ under more after) =
      some { token := .node (raw ++ l) (.textBlock (text ++ 10 :: l) (text ++ 10 :: l)) []
             size := l.length, amends := true } := by
  obtain ⟨⟨u, t, rfl, seen, html⟩, label, clean⟩ := flush
  obtain ⟨_, rules, headings, quotes, fences, lists, _⟩ := run.starts
  have header := runs_header runs stops single
  obtain ⟨first, left⟩ := line_whole_under (more := more) single stops
  have noSetext : setextStep context (some (.node raw (.textBlock text text) [])) (u :: t ++ under more after) = none := by
    unfold setextStep setext
    rw [left, runs_setext runs stops]
    simp
  have noTable : tableStep context (u :: t ++ under more after) = none := by
    unfold tableStep
    rw [tableAt_eq plain, header]
    rfl
  have noDefinition : definitionStep unicode (some (.node raw (.textBlock text text) [])) (u :: t ++ under more after) = none :=
    definitionStep_none (definition_unlabelled label)
  have noParagraph : paragraphStep context (some (.node raw (.textBlock text text) [])) (u :: t ++ under more after) = none := by
    unfold paragraphStep; rw [item]; rfl
  have noList : listStep lexer context (some (.node raw (.textBlock text text) [])) (u :: t ++ under more after) = none :=
    (listStep_none (by simp)).mpr (.inr (.inl ⟨rfl, lists⟩))
  have made : textStep context (some (.node raw (.textBlock text text) [])) (u :: t ++ under more after) =
      some { token := .node (raw ++ u :: t) (.textBlock (text ++ 10 :: u :: t) (text ++ 10 :: u :: t)) []
             size := (u :: t).length, amends := true } := by
    have same : stripLines true (u :: t) = u :: t := by
      have := stripLines_row clean true []
      rw [append_nil] at this
      rw [this, dropWhile_cons_of_neg (by simp [blank_tab seen])]
      simp [stripLines]
    unfold textStep
    rw [first, left, flush_indented stops next]
    simp [same, Token.isText, Token.info, Token.append, ended]
  have whole : u :: t ++ under more after = spaces 0 ++ u :: (t ++ under more after) := rfl
  rw [step_iff]
  rw [whole] at made noSetext noTable noDefinition noParagraph noList ⊢
  rw [spaceStep_no seen, codeStep_no seen (by omega), htmlStep_no seen html, noSetext, noTable, noDefinition,
    noParagraph, noList, quoteStep_none.mpr (by rw [← whole]; exact quotes)]
  rw [← whole] at made ⊢
  rw [cons_append] at made fences headings rules ⊢
  simpa [fenceStep, fence, fences, headingStep, heading, headings, hrStep, rules] using made

/-- All lines below the first one go into its token. -/
theorem run_lines (item : context.top = false) (plain : context.column = none) (stops : Stops after)
    (runs : Runs after more) (flush : ∀ a l b, more = a ++ l :: b → Flush l (l ++ under b after)) :
    run unicode lexer context (some (.node raw (.textBlock text text) [])) (under more after) =
      run unicode lexer context (some (.node (raw ++ under more [])
        (.textBlock (text ++ under more []) (text ++ under more [])) [])) after := by
  induction more generalizing raw text with
  | nil => simp [under]
  | cons l more ih =>
    obtain ⟨single, run, later⟩ := runs
    have here := flush [] l more rfl
    obtain ⟨u, t, eq, seen, _⟩ := here.seen
    have lf : step unicode lexer context (some (.node raw (.textBlock text text) [])) (10 :: (l ++ under more after)) =
        some { token := .node (raw ++ [10]) (.textBlock text text) [], size := 1, amends := true } := by
      have one : space (10 :: (l ++ under more after)) = [10] := by
        rw [eq]
        unfold space
        dsimp only
        rw [takeWhile_cons_of_pos (by decide), cons_append, takeWhile_cons_of_neg (by simp [seen])]
        split <;> rfl
      rw [step_iff]
      left
      unfold spaceStep
      rw [one]
      rfl
    have goes := text_goes (unicode := unicode) (lexer := lexer) (raw := raw ++ [10]) (text := text) item plain single here run
      later stops (fun m member => by
        cases more with
        | nil => simp at member
        | cons m' more =>
          obtain rfl : m' = m := by simpa using member
          obtain ⟨v, r, eq, seen, _⟩ := (flush [l] m' more rfl).seen
          exact ⟨v, r, eq, seen⟩) (by simp)
    rw [under_cons, run_takes (by simp) lf]
    dsimp only
    rw [show (10 :: (l ++ under more after)).drop 1 = l ++ under more after from rfl,
      run_takes (by rw [eq]; simp) goes]
    dsimp only
    rw [drop_left, ih later fun a m b eq => flush (l :: a) m b (by rw [eq]; rfl)]
    simp [under]

end

end Incremental.Marked
