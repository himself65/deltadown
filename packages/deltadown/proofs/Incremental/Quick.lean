import Incremental.Settle
import Incremental.Closing
import Incremental.HeldLine
import Incremental.TableExit
import Incremental.Whole

/-!
# Faster ways to read the text after the last cut

`Whole.reading` turns a reader into a path of the stream, if it gives the same
tokens as Marked for the old and the new text together. Here are such readers.
Each takes the text apart, keeps what it knows and gives only the rest to
Marked. `Parts` has the laws of Marked about these parts. They are about
complete inputs, like those in `Grammar`.
-/
namespace Incremental.Quick
open List
open Whole (Text Grammar Quick Reads Block Open FenceOpener)

/-- The text after a gap starts a block of its own. -/
def visible (rest : Text) : Prop := ∃ u more, rest = u :: more ∧ BlockCuts.space u = false

/-! ## Lines of a paragraph

`textLine` in src/inline.ts: no block starts with such a line. So it is the text
of a paragraph at the start of a block, and also after a line of a paragraph. -/

/-- A letter or a number starts here. -/
def word (unicode : Plain.Unicode) : Text → Bool
  | [] => false
  | u :: rest => unicode.letter u.toNat || unicode.number u.toNat ||
      match rest with
      | v :: _ => Plain.high u && Plain.low v &&
          (unicode.letter (Plain.pair u v) || unicode.number (Plain.pair u v))
      | [] => false

/-- One or two of these units and then another one. A space can only follow `ticks`. -/
def short (ticks : Bool) (unit : UInt16) : Text → Bool
  | v :: rest =>
    if v == unit then rest.head?.any fun w => w != unit && (ticks || !BlockCuts.space w)
    else ticks || !BlockCuts.space v
  | [] => false

def digits : Text → Bool
  | [] => false
  | u :: rest =>
    if HtmlOpener.digit u then digits rest
    else if u == 46 || u == 41 then rest.head?.any fun v => !BlockCuts.space v
    else true

def startsText (unicode : Plain.Unicode) : Text → Bool
  | [] => false
  | u :: rest =>
    if u == 42 || u == 95 || u == 96 || u == 126 then short (u == 96 || u == 126) u rest
    else if u == 45 || u == 43 then word unicode rest
    else if HtmlOpener.digit u then digits (u :: rest)
    else !(BlockCuts.space u || [35, 58, 60, 61, 62, 124].contains u)

def blank (u : UInt16) : Bool := u == 32 || u == 9

/-- Up to three spaces before the first line. Any white space before the others. -/
def firstLine (unicode : Plain.Unicode) (line : Text) : Bool :=
  startsText unicode (line.dropWhile (· == 32)) && decide ((line.takeWhile (· == 32)).length ≤ 3)
def nextLine (unicode : Plain.Unicode) (line : Text) : Bool :=
  startsText unicode (line.dropWhile blank)

/-- After another line, up to two delimiters are text until more follows. -/
def partialLine (ended : Bool) (line : Text) : Bool :=
  let rest := line.dropWhile blank
  (rest.isEmpty && !ended) ||
    ([[42], [42, 42], [95], [95, 95], [96], [96, 96]] : List Text).contains rest

/-- The LF after a line counts as its next unit. It ends a number, for instance. -/
def nextLines (unicode : Plain.Unicode) (ended : Bool) : List Text → Bool
  | [] => true
  | [line] => nextLine unicode (line ++ if ended then [10] else []) || partialLine ended line
  | line :: rest => nextLine unicode (line ++ [10]) && nextLines unicode ended rest

/-- The raw of a table that starts with this text. Without more rows its last LF belongs to the
text after the table. -/
def tableRaw (start : Text) : Option Text → Text
  | some raw => start ++ raw
  | none => start.dropLast

/-- The text behind a bracket is no definition. The next bracket without a backslash does not end a
label with a colon, or there is a word behind the destination. -/
def undefined : Text → Bool
  | [] => true
  | [_] => true
  | u :: v :: rest =>
    if u = 92 then undefined rest
    else if u = 91 then true
    else if u = 93 then v != 58 || Cut.dead rest
    else undefined (v :: rest)

/-- No definition starts here. -/
def unlabelled (src : Text) : Bool :=
  let text := src.dropWhile blank
  text.head? != some 91 || undefined text.tail

/-- Lines that stay one paragraph. The last one can end with an LF. An angle bracket is
fine in a single line without an LF. A line separator is fine in a single line that starts
with neither a space nor a control character. -/
def prose (unicode : Plain.Unicode) (raw : Text) : Bool :=
  let held := HeldLine.view raw
  match held.text.splitOn 10 with
  | [] => false
  | first :: rest =>
      firstLine unicode (first ++ if rest.isEmpty && !held.afterLF then [] else [10]) &&
      nextLines unicode held.afterLF rest &&
      (!raw.contains 10 || !raw.contains 60) &&
      (!(held.text.contains 10 || raw.head?.any (· ≤ 32)) || ![13, 0x2028, 0x2029].any raw.contains) &&
      unlabelled raw

