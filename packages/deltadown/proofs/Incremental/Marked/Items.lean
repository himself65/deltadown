import Incremental.Marked.Definition
import Incremental.Marked.Rules

/-!
# The lines of a list item

`list` in Tokenizer.ts reads a list line by line. This file has what one more line
does to an item. Most of it finds out whether a line without indentation continues
a paragraph. For this Marked looks at the lines before it (`Scan`), and sometimes
it lexes the whole item so far, which is the parameter `opens`. What it lexes ahead has
a limit, so the loop also counts that text. Here the count can have any type `β`.
-/
namespace Incremental.Marked
open List

/-- `blockquoteFenceOpen` -/
def fenceOpen (l : Text) : Option Text :=
  if fenceStart 3 l then
    let s := l.drop (indent l)
    some (s.takeWhile fun u => some u == s.head?)
  else none

/-- Nobody knows whether a line that looks like a fence is one. -/
def unsure : Text := [63]

/-- `trackFence`: the fence that is open after a line. -/
def trackFence (fence l : Text) : Text :=
  if fence == unsure then fence
  else if !fence.isEmpty then if closing fence l then [] else fence
  else
    let first := (l.drop (min 3 (indent l))).head?
    if first == some 60 || first == some 62 || listStart 3 l then unsure
    else if first != some 96 && first != some 126 then []
    else (fenceOpen l).getD []

/-- `nestedBlockMarker`: the length of the marker with its indentation, or zero. -/
def nestedMarker (s : Text) : Nat :=
  let n := indent s
  let s := s.drop n
  if 3 < n then 0
  else if s.head? == some 62 then n + if (s.drop 1).head? == some 32 then 2 else 1
  else if bullet s == 0 then 0
  else match s.drop (bullet s) with
    | [] => n + bullet s
    | u :: _ => if u == 32 then n + bullet s + 1 else 0

/-- The loop of `skipNestedMarkers`: what is left of the line and the columns. -/
def skipMarkers (most : Nat) (l : Text) :
    Nat → (block : Text) → (columns start : Nat) → (inList : Bool) → Text × Nat × Nat × Bool
  | 0, block, columns, start, inList => (block, columns, start, inList)
  | n + 1, block, columns, start, inList =>
    let marker := nestedMarker block
    if hr most block || marker == 0 then (block, columns, start, inList)
    else
      let here := l.length - block.length + indent block
      let columns := if inList then columns + here - start else columns
      let start := if inList then here else start
      let inList := (l.drop here).head? != some 62
      let block := block.drop marker
      skipMarkers most l n block columns (if inList then start else l.length - block.length) inList

/-- `skipNestedMarkers` -/
def skipNestedMarkers (most : Nat) (l : Text) : Text × Int :=
  let (block, columns, start, inList) :=
    skipMarkers most l l.length l 0 (if (units " >").isPrefixOf l then 1 else 0) true
  let n := indent l
  if 1 < n && (l.drop n).head? == some 62 then (block, -1)
  else (block, if inList then columns + (l.length - block.length : Nat) + search block - start
    else columns)

/-- `expandNestedListMarkerTabs` -/
def expandMarkerTabs : Nat → (column : Nat) → Text → Text
  | 0, _, s => s
  | n + 1, column, s =>
    let width := bullet s
    let pad := (s.drop width).takeWhile spaceTab
    if width == 0 || pad.isEmpty then s
    else
      let marker := expandTabs column (s.take (width + pad.length))
      let after := s.drop (width + pad.length)
      marker ++ if 4 < marker.length - width then after
        else expandMarkerTabs n (column + marker.length) after

/-- `nestedContainerMarkers`: what follows them. -/
def dropContainers : Nat → Text → Text
  | 0, s => s
  | n + 1, s =>
    let t := s.drop (indent s)
    if 3 < indent s then s
    else if t.head? == some 62 then
      dropContainers n (if (t.drop 1).head?.any spaceTab then t.drop 2 else t.drop 1)
    else
      let after := t.drop (bullet t)
      if bullet t != 0 && after.head?.any spaceTab then dropContainers n (after.dropWhile spaceTab)
      else s

