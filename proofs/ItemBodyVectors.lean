import Lean
import Incremental.ItemBody

open Lean Incremental Incremental.ItemBody
open Incremental.ListTail (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def string (xs : Text) := String.ofList (xs.map fun u => Char.ofNat u.toNat)
private def spaces (n : Nat) := String.ofList (List.replicate n ' ')

private def stream (marker fence : String) (loose : Bool) : IO Unit := do
  let width := marker.length
  let indent := spaces width
  let prior := bmp (marker ++ "First" ++ (if loose then "\n\n" else "\n"))
  let gap := if loose then "\n\n" else "\n"
  let header := if fence.isEmpty then "" else fence ++ "js\n"
  let initial := bmp ("Intro" ++ gap ++ indent ++
    (if fence.isEmpty then "Next" else header ++ indent ++ "x"))
  let some start := full width initial | throw (IO.userError "Invalid initial indent")
  let fixed := bmp ("Intro" ++ gap)
  let mut state := start
  let mut code := Fence.parseOpen (bmp header) (bmp "x")
  let mut steps := #[]
  let chunks := [string (prior ++ bmp marker ++ initial), " ", " ", "", "more", "\n",
    " ", spaces (width - 1), "Second", "  \n", indent ++ "Third", "\n ",
    "\n" ++ indent ++ "Another", " **bold", "**", "  ", "\n", indent ++ "Last"]
  let chunks := if fence.isEmpty then chunks else
    chunks ++ ["\n" ++ spaces (width + 2) ++ "\n", indent ++ "a[i] < 1", " more"]
  for (chunk, i) in chunks.zipIdx do
    let old := state
    if i > 0 then
      let some next := write width old (bmp chunk) | throw (IO.userError "Invalid projection")
      state := next
      if !fence.isEmpty then
        code := Fence.write code (delta old state)
    let out := snapshot prior (bmp marker) state
    if !fence.isEmpty && fixed ++ code.raw != state.text then
      throw (IO.userError "Fence body does not partition the item")
    steps := steps.push (Json.mkObj [
      ("chunk", toJson chunk), ("raw", toJson (string out.listRaw)),
      ("item", toJson (string out.itemRaw)), ("body", toJson (string out.itemText)),
      ("spacer", toJson (string (out.spacer.getD []))),
      ("pending", toJson (string state.outer.spaces)),
      ("code", if fence.isEmpty then Json.null else toJson (string code.text))])
  let short := "\n" ++ spaces (width - 1) ++ "lazy"
  unless (write width state (bmp short)).isNone do throw (IO.userError "Accepted a short line")
  IO.println (Json.mkObj [("steps", Json.arr steps), ("loose", toJson loose),
    ("fixed", toJson (string fixed)), ("short", toJson short)]).compress

def main : IO Unit := do
  for marker in ["- ", "  + ", "*    ", "21. ", "3)  "] do
    stream marker "" true
    for fence in ["~~~", "```"] do
      stream marker fence false
      stream marker fence true
