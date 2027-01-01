import Incremental.BlockCuts
import Incremental.Marked.Text

/-!
# The block rules of Marked

Each regular expression of rules.ts is a function here. Where it has a choice,
only one way can succeed, because the parts start with different units. So there
is no need for backtracking. A rule that looks at one line gets all text from that
line on and says so with `line`.
-/
namespace Incremental.Marked
open List

/-! ## Starts of blocks -/

/-- `(?:[*+-]|\d{1,9}[.)])`: the length of the marker, or zero. -/
def bullet (s : Text) : Nat :=
  if s.head?.any BlockCuts.bullet then 1
  else
    let n := (s.takeWhile digit).length
    if 1 ≤ n && n ≤ 9 && (s.drop n).head?.any BlockCuts.stop then n + 1 else 0

/-- `[ \t]|\n|$` -/
def breaks (s : Text) : Bool := s.head?.all blankUnit

/-- `listStartsBlock` and `nextBulletRegex` -/
def listStart (most : Nat) : Text → Bool := within most fun s =>
  bullet s != 0 && breaks (s.drop (bullet s))

/-- `0{0,8}1[.)]` or a bullet -/
def startsAtOne (s : Text) : Bool :=
  bullet s == 1 || (s.take (bullet s - 1)).dropWhile (· == 48) == [49]

/-- `listInterruptsParagraph` -/
def listInterrupts : Text → Bool := within 3 fun s =>
  let after := s.drop (bullet s)
  bullet s != 0 && startsAtOne s && after.head?.any spaceTab &&
    (after.dropWhile spaceTab).head?.any (· != 10)

/-- `headingInterrupt` -/
def headingStart (most : Nat) : Text → Bool := within most fun s =>
  let n := (s.takeWhile (· == 35)).length
  1 ≤ n && n ≤ 6 && breaks (s.drop n)

/-- `(?:-[\t ]*){3,}|(?:_[ \t]*){3,}|(?:\*[ \t]*){3,}` up to the end of the line -/
def hr (most : Nat) : Text → Bool := within most fun s =>
  s.head?.any fun mark => (mark == 45 || mark == 95 || mark == 42) &&
    (line s).all (fun u => u == mark || spaceTab u) && 3 ≤ (line s).count mark

/-- ``(?:`{3,}(?=[^`\n]*(?:\n|$))|~{3,})`` -/
def fenceStart (most : Nat) : Text → Bool := within most fun s =>
  (units "~~~").isPrefixOf s ||
    ((units "```").isPrefixOf s && !((line s).dropWhile (· == 96)).contains 96)

/-- ` {0,3}>` -/
def quoteStart (most : Nat) : Text → Bool := within most fun s => s.head? == some 62

/-- `[ \t]+|\n|/?>`, and `$` in some of the rules -/
def tagEnds (atEnd : Bool) : Text → Bool
  | [] => atEnd
  | u :: rest => blankUnit u || u == 62 || (u == 47 && rest.head? == some 62)

def alphanumeric (u : UInt16) : Bool := letter u || digit u

/-- `</?(?:tag)(?:[ \t]+|\n|/?>)` after its `<` -/
def blockTag (fold atEnd : Bool) (s : Text) : Bool :=
  let s := if s.head? == some 47 then s.drop 1 else s
  let name := s.takeWhile alphanumeric
  HtmlOpener.blockNames.contains (if fold then name.map lower else name) &&
    tagEnds atEnd (s.drop name.length)

/-- `(?:script|pre|style|textarea)(?:[\s>]|$)` -/
def rawTag (fold : Bool) (s : Text) : Bool :=
  let name := s.takeWhile letter
  HtmlOpener.rawNames.contains (if fold then name.map lower else name) &&
    (s.drop name.length).head?.all fun u => white u || u == 62

def cdata (fold : Bool) (s : Text) : Bool :=
  if fold then (units "![cdata[").isPrefixOf (s.map lower) else (units "![CDATA[").isPrefixOf s

def declaration : Text → Bool
  | 33 :: u :: _ => letter u
  | _ => false