/-- The first alternative of `listTextInterrupt` -/
def startsBlock (s : Text) : Bool :=
  s.head? == some 62 || s.head? == some 60 || headingStart 0 s || (units "```").isPrefixOf s ||
    (units "~~~").isPrefixOf s || (bullet s != 0 && breaks (s.drop (bullet s))) ||
    (s.head?.any fun u => (u == 61 || u == 45) && blank (s.dropWhile (· == u))) ||
    (s.head?.any (fun u => u == 45 || u == 42 || u == 95) &&
      s.all (fun u => u == 45 || u == 42 || u == 95 || spaceTab u) &&
      3 ≤ (s.filter fun u => !spaceTab u).length)

/-- `isListText`. A lazy line with a delimiter does not start a table. -/
def isListText (row : Bool) (s : Text) : Bool :=
  !startsBlock s && (row || !s.contains 124)

/-- `isOrderedText` -/
def isOrderedText (s : Text) : Bool :=
  within 3 (fun s =>
    let after := s.drop (bullet s)
    1 < bullet s && after.head?.any spaceTab && (after.dropWhile spaceTab).head?.any (· != 10)) s &&
  !listInterrupts s

/-- `blockquoteSetextReplace2` at the start of a line -/
def dropQuote (s : Text) : Text :=
  if quoteStart 3 s then
    let after := s.drop (indent s + 1)
    if after.head?.any spaceTab then after.drop 1 else after
  else s

/-- `indexOf` and `lastIndexOf` for one unit -/
def indexOf (u : UInt16) (s : Text) : Int := if s.contains u then s.idxOf u else -1
def lastIndexOf (u : UInt16) (s : Text) : Int :=
  if s.contains u then s.length - 1 - s.reverse.idxOf u else -1

/-- `onlyMarkers` -/
def onlyMarkers (l : Text) : Bool :=
  let s := trimEnd spaceTab l
  s.getLast?.any ((units "-*+>.)").contains) &&
    s.all fun u => (units "-*+>.) \t").contains u || digit u

/-- What Marked knows about the paragraph that a lazy line can continue. -/
structure Scan where
  /-- `textCol`: the column of its text, -1 if unsure and -2 behind a fence or HTML. -/
  column : Int := -1
  /-- `textPad` -/
  pad : Nat := 0
  /-- `textListIndent` -/
  nested : Int := 0
  /-- `textInQuote` -/
  inQuote : Bool := false
  /-- `textClosed` -/
  closed : Bool := true
  /-- `textChecked` -/
  checked : Nat := 0
  fence : Text := []
  /-- `betweenBlocks`, only during one check -/
  between : Bool := false
  /-- `nestedFence`, only during one check -/
  inner : Text := []

/-- What Marked looks up for one item. -/
structure Shape where
  /-- `indent`: where the text of the item starts. -/
  width : Nat
  /-- The column of this item in the document, if its tabs depend on it. -/
  parent : Int

/-- Blocks that end an item can have this many spaces before them. -/
def Shape.most (shape : Shape) : Nat := min 3 (shape.width - 1)

def Shape.column (shape : Shape) : Nat := (shape.parent + shape.width).toNat