/-- In an item each line starts like a block, so its indentation counts and a label in it can be
a definition. No line above the first blank one is like this. -/
def flushLines : List Text → Bool
  | [] => true
  | line :: rest => line.isEmpty ||
      !line.head?.any blank && unlabelled ([10].intercalate (line :: rest)) && flushLines rest
def flush (src : Text) : Bool := flushLines (src.splitOn 10)

/-- Marked drops the white space before every line, and the last LF. -/
def text (raw : Text) : Text :=
  [10].intercalate (((HeldLine.view raw).text.splitOn 10).map (dropWhile blank))

section
variable {Token : Type} (unicode : Plain.Unicode) (view : Token → Settle.Span)

/-- A numeric reference in the first span can escape an `&` in the text before it. Then
the two cannot be joined. -/
def joins (head : Text) (spans : List Token) : Bool :=
  !head.contains 38 || spans.head?.all fun first =>
    (view first).kind != .text || (view first).text == (view first).raw

/-- The spans before the cut, and the ones after it. The cut can stand in a text token.
Marked joins its start with a first span of text. `literal` changes the raw and the text
of a token. -/
def join (literal : Token → Text → Text → Token) (cut : Settle.Place) (old spans : List Token) :
    List Token :=
  old.take cut.index ++ match if cut.head = [] then none else old[cut.index]?, spans with
    | none, _ => spans
    | some span, [] => [literal span cut.head cut.head]
    | some span, first :: rest =>
      if (view first).kind == .text then
        literal span (cut.head ++ (view first).raw) (cut.head ++ (view first).text) :: rest
      else literal span cut.head cut.head :: spans

/-- More text in the same paragraph, which can be joined at this cut. -/
def continues (inline : Text → List Token) (cut : Settle.Place) (old more : Text) : Bool :=
  prose unicode more && decide (old <+: more ∧ text old <+: text more) &&
    joins view cut.head (inline ((text more).drop cut.cut))

/-- The cuts that `advance` in src/inline.ts finds while the paragraph grows. Each search
starts at the last cut. It can end behind the place where a new search would stop, for
instance if a delimiter was text and now opens a span. -/
inductive Reached (rules : Settle.Rules) (inline : Text → List Token) : Text → Settle.Place → Prop where
  | zero (raw : Text) : prose unicode raw = true → Reached rules inline raw .zero
  | next {old more : Text} {cut : Settle.Place} : Reached rules inline old cut →
      continues unicode view inline cut old more = true →
      Reached rules inline more (cut.next unicode rules ((inline (text more)).map view))

end

/-- The blank lines at the start of this text, if there is something visible below them. -/
def blankLines (src : Text) : Text :=
  let white := src.takeWhile fun u => blank u || u == 10
  if white.length = src.length then [] else (white.reverse.dropWhile blank).reverse

