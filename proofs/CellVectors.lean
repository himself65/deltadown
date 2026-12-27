import Lean
import Incremental.Cells

open Lean Incremental.Cells

-- Independent, pairwise escape classification for these finite examples.
private def decode : Text → LogicalRow
  | 92 :: 92 :: rest => some 92 :: some 92 :: decode rest
  | 92 :: 124 :: rest => some 124 :: decode rest
  | 124 :: rest => none :: decode rest
  | u :: rest => some u :: decode rest
  | [] => []

-- Token contents are checked by the consumer against the complete Marked
-- graph. Here we project just the text and alignment of each modeled cell.
private def tokenize (_ : Text) := ()

private def hints (align : List Align) (state : State Unit) (row : Text) : Hints tokenize align :=
  let old := if state.table.pending.isPrefixOf row then
    (state.table.rows[state.table.count]?.getD []).map Cell.text else []
  let cells := state.table.rows.flatten
  let lookup : Lookup Unit := fun a t => cells.find? (fun c => c.align == a && c.text == t)
  ⟨lookup, render tokenize align old, by
    intro a t cell hit
    dsimp only [lookup] at hit
    have found := List.find?_some hit
    cases cell
    simp_all [fresh, tokenize], ⟨old, rfl⟩⟩

private def name : Align → Json
  | .left => toJson "left"
  | .center => toJson "center"
  | .right => toJson "right"
  | .unset => Json.null

private def units (text : Text) : Json := toJson (text.map UInt16.toNat)
private def cellJson (c : Cell Unit) : Json :=
  Json.mkObj [("align", name c.align), ("text", units c.text)]

private def emit (width : Nat) (chunks : List Text) : IO Unit := do
  let align := [Align.left, .center, .right, .unset].take width
  let ref := fun row => render tokenize align (split width (decode row))
  let mut state := Incremental.Stream.wholeTable ref [] []
  let mut steps := #[]
  for chunk in chunks do
    state := write tokenize decode align (hints align) state chunk
    let raw := state.table.raw.map (·.getD 10)
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("raw", units raw),
      ("completed", toJson state.table.count), ("rows", toJson (state.table.rows.map (·.map cellJson)))])
  IO.println (Json.mkObj [("width", toJson width), ("steps", toJson steps)]).compress

-- BMP input only here. The explicit surrogate pair below is split across writes.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

def main : IO Unit := do
  for width in [1, 2, 4] do
    for lead in ["|", "  |", "　|", ""] do
      emit width ([
        lead ++ "**a", "**", " \t", "| **a**|", "~~b", "~~", "|[c](/d)", " | ignored |",
        "\r", "", "\n", lead ++ " **a** |**a**|~~b~~|[c](/d)\r\n",
        lead ++ "short", "\n", lead ++ "x|| z | "] |>.map bmp)
    emit width (["|", "|", " |", "|", "x|y", "\r", "\n|　猫　|\tA\t|B|C\n|d||"] |>.map bmp)
    emit width [bmp "|", [0xa0, 0xd83d], [0xde00, 0xfeff, 124], bmp " `x`", [0x2000, 124, 0x202f],
      bmp "中 | *尾*\r", bmp "\n|`x`|`x`|*尾*"]
    for count in [:7] do
      let boundary := List.replicate count 92
      emit width [bmp "|a", boundary, bmp "|b|c", bmp "|d|other\n|`a", boundary, bmp "|b`|c|d|other"]