/-- One line of the loop over the lines that are not checked yet. `row` is
`tableContinuation`, and `contents` are all lines of the item. -/
def Scan.check (shape : Shape) (row : Bool) (contents : Text) (s : Scan) (added : Text) : Scan :=
  let s := { s with fence := trackFence s.fence added }
  if s.column == -2 then s
  else
    let n := search added
    let doubtful := (s.column == -1 || s.nested < 0) && !s.closed
    let s := { s with closed := n < 0, checked := s.checked + added.length + 1 }
    if !s.inner.isEmpty && (n < 0 || s.column ≤ n) then
      { s with inner := trackFence s.inner (added.drop s.column.toNat) }
    else
      let s := { s with inner := [] }
      if row && n < 0 && 0 < s.column && s.pad == 0 then { s with between := true }
      else if s.between && s.column + 4 ≤ n then s
      else
        let s := { s with between := false }
        if n < 0 then { s with column := -1 }
        else
          let text := added.drop n.toNat
          let s := if row then { s with nested := -1 } else s
          let base := if 0 ≤ s.nested then s.nested else s.column
          if 0 ≤ s.column && (base + 4 ≤ n || isListText row text ||
              (row && listStart 3 text && !listInterrupts text) ||
              (s.column ≤ n && s.nested == s.column && isOrderedText text) ||
              (s.inQuote && base ≤ n && text.head? == some 62 && isOrderedText (dropQuote text)))
          then s
          else
            let s := { s with column := -1 }
            let l := if row then expandTabs shape.column added else added
            let (block, columns) := if l.contains 9 then (l, n) else skipNestedMarkers shape.most l
            let k := search block
            if k < 0 then s
            else
              let inside := block.drop k.toNat
              if k < 4 && isListText row inside then
                let column := l.length - inside.length
                let quote := indexOf 62 l
                let column : Nat := if row && 0 ≤ quote && quote < column then quote.toNat else column
                { s with
                  column
                  pad := if block == l then column + 4 else 0
                  nested := if (doubtful && text.head? != some 62 && !listInterrupts text) ||
                      (definition inside).isSome || (row && (l.contains 124 || l.contains 62))
                    then -1 else columns
                  inQuote := quote == columns && lastIndexOf 62 (l.take (column + 1)) == quote }
              else if row && block != l && !quoteStart 3 l then
                let whole := block ++ contents.drop (s.checked - 1)
                { s with
                  inner := if inside.head? == some 60
                    then if (html whole).any (·.1 == whole) then unsure else []
                    else (fenceOpen block).getD []
                  column := (l.length - block.length : Nat)
                  pad := 0
                  between := true }
              else if k < 4 && inside.head?.any ((units "`~<").contains) then { s with column := -2 }
              else s

/-- What can be lexed ahead: about twice the text of an item, and a part that all items of a
document share. An item uses its own part first. -/
structure Allowance where
  /-- `lexedAhead`: what this item has used of its own part. -/
  lexed : Nat := 0
  /-- `spareLookahead`: what is left of the shared part. -/
  spare : Nat := 20000
  deriving DecidableEq

/-- `canContinue`: whether the last paragraph of a text is open. It gets the count, the length
of the item so far and `lineColumn`. -/
abbrev CanContinue (β : Type := Allowance) := β → Nat → Option (Nat → Int) → Text → Bool × β

/-- An item asks only if enough is left, and else the paragraph counts as open. `ahead` also gets
what is left, and it gives what is left then. -/
def Allowance.opens (ahead : Option (Nat → Int) → Text → Nat → Bool × Nat) : CanContinue :=
  fun count size column text =>
    let share := 2 * size + 100
    let left := share + count.spare - count.lexed
    if text.length ≤ left then
      let (isOpen, left) := ahead column text left
      (isOpen, { lexed := share - (left - count.spare), spare := min left count.spare })
    else (true, count)

/-- An item while its lines are read. -/
structure Loop (β : Type := Allowance) where
  /-- `itemContents` -/
  contents : Text
  /-- The last line, relative to the text of the item. -/
  line : Text
  /-- `blankLine`: the last line is blank. -/
  blank : Bool
  /-- `lineIsLazy`: the last line continues a paragraph without indentation. -/
  isLazy : Bool := false
  scan : Scan := {}
  /-- `lazyRows`: where lines start that look like a delimiter row, but are text. -/
  rows : List Nat := []
  /-- `endedByRow` -/
  ended : Bool := false
  /-- What is lexed ahead. -/
  count : β

/-- The line ends the item. -/
def Shape.stops (shape : Shape) (l : Text) : Bool :=
  listStart shape.most l || quoteStart shape.most l || fenceStart shape.most l ||
    headingStart shape.most l || htmlStart shape.most true true l || hr shape.most l

/-- The blocks in the last line leave no paragraph open. -/
def Shape.solid (shape : Shape) (last l : Text) : Bool :=
  let inside := dropContainers l.length l
  fenceStart shape.most last || headingStart shape.most last ||
    htmlStart shape.most true true last || hr shape.most last ||
    fenceStart 3 inside || headingStart 3 inside || hr 3 inside