structure Parts {Token Links : Type} (g : Grammar Token Links) (Row : Type) where
  /-- Blank lines between two blocks. -/
  space : Text → Token
  inline : Links → Text → List Token
  paragraph : Text → List Token → Token
  /-- Which of these lines are one block here too. In an item it is `flush`. -/
  admits : Text → Bool := fun _ => true
  /-- The same grammar options govern every cut and the corresponding resume law. -/
  rules : Settle.Rules := {}
  /-- What the rules for cuts read from a span. -/
  view : Token → Settle.Span
  /-- This text token with another raw and text. -/
  literal : Token → Text → Text → Token
  /-- The table with this header, rows and raw. -/
  table : Links → Text → List Row → Text → Token
  /-- The cells of a line under this header. -/
  cells : Links → Text → Text → Row
  /-- The two first lines of a table. -/
  isHeader : Text → Bool
  /-- Marked's rule for a table takes all these lines under the header `x`, and none of
  them is blank. -/
  isRows : Text → Bool
  /-- The rows of the table that these tokens start with, its raw after the header, and
  the other tokens. The raw is `none` if the table ends before the LF of its header. -/
  first : Links → Text → List Token → Option (List Row × Option Text × List Token)
  nothing : (∀ links, g.parse links [] = []) ∧ g.defs [] = g.empty
  /-- Below blank lines at the start, Marked reads a new input. -/
  lead : ∀ links gap rest, gap ≠ [] → blankLines (gap ++ rest) = gap →
    g.parse links (gap ++ rest) = space gap :: g.parse links rest ∧
    g.defs (gap ++ rest) = g.defs rest
  /-- A closing line ends the fence. One LF after it belongs to the raw. -/
  fenceEnd : ∀ links marker width header inner after, FenceOpener marker width header →
    (header ++ inner).getLast? = some 10 → FenceEnd.closes marker width inner = false →
    after = [] ∨ after = [10] →
    g.parse links (header ++ inner ++ replicate width marker ++ after) =
      [g.code header (header ++ inner ++ replicate width marker ++ after)
        (Fence.parseOpen header inner).text] ∧
    g.defs (header ++ inner ++ replicate width marker ++ after) = g.empty
  /-- After a gap Marked goes on as in a new input. -/
  fenceGap : ∀ links marker width header inner rest, FenceOpener marker width header →
    (header ++ inner).getLast? = some 10 → FenceEnd.closes marker width inner = false →
    rest = [] ∨ visible rest → g.defs rest = g.empty →
    g.parse links (header ++ inner ++ replicate width marker ++ ([10, 10] ++ rest)) =
      g.code header (header ++ inner ++ replicate width marker)
        (Fence.parseOpen header inner).text :: space [10, 10] :: g.parse links rest ∧
    g.defs (header ++ inner ++ replicate width marker ++ ([10, 10] ++ rest)) = g.empty
  prose : ∀ links body, Quick.prose g.unicode body = true → admits body = true →
    g.parse links body = [paragraph body (inline links (text body))] ∧ g.defs body = g.empty
  /-- The last line is more than spaces, or the gap would start with it. A label can go on
  after a blank line, if a backslash stands before it. -/
  proseGap : ∀ links body rest, Quick.prose g.unicode (body ++ [10]) = true → body.getLast? ≠ some 10 →
    60 ∉ body → unlabelled (body ++ ([10, 10] ++ rest)) = true → admits (body ++ ([10, 10] ++ rest)) = true →
    visible rest → g.defs rest = g.empty →
    g.parse links (body ++ ([10, 10] ++ rest)) =
      paragraph body (inline links (text body)) :: space [10, 10] :: g.parse links rest ∧
    g.defs (body ++ ([10, 10] ++ rest)) = g.empty
  /-- More text in the paragraph changes nothing before that cut. -/
  resume : ∀ old more cut, Reached g.unicode view rules (inline g.empty) old cut →
    continues g.unicode view (inline g.empty) cut old more = true →
    inline g.empty (text more) = join view literal cut (inline g.empty (text old))
      (inline g.empty ((text more).drop cut.cut))
  /-- Lines that start with a pipe are rows. The last one can be incomplete. For other
  lines Marked's rule decides, and it does not depend on the header. -/
  rows : ∀ links header body, isHeader header = true → 60 ∉ header ++ body →
    unlabelled (header ++ body) = true →
    body = [] ∨ Pipes.skipProbe body = true ∨ isRows body = true →
    g.parse links (header ++ body) = [table links header
      (Table.full (cells links header) (Stream.lines header) (Stream.lines body)).rows
      (header ++ body)] ∧
    g.defs (header ++ body) = g.empty
  rowsGap : ∀ links header body rest, isHeader header = true → 60 ∉ header ++ body →
    unlabelled (header ++ body ++ ([10, 10] ++ rest)) = true →
    Pipes.skipProbe body = true → body.getLast? ≠ some 10 → visible rest →
    g.defs rest = g.empty →
    g.parse links (header ++ body ++ ([10, 10] ++ rest)) = table links header
      (Table.full (cells links header) (Stream.lines header) (Stream.lines body)).rows
      (header ++ body) :: space [10, 10] :: g.parse links rest ∧
    g.defs (header ++ body ++ ([10, 10] ++ rest)) = g.empty
  firstTable : ∀ links header tokens found raw rest,
    first links header tokens = some (found, raw, rest) →
    tokens = table links header found (tableRaw header raw) :: rest
  /-- Complete rows change nothing in the text after them, and it changes nothing in them.
  Only a label can go through all of it. A line end is an LF here: Marked drops rows of CR
  alone if there is no other row. -/
  rowsSplit : ∀ links header done tail before found raw rest, isHeader header = true →
    60 ∉ header ++ done → 13 ∉ done ++ tail → done.getLast? = some 10 →
    unlabelled (header ++ done ++ tail) = true → unlabelled (header ++ tail) = true →
    g.parse links (header ++ done) = [table links header before (header ++ done)] →
    g.parse links (header ++ tail) = table links header found (tableRaw header raw) :: rest →
    g.defs (header ++ tail) = g.empty →
    g.parse links (header ++ done ++ tail) =
      table links header (before ++ found) (tableRaw (header ++ done) raw) :: rest ∧
    g.defs (header ++ done ++ tail) = g.empty

variable {Token Links Row : Type} [DecidableEq Links]
variable (g : Grammar Token Links) (p : Parts g Row)

/-! ## The end of a code fence -/

/-- What Marked shows for a closed fence and the units after its closing line. -/
def afterFence (links : Links) (header : Text) (code : Closing.Code) (gap : Text) :
    Option (List Token) :=
  match Closing.decideGap BlockCuts.space code gap with
  | .pending pending =>
    let shown := Closing.visible code pending
    some (g.code header shown.1.raw shown.1.text ::
      if shown.2.isEmpty then [] else [p.space shown.2])
  | .stable rest =>
    if g.defs rest = g.empty then
      some (g.code header code.raw code.text :: p.space [10, 10] :: g.parse links rest)
    else none
  | .delegate _ => none

