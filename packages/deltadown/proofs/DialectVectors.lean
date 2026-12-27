import Lean
import Incremental.Dialect

open Lean Incremental.Dialect

-- All fixture characters are in the BMP. A variation selector uses one unit.
private def units (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def name : Kind → String
  | .inline => "inline"
  | .list => "list"
  | .fence => "fence"
  | .other => "other"

private def emit (kind : Kind) (prior pending chunk : String) : IO Unit := do
  let s : Cursor := ⟨kind, units prior, units pending⟩
  for enabled in [false, true] do
    let (replay, input) := match plan enabled s (units chunk) with
      | .block src => (true, src)
      | .resume src => (false, src)
    IO.println (Json.mkObj [
      ("enabled", toJson enabled), ("kind", toJson (name kind)),
      ("tail", toJson (str s.tail)), ("pending", toJson pending),
      ("chunk", toJson chunk), ("replay", toJson replay), ("input", toJson (str input))
    ]).compress

def main : IO Unit := do
  -- Here the saved suffix and full-block branches each force exactly
  -- one measured lexer call. An initial list marker is part of the block.
  for (kind, marker) in [(Kind.inline, ""), (.list, "- ")] do
    for (prior, pending, chunk) in [
        ("x_：", "a", "_"), ("x_： ", "a", "_"), ("x__：", "a", "__"),
        ("x_：", "a", "@x.io"),
        ("，", "\uFE0E*:", "*"), ("x。", "\uFE00**:", "**"),
        ("x。", "\uFE0E~~:", "~~"), ("x。", "\uFE0F*:", "*"),
        -- Each immediate neighbour of the selectors leaves the cut alone.
        ("x。", "\uFDFF*:", "*"), ("x。", "\uFE10*:", "*")] do
      emit kind (marker ++ prior) pending chunk
    -- An underscore or a selector in a later write leaves the cut alone.
    for chunk in ["_id", "\uFE00@x.io", "\uFE0F@x.io", "\uFDFF@x.io",
        "\uFE10@x.io", "@x.io"] do
      emit kind (marker ++ "x/：") "a" chunk
  emit .inline "[x_：] " "x" "_"
  -- Literal fence continuation uses the chunk directly and invokes no lexer.
  emit .fence "~~~txt\nA_" "" "x"
  emit .fence "~~~txt\nA" "" "\uFE0E"