/-- `continuation`: how a lazy line stands in the item, so that it stays text. -/
def Shape.keep {β : Type} (shape : Shape) (s : Loop β) (scan : Scan) (indented row : Bool) (l : Text) :
    Text × Int :=
  let flat := expandIndent 0 l
  let n := search flat
  let text := flat.drop n.toNat
  let isUnderline := underline l && (indented || s.isLazy ||
    (!l.contains 9 && (setext false (s.line ++ 10 :: l)).isSome))
  if row then (trimStart white l, scan.nested)
  else if 0 ≤ scan.column && scan.pad == 0 && 0 ≤ scan.nested && 4 ≤ n &&
      scan.nested + 4 ≤ n + shape.width then
    (spaces (max (scan.nested + 4) (if scan.nested < scan.column then n else 0)).toNat ++ text,
      scan.nested)
  else
    let first := if isUnderline
      then spaces (if indented then scan.pad else if 0 ≤ scan.column && scan.pad == 0 then 0 else 4)
        ++ trimStart white l
      else l
    let marker := indent s.line + bullet (s.line.drop (indent s.line))
    let inside := expandIndent marker (s.line.drop marker)
    let padding := search inside
    let nestedItem := !s.isLazy && (spaces 4).isPrefixOf flat && listStart 3 s.line &&
      !(s.line.drop marker).isEmpty && 0 < padding && padding ≤ 4 &&
      nestedMarker (inside.drop padding.toNat) == 0 && marker + padding ≤ n &&
      listInterrupts (flat.drop (marker + padding.toNat))
    (if nestedItem then spaces 4 ++ flat else first,
      if isListText false text then scan.nested else -1)

/-- `hasTabbedTable` -/
def hasTabbedTable (text : Text) : Bool :=
  text.contains 9 && (lines text).any fun l =>
    delimiterRow (dropContainers l.length (trimStart white l))

/-- The function `lineColumn` for the lines of an item. It gets the number of units from
a line to the end of `text`, and -1 means that the line is lazy. -/
def Shape.columns (shape : Shape) (rows : List Nat) (size left : Nat) : Int :=
  if left ≤ size && rows.contains (size - left) then -1 else shape.parent + shape.width

/-- One more line: the item with it, or the item without it if the line ends the item. -/
def Loop.next {β : Type} (shape : Shape) (opens : CanContinue β) (s : Loop β) (l : Text) : Loop β × Bool :=
  if shape.stops l then (s, false)
  else
    let flat := expandIndent 0 l
    let n := search flat
    let done (s : Loop β) := { s with blank := Marked.blank l, line := flat.drop shape.width }
    if shape.width ≤ n || Marked.blank l then
      (done { s with contents := s.contents ++ 10 :: flat.drop shape.width, isLazy := false }, true)
    else if s.blank then (s, false)
    else
      let row := delimiterRow l
      let scan := if s.isLazy then s.scan else
        (lines (s.contents.drop s.scan.checked)).foldl (Scan.check shape row s.contents)
          { s.scan with between := false, inner := [] }
      if !s.isLazy && (!scan.inner.isEmpty || (!scan.fence.isEmpty && scan.fence != unsure)) then
        (s, false)
      else
        let text := trimEnd blankUnit s.contents
        let (isOpen, count) := if s.isLazy || !onlyMarkers s.line then (true, s.count)
          else opens s.count s.contents.length (if row || !s.rows.isEmpty || hasTabbedTable text
            then some (shape.columns s.rows text.length) else none) text
        let s := { s with count }
        if !isOpen then ({ s with ended := row && text.contains 9 }, false)
        else
          let scan := if !s.isLazy && scan.between then { scan with column := -1 } else scan
          let single := !s.contents.contains 10 && !s.line.contains 9
          let last := if single then (skipNestedMarkers shape.most s.line).1 else s.line
          let indented := !s.isLazy &&
            4 ≤ search (last.flatMap fun u => if u == 9 then spaces 4 else [u])
          if (single && Marked.blank last) ||
              (!s.isLazy && ((indented && scan.column < 0) || shape.solid last s.line)) then
            (s, false)
          else
            let (kept, nested) := shape.keep s scan indented row l
            let contents := s.contents ++ 10 :: kept
            (done { s with
              contents
              isLazy := true
              rows := if row then (s.contents.length + 1) :: s.rows else s.rows
              scan := { scan with nested, checked := contents.length + 1 } }, true)

end Incremental.Marked