theorem afterFence_correct (links : Links) (marker : UInt16) (width : Nat)
    (header inner gap : Text) (out : List Token) (opener : FenceOpener marker width header)
    (line : (header ++ inner).getLast? = some 10)
    (isOpen : FenceEnd.closes marker width inner = false)
    (hit : afterFence g p links header ⟨header ++ inner ++ replicate width marker,
      (Fence.parseOpen header inner).text⟩ gap = some out) :
    out = g.parse links (header ++ inner ++ replicate width marker ++ gap) ∧
    g.defs (header ++ inner ++ replicate width marker ++ gap) = g.empty := by
  unfold afterFence Closing.decideGap at hit
  split at hit
  · rename_i pending found
    split at found
    · cases found
      obtain ⟨shown, none⟩ := p.fenceEnd links marker width header inner [] opener line isOpen
        (Or.inl rfl)
      simp only [append_nil] at shown none ⊢
      exact ⟨by rw [shown, ← Option.some.inj hit]; rfl, none⟩
    · cases found
      obtain ⟨shown, none⟩ := p.fenceEnd links marker width header inner [10] opener line isOpen
        (Or.inr rfl)
      exact ⟨by rw [shown, ← Option.some.inj hit]; rfl, none⟩
    · cases found
      obtain ⟨shown, none⟩ := p.fenceGap links marker width header inner [] opener line isOpen
        (Or.inl rfl) (g.quiet [] (by decide))
      simp only [append_nil, p.nothing.1] at shown none
      exact ⟨by rw [shown, ← Option.some.inj hit]; rfl, none⟩
    · split at found <;> contradiction
    · contradiction
  · rename_i rest found
    split at found <;> try contradiction
    rename_i u tail
    split at found
    · contradiction
    · rename_i plain
      cases found
      split at hit
      · rename_i nothing
        obtain ⟨shown, none⟩ := p.fenceGap links marker width header inner (u :: tail) opener
          line isOpen (Or.inr ⟨u, tail, rfl, Bool.eq_false_iff.mpr plain⟩) nothing
        exact ⟨by rw [← Option.some.inj hit]; exact shown.symm, none⟩
      · contradiction
  · contradiction

/-- closeFence in src/literals.ts. `start` finds the closing run in the new text. -/
def closeFence (find : Text → Option Block) (start : Text → Text → Nat) : Quick Token Links :=
  fun links old _ chunk => match find old with
    | some (.fence marker width header s) =>
      let delta := chunk.take (start old chunk)
      let more := chunk.drop (start old chunk)
      match Closing.candidate marker width s delta (more.take width) with
      | some code => afterFence g p links header code (more.drop width)
      | none => none
    | _ => none

theorem closeFence_reads (find : Text → Option Block) (start : Text → Text → Nat)
    (right : ∀ src b, find src = some b → Open g src b) :
    Reads g (closeFence g p find start) := by
  intro links old chunk out _ found
  unfold closeFence at found
  split at found
  · rename_i marker width header s known
    obtain ⟨inner, rfl, opener, isOpen, short, rfl⟩ := right _ _ known
    dsimp only at found
    split at found
    · rename_i code accepted
      have parts : chunk = chunk.take (start (header ++ inner) chunk) ++
          ((chunk.drop (start (header ++ inner) chunk)).take width ++
            (chunk.drop (start (header ++ inner) chunk)).drop width) := by
        rw [take_append_drop, take_append_drop]
      generalize chunk.take (start (header ++ inner) chunk) = delta at *
      generalize chunk.drop (start (header ++ inner) chunk) = more at *
      generalize more.drop width = gap at *
      have openingLF : header.getLast? = some 10 := by
        obtain ⟨_, _, info, rfl, _⟩ := opener
        simp
      obtain ⟨line, _, _, run, raw, text⟩ :=
        Closing.candidate_correct marker width header inner delta _ code openingLF short accepted
      have clear : ∃ count, Fence.scan marker width (Fence.trailing marker inner) delta =
          some count := by
        unfold Closing.candidate at accepted
        split at accepted
        · rename_i guards
          exact Option.isSome_iff_exists.mp guards.2.1
        · contradiction
      obtain ⟨count, scanned⟩ := clear
      have still := FenceEnd.keeps_open marker width inner delta count short isOpen scanned
      obtain ⟨codeRaw, codeText⟩ := code
      dsimp only at raw text
      subst raw text
      rw [run] at parts found
      have result := afterFence_correct g p links marker width header (inner ++ delta) gap out
        opener (by simpa using line) still (by simpa using found)
      rw [parts]
      simpa using result
    · contradiction
  · contradiction

