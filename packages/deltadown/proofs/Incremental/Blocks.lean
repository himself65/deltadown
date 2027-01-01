import Incremental.Lists
import Incremental.Loose

/-!
# Simple blocks between blank lines, and lists of tasks

`paragraphs` and `simpleBlocks` read a tail without Marked: single paragraphs,
titles, quoted lines and tasks with blank lines between them. One law says that
a blank line separates such a block from any text after it. The rest is
induction. A task is not local, since Marked moves its checkbox at the end of a
pass over all items. So lists of tasks have a law of their own.
-/
namespace Incremental.Blocks
open List
open Whole (Text Grammar Reads)
open Siblings (Row)
open Quick (prose visible)

def trim (space : UInt16 → Bool) (text : Text) : Text :=
  ((text.dropWhile space).reverse.dropWhile space).reverse

def titleText (line : Text) : Text :=
  trim BlockCuts.space (line.dropWhile (· == 35))

/-- A title of one line without a closing run. Its text can be empty. It has no other white
space than spaces and tabs at its ends, where versions of Marked differ. -/
def title (line : Text) : Bool :=
  let marks := line.takeWhile (· == 35)
  decide (1 ≤ marks.length ∧ marks.length ≤ 6) && match line.dropWhile (· == 35) with
    | 32 :: text => text.all (fun u => ![10, 35, 60, 0x2028, 0x2029].contains u) &&
        titleText line == trim HtmlGap.horizontal text
    | _ => false

/-- One literal line, which starts with a letter and does not end with a space. -/
def literal (unicode : Plain.Unicode) (text : Text) : Bool :=
  Plain.startsWithLetter unicode text && Plain.literal unicode text && !Plain.www text &&
    !text.getLast?.any BlockCuts.space

/-- A quoted line that starts with a letter. -/
def quoted (unicode : Plain.Unicode) (line : Text) : Bool :=
  match line with
  | 62 :: 32 :: text => Plain.startsWithLetter unicode text &&
      text.all fun u => ![10, 60, 0x2028, 0x2029].contains u
  | _ => false

/-- A paragraph that more than an LF can follow. -/
def paragraph (unicode : Plain.Unicode) (raw : Text) : Bool :=
  prose unicode raw && prose unicode (raw ++ [10]) && raw.getLast? != some 10 && !raw.contains 60

/-! ## Rows of tasks -/

/-- The first line already has a checkbox. Its body may start with formatting. -/
def taskLine : Text → Bool
  | b :: 32 :: 91 :: u :: 93 :: 32 :: text => BlockCuts.bullet b && (u == 32 || u == 120 || u == 88) &&
      !text.isEmpty && !text.any fun u => u == 60 || u == 91
  | _ => false

/-- A nested bullet still needs a letter at the start and no checkbox. -/
def childLine (unicode : Plain.Unicode) : Text → Bool
  | 32 :: 32 :: b :: 32 :: text => BlockCuts.bullet b && Plain.startsWithLetter unicode text &&
      !text.any fun u => u == 60 || u == 91
  | _ => false

/-- `taskParent` in src/list.ts, or one line with a blank line after it. -/
def parent (unicode : Plain.Unicode) (raw : Text) : Bool :=
  match raw.splitOn 10 with
  | [] => false
  | first :: rest => taskLine first && (rest == [[], []] ||
      (if rest.getLast? == some [] then rest.dropLast else rest).all (childLine unicode))

/-- A completed parent owns one LF. For any allowed children it is eligible
exactly when its body is nonempty and excludes tag and label openers. -/
theorem closed_parent_iff (unicode : Plain.Unicode) (b : UInt16) (row : Tasks.Row)
    (children : List Text) (bullet : BlockCuts.bullet b = true) (single : 10 ∉ row.text)
    (valid : ∀ c ∈ children, 10 ∉ c ∧ childLine unicode c = true) :
    parent unicode ([10].intercalate (Tasks.line b row :: (children ++ [[]]))) = true ↔
      row.text ≠ [] ∧ 60 ∉ row.text ∧ 91 ∉ row.text := by
  have first : 10 ∉ Tasks.line b row := by
    obtain ⟨mark, text⟩ := row
    simp [BlockCuts.bullet] at bullet
    cases mark <;> simp [Tasks.line, Tasks.Mark.unit] <;> grind
  have lines : ∀ c ∈ Tasks.line b row :: (children ++ [[]]), 10 ∉ c := by
    simp [first]
    rintro c (h | rfl)
    · exact (valid c h).1
    · simp
  have all : children.all (childLine unicode) = true :=
    List.all_eq_true.mpr fun c h => (valid c h).2
  rw [parent, List.splitOn_intercalate 10 lines (by simp)]
  obtain ⟨mark, text⟩ := row
  cases mark <;> simp [Tasks.line, Tasks.Mark.unit, taskLine, bullet, all] <;> grind