/-- `_htmlInterrupt` and `htmlBeginRegex` -/
def htmlStart (most : Nat) (fold atEnd : Bool) : Text → Bool := within most fun s =>
  match s with
  | 60 :: s => blockTag fold atEnd s || rawTag fold s || (units "!--").isPrefixOf s ||
      s.head? == some 63 || declaration s || cdata fold s
  | _ => false

/-- `(?: {4}| {0,3}\t)` -/
def codeStart (s : Text) : Bool :=
  4 ≤ indent s || (s.drop (indent s)).head? == some 9

/-- `(?: {4}| {0,3}\t)[^\n]` -/
def codeLine (s : Text) : Bool :=
  codeStart s && (s.drop (if 4 ≤ indent s then 4 else indent s + 1)).head?.any (· != 10)

/-! ## Space, code, rules and headings -/

/-- `newline`: all blank lines. At the end of the input the last one needs no LF. -/
def space (s : Text) : Text :=
  let run := s.takeWhile blankUnit
  if run.length == s.length then run else trimEnd spaceTab run

/-- `(?:\n(?:[ \t]*(?:\n|$))*)?` -/
def gapAfter (s : Text) : Text :=
  match s with
  | [] => []
  | u :: s => u :: space s

/-- `blockCode` -/
def code (s : Text) : Text :=
  if codeLine s then
    let first := line s ++ gapAfter (rest s)
    first ++ code (s.drop first.length)
  else []
termination_by s.length
decreasing_by
  rename_i h
  have : s ≠ [] := by rintro rfl; simp [codeLine, codeStart, indent] at h
  have := length_pos_iff.mpr this
  have : 0 < (line s).length := by
    cases s with
    | nil => contradiction
    | cons u s =>
      by_cases lf : u = 10
      · subst lf; simp [codeLine, codeStart, indent] at h
      · simp [line, lf]
  simp only [length_drop, length_append]
  omega

/-- The raw of an indented block: no more than one LF at its end. -/
def codeRaw (s : Text) : Text :=
  let raw := trimBlankLines (code s)
  let body := trimEnd spaceTab raw
  if body.length != raw.length && body.getLast? == some 10 then body.dropLast else raw

/-- The heading rule: how many `#` and the text. The raw is the line. -/
def heading (s : Text) : Option (Nat × Text) :=
  if headingStart 3 s then
    let s := (line s).drop (indent s)
    let n := (s.takeWhile (· == 35)).length
    let text := trimEnd blankUnit (s.drop n)
    let short := trimEnd (· == 35) text
    let text := if short.length != text.length && short.getLast?.all spaceTab
      then trimEnd blankUnit short else text
    some (n, trimStart spaceTab text)
  else none

/-! ## Fences -/

structure Fence where
  /-- The source of the block. -/
  raw : Text
  /-- The opening run. -/
  run : Text
  info : Text
  /-- The lines between the two fences, or none if there are none. -/
  body : Option Text