/-- A closed fence that can still get blank lines. This is showCloser in src/fast.ts. -/
structure Ended where
  marker : UInt16
  width : Nat
  header : Text
  inner : Text

def Ended.raw (e : Ended) : Text := e.header ++ e.inner ++ replicate e.width e.marker

def Ended.Valid (e : Ended) (src : Text) : Prop :=
  FenceOpener e.marker e.width e.header ∧ (e.header ++ e.inner).getLast? = some 10 ∧
  FenceEnd.closes e.marker e.width e.inner = false ∧ e.raw <+: src

def afterCloser (find : Text → Option Ended) : Quick Token Links :=
  fun links old _ chunk => match find old with
    | some e => afterFence g p links e.header ⟨e.raw, (Fence.parseOpen e.header e.inner).text⟩
        (old.drop e.raw.length ++ chunk)
    | none => none

theorem afterCloser_reads (find : Text → Option Ended)
    (right : ∀ src e, find src = some e → e.Valid src) : Reads g (afterCloser g p find) := by
  intro links old chunk out _ found
  unfold afterCloser at found
  split at found
  · rename_i e known
    obtain ⟨opener, line, isOpen, gap, rfl⟩ := right _ _ known
    rw [drop_left] at found
    simpa [Ended.raw] using
      afterFence_correct g p links e.marker e.width e.header e.inner (gap ++ chunk) out opener line
        isOpen found
  · contradiction

/-! ## Paragraphs -/

/-- Look for a cut in each of these texts, from the last cut on. -/
def search (old : Text) (cut : Settle.Place) : List Text → Text × Settle.Place
  | [] => (old, cut)
  | more :: rest =>
    if continues g.unicode p.view (p.inline g.empty) cut old more = true then
      search more (cut.next g.unicode p.rules ((p.inline g.empty (text more)).map p.view)) rest
    else search old cut rest

omit [DecidableEq Links] in
theorem search_reached {old : Text} {cut : Settle.Place} (texts : List Text)
    (h : Reached g.unicode p.view p.rules (p.inline g.empty) old cut) :
    Reached g.unicode p.view p.rules (p.inline g.empty) (search g p old cut texts).1
      (search g p old cut texts).2 := by
  induction texts generalizing old cut with
  | nil => exact h
  | cons more rest ih =>
    unfold search
    split
    · rename_i ok
      exact ih (.next h ok)
    · exact ih h

/-- Read only the text after the last cut in the paragraph. `texts` are the starts of the
paragraph in which the stream looked for one. With definitions, or without a cut, read
all of it. -/
def resumed (links : Links) (texts : List Text) (more : Text) : List Token :=
  match texts with
  | first :: _ =>
    let found := search g p first .zero texts
    if links = g.empty ∧ prose g.unicode first = true ∧
        continues g.unicode p.view (p.inline g.empty) found.2 found.1 more = true then
      join p.view p.literal found.2 (p.inline links (text found.1))
        (p.inline links ((text more).drop found.2.cut))
    else p.inline links (text more)
  | [] => p.inline links (text more)

theorem resumed_correct (links : Links) (texts : List Text) (more : Text) :
    resumed g p links texts more = p.inline links (text more) := by
  unfold resumed
  split
  · rename_i first rest
    dsimp only
    split
    · rename_i ok
      obtain ⟨rfl, start, grows⟩ := ok
      exact (p.resume _ more _ (search_reached g p _ (.zero first start)) grows).symm
    · rfl
  · rfl

/-- More text in the paragraph, also with new lines. `texts` is where the stream
looked for a cut. -/
def growProse (texts : Text → List Text) : Quick Token Links := fun links old _ chunk =>
  if prose g.unicode (old ++ chunk) = true ∧ p.admits (old ++ chunk) = true then
    some [p.paragraph (old ++ chunk) (resumed g p links (texts old) (old ++ chunk))]
  else none

theorem growProse_reads (texts : Text → List Text) : Reads g (growProse g p texts) := by
  intro links old chunk out _ found
  unfold growProse at found
  split at found
  · rename_i ok
    obtain ⟨shown, none⟩ := p.prose links (old ++ chunk) ok.1 ok.2
    exact ⟨by rw [shown, ← Option.some.inj found,
      resumed_correct g p links], none⟩
  · contradiction

/-- The LF that the paragraph holds back, and its other text. -/
def body (raw : Text) : Text := (HeldLine.view raw).text
def heldLF (raw : Text) : Text := if (HeldLine.view raw).afterLF then [10] else []

theorem body_held (raw : Text) : body raw ++ heldLF raw = raw := by
  change (if raw.getLast? == some (10 : UInt16) then raw.dropLast else raw) ++
      (if raw.getLast? == some (10 : UInt16) then [10] else []) = raw
  split
  · rename_i last
    obtain ⟨init, rfl⟩ := getLast?_eq_some_iff.mp (beq_iff_eq.mp last)
    simp
  · simp