/-- `incomplete` in src/list.ts: this can still become a task. -/
def incomplete : Text → Bool
  | b :: rest => BlockCuts.bullet b && (([[], [32], [32, 91]] : List Text).contains rest ||
      match rest with
      | 32 :: 91 :: u :: rest => (u == 32 || u == 120 || u == 88) &&
          ([[], [93], [93, 32]] : List Text).contains rest
      | _ => false)
  | [] => false

/-- The last row of a list of tasks can be incomplete. -/
def tasks (unicode : Plain.Unicode) : List Row → Bool
  | [] => false
  | [row] => parent unicode row.raw || incomplete row.raw
  | row :: rest => parent unicode row.raw && tasks unicode rest

/-- A literal task and the line feeds before the next one. -/
def taskRow (bullet : UInt16) (p : Loose.Followed) : Row :=
  ⟨Tasks.line bullet p.row ++ (if p.blank then [10, 10] else [10]), p.blank⟩

def taskRows (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row) : List Row :=
  before.map (taskRow bullet) ++ [⟨Tasks.line bullet last, false⟩]

theorem source_cons (bullet : UInt16) (p : Loose.Followed) (ps : List Loose.Followed) (last : Tasks.Row) :
    Loose.source bullet (p :: ps) last = (taskRow bullet p).raw ++ Loose.source bullet ps last := by
  have more : Loose.lines bullet ps last ≠ [] := by cases ps <;> simp [Loose.lines]
  obtain ⟨l, rows, eq⟩ := exists_cons_of_ne_nil more
  unfold Loose.source taskRow
  rw [Loose.lines, eq]
  cases p.blank <;> simp [intercalate_cons_cons]

theorem source_rows (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row) :
    Loose.source bullet before last = Siblings.raw (before.map (taskRow bullet)) ++ Tasks.line bullet last := by
  induction before with
  | nil => simp [Loose.source, Loose.lines, Siblings.raw]
  | cons p ps ih => rw [source_cons, ih]; simp [Siblings.raw]

theorem rows_raw (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row) :
    Siblings.raw (taskRows bullet before last) = Loose.source bullet before last := by
  rw [source_rows]; simp [taskRows, Siblings.raw]

