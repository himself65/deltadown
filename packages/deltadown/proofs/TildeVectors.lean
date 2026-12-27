import Lean
import Incremental.Tilde

open Lean Incremental.Tilde

-- All strings are BMP. The initial source contains a special character
-- so the ASCII extension, rather than ordinary prose, handles its tail.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

private def emit (start : String) (chunks : List String) : IO Unit := do
  let mut raw := bmp start
  unless valid raw do throw (IO.userError start)
  let mut active := some (cursor raw)
  let mut trace := #[]
  for chunk in chunks do
    let more := bmp chunk
    raw := raw ++ more
    let observed := active.map fun s => (step s more).isSome
    if let some accepted := observed then
      unless accepted == valid raw do throw (IO.userError chunk)
    active := active.bind fun s => step s more
    trace := trace.push (Json.mkObj [
      ("chunk", toJson chunk), ("accepted", toJson observed)])
  IO.println (Json.mkObj [("start", toJson start), ("steps", toJson trace)]).compress

def main : IO Unit := do
  for start in ["A ~", "A ~5", "B_ ", "C &", "X/", "Path_9"] do
    for endChunk in ["~", "_", " ~5", "2_3", "a_B/1,-&.", " /_", "\\_", "\\~",
          "www.example.org", " #", ";", "中", "\nNext"] do
      emit start [endChunk]
  emit "Estimate ~" ["5", " days", " ", "~", "6 days", "/x", "_", "1", "~"]
  emit "A ~5" ["\\", "~", "~"]
  emit "A ~5" ["~", "~", "end~~"]
  emit "Key_" ["\\_", " more"]
  emit "Key_" ["\\", "*", "_"]
  emit "A &" ["#", "65;"]
  emit "A &" ["#x26;", " end"]
  for (start, rest) in [("A ~5 ", "www."), ("A ~5 w", "ww."), ("A ~5 wW", "w."),
      ("A ~5 wwW", ".")] do
    emit start [rest, "example.org"]
  emit "A ~5 " ["w", "W", "w", ".", "example.org"]