/-- The end of the last line, a gap and another block. The gap can start in the old text. -/
def closeProse (texts : Text → List Text) : Quick Token Links := fun links old _ chunk =>
  match Paragraph.split BlockCuts.space (heldLF old ++ chunk) with
  | some (delta, rest) =>
    let raw := body old ++ delta
    if prose g.unicode (raw ++ [10]) = true ∧ raw.getLast? ≠ some 10 ∧ 60 ∉ raw ∧ unlabelled (raw ++ ([10, 10] ++ rest)) = true ∧
        p.admits (raw ++ ([10, 10] ++ rest)) = true ∧ g.defs rest = g.empty then
      some (p.paragraph raw (resumed g p links (texts old) raw) :: p.space [10, 10] ::
        g.parse links rest)
    else none
  | none => none

theorem closeProse_reads (texts : Text → List Text) : Reads g (closeProse g p texts) := by
  intro links old chunk out _ found
  unfold closeProse at found
  split at found
  · rename_i delta rest parts
    dsimp only at found
    split at found
    · rename_i ok
      obtain ⟨solid, last, angle, label, here, nothing⟩ := ok
      obtain ⟨_, input, next⟩ := Paragraph.split_exact parts
      have same : old ++ chunk = body old ++ delta ++ ([10, 10] ++ rest) := by
        calc old ++ chunk = body old ++ (heldLF old ++ chunk) := by
              rw [← append_assoc, body_held]
          _ = _ := by rw [input]; simp only [append_assoc]
      obtain ⟨shown, none⟩ := p.proseGap links _ rest solid last angle label here next nothing
      rw [same]
      exact ⟨by rw [shown, ← Option.some.inj found,
        resumed_correct g p links], none⟩
    · contradiction
  · contradiction

/-! ## Blank lines at the start -/

theorem blankLines_prefix (src : Text) : blankLines src <+: src := by
  unfold blankLines
  dsimp only
  split
  · exact nil_prefix
  · refine IsPrefix.trans ?_ (takeWhile_prefix fun u => blank u || u == 10)
    rw [← reverse_suffix, reverse_reverse]
    exact dropWhile_suffix _

/-- More text changes nothing in them. -/
theorem blankLines_more {old : Text} (some : blankLines old ≠ []) (chunk : Text) :
    blankLines (old ++ chunk) = blankLines old := by
  unfold blankLines at some ⊢
  dsimp only at some ⊢
  split at some
  · contradiction
  · rename_i short
    have size := (takeWhile_prefix (l := old) fun u => blank u || u == 10).length_le
    rw [takeWhile_append, ite_eq_right short, ite_eq_right short, ite_eq_right]
    rw [length_append]
    omega

/-- The text of an item can start with blank lines. This reader goes on below them. -/
def below (q : Quick Token Links) : Quick Token Links := fun links old tokens chunk =>
  let gap := blankLines old
  if gap = [] then none
  else (q links (old.drop gap.length) (tokens.drop 1) chunk).map (tokens.take 1 ++ ·)

include p in
omit [DecidableEq Links] in
theorem below_reads (q : Quick Token Links) (reads : Reads g q) : Reads g (below q) := by
  intro links old chunk out none found
  unfold below at found
  dsimp only at found
  split at found
  · contradiction
  · rename_i some
    obtain ⟨rest, split⟩ := blankLines_prefix old
    have more := blankLines_more some chunk
    generalize whole : blankLines old = gap at some split more found
    subst split
    obtain ⟨before, same⟩ := p.lead links gap rest some whole
    rw [drop_left, before] at found
    obtain ⟨shown, hit, rfl⟩ := Option.map_eq_some_iff.mp found
    obtain ⟨rfl, still⟩ := reads links rest chunk shown (same.symm.trans none) hit
    rw [append_assoc] at more ⊢
    obtain ⟨after, nothing⟩ := p.lead links gap (rest ++ chunk) some more
    exact ⟨after.symm, nothing.trans still⟩

/-! ## Rows of a table -/

/-- `done` are complete rows. The last line, `pending`, can still change. -/
structure Grid where
  header : Text
  done : Text
  pending : Text

/-- The rows of `done`. The cursor of an open table knows them. -/
def rowsOf (links : Links) (t : Grid) : List Row :=
  (Table.full (p.cells links t.header) (Stream.lines t.header) (Stream.lines t.done)).rows

def Grid.Valid (t : Grid) (src : Text) : Prop :=
  src = t.header ++ t.done ++ t.pending ∧ p.isHeader t.header = true ∧
  60 ∉ t.header ++ t.done ∧ 13 ∉ t.done ∧ (t.done = [] ∨ t.done.getLast? = some 10) ∧
  ∀ links, g.parse links (t.header ++ t.done) =
    [p.table links t.header (rowsOf g p links t) (t.header ++ t.done)]

