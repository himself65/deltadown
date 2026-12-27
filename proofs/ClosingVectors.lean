import Lean
import Incremental.Closing

open Lean Incremental.Closing
open Incremental.Fence (Text whole)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)
private def space (u : UInt16) : Bool := [9, 10, 32, 0x3000].contains u

private def delegated (chunk source : Text) (recovering : Bool) : Json :=
  Json.mkObj [("kind", toJson "delegate"), ("chunk", units chunk), ("source", units source),
    ("recovering", toJson recovering)]

private def project (chunk : Text) (recovering : Bool) (code : Code) (step : Step) : Json :=
  let source := step.source code
  let showCode := fun (kind : String) (token : Code) (gap rest : Text) =>
    Json.mkObj [("kind", toJson kind), ("chunk", units chunk), ("source", units source),
      ("raw", units token.raw), ("text", units token.text), ("gap", units gap), ("rest", units rest)]
  match step with
  | .pending p =>
    let (token, gap) := visible code p
    showCode "pending" token gap []
  | .stable rest => showCode "stable" code [10, 10] rest
  | .delegate tail => delegated chunk tail recovering

private def emit (marker : UInt16) (width : Nat) (body delta run : Text)
    (gaps : List Text) : IO Unit := do
  let header := List.replicate width marker ++ bmp "ts\n"
  let opened := whole marker header body
  let mut steps := #[Json.mkObj [("kind", toJson "open"), ("chunk", units opened.token.raw),
    ("source", units opened.token.raw), ("raw", units opened.token.raw),
    ("text", units opened.token.text), ("gap", units []), ("rest", units [])]]
  let ending := delta ++ run
  match candidate marker width opened delta run with
  | none =>
    unless gaps == [[]] do throw (IO.userError "Unexpectedly rejected closing line")
    steps := steps.push (delegated ending (opened.token.raw ++ ending) false)
  | some code =>
    let mut tail := code.raw
    let mut live := true
    for gap in gaps, i in [:gaps.length] do
      unless live do throw (IO.userError "Only a pending closer accepts another write")
      let chunk := if i == 0 then ending ++ gap else gap
      let recovering := decide ([93, 58] <:+: chunk)
      let step := resume space recovering code tail gap
      steps := steps.push (project chunk recovering code step)
      tail := step.source code
      live := match step with | .pending _ => true | _ => false
  IO.println (toJson steps).compress

def main : IO Unit := do
  for (marker, width) in [(96, 3), (126, 4)] do
    let run := List.replicate width marker
    for (body, delta) in [("", ""), ("A\n", ""), ("A", "B\n"), ("A\n", "B\n\n"),
        ("A\n\n", "\n")] do
      -- The first gap shares a chunk with the run. Subsequent gaps are new writes.
      for gaps in [["", "\n", "\n", "Next"], ["", "\n\nNext"], ["\n", "\nNext"],
          ["\n\n", "Next"], ["\n\nNext"], ["", "X"], ["", " "], ["\n", "Next"],
          ["\n\n", " Next"], ["\n\n", "\tB"], ["\n\n", "　B"], ["\n\n", "\n"],
          ["", "\n\n[x]: /late"], ["\n\n", "[x]: /late"], ["\n\n[x]: /late"]] do
        emit marker width (bmp body) (bmp delta) run (gaps.map bmp)
      emit marker width (bmp body) (bmp delta) run [[], [marker]]
    -- Split run, missing line break, indentation and an earlier complete run.
    emit marker width (bmp "A\n" ++ [marker]) [] (run.drop 1) [[]]
    emit marker width (bmp "A") [] run [[]]
    emit marker width (bmp "A\n") [32] run [[]]
    emit marker width (bmp "A\n") ([65] ++ run ++ [10]) run [[]]
