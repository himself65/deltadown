import Lean
import Incremental.Cut

/-! Reads tokens of Marked from standard input and looks for cuts with the model. -/
open Lean Incremental

private structure Token where
  type : String
  raw : String
  leaks : Bool
  deriving FromJson

private structure Document where
  tokens : List Token
  source : String
  /-- Texts that could follow the document. -/
  more : List String
  /-- Texts that could follow the first unit after a cut. -/
  swaps : List String
  deriving FromJson

private def kind (t : Token) : Cut.Kind := match t.type with
  | "list" => .list false
  | "ordered" => .list true
  | "heading" => .heading
  | "hr" => .hr
  | "fence" => .fence
  | "code" => .code
  | "table" => .table
  | "paragraph" => .paragraph
  | _ => .other

/-- All characters of these inputs are single UTF-16 units. -/
private def utf16 (s : String) : Cut.Text := s.toList.map (·.val.toUInt16)
private def raw (t : Token) := utf16 t.raw

/-- Each cut starts at the one before it, like repeated moves of `Whole.moveCut`. -/
private def search (d : Document) : List Json := Id.run do
  let mut start := 0
  let mut tail := utf16 d.source
  let mut cuts := #[]
  for i in List.range d.tokens.length do
    let first := (d.tokens.drop start).take (i + 1 - start)
    let before := Cut.raws raw first
    unless before.isPrefixOf tail do break
    let after := tail.drop before.length
    let ends (tail : Cut.Text) := Cut.ends kind raw Token.leaks first tail
    let stops := Cut.stops kind raw Token.leaks first (d.tokens[i + 1]?.map kind) after
    if ends after || stops then
      let texts := (d.more.map fun m => (true, after ++ utf16 m)) ++
        d.swaps.map fun m => (ends after && ends (after.take 1 ++ utf16 m), after.take 1 ++ utf16 m)
      let rows := texts.map fun (covered, text) =>
        toJson [covered, decide (Cut.Quiet (before ++ text))]
      cuts := cuts.push (toJson [toJson start, toJson (i + 1), toJson (ends after),
        toJson (Cut.closed before), toJson (decide (Cut.Quiet before)), toJson rows])
      start := i + 1
      tail := after
  return cuts.toList

def main : IO Unit := do
  let input ← (← IO.getStdin).readToEnd
  for line in input.splitOn "\n" do
    match Json.parse line >>= fromJson? (α := Document) with
    | .ok d => IO.println (toJson (search d)).compress
    | .error e => throw (IO.userError e)
