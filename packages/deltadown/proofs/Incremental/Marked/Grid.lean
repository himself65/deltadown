import Incremental.Marked.ProseLaws

/-!
# What the stream knows of a table

The header are the first two lines. The columns in it say how Marked reads each later row, so
the stream can read new rows alone.
-/
namespace Incremental.Marked
open List

/-- The cells of both lines, if they are the start of a table. -/
def columnsOf (header : Text) : Option (List Text × List Text) := (tableHeader header).bind tableColumns

/-- No rule before the one for tables reads this line. -/
def opensTable (s : Text) : Bool :=
  !(blank (line s) || codeLine s || fenceStart 3 s || headingStart 3 s || hr 3 s || quoteStart 3 s ||
    listStart 3 s)

/-- Two lines that start a table. -/
def isHeader (header : Text) : Bool := match lines header with
  | [_, _, []] => opensTable header && (columnsOf header).isSome
  | _ => false

/-- The lines of the body. Spaces after the last LF are no row. -/
def rowLines (body : Text) : List Text :=
  if body.all cellPad then []
  else
    let pad := trimEnd spaceTab body
    lines (if pad.getLast? == some 10 then pad.dropLast else body)

/-- All these lines are rows, and none of them is blank. -/
def isRows (body : Text) : Bool :=
  tableRows body == body && (lines body).all fun l => l.isEmpty || !l.all cellPad

def alignsOf (header : Text) : List Align := ((columnsOf header).getD ([], [])).2.map align
def countOf (header : Text) : Nat := ((columnsOf header).getD ([], [])).1.length

def rowToken (isHead : Bool) (aligns : List Align) (texts : List Text) : Token :=
  .node [] .row ((texts.zip aligns).map fun (text, align) => .node [] (.cell text isHead align) [])

def headRow (header : Text) : Token := rowToken true (alignsOf header) ((columnsOf header).getD ([], [])).1
def bodyRow (header line : Text) : Token := rowToken false (alignsOf header) (rowCells (countOf header) line)

section
variable (unicode : Unicode)

/-- The table with this header, rows and raw. -/
def tableToken (links : Links) (header : Text) (rows : List Token) (raw : Text) : Token :=
  .node raw (.table (alignsOf header)) (fill (inline unicode links) (headRow header) :: rows)

/-- The cells of a line under this header. -/
def cellsToken (links : Links) (header line : Text) : Token := fill (inline unicode links) (bodyRow header line)

end

end Incremental.Marked
