import Incremental.Complete
import Incremental.Marked.Closed
import Incremental.Marked.Spans
import Incremental.Marked.TableLaws
import Incremental.Marked.TaskLaws

/-!
# The whole stream for the model

`Complete.Laws` is all that the paths of the stream assume about Marked. Here each of these laws
is a theorem about the model, in a document and in any item or quote.
-/
namespace Incremental.Marked
open List

/-- More text in a paragraph changes nothing before a cut that the stream finds. -/
def Resumes (unicode : Unicode) : Prop :=
  ∀ old more cut, Quick.Reached unicode.toUnicode viewSpan {} (inline unicode []) old cut →
    Quick.continues unicode.toUnicode viewSpan (inline unicode []) cut old more = true →
    inline unicode [] (Quick.text more) = Quick.join viewSpan literalSpan cut (inline unicode [] (Quick.text old))
      (inline unicode [] ((Quick.text more).drop cut.cut))

section
variable (context : Context) (plain : context.column = none) {unicode : Unicode} (sound : unicode.Sound)
  (fenced : Token → Nat) (resumes : Resumes unicode)

/-- Fences, paragraphs and tables. -/
def parts : Quick.Parts (grammarIn context plain sound fenced) Token where
  space := spaceToken
  inline := inline unicode
  paragraph raw tokens := .node raw (context.prose (Quick.text raw) (Quick.text raw)) tokens
  admits := context.admits
  view := viewSpan
  literal := literalSpan
  table := tableToken unicode
  cells := cellsToken unicode
  isHeader := isHeader
  isRows := isRows
  first := tableFirst unicode
  nothing links := show parse context unicode links [] = [] by rw [parse, blocks_nil]; rfl
  lead links _ _ some all := lead_law context unicode links some all
  fenceEnd links _ _ _ _ _ opener ended still ends := closed_law context links opener ended still ends
  fenceGap links _ _ _ _ _ opener ended still next none := closed_gap_law context links opener ended still next none
  prose links raw h admits := prose_law plain sound links raw h admits
  proseGap links raw rest ended last _ free admits next none :=
    prose_gap_law plain sound links raw rest ended last free admits next none
  resume := resumes
  rows links _ _ ok angle free h := rows_law plain links ok angle free h
  rowsGap links _ _ _ ok angle free pipes last next none := rows_gap_law plain links ok angle free pipes last next none
  firstTable _ _ _ _ _ _ found := tableFirst_law found
  rowsSplit links _ _ _ _ _ _ _ ok angle clean last free tail above below none :=
    rows_split_law plain links ok angle clean last free tail above below none

/-- No declared tags: without an extension Marked has none. -/
def noTags : Edits.Laws (grammarIn context plain sound fenced) where
  names := []
  paragraph raw tokens := .node raw (context.prose raw raw) tokens
  tag _ _ _ := spaceToken []
  lead _ _ := []
  line _ _ declared := by simp [Edits.tagged] at declared

/-- The model of Marked has all laws. -/
def laws : Complete.Laws (grammarIn context plain sound fenced) Token Token where
  parts := parts context plain sound fenced resumes
  lists := listLaws context plain sound fenced
  blocks := blockLaws context plain sound fenced _ rfl rfl rfl
  tags := noTags context plain sound fenced

end

/-! ## Streams inside of quotes and items -/

/-- What a stream remembers about the old text, for each place where it can be: in the document,
in a quote or in an item. `history` are the writes that it got. -/
structure Memory where
  finders (context : Context) (plain : context.column = none) : Quick.Finders
  count (context : Context) (plain : context.column = none) : Whole.Cursor Token Links → Nat
  relinkable (context : Context) (plain : context.column = none) : Whole.Cursor Token Links → Nat
  rows (context : Context) (plain : context.column = none) : Text → Option (Lists.Rows Token Links)
  restart (context : Context) (plain : context.column = none) : Text → Text → Option (Lists.Rows Token Links)
  pieces (context : Context) (plain : context.column = none) : Text → List Blocks.Piece × Blocks.End
  history (context : Context) (plain : context.column = none) : Text → List Text

section
variable {unicode : Unicode} (sound : unicode.Sound) (fenced : Token → Nat) (resumes : Resumes unicode)

/-- It describes the old text: this block is open, these rows are complete. -/
structure Memory.Right (m : Memory) : Prop where
  finders : ∀ context plain, (m.finders context plain).Right (grammarIn context plain sound fenced)
    (parts context plain sound fenced resumes)
  rows : ∀ context plain src r, m.rows context plain src = some r →
    r.Valid (grammarIn context plain sound fenced) (listLaws context plain sound fenced) src
  restart : ∀ context plain src chunk r, m.restart context plain src chunk = some r →
    r.Valid (grammarIn context plain sound fenced) (listLaws context plain sound fenced) src
  history : ∀ context plain old, (m.history context plain old).flatten = old

/-- The cursors of a stream that has streams inside, down to this depth. -/
def cursors (m : Memory) : Nat → (context : Context) → (plain : context.column = none) →
    Complete.Cursors (laws context plain sound fenced resumes)
  | 0, context, plain =>
    { finders := m.finders context plain, count := m.count context plain
      relinkable := m.relinkable context plain, rows := m.rows context plain
      restart := m.restart context plain, pieces := m.pieces context plain, tag := fun _ => none
      quoted := [], inner := [] }
  | depth + 1, context, plain =>
    let inside (context : Context) (plain : context.column = none) : Whole.Quick Token Links :=
      Complete.inside (laws context plain sound fenced resumes) (cursors m depth context plain)
        (m.history context plain)
    { finders := m.finders context plain, count := m.count context plain
      relinkable := m.relinkable context plain, rows := m.rows context plain
      restart := m.restart context plain, pieces := m.pieces context plain, tag := fun _ => none
      quoted := [inside { context with top := true, inQuote := true } plain]
      inner := [inside { context with top := false } plain] }

theorem cursors_right {m : Memory} (right : m.Right sound fenced resumes) (depth : Nat) (context : Context)
    (plain : context.column = none) : (cursors sound fenced resumes m depth context plain).Right := by
  induction depth generalizing context with
  | zero =>
    exact ⟨right.finders context plain, right.rows context plain, right.restart context plain, by simp [cursors],
      by simp [cursors]⟩
  | succ depth ih =>
    refine ⟨right.finders context plain, right.rows context plain, right.restart context plain,
      fun q known => ?_, fun q known => ?_⟩ <;>
    · rw [mem_singleton.mp known]
      exact Complete.inside_reads _ _ (ih _ _) _ (right.history _ _)

/-- The stream with all its paths, in the document and in quotes and items down to any depth. After
each call the tokens and the definitions are those that the model reads in the whole text. -/
theorem every_prefix_deep {m : Memory} (right : m.Right sound fenced resumes) (depth : Nat)
    (calls : List (Retry.Call (Whole.Cache Token Links))) (n : Nat) :
    let p := laws {} rfl sound fenced resumes
    let c := cursors sound fenced resumes m depth {} rfl
    let s := (calls.take n).foldl (Complete.step p c) (Complete.start p c)
    let src := Normalize.whole ((calls.take n).foldl Retry.consume [])
    s.failed = false → Whole.view (grammar sound fenced) s.cache.2 = (lex unicode src, definitions {} unicode src) :=
  fun healthy => Complete.every_prefix _ _ (cursors_right sound fenced resumes right depth {} rfl) calls n healthy

end

end Incremental.Marked
