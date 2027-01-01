import Lean
import Incremental.Cut

/-! Reads tokens of Marked from standard input and looks for cuts with the model. -/
open Lean Incremental

private structure Token where
  type : String
  raw : String
  leaks : Bool
  defines : Bool
  fenced : Nat
  deriving FromJson

private structure Document where
  tokens : List Token
  source : String
  /-- Texts that could follow the document. -/
  more : List String
  /-- Texts that could stand after a cut, and how much of the old text they keep. -/
  swaps : List (Nat × String)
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
  | "text" => .text
  | "blockquote" => .quote
  | _ => .other

/-- All characters of these inputs are single UTF-16 units. -/
private def utf16 (s : String) : Cut.Text := s.toList.map (·.val.toUInt16)
private def raw (t : Token) := utf16 t.raw

private def letter : Cut.Text → Bool
  | [u] => (48 ≤ u && u ≤ 57) || (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)
  | _ => false

/-- Each cut starts at the one before it, like repeated moves of `Whole.move`. The rows
are the texts after a cut that the laws `keep` and `join` cover. -/
private def search (d : Document) : List Json := Id.run do
  let mut start := 0
  let mut tail := utf16 d.source
  let mut cuts := #[]
  for i in List.range d.tokens.length do
    let first := (d.tokens.drop start).take (i + 1 - start)
    let before := Cut.raws raw first
    unless before.isPrefixOf tail do break
    let after := tail.drop before.length
    let next := d.tokens[i + 1]?.map kind
    if Cut.splits kind raw Token.leaks Token.defines Token.fenced first next after then
      let texts := (d.more.map fun m => after ++ utf16 m) ++
        d.swaps.map fun (n, m) => after.take n ++ utf16 m
      let rows := texts.map fun text => toJson [Cut.follows letter before after text, Cut.fits text]
      let rule := if Cut.ends kind raw Token.leaks first after then "ends"
        else if Cut.stops kind raw Token.leaks first next after then "stops" else "run"
      cuts := cuts.push (Json.arr #[toJson start, toJson (i + 1), toJson rule,
        toJson (Cut.closed before), toJson (first.all (Cut.linkable kind raw Token.leaks)), toJson rows])
      if Cut.closed before || Cut.fits after then
        start := i + 1
        tail := after
  return cuts.toList

def main : IO Unit := do
  let input ← (← IO.getStdin).readToEnd
  for line in input.splitOn "\n" do
    match Json.parse line >>= fromJson? (α := Document) with
    | .ok d => IO.println (toJson (search d)).compress
    | .error e => throw (IO.userError e)