/-- ``{0,3}(?:(?=`)\1`*|(?=~)\1~*)[ \t]*`` for a complete line -/
def closing (run : Text) : Text → Bool := within 3 fun s =>
  run.isPrefixOf s && blank (s.dropWhile fun u => some u == run.head?)

/-- The text before the closing line, each line with its LF, and this line. -/
def fenceBody (run : Text) (s : Text) : Text × Text :=
  if closing run (line s) then ([], line s)
  else if _more : rest s = [] then (line s, [])
  else
    let (body, last) := fenceBody run (next s)
    (line s ++ 10 :: body, last)
termination_by s.length
decreasing_by exact next_length _more

def fence (s : Text) : Option Fence :=
  if fenceStart 3 s then
    let first := (line s).drop (indent s)
    let run := first.takeWhile fun u => some u == first.head?
    let info := first.drop run.length
    match rest s with
    | [] => some ⟨line s, run, info, none⟩
    | u :: after =>
      let (body, last) := fenceBody run after
      let content := if body.isEmpty then none
        else if body.getLast? == some 10 then some body.dropLast else some body
      some ⟨line s ++ u :: (body ++ last), run, info, content⟩
  else none

/-! ## Paragraphs and setext headings -/

/-- `_comment`, `_attribute` and the two kinds of complete tags come from HtmlOpener.
This is one attribute after its space: what follows it. In a block all of it is on one
line, and `space` is `[ \t]`. In text it is `\s`. -/
def tagAttribute (space : UInt16 → Bool) (s : Text) : Option Text :=
  match s with
  | [] => none
  | u :: after =>
    if !(letter u || u == 58 || u == 95) then none
    else
      let after := after.dropWhile fun u => wordUnit u || u == 46 || u == 58 || u == 45
      match after.dropWhile space with
      | 61 :: value =>
        let value := value.dropWhile space
        match value with
        | [] => some after
        | q :: inner =>
          if q == 34 || q == 39 then
            match inner.dropWhile fun u => u != q && (space 10 || u != 10) with
            | v :: rest => if v == q then some rest else some after
            | [] => some after
          else
            let rest := value.dropWhile fun u => !white u && !(units "\"'=<>`").contains u
            if rest.length == value.length then some after else some rest
      | _ => some after

/-- `(?:attribute)*?[ \t]*/?>`: what follows. -/
def attributes (space : UInt16 → Bool) : Nat → Text → Option Text
  | 0, _ => none
  | n + 1, s =>
    match s.dropWhile space with
    | 62 :: after => some after
    | 47 :: 62 :: after => some after
    | t => if t.length == s.length then none else (tagAttribute space t).bind (attributes space n)

/-- A complete tag alone on its line, after its `<`: `_htmlTagLine`. -/
def tagLine (s : Text) : Bool :=
  let isTail (after : Option Text) := after.any fun after => blank (line after)
  let nameUnit := fun u => letter u || digit u || u == 45
  match s with
  | 47 :: s => s.head?.any letter && isTail (
      match (s.dropWhile nameUnit).dropWhile spaceTab with
      | 62 :: after => some after
      | _ => none)
  | s =>
    let name := s.takeWhile nameUnit
    s.head?.any letter && !HtmlOpener.rawNames.contains (name.map lower) &&
      isTail (attributes spaceTab s.length (s.drop name.length))

/-- `:?-+:?[ \t]*`: what follows. -/
def delimiterCell (s : Text) : Option Text :=
  let s := if s.head? == some 58 then s.drop 1 else s
  if s.head? != some 45 then none
  else
    let s := s.dropWhile (· == 45)
    some ((if s.head? == some 58 then s.drop 1 else s).dropWhile spaceTab)

/-- `(?:\|[ \t]*:?-+:?[ \t]*)*(?:\|[ \t]*)?` up to the end -/
def delimiterCells : Nat → Text → Bool
  | _, [] => true
  | 0, _ => false
  | n + 1, u :: s => u == 124 &&
      let s := s.dropWhile spaceTab
      s.isEmpty || (delimiterCell s).any (delimiterCells n)

/-- `gfmTableDelimiter` for a complete line -/
def delimiter (s : Text) : Bool :=
  !(s.head? == some 45 && (s.drop 1).head?.any spaceTab) &&
    (delimiterCell (if s.head? == some 124 then (s.drop 1).dropWhile spaceTab else s)).any
      (delimiterCells s.length)

/-- `tableDelimiterRow` -/
def delimiterRow (s : Text) : Bool :=
  (s.dropWhile fun u => u == 45 || spaceTab u).head?.any (fun u => u == 58 || u == 124) &&
    delimiter (s.dropWhile spaceTab)

/-- `tableHeader`: the two lines without their indentation. -/
def tableHeader (s : Text) : Option (Text × Text) :=
  let first := (line s).dropWhile (· == 32)
  let second := line (next s)
  if !first.isEmpty && !(rest s).isEmpty && within 3 delimiter second
  then some (first, second.drop (indent second)) else none

/-- What ends a paragraph. `quoted` is `blockquoteParagraph`, where any list does and no
table, and `table` is `getParagraphRule`. -/
def paragraphEnds (quoted table : Bool) (s : Text) : Bool :=
  (line s).isEmpty || (blank (line s) && !(rest s).isEmpty) || hr 3 s || headingStart 3 s ||
    quoteStart 3 s || fenceStart 3 s || (if quoted then listStart 3 s else listInterrupts s) ||
    htmlStart 3 false false s || (table && !quoted && (tableHeader s).isSome)

/-- `(?:\n(?!ends)[^\n]+)*` -/
def moreLines (ends : Text → Bool) (s : Text) : Text :=
  match s with
  | [] => []
  | u :: after => if ends after then [] else u :: line after ++ moreLines ends (rest after)
termination_by s.length
decreasing_by
  have : (rest after).length ≤ after.length := (dropWhile_sublist _).length_le
  simp only [length_cons]
  omega

/-- The raw of a paragraph. -/
def paragraph (quoted table : Bool) (s : Text) : Text :=
  line s ++ moreLines (paragraphEnds quoted table) (rest s)

/-- ` {0,3}(=+|-+)[ \t]*` for a complete line -/
def underline : Text → Bool := within 3 fun s => s.head?.any fun u =>
  (u == 61 || u == 45) && blank (s.dropWhile (· == u))

def setextEnds (s : Text) : Bool :=
  (blank (line s) && !(rest s).isEmpty) || listInterrupts s || fenceStart 3 s ||
    quoteStart 3 s || headingStart 3 s || hr 3 s || htmlStart 3 false false s

/-- The lines of a setext heading after the first one, and the line below them. -/
def setextLines (s : Text) : Option (Text × Text) :=
  match s with
  | [] => none
  | u :: after =>
    if underline (line after) then some ([], line after)
    else if setextEnds after then none
    else (setextLines (rest after)).map fun (text, last) => (u :: line after ++ text, last)
termination_by s.length
decreasing_by
  have : (rest after).length ≤ after.length := (dropWhile_sublist _).length_le
  simp only [length_cons]
  omega

/-- `lheading` and `lheadingAfterDef`: the text and the line below it. -/
def setext (afterDef : Bool) (s : Text) : Option (Text × Text) :=
  let bulletSpace := within 3 fun s => bullet s != 0 && (s.drop (bullet s)).head? == some 32
  if (if afterDef then listInterrupts s else bulletSpace s || codeStart s) || fenceStart 3 s ||
      quoteStart 3 s || headingStart 3 s || htmlStart 3 false false s || (line s).isEmpty then none
  else (setextLines (rest s)).map fun (text, last) => (line s ++ text, last)

/-! ## HTML -/

/-- `[^\n]*\n*` -/
def toNextBlock (s : Text) : Text := line s ++ (rest s).takeWhile (· == 10)

/-- `[\s\S]*?(?:closer[^\n]*\n*|$)`. `closer` gives the length of an end at this place. -/
def htmlBody (closer : Text → Nat) : Text → Text
  | [] => []
  | u :: s =>
    let n := closer (u :: s)
    if n == 0 then u :: htmlBody closer s
    else (u :: s).take n ++ toNextBlock ((u :: s).drop n)

/-- `[\s\S]*?(?:(?:\n[ \t]*)+\n|$)` -/
def htmlGap : Text → Text
  | [] => []
  | u :: s =>
    let run := trimEnd spaceTab ((u :: s).takeWhile blankUnit)
    if u == 10 && 2 ≤ run.count 10 then run else u :: htmlGap s

def literal (mark : Text) (s : Text) : Nat := if mark.isPrefixOf s then mark.length else 0

/-- `</(?:script|pre|style|textarea)>` -/
def rawCloser (s : Text) : Nat :=
  match s with
  | 60 :: 47 :: s =>
    let name := s.takeWhile letter
    if HtmlOpener.rawNames.contains (name.map lower) && (s.drop name.length).head? == some 62
    then name.length + 3 else 0
  | _ => 0

/-- The opening of a block of type (6) after its `<`: its length. -/
def blockTagLength (s : Text) : Nat :=
  let slash := if s.head? == some 47 then 1 else 0
  let name := (s.drop slash).takeWhile alphanumeric
  slash + name.length +
    match s.drop (slash + name.length) with
    | u :: after => if u == 47 then 2
        else if spaceTab u then 1 + (after.takeWhile spaceTab).length else 1
    | [] => 0

/-- The text of an HTML block after its `<`, by type, and the name in a raw block. -/
def htmlAfter (s : Text) : Option (Text × Text) :=
  let split (n : Nat) (body : Text → Text) := some (s.take n ++ body (s.drop n), [])
  if rawTag true s then
    let name := s.takeWhile letter
    some (s.take (name.length + 1) ++ htmlBody rawCloser (s.drop (name.length + 1)), name)
  else if (units "!-->").isPrefixOf s then split 4 toNextBlock
  else if (units "!--->").isPrefixOf s then split 5 toNextBlock
  else if (units "!--").isPrefixOf s then split 3 (htmlBody (literal (units "-->")))
  else if s.head? == some 63 then split 0 (htmlBody (literal (units "?>")))
  else if declaration s then split 2 (htmlBody (literal (units ">")))
  else if cdata true s then split 8 (htmlBody (literal (units "]]>")))
  else if blockTag true true s then split (blockTagLength s) htmlGap
  else if tagLine s then
    let n := s.length - (rest s).length
    split n htmlGap
  else none

/-- The block rule `html`: its match and the name. -/
def html (s : Text) : Option (Text × Text) :=
  let n := indent s
  if n ≤ 3 && (s.drop n).head? == some 60
  then (htmlAfter (s.drop (n + 1))).map fun (body, name) => (s.take (n + 1) ++ body, name)
  else none

/-! ## Tables -/

/-- `[ \t\r\n]` -/
def cellPad (u : UInt16) : Bool := blankUnit u || u == 13

/-- The cells of a row. A pipe after an odd number of backslashes does not end one. -/
def splitPipes : (odd : Bool) → Text → List Text
  | _, [] => [[]]
  | odd, u :: s =>
    if u == 124 && !odd then [] :: splitPipes false s
    else match splitPipes (u == 92 && !odd) s with
      | [] => [[u]]
      | cell :: cells => (u :: cell) :: cells

/-- `replace(/\\\|/g, '|')` -/
def unescapePipes : Text → Text
  | [] => []
  | [u] => [u]
  | u :: v :: s =>
    if u == 92 && v == 124 then v :: unescapePipes s else u :: unescapePipes (v :: s)

/-- `splitCells` without a count -/
def splitCells (row : Text) : List Text :=
  let cells := splitPipes false row
  let cells := if cells.head?.any (·.all cellPad) then cells.drop 1 else cells
  let cells := if cells.getLast?.any (·.all cellPad) then cells.dropLast else cells
  cells.map fun cell => unescapePipes (trimEnd cellPad (trimStart cellPad cell))

/-- `splitCells` with the number of columns -/
def rowCells (count : Nat) (row : Text) : List Text :=
  let cells := (splitCells row).take count
  cells ++ replicate (count - cells.length) []

/-- `tableColumns`: the header cells and the delimiter cells. -/
def tableColumns (header : Text × Text) : Option (List Text × List Text) :=
  let heads := splitCells header.1
  let aligns := splitCells header.2
  if header.2.any (fun u => u == 58 || u == 124) && heads.length == aligns.length
  then some (heads, aligns) else none

/-- What ends the rows of a table. -/
def rowEnds (s : Text) : Bool :=
  (blank (line s) && !(rest s).isEmpty) || hr 3 s || headingStart 3 s || quoteStart 3 s ||
    codeLine s || fenceStart 3 s || listStart 3 s || htmlStart 3 true false s ||
    within 3 (fun s => s.head? == some 60 && tagLine (s.drop 1)) s

/-- The rows after the LF of the delimiter row. -/
def tableRows (s : Text) : Text :=
  if s.isEmpty || rowEnds s then []
  else if _more : rest s = [] then line s
  else line s ++ 10 :: tableRows (next s)
termination_by s.length
decreasing_by exact next_length _more

end Incremental.Marked