/-- A literal task does not end with an LF, so only a blank line makes the list loose. -/
theorem literal_witness {unicode : Plain.Unicode} {row : Tasks.Row} (ok : literal unicode row.text = true)
    (bullet : UInt16) (isBlank : Bool) (gap : Text) (short : gap = [] ∨ gap = [10]) :
    Siblings.witness ⟨Tasks.line bullet row ++ gap, isBlank⟩ = false := by
  simp only [literal, Bool.and_eq_true, Bool.not_eq_true'] at ok
  obtain ⟨⟨⟨letter, _⟩, _⟩, last⟩ := ok
  simp only [Siblings.witness, decide_eq_false_iff_not]
  rintro ⟨p, eq⟩
  have final : (Tasks.line bullet row).getLast? = some 10 := by
    rcases short with rfl | rfl
    · rw [append_nil] at eq; rw [← eq]; simp
    · rw [show p ++ [10, 10] = (p ++ [10]) ++ [10] by simp] at eq
      rw [← append_cancel_right eq]; simp
  rw [Tasks.line, getLast?_append] at final
  cases text : row.text.getLast? with
  | none => rw [getLast?_eq_none_iff.mp text] at letter; contradiction
  | some v =>
    rw [text] at final last
    cases final
    contradiction

theorem kept_loose {unicode : Plain.Unicode} (bullet : UInt16) {before : List Loose.Followed}
    (ok : ∀ p ∈ before, literal unicode p.row.text = true) :
    Siblings.loose (before.map (taskRow bullet)) = Loose.mode before := by
  unfold Siblings.loose Loose.mode
  rw [any_map, Bool.eq_iff_iff, any_eq_true, any_eq_true]
  refine exists_congr fun p => and_congr_right fun member => ?_
  rw [Function.comp_apply]
  unfold taskRow
  cases h : p.blank with
  | true => simp
  | false => simpa using literal_witness (ok p member) bullet false [10] (.inr rfl)

theorem rows_loose {unicode : Plain.Unicode} (bullet : UInt16) {before : List Loose.Followed} {last : Tasks.Row}
    (ok : ∀ row ∈ before.map Loose.Followed.row ++ [last], literal unicode row.text = true) :
    Siblings.loose (taskRows bullet before last) = Loose.mode before := by
  have final := literal_witness (ok last (by simp)) bullet false [] (.inl rfl)
  rw [append_nil] at final
  rw [← kept_loose bullet fun p member => ok p.row (by simp; exact .inl ⟨p, member, rfl⟩)]
  simp [taskRows, Siblings.loose, final]

/-- The inline markers in `plainSpan`. The angle bracket is already
excluded by `Pipes.allowed`, along with the non-LF line separators. -/
def pipeMarker (raw : Text) : Bool :=
  raw.any (fun u => [92, 96, 42, 95, 91, 126, 64, 38].contains u) ||
    Plain.www raw || decide ([58, 47, 47] <:+: raw)

/-- A line without markers that can become the first row of a table. -/
def pipeLine (raw : Text) : Bool :=
  raw.head? == some 124 && raw.all (fun u => u != 10 && Pipes.allowed u) && !pipeMarker raw

structure Laws {Token Links Row Item : Type} (g : Grammar Token Links)
    (parts : Quick.Parts g Row) (lists : Lists.Laws g Item) where
  /-- The heading with this raw, text and spans. -/
  heading : Text → Text → List Token → Token
  quoteLine : Text → Text → List Token → Token
  /-- The item of a literal task. -/
  task : Loose.Fields → Item
  headings : ∀ links line ending, title line = true → ending = [] ∨ ending = [10] →
    g.parse links (line ++ ending) =
      [heading (line ++ ending) (titleText line) (parts.inline links (titleText line))] ∧
    g.defs (line ++ ending) = g.empty
  quotes : ∀ links text ending, quoted g.unicode (62 :: 32 :: text) = true →
    ending = [] ∨ ending = [10] →
    g.parse links (62 :: 32 :: text ++ ending) =
      [quoteLine (62 :: 32 :: text ++ ending) text (parts.inline links text)] ∧
    g.defs (62 :: 32 :: text ++ ending) = g.empty
  /-- A line that starts with a pipe is text as long as there is no second line. -/
  pipes : ∀ links raw, pipeLine raw = true → g.parse links raw = [g.plain raw] ∧ g.defs raw = g.empty
  /-- Literal tasks with single or blank lines between them. -/
  rows : ∀ bullet before last ending, BlockCuts.bullet bullet = true →
    (∀ row ∈ before.map Loose.Followed.row ++ [last], literal g.unicode row.text = true) →
    ending = [] ∨ ending = [10] →
    lists.find (Loose.source bullet before last ++ ending) =
      some { start := none, rows := taskRows bullet before last, ending, rest := fun _ => [] } ∧
    g.defs (Loose.source bullet before last ++ ending) = g.empty
  items : ∀ links loose bullet row more isBlank, BlockCuts.bullet bullet = true →
    literal g.unicode row.text = true → (isBlank = true → more = true) →
    lists.emit links loose ⟨(Loose.fields bullet loose row more isBlank).raw, isBlank⟩ =
      task (Loose.fields bullet loose row more isBlank)
  /-- A blank line separates such a block from any other text, if it is not part of a label. -/
  gap : ∀ links raw token rest,
    title raw = true ∨ quoted g.unicode raw = true ∨
      paragraph g.unicode raw = true ∧ parts.admits (raw ++ ([10, 10] ++ rest)) = true →
    g.parse links raw = [token] → Quick.unlabelled (raw ++ ([10, 10] ++ rest)) = true →
    visible rest → g.defs rest = g.empty →
    g.parse links (raw ++ ([10, 10] ++ rest)) =
      token :: parts.space [10, 10] :: g.parse links rest ∧
    g.defs (raw ++ ([10, 10] ++ rest)) = g.empty
  /-- After tasks, only a letter rules out one more item. -/
  taskGap : ∀ links bullet before last token rest, BlockCuts.bullet bullet = true →
    (∀ row ∈ before.map Loose.Followed.row ++ [last], literal g.unicode row.text = true) →
    g.parse links (Loose.source bullet before last) = [token] →
    Plain.startsWithLetter g.unicode rest = true → g.defs rest = g.empty →
    g.parse links (Loose.source bullet before last ++ ([10, 10] ++ rest)) =
      token :: parts.space [10, 10] :: g.parse links rest ∧
    g.defs (Loose.source bullet before last ++ ([10, 10] ++ rest)) = g.empty
  /-- The same for no text at all after the blank line. -/
  gapEnd : ∀ links raw token,
    (title raw = true ∨ quoted g.unicode raw = true ∨
      paragraph g.unicode raw = true ∧ parts.admits (raw ++ [10, 10]) = true ∨
      ∃ bullet before last, BlockCuts.bullet bullet = true ∧ raw = Loose.source bullet before last ∧
        ∀ row ∈ before.map Loose.Followed.row ++ [last], literal g.unicode row.text = true) →
    g.parse links raw = [token] →
    g.parse links (raw ++ [10, 10]) = [token, parts.space [10, 10]] ∧
    g.defs (raw ++ [10, 10]) = g.empty
  /-- Complete tasks stay if the list after them has only tasks. -/
  split : ∀ links kept old before tail more after,
    lists.find (Siblings.raw kept ++ tail) = some before → before.rows = kept ++ old → old ≠ [] →
    tail <+: more → tasks g.unicode (kept ++ after.rows) = true → lists.find more = some after →
    after.rest links = [] → before.start = none → after.start = none →
    g.defs (Siblings.raw kept ++ tail) = g.empty → g.defs more = g.empty →
    lists.find (Siblings.raw kept ++ more) = some { after with rows := kept ++ after.rows } ∧
    g.defs (Siblings.raw kept ++ more) = g.empty

variable {Token Links Row Item : Type} [DecidableEq Links]
variable (g : Grammar Token Links) (parts : Quick.Parts g Row) (lists : Lists.Laws g Item)
variable (p : Laws g parts lists)

/-! ## One provisional line before a possible table delimiter

This reader checks the entire uncommitted tail. It is not a `Piece` since it cannot use the
laws for a blank line or a final LF. -/

def pipe : Whole.Quick Token Links := fun _ old _ chunk =>
  if pipeLine (old ++ chunk) = true then some [g.plain (old ++ chunk)] else none

omit [DecidableEq Links] in
theorem pipe_reads (p : Laws g parts lists) : Reads g (pipe g) := by
  intro links old chunk out _ found
  obtain ⟨pass, shown⟩ := Option.ite_none_right_eq_some.mp found
  obtain ⟨read, empty⟩ := p.pipes links _ pass
  exact ⟨(Option.some.inj shown).symm.trans read.symm, empty⟩

omit [DecidableEq Links] in
/-- Even a bare LF invalidates the shortcut. In particular, a delimiter
row must be parsed together with the header, never appended to its text. -/
theorem pipe_reopen (links : Links) (old : Text) (prior : List Token) (more rest : Text)
    (sep : UInt16) (lineBreak : sep ∈ [10, 13, 0x2028, 0x2029]) :
    pipe g links old prior (more ++ sep :: rest) = none := by
  have reject : ((old ++ (more ++ sep :: rest)).all
      (fun u => u != 10 && Pipes.allowed u)) = false := by
    apply Bool.eq_false_iff.mpr
    intro ok
    have := List.all_eq_true.mp ok sep (by simp)
    simp at lineBreak
    rcases lineBreak with rfl | rfl | rfl | rfl <;> simp [Pipes.allowed] at this
  simp [pipe, pipeLine, reject]

/-! ## Blocks between blank lines -/

/-- One block that the stream reads without Marked. -/
inductive Piece where
  | title (line : Text)
  | quote (text : Text)
  | paragraph (raw : Text)
  | tasks (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row)

def Piece.raw : Piece → Text
  | .title line => line
  | .quote text => 62 :: 32 :: text
  | .paragraph raw => raw
  | .tasks bullet before last => Loose.source bullet before last

def Piece.valid : Piece → Bool
  | .title line => Blocks.title line
  | .quote text => quoted g.unicode (62 :: 32 :: text)
  | .paragraph raw => Blocks.paragraph g.unicode raw &&
      ([[], [10], [10, 10]] : List Text).all fun ending => parts.admits (raw ++ ending)
  | .tasks bullet before last => BlockCuts.bullet bullet &&
      (before.map Loose.Followed.row ++ [last]).all fun row => literal g.unicode row.text

/-- A list of literal tasks. -/
def taskBlock (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row) (ending : Text) :
    Siblings.Block Item where
  start := none
  raw := Loose.source bullet before last ++ ending
  loose := Loose.mode before
  items := (Loose.render bullet (Loose.mode before) before last).map p.task

/-- Its token. The LF at the end of the input belongs to the raw only. -/
def Piece.token (links : Links) (ending : Text) : Piece → Token
  | .title line => p.heading (line ++ ending) (titleText line) (parts.inline links (titleText line))
  | .quote text => p.quoteLine (62 :: 32 :: text ++ ending) text (parts.inline links text)
  | .paragraph raw => parts.paragraph (raw ++ ending) (parts.inline links (Quick.text (raw ++ ending)))
  | .tasks bullet before last => lists.list (taskBlock g parts lists p bullet before last ending)

omit [DecidableEq Links] in
theorem kept_items (links : Links) (loose : Bool) {bullet : UInt16} {before : List Loose.Followed}
    (isBullet : BlockCuts.bullet bullet = true) (ok : ∀ q ∈ before, literal g.unicode q.row.text = true) :
    (before.map (taskRow bullet)).map (lists.emit links loose) =
      before.map fun q => p.task (Loose.completed bullet loose q) := by
  rw [map_map]
  refine map_congr_left fun q member => ?_
  have made := p.items links loose bullet q.row true q.blank isBullet (ok q member) (fun _ => rfl)
  rw [Function.comp_apply, Loose.completed, ← made]
  unfold taskRow Loose.fields
  cases q.blank <;> rfl

omit [DecidableEq Links] in
theorem tasks_alone (links : Links) (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row) (ending : Text)
    (isBullet : BlockCuts.bullet bullet = true)
    (ok : ∀ row ∈ before.map Loose.Followed.row ++ [last], literal g.unicode row.text = true)
    (ends : ending = [] ∨ ending = [10]) :
    g.parse links (Loose.source bullet before last ++ ending) =
      [lists.list (taskBlock g parts lists p bullet before last ending)] ∧
    g.defs (Loose.source bullet before last ++ ending) = g.empty := by
  obtain ⟨found, none⟩ := p.rows bullet before last ending isBullet ok ends
  refine ⟨?_, none⟩
  have kept := kept_items g parts lists p links (Loose.mode before) isBullet
    fun q member => ok q.row (by simp; exact .inl ⟨q, member, rfl⟩)
  have final := p.items links (Loose.mode before) bullet last false false isBullet (ok last (by simp)) (by simp)
  rw [show (Loose.fields bullet (Loose.mode before) last false false).raw = Tasks.line bullet last by
    simp [Loose.fields]] at final
  rw [lists.shown links _ _ found]
  unfold Siblings.render taskBlock
  dsimp only
  rw [rows_raw, rows_loose bullet ok, taskRows, map_append, map_singleton, kept, final, Loose.render, map_append,
    map_map, map_singleton]
  rfl

omit [DecidableEq Links] in
theorem piece_alone (links : Links) (piece : Piece) (ending : Text) (ok : piece.valid g parts = true)
    (last : ending = [] ∨ ending = [10]) :
    g.parse links (piece.raw ++ ending) = [piece.token g parts lists p links ending] ∧
      g.defs (piece.raw ++ ending) = g.empty := by
  cases piece with
  | title line => exact p.headings links line ending ok last
  | quote text => exact p.quotes links text ending ok last
  | paragraph raw =>
    simp only [Piece.valid, Blocks.paragraph, Bool.and_eq_true, all_cons, append_nil] at ok
    rcases last with rfl | rfl
    · simpa [Piece.raw, Piece.token] using parts.prose links raw ok.1.1.1.1 ok.2.1
    · exact parts.prose links (raw ++ [10]) ok.1.1.1.2 ok.2.2.1
  | tasks bullet before row =>
    simp only [Piece.valid, Bool.and_eq_true, all_eq_true] at ok
    exact tasks_alone g parts lists p links bullet before row ending ok.1 ok.2 last

def starts : Text → Bool
  | u :: _ => !BlockCuts.space u
  | [] => false

/-- What can follow the blank line after this block. -/
def Piece.follows (rest : Text) : Piece → Bool
  | .tasks .. => Plain.startsWithLetter g.unicode rest
  | .paragraph raw => starts rest && Quick.unlabelled (raw ++ ([10, 10] ++ rest)) &&
      parts.admits (raw ++ ([10, 10] ++ rest))
  | piece => starts rest && Quick.unlabelled (piece.raw ++ ([10, 10] ++ rest))

omit [DecidableEq Links] in
theorem piece_gap (links : Links) (piece : Piece) (rest : Text) (ok : piece.valid g parts = true)
    (next : piece.follows g parts rest = true) (none : g.defs rest = g.empty) :
    g.parse links (piece.raw ++ ([10, 10] ++ rest)) =
      piece.token g parts lists p links [] :: parts.space [10, 10] :: g.parse links rest ∧
    g.defs (piece.raw ++ ([10, 10] ++ rest)) = g.empty := by
  have alone := (piece_alone g parts lists p links piece [] ok (.inl rfl)).1
  rw [append_nil] at alone
  have seen (h : starts rest = true) : visible rest := by
    cases rest with
    | nil => contradiction
    | cons u more => exact ⟨u, more, rfl, by simpa [starts] using h⟩
  have both {raw : Text} (h : (starts rest && Quick.unlabelled (raw ++ ([10, 10] ++ rest))) = true) :=
    Bool.and_eq_true_iff.mp h
  cases piece with
  | title line => exact p.gap links line _ rest (.inl ok) alone (both next).2 (seen (both next).1) none
  | quote text => exact p.gap links _ _ rest (.inr (.inl ok)) alone (both next).2 (seen (both next).1) none
  | paragraph raw =>
    obtain ⟨next, admits⟩ := Bool.and_eq_true_iff.mp next
    exact p.gap links raw _ rest (.inr (.inr ⟨(Bool.and_eq_true_iff.mp ok).1, admits⟩)) alone (both next).2
      (seen (both next).1) none
  | tasks bullet before row =>
    simp only [Piece.valid, Bool.and_eq_true, all_eq_true] at ok
    exact p.taskGap links bullet before row _ rest ok.1 ok.2 alone next none

/-- Literal tasks above the list that Marked reads: the last complete task and what can still become
one. This is pendingTask in src/list.ts. -/
def pending (links : Links) (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row) (more : Text) :
    Option (Text × List Token) :=
  let kept := before.map (taskRow bullet)
  let text := Tasks.line bullet last ++ more
  match lists.find text with
  | some after =>
    let loose := Siblings.loose after.rows
    if (Piece.tasks bullet before last).valid g parts = true ∧ tasks g.unicode (kept ++ after.rows) = true ∧
        after.start = none ∧ (Loose.mode before = true → loose = true) ∧ g.defs text = g.empty ∧
        (after.rest links).isEmpty = true then
      let block := Siblings.render (lists.emit links) none after.rows after.ending
      some (Siblings.raw kept ++ text, [lists.list { block with
        raw := Siblings.raw kept ++ block.raw
        items := (before.map fun q => p.task (Loose.completed bullet loose q)) ++ block.items }])
    else none
  | none => none

theorem pending_correct (links : Links) (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row)
    (more src : Text) (out : List Token)
    (hit : pending g parts lists p links bullet before last more = some (src, out)) :
    out = g.parse links src ∧ g.defs src = g.empty := by
  unfold pending at hit
  dsimp only at hit
  split at hit
  · rename_i after found
    split at hit
    · rename_i ok
      obtain ⟨valid, all, first, mode, still, single⟩ := ok
      cases hit
      simp only [Piece.valid, Bool.and_eq_true, all_eq_true] at valid
      obtain ⟨isBullet, literal⟩ := valid
      have empty := isEmpty_iff.mp single
      have old := p.rows bullet before last [] isBullet literal (.inl rfl)
      rw [append_nil, source_rows] at old
      obtain ⟨whole, nothing⟩ := p.split links _ _ _ _ _ after old.1 rfl (by simp) (prefix_append _ more)
        all found empty rfl first old.2 still
      refine ⟨?_, nothing⟩
      have literal : ∀ q ∈ before, Blocks.literal g.unicode q.row.text = true :=
        fun q member => literal q.row (by simp; exact .inl ⟨q, member, rfl⟩)
      have same : Siblings.loose (before.map (taskRow bullet) ++ after.rows) = Siblings.loose after.rows := by
        rw [show ∀ a b, Siblings.loose (a ++ b) = (Siblings.loose a || Siblings.loose b) by simp [Siblings.loose],
          kept_loose bullet literal]
        cases h : Loose.mode before with
        | false => rfl
        | true => rw [mode h]; rfl
      rw [lists.shown links _ _ whole]
      unfold Siblings.render
      dsimp only
      rw [same, map_append, kept_items g parts lists p links _ isBullet literal, empty, first]
      simp [Siblings.raw]
    · contradiction
  · contradiction

/-- The end of a run of simple blocks. -/
inductive End where
  /-- The last block, and nothing, one LF or a blank line after it. -/
  | stop (last : Piece) (below : Text)
  /-- Text for Marked. -/
  | marked (rest : Text)
  /-- Tasks of which Marked only reads the last one. -/
  | pending (bullet : UInt16) (before : List Loose.Followed) (last : Tasks.Row) (more : Text)

/-- Its text and tokens, if the rules allow it. -/
def End.read (links : Links) : End → Option (Text × List Token)
  | .stop piece below => if piece.valid g parts = true then match below with
      | [] => some (piece.raw, [piece.token g parts lists p links []])
      | [10] => some (piece.raw ++ [10], [piece.token g parts lists p links [10]])
      | [10, 10] => some (piece.raw ++ [10, 10], [piece.token g parts lists p links [], parts.space [10, 10]])
      | _ => none
    else none
  | .marked rest => if g.defs rest = g.empty then some (rest, g.parse links rest) else none
  | .pending bullet before last more => Blocks.pending g parts lists p links bullet before last more

theorem end_correct (links : Links) (ending : End) (src : Text) (tokens : List Token)
    (hit : ending.read g parts lists p links = some (src, tokens)) :
    tokens = g.parse links src ∧ g.defs src = g.empty := by
  cases ending with
  | stop piece below =>
    unfold End.read at hit
    dsimp only at hit
    split at hit
    · rename_i ok
      have alone := piece_alone g parts lists p links piece [] ok (.inl rfl)
      rw [append_nil] at alone
      split at hit
      · cases hit; exact ⟨alone.1.symm, alone.2⟩
      · cases hit
        have h := piece_alone g parts lists p links piece [10] ok (.inr rfl)
        exact ⟨h.1.symm, h.2⟩
      · cases hit
        have h := p.gapEnd links piece.raw _ (by
          cases piece with
          | title => exact .inl ok
          | quote => exact .inr (.inl ok)
          | paragraph =>
            simp only [Piece.valid, Bool.and_eq_true, all_cons] at ok
            exact .inr (.inr (.inl ⟨ok.1, ok.2.2.2.1⟩))
          | tasks bullet before row =>
            simp only [Piece.valid, Bool.and_eq_true, all_eq_true] at ok
            exact .inr (.inr (.inr ⟨bullet, before, row, ok.1, rfl, ok.2⟩))) alone.1
        exact ⟨h.1.symm, h.2⟩
      · contradiction
    · contradiction
  | marked rest =>
    obtain ⟨none, hit⟩ := Option.ite_none_right_eq_some.mp hit
    cases hit
    exact ⟨rfl, none⟩
  | pending bullet before last more => exact pending_correct g parts lists p links bullet before last more src tokens hit

/-- The tokens of simple blocks with blank lines between them. -/
def assemble (links : Links) (ending : End) : List Piece → Option (Text × List Token)
  | [] => ending.read g parts lists p links
  | piece :: more => (assemble links ending more).bind fun (rest, tokens) =>
      if piece.valid g parts = true ∧ piece.follows g parts rest = true then
        some (piece.raw ++ ([10, 10] ++ rest),
          piece.token g parts lists p links [] :: parts.space [10, 10] :: tokens)
      else none

theorem assemble_correct (links : Links) (ending : End) (pieces : List Piece) (src : Text)
    (tokens : List Token) (hit : assemble g parts lists p links ending pieces = some (src, tokens)) :
    tokens = g.parse links src ∧ g.defs src = g.empty := by
  induction pieces generalizing src tokens with
  | nil => exact end_correct g parts lists p links ending src tokens hit
  | cons piece more ih =>
    obtain ⟨⟨text, found⟩, inner, hit⟩ := Option.bind_eq_some_iff.mp hit
    obtain ⟨rfl, none⟩ := ih text found inner
    dsimp only at hit
    split at hit
    · rename_i ok
      cases hit
      have h := piece_gap g parts lists p links piece text ok.1 ok.2 none
      exact ⟨h.1.symm, h.2⟩
    · contradiction

/-- paragraphs and simpleBlocks. `cut` finds the blocks. The reader checks each of them. -/
def simple (cut : Text → Option (List Piece × End)) : Whole.Quick Token Links := fun links old _ chunk =>
  (cut (old ++ chunk)).bind fun (pieces, ending) =>
    (assemble g parts lists p links ending pieces).bind fun (src, tokens) =>
      if src = old ++ chunk then some tokens else none

theorem simple_reads (cut : Text → Option (List Piece × End)) : Reads g (simple g parts lists p cut) := by
  intro links old chunk out _ found
  obtain ⟨⟨pieces, ending⟩, _, found⟩ := Option.bind_eq_some_iff.mp found
  obtain ⟨⟨src, tokens⟩, hit, same⟩ := Option.bind_eq_some_iff.mp found
  dsimp only at same
  split at same
  · rename_i eq
    cases same
    rw [← eq]
    exact assemble_correct g parts lists p links _ _ _ _ hit
  · contradiction

/-! ## Lists of tasks -/

/-- resumeTightTasks and pendingTask: Marked reads the list again from a later task. -/
def resumeTasks (rows : Text → Text → Option (Lists.Rows Token Links)) : Whole.Quick Token Links :=
  fun links old _ chunk => match rows old (old ++ chunk) with
    | some r =>
      let more := r.tail ++ chunk
      match lists.find more with
      | some after =>
        if tasks g.unicode (r.kept ++ after.rows) = true ∧ r.before.start = none ∧
            after.start = none ∧ Siblings.loose r.before.rows = Siblings.loose after.rows ∧
            g.defs more = g.empty ∧ (after.rest links).isEmpty = true then
          let block := Siblings.render (lists.emit links) none after.rows after.ending
          some [lists.list { block with
            raw := Siblings.raw r.kept ++ block.raw
            items := r.kept.map (lists.emit links (Siblings.loose r.before.rows)) ++ block.items }]
        else none
      | none => none
    | none => none

include p in
theorem resumeTasks_reads (rows : Text → Text → Option (Lists.Rows Token Links))
    (right : ∀ src text r, rows src text = some r → r.Valid g lists src) :
    Reads g (resumeTasks g lists rows) := by
  intro links old chunk out none hit
  unfold resumeTasks at hit
  split at hit
  · rename_i r known
    obtain ⟨source, before, found, some⟩ := right _ _ _ known
    dsimp only at hit
    split at hit
    · rename_i after more
      split at hit
      · rename_i ok
        obtain ⟨all, first, second, same, still, single⟩ := ok
        have empty := isEmpty_iff.mp single
        rw [source] at none before
        obtain ⟨whole, nothing⟩ := p.split links r.kept r.old r.before r.tail (r.tail ++ chunk) after
          before found some ⟨chunk, rfl⟩ all more empty first second none still
        rw [source, append_assoc]
        refine ⟨?_, nothing⟩
        have mode := Siblings.same_mode r.kept r.old after.rows (by rw [← found]; exact same)
        rw [lists.shown links _ _ whole, ← Option.some.inj hit]
        simp [Siblings.render, Siblings.raw, mode, same, empty, second]
      · contradiction
    · contradiction
  · contradiction

end Incremental.Blocks
