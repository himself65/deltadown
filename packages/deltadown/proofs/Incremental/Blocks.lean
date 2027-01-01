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

/-- A title of one line without a closing run. It has no other white space than spaces
and tabs at its ends, where versions of Marked differ. -/
def title (line : Text) : Bool :=
  let marks := line.takeWhile (· == 35)
  decide (1 ≤ marks.length ∧ marks.length ≤ 6) && match line.dropWhile (· == 35) with
    | 32 :: text => text.any (fun u => !BlockCuts.space u) &&
        text.all (fun u => ![10, 35, 60, 0x2028, 0x2029].contains u) &&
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

structure Laws {Token Links Row Item : Type} (g : Grammar Token Links)
    (parts : Quick.Parts g Row) (lists : Lists.Laws g Item) where
  /-- The heading with this raw, text and spans. -/
  heading : Text → Text → List Token → Token
  quoteLine : Text → Text → List Token → Token
  taskList : UInt16 → Bool → List Loose.Fields → Text → Token
  headings : ∀ links line ending, title line = true → ending = [] ∨ ending = [10] →
    g.parse links (line ++ ending) =
      [heading (line ++ ending) (titleText line) (parts.inline links (titleText line))] ∧
    g.defs (line ++ ending) = g.empty
  quotes : ∀ links text ending, quoted g.unicode (62 :: 32 :: text) = true →
    ending = [] ∨ ending = [10] →
    g.parse links (62 :: 32 :: text ++ ending) =
      [quoteLine (62 :: 32 :: text ++ ending) text (parts.inline links text)] ∧
    g.defs (62 :: 32 :: text ++ ending) = g.empty
  /-- Literal tasks with single or blank lines between them. -/
  taskRows : ∀ links bullet before last ending, BlockCuts.bullet bullet = true →
    (∀ row ∈ before.map Loose.Followed.row ++ [last], literal g.unicode row.text = true) →
    ending = [] ∨ ending = [10] →
    g.parse links (Loose.source bullet before last ++ ending) =
      [taskList bullet (Loose.mode before) (Loose.render bullet (Loose.mode before) before last)
        (Loose.source bullet before last ++ ending)] ∧
    g.defs (Loose.source bullet before last ++ ending) = g.empty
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
  /-- Complete tasks stay if the list after them has only tasks and the same mode. -/
  split : ∀ links kept old before tail more after,
    lists.find (Siblings.raw kept ++ tail) = some before → before.rows = kept ++ old → old ≠ [] →
    tail <+: more → tasks g.unicode (kept ++ after.rows) = true → lists.find more = some after →
    after.rest links = [] → before.start = none → after.start = none →
    Siblings.loose before.rows = Siblings.loose after.rows →
    g.defs (Siblings.raw kept ++ tail) = g.empty → g.defs more = g.empty →
    lists.find (Siblings.raw kept ++ more) = some { after with rows := kept ++ after.rows } ∧
    g.defs (Siblings.raw kept ++ more) = g.empty

variable {Token Links Row Item : Type} [DecidableEq Links]
variable (g : Grammar Token Links) (parts : Quick.Parts g Row) (lists : Lists.Laws g Item)
variable (p : Laws g parts lists)

/-! ## One provisional line before a possible table delimiter

This reader checks the entire uncommitted tail, with no inherited links.
It is not a `Piece` since it cannot use the blank-line or final-LF laws. -/

/-- The inline markers in `plainSpan`. The angle bracket is already
excluded by `Pipes.allowed`, along with the non-LF line separators. -/
def pipeMarker (raw : Text) : Bool :=
  raw.any (fun u => [92, 96, 42, 95, 91, 126, 64, 38].contains u) ||
    Plain.www raw || decide ([58, 47, 47] <:+: raw)

def pipeLine (raw : Text) : Bool :=
  raw.head? == some 124 && raw.all (fun u => u != 10 && Pipes.allowed u) && !pipeMarker raw

def pipe : Whole.Quick Token Links := fun links old _ chunk =>
  let raw := old ++ chunk
  if links = g.empty ∧ pipeLine raw = true then some [g.plain raw] else none