omit [DecidableEq Links] in
/-- Put the complete rows back in front of what Marked says about the text after them. -/
theorem split_rows (links : Links) (t : Grid) (src tail : Text) (valid : t.Valid g p src)
    (found : List Row) (raw : Option Text) (rest : List Token) (single : 13 ∉ tail)
    (label : unlabelled (t.header ++ t.done ++ tail) = true) (below : unlabelled (t.header ++ tail) = true)
    (shown : g.parse links (t.header ++ tail) =
      p.table links t.header found (tableRaw t.header raw) :: rest)
    (none : g.defs (t.header ++ tail) = g.empty) :
    g.parse links (t.header ++ t.done ++ tail) =
      p.table links t.header (rowsOf g p links t ++ found) (tableRaw (t.header ++ t.done) raw) :: rest ∧
    g.defs (t.header ++ t.done ++ tail) = g.empty := by
  obtain ⟨_, header, clean, lineEnds, ended, before⟩ := valid
  rcases ended with empty | last
  · have no : rowsOf g p links t = [] := by
      unfold rowsOf
      rw [empty]
      rfl
    rw [no, empty]
    simpa using And.intro shown none
  · exact p.rowsSplit links t.header t.done tail _ found raw rest header clean
      (by simp [lineEnds, single]) last label below (before links) shown none

/-- New lines, or more of the last line. -/
def growTable (find : Text → Option Grid) : Quick Token Links :=
  fun links old _ chunk => match find old with
    | some t =>
      let tail := t.pending ++ chunk
      if 60 ∉ tail ∧ 13 ∉ tail ∧ unlabelled (t.header ++ tail) = true ∧
          unlabelled (t.header ++ t.done ++ tail) = true ∧
          (tail = [] ∨ Pipes.skipProbe tail = true ∨ p.isRows tail = true) then
        some [p.table links t.header (rowsOf g p links t ++
          (Table.full (p.cells links t.header) (Stream.lines t.header) (Stream.lines tail)).rows)
          (old ++ chunk)]
      else none
    | none => none

omit [DecidableEq Links] in
theorem growTable_reads (find : Text → Option Grid)
    (right : ∀ src t, find src = some t → t.Valid g p src) :
    Reads g (growTable g p find) := by
  intro links old chunk out _ found
  unfold growTable at found
  split at found
  · rename_i t known
    have valid := right _ _ known
    dsimp only at found
    split at found
    · rename_i ok
      have clean := valid.2.2.1
      obtain ⟨shown, none⟩ := p.rows links t.header (t.pending ++ chunk) valid.2.1
        (by simp only [mem_append, not_or] at clean ok ⊢; exact ⟨clean.1, ok.1⟩) ok.2.2.1 ok.2.2.2.2
      have whole := split_rows g p links t old _ valid _ (some _) _ ok.2.1 ok.2.2.2.1 ok.2.2.1 shown none
      rw [← Option.some.inj found, valid.1]
      simpa only [append_assoc, tableRaw] using And.intro whole.1.symm whole.2
    · contradiction
  · contradiction

/-- The end of the last row, a gap and another block. -/
def closeTable (find : Text → Option Grid) : Quick Token Links :=
  fun links old _ chunk => match find old with
    | some t => match Paragraph.split BlockCuts.space chunk with
      | some (delta, rest) =>
        let tail := t.pending ++ delta
        if 60 ∉ tail ∧ 13 ∉ tail ++ ([10, 10] ++ rest) ∧
            unlabelled (t.header ++ tail ++ ([10, 10] ++ rest)) = true ∧
            unlabelled (t.header ++ t.done ++ (tail ++ ([10, 10] ++ rest))) = true ∧
            Pipes.skipProbe tail = true ∧ tail.getLast? ≠ some 10 ∧ g.defs rest = g.empty then
          some (p.table links t.header (rowsOf g p links t ++
            (Table.full (p.cells links t.header) (Stream.lines t.header) (Stream.lines tail)).rows)
            (old ++ delta) :: p.space [10, 10] :: g.parse links rest)
        else none
      | none => none
    | none => none

theorem closeTable_reads (find : Text → Option Grid)
    (right : ∀ src t, find src = some t → t.Valid g p src) :
    Reads g (closeTable g p find) := by
  intro links old chunk out _ found
  unfold closeTable at found
  split at found
  · rename_i t known
    have valid := right _ _ known
    split at found
    · rename_i delta rest parts
      dsimp only at found
      split at found
      · rename_i ok
        have clean := valid.2.2.1
        obtain ⟨_, rfl, next⟩ := Paragraph.split_exact parts
        obtain ⟨shown, none⟩ := p.rowsGap links t.header (t.pending ++ delta) rest valid.2.1
          (by simp only [mem_append, not_or] at clean ok ⊢; exact ⟨clean.1, ok.1⟩)
          ok.2.2.1 ok.2.2.2.2.1 ok.2.2.2.2.2.1 next ok.2.2.2.2.2.2
        have whole := split_rows g p links t old _ valid _ (some (t.pending ++ delta)) _ ok.2.1 ok.2.2.2.1
          (by simpa only [append_assoc] using ok.2.2.1)
          (by simpa only [append_assoc, tableRaw] using shown) (by simpa only [append_assoc] using none)
        rw [← Option.some.inj found, valid.1]
        simpa only [append_assoc, tableRaw] using And.intro whole.1.symm whole.2
      · contradiction
    · contradiction
  · contradiction

