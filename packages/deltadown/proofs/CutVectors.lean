import Lean
import Incremental.Cut

/-! Reads tokens of Marked from standard input and answers with the rules for cuts. -/
open Lean Incremental

private abbrev Token := Cut.Kind × Cut.Text

private def kind : String → Cut.Kind
  | "list" => .list
  | "heading" => .heading
  | "hr" => .hr
  | "fence" => .fence
  | _ => .other

/-- All characters of these inputs are single UTF-16 units. -/
private def utf16 (s : String) : Cut.Text := s.toList.map (·.val.toUInt16)

private def answer (line : String) : Except String String := do
  let (tokens, tails) ← fromJson? (α := List (String × String) × List String) (← Json.parse line)
  let tokens : List Token := tokens.map fun (k, raw) => (kind k, utf16 raw)
  let before := Cut.raws (·.2) tokens
  let bit (b : Bool) := if b then "1" else "0"
  let rows := tails.map fun tail =>
    bit (Cut.ends (·.1) (·.2) tokens (utf16 tail)) ++ bit (decide (Cut.Quiet (before ++ utf16 tail)))
  return bit (Cut.closed before) ++ bit (decide (Cut.Quiet before)) ++ String.join rows

def main : IO Unit := do
  let input ← (← IO.getStdin).readToEnd
  for line in input.splitOn "\n" do
    match answer line with
    | .ok row => IO.println row
    | .error e => throw (IO.userError e)