/-- A local law for an isolated line. Nothing is assumed about how
Marked parses the same line when another line follows. -/
theorem pipe_reads (single : ∀ raw : Text, raw.head? = some 124 → Pipes.clean raw →
    pipeMarker raw = false →
    g.parse g.empty raw = [g.plain raw] ∧ g.defs raw = g.empty) :
    Reads g (pipe g) := by
  intro links old chunk out _ found
  unfold pipe at found
  dsimp only at found
  split at found
  · rename_i ok
    obtain ⟨rfl, pass⟩ := ok
    cases found
    simp only [pipeLine, Bool.and_eq_true, beq_iff_eq, Bool.not_eq_true'] at pass
    obtain ⟨⟨first, units⟩, plain⟩ := pass
    have clean : Pipes.clean (old ++ chunk) := by
      intro u mem
      simpa using List.all_eq_true.mp units u mem
    obtain ⟨read, empty⟩ := single _ first clean plain
    exact ⟨read.symm, empty⟩
  · contradiction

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

/-- Its token. The LF at the end of the input belongs to the raw only. -/
def Piece.token (links : Links) (ending : Text) : Piece → Token
  | .title line => p.heading (line ++ ending) (titleText line) (parts.inline links (titleText line))
  | .quote text => p.quoteLine (62 :: 32 :: text ++ ending) text (parts.inline links text)
  | .paragraph raw => parts.paragraph (raw ++ ending) (parts.inline links (Quick.text (raw ++ ending)))
  | .tasks bullet before last => p.taskList bullet (Loose.mode before)
      (Loose.render bullet (Loose.mode before) before last)
      (Loose.source bullet before last ++ ending)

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
    exact p.taskRows links bullet before row ending ok.1 ok.2 last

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

/-- What comes after the last simple block. -/
inductive End where
  /-- Nothing, one LF or a blank line. -/
  | stop (text : Text)
  /-- A blank line and text for Marked. -/
  | marked (rest : Text)

/-- The tokens of simple blocks with blank lines between them. -/
def assemble (links : Links) (ending : End) : List Piece → Option (Text × List Token)
  | [] => none
  | [piece] => if piece.valid g parts then match ending with
      | .stop [] => some (piece.raw, [piece.token g parts lists p links []])
      | .stop [10] => some (piece.raw ++ [10], [piece.token g parts lists p links [10]])
      | .stop [10, 10] => some (piece.raw ++ [10, 10],
          [piece.token g parts lists p links [], parts.space [10, 10]])
      | .stop _ => none
      | .marked rest => if piece.follows g parts rest = true ∧ g.defs rest = g.empty then
          some (piece.raw ++ ([10, 10] ++ rest),
            piece.token g parts lists p links [] :: parts.space [10, 10] :: g.parse links rest)
        else none
    else none
  | piece :: more => (assemble links ending more).bind fun (rest, tokens) =>
      if piece.valid g parts = true ∧ piece.follows g parts rest = true then
        some (piece.raw ++ ([10, 10] ++ rest),
          piece.token g parts lists p links [] :: parts.space [10, 10] :: tokens)
      else none

theorem assemble_correct (links : Links) (ending : End) (pieces : List Piece) (src : Text)
    (tokens : List Token) (hit : assemble g parts lists p links ending pieces = some (src, tokens)) :
    tokens = g.parse links src ∧ g.defs src = g.empty := by
  induction pieces generalizing src tokens with
  | nil => simp [assemble] at hit
  | cons piece more ih =>
    cases more with
    | nil =>
      unfold assemble at hit
      split at hit
      · rename_i ok
        split at hit
        · cases hit
          have h := piece_alone g parts lists p links piece [] ok (.inl rfl)
          rw [append_nil] at h
          exact ⟨h.1.symm, h.2⟩
        · cases hit
          have h := piece_alone g parts lists p links piece [10] ok (.inr rfl)
          exact ⟨h.1.symm, h.2⟩
        · cases hit
          have alone := (piece_alone g parts lists p links piece [] ok (.inl rfl)).1
          rw [append_nil] at alone
          have h := p.gapEnd links piece.raw _ (by
            cases piece with
            | title => exact .inl ok
            | quote => exact .inr (.inl ok)
            | paragraph =>
              simp only [Piece.valid, Bool.and_eq_true, all_cons] at ok
              exact .inr (.inr (.inl ⟨ok.1, ok.2.2.2.1⟩))
            | tasks bullet before row =>
              simp only [Piece.valid, Bool.and_eq_true, all_eq_true] at ok
              exact .inr (.inr (.inr ⟨bullet, before, row, ok.1, rfl, ok.2⟩))) alone
          exact ⟨h.1.symm, h.2⟩
        · contradiction
        · split at hit
          · rename_i next
            cases hit
            have h := piece_gap g parts lists p links piece _ ok next.1 next.2
            exact ⟨h.1.symm, h.2⟩
          · contradiction
      · contradiction
    | cons second rest =>
      rw [assemble] at hit
      · obtain ⟨⟨text, found⟩, inner, hit⟩ := Option.bind_eq_some_iff.mp hit
        obtain ⟨rfl, none⟩ := ih text found inner
        dsimp only at hit
        split at hit
        · rename_i ok
          cases hit
          have h := piece_gap g parts lists p links piece text ok.1 ok.2 none
          exact ⟨h.1.symm, h.2⟩
        · contradiction
      · simp

/-- paragraphs and simpleBlocks. `cut` finds the blocks. The reader checks each of them. -/
def simple (cut : Text → List Piece × End) : Whole.Quick Token Links := fun links old _ chunk =>
  let (pieces, ending) := cut (old ++ chunk)
  (assemble g parts lists p links ending pieces).bind fun (src, tokens) =>
    if src = old ++ chunk then some tokens else none

theorem simple_reads (cut : Text → List Piece × End) : Reads g (simple g parts lists p cut) := by
  intro links old chunk out _ found
  unfold simple at found
  dsimp only at found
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
def resumeTasks (rows : Text → Option (Lists.Rows Token Links)) : Whole.Quick Token Links :=
  fun links old _ chunk => match rows old with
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
theorem resumeTasks_reads (rows : Text → Option (Lists.Rows Token Links))
    (right : ∀ src r, rows src = some r → r.Valid g lists src) :
    Reads g (resumeTasks g lists rows) := by
  intro links old chunk out none hit
  unfold resumeTasks at hit
  split at hit
  · rename_i r known
    obtain ⟨source, before, found, some⟩ := right _ _ known
    dsimp only at hit
    split at hit
    · rename_i after more
      split at hit
      · rename_i ok
        obtain ⟨all, first, second, same, still, single⟩ := ok
        have empty := isEmpty_iff.mp single
        rw [source] at none before
        obtain ⟨whole, nothing⟩ := p.split links r.kept r.old r.before r.tail (r.tail ++ chunk) after
          before found some ⟨chunk, rfl⟩ all more empty first second same none still
        rw [source, append_assoc]
        refine ⟨?_, nothing⟩
        have mode := Siblings.same_mode r.kept r.old after.rows (by rw [← found]; exact same)
        rw [lists.shown links _ _ whole, ← Option.some.inj hit]
        simp [Siblings.render, Siblings.raw, mode, same, empty, second]
      · contradiction
    · contradiction
  · contradiction

end Incremental.Blocks