/-- Marked reads the header and the text after the complete rows. The table can end there. -/
def restTable (find : Text → Option Grid) : Quick Token Links :=
  fun links old _ chunk => match find old with
    | some t =>
      let input := t.header ++ (t.pending ++ chunk)
      if g.defs input = g.empty ∧ 13 ∉ t.pending ++ chunk ∧ unlabelled input = true ∧
          unlabelled (t.header ++ t.done ++ (t.pending ++ chunk)) = true then
        (p.first links t.header (g.parse links input)).map fun (found, raw, rest) =>
          p.table links t.header (rowsOf g p links t ++ found) (tableRaw (t.header ++ t.done) raw) :: rest
      else none
    | none => none

theorem restTable_reads (find : Text → Option Grid)
    (right : ∀ src t, find src = some t → t.Valid g p src) :
    Reads g (restTable g p find) := by
  intro links old chunk out _ found
  unfold restTable at found
  split at found
  · rename_i t known
    have valid := right _ _ known
    dsimp only at found
    split at found
    · rename_i ok
      obtain ⟨nothing, single, below, label⟩ := ok
      obtain ⟨⟨rows, raw, rest⟩, first, rfl⟩ := Option.map_eq_some_iff.mp found
      have shown := p.firstTable links t.header _ rows raw rest first
      rw [valid.1, append_assoc _ t.pending]
      have whole := split_rows g p links t old _ valid rows raw rest single label below shown nothing
      exact ⟨whole.1.symm, whole.2⟩
    · contradiction
  · contradiction

/-! ## All readers together -/

/-- What the runtime looks up in the old text. Any function will do that is right. -/
structure Finders where
  block : Text → Option Block
  start : Text → Text → Nat
  /-- The starts of an open paragraph in which the stream looked for a cut. -/
  texts : Text → List Text
  ended : Text → Option Ended
  grid : Text → Option Grid

structure Finders.Right (f : Finders) : Prop where
  block : ∀ src b, f.block src = some b → Open g src b
  ended : ∀ src e, f.ended src = some e → e.Valid src
  grid : ∀ src t, f.grid src = some t → t.Valid g p src

def readers (f : Finders) : List (Quick Token Links) :=
  [afterCloser g p f.ended, closeFence g p f.block f.start, growProse g p f.texts,
    closeProse g p f.texts, growTable g p f.grid, closeTable g p f.grid,
    restTable g p f.grid]

theorem readers_read (f : Finders) (right : f.Right g p) :
    ∀ q ∈ readers g p f, Reads g q := by
  intro q known
  simp only [readers, mem_cons, not_mem_nil, or_false] at known
  rcases known with rfl | rfl | rfl | rfl | rfl | rfl | rfl
  · exact afterCloser_reads g p _ right.ended
  · exact closeFence_reads g p _ _ right.block
  · exact growProse_reads g p _
  · exact closeProse_reads g p _
  · exact growTable_reads g p _ right.grid
  · exact closeTable_reads g p _ right.grid
  · exact restTable_reads g p _ right.grid

/-- The stream with these readers as paths. `rest` are the paths of other files. -/
theorem every_prefix (f : Finders) (right : f.Right g p) (count : Whole.Cursor Token Links → Nat)
    (more : Text → Whole.Cursor Token Links → Whole.Cursor Token Links)
    (rest : List (Whole.Path Token Links)) (swaps : List (Whole.Quick Token Links))
    (settles : Whole.Settles g more) (sound : ∀ q ∈ rest, Whole.Sound g q)
    (swap : ∀ q ∈ swaps, Whole.Swaps g q)
    (calls : List (Retry.Call (Whole.Cache Token Links))) (n : Nat)
    (s : Retry.State (Whole.Cache Token Links))
    (run : s = (calls.take n).foldl
      (Whole.step g (Whole.settled g count f.block more)
        (Whole.paths g ((readers g p f).map (Whole.reading g) ++ rest)) swaps)
      (Retry.reset (Whole.parse g (Whole.settled g count f.block more))))
    (healthy : s.failed = false) :
    Whole.view g s.cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) := by
  refine Whole.every_prefix g count f.block more _ swaps right.block settles ?_ swap calls n s run healthy
  intro q known
  rcases mem_append.mp known with reader | other
  · obtain ⟨r, member, rfl⟩ := mem_map.mp reader
    exact Whole.reading_sound g r (readers_read g p f right r member)
  · exact sound q other

end Incremental.Quick
