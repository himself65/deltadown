import Lean
import Incremental.TableExit
import Incremental.Cells

open Lean Incremental Incremental.TableExit
open Incremental.BlockCuts (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)
private def row (src : Text) := Cells.scan 2 (Pipes.decode src)

private def emit (earlier pending chunk : String) (prior : List String := []) : IO Unit := do
  let header := "|A|B|\n|:-|-:|\n"
  let body := earlier ++ pending
  let state := Table.full row (Stream.lines (bmp header)) (Stream.lines (bmp body))
  let independent := (prior.isEmpty || MarkerPrefix.closed (prior.map bmp)) &&
    !(header ++ body ++ chunk).contains '['
  let base := [("prior", toJson prior), ("initial", toJson (header ++ body)),
    ("chunk", toJson chunk)]
  let some (delta, rest) := split independent state (bmp chunk)
    | IO.println (Json.mkObj base).compress
  let out := close row id state delta rest
  IO.println (Json.mkObj (base ++ [
    ("raw", toJson (str (out.table.raw.map (·.getD 10)))), ("gap", toJson (str out.gap)),
    ("rest", toJson (str out.blocks)), ("kept", toJson state.count),
    ("rows", toJson (out.table.rows.map (·.map str)))])).compress

def main : IO Unit := do
  for earlier in ["", "|3|4|\n|中文|**Q2**|\n"] do
    for (pending, delta) in [("|", "Revenue|**1**"), ("| A \\", "|B | 42 |"),
        ("|a|b", ""), ("|**A", "** | 9 |"), ("|量|12", "  "), ("|a|", "b|ignored|")] do
      for rest in ["### 具体拆解", "1. **交付**", "普通段落", "Next\n\n- row"] do
        emit earlier pending (delta ++ "\n\n" ++ rest)
    for chunk in ["\n\n", "\n\n Next", "\n\n\tNext", "\n\n\nNext",
        "\n|x|y|\n\nNext", "\n\n<stock>Q</stock>", "\u2028\n\nNext",
        "\n\nNext\u2029"] do
      emit earlier "|x|y" chunk
    emit earlier "x|y" "\n\nNext"
    emit earlier "|<stock>x</stock>|y" "\n\nNext"
    emit earlier "|x|y" "\n\n[x]: /late"
    let link := ["See [link](/saved)", "\n\n"]
    for prior in [link, link ++ ["Context", "\n\n"], ["See [open", "\n\n"],
        ["See [escaped\\]", "\n\n"], link ++ ["Another [", "\n\n"]] do
      emit earlier "|x|y" " |\n\n### Next" prior
    emit earlier "|x|[link]" " |\n\n### Next" link
    emit earlier "|x|y" " |\n\nSee [link]" link
