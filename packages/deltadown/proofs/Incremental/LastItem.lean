import Incremental.BlockCuts
import Incremental.ItemBody

/-!
# More text in the last item

The text of an item is what stands behind its marker, and the lines below without their
indentation. New text at the end changes nothing in the lines before it. So the stream does not
read the item again. It takes the old text from Marked and adds the new lines without their
indentation. This file has everything that the stream looks at for this.
-/
namespace Incremental.LastItem
open List
open ListTail (Text)

def blank (u : UInt16) : Bool := u == 32 || u == 9

def lines (src : Text) : List Text := src.splitOn 10

/-- The column behind the spaces and tabs at the start of this line. -/
def column (start : Nat) : Text → Nat
  | [] => start
  | u :: l => if u == 32 then column (start + 1) l
      else if u == 9 then column (start + (4 - start % 4)) l else start

/-- The length of a marker like `-` or `12.`, and zero if there is none. -/
def sign (src : Text) : Nat :=
  if src.head?.any BlockCuts.bullet then 1
  else
    let n := (src.takeWhile BlockCuts.digit).length
    if 1 ≤ n && n ≤ 9 && (src.drop n).head?.any BlockCuts.stop then n + 1 else 0

/-- The marker with the spaces before it. -/
def marker (src : Text) : Nat :=
  let pad := (src.takeWhile (· == 32)).length
  pad + sign (src.drop pad)

/-- Where the text of the item starts: one to four columns behind the marker. -/
def width (item : Text) : Nat :=
  let first := (item.takeWhile (· != 10)).drop (marker item)
  let gap := column (marker item) first - marker item
  marker item + if first.all blank || 4 < gap then 1 else gap

/-- A line of the text of an item has its indentation, or it is blank. -/
def deep (width : Nat) (line : Text) : Bool := line.all blank || decide (width ≤ column 0 line)

/-- Its last line is a part of its text. So this line can get longer. -/
def grows (item : Text) : Bool :=
  let behind := item.drop (marker item)
  decide ((item.takeWhile (· == 32)).length ≤ 3 ∧ (item.takeWhile (· == 32)).length < marker item) &&
    behind.head?.any (fun u => blank u || u == 10) &&
    if item.contains 10 then decide (width item ≤ column 0 (item.reverse.takeWhile (· != 10)).reverse)
    else !behind.all blank

/-- The number of an ordered item. -/
def number (item : Text) : Option Nat :=
  let src := item.dropWhile (· == 32)
  if sign src = 1 then none
  else some ((src.takeWhile BlockCuts.digit).foldl (fun n u => 10 * n + (u.toNat - 48)) 0)

/-- The first line has the same mark three times and nothing else, like `- - -`. -/
def isRule (src : Text) : Bool :=
  let marks := (src.takeWhile (· != 10)).filter (!blank ·)
  decide (3 ≤ marks.length) && (marks.all (· == 42) || marks.all (· == 45) || marks.all (· == 95))

/-- The text of a task: `[x] a`. -/
def boxed : Text → Bool
  | 91 :: u :: 93 :: text => BlockCuts.taskUnit u && text.head?.any blank &&
      (text.dropWhile blank).head?.any (!BlockCuts.space ·)
  | _ => false

/-- White space and what markers are made of. -/
def leads (u : UInt16) : Bool :=
  BlockCuts.space u || BlockCuts.digit u || BlockCuts.bullet u || BlockCuts.stop u || u == 62

/-- From its first pipe or colon the line has only what stands in the delimiter row of a table. -/
def rowLike (line : Text) : Bool :=
  let row := line.dropWhile leads
  row.head?.any (fun u => u == 124 || u == 58) &&
    row.all fun u => blank u || u == 45 || u == 124 || u == 58

/-- Marked reads the text of this item like any other text. It does not if a delimiter row is a lazy
line, and if there is one in a text with a tab, whose width depends on the column in the document. -/
def quiet (item text : Text) : Bool :=
  (lines item).tail.all (fun line => deep (width item) line || !rowLike line) &&
    (!text.contains 9 || (lines text).all (!rowLike ·))

end Incremental.LastItem
