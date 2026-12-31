import Lean
import Incremental.Blocks
import Incremental.Pipes
import Incremental.Cells

open Lean Incremental.Pipes

private def units (s : Text) := toJson (s.map UInt16.toNat)
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

/-- Emit the normalized pending tail at each write. The escape examples
stay within one row so we can also compare the exact projected cells. -/
private def emit (chunks : List Text) (oneRow := false) : IO Unit := do
  let mut state := Incremental.Normalize.initial
  let mut steps := #[]
  for chunk in chunks do
    let pending := (state.text.splitOn 10).getLast?.getD []
    let start := state.text.length - pending.length
    state := Incremental.Normalize.write state chunk
    let tail := state.text.drop start
    let fields := if oneRow then
        toJson ((Incremental.Cells.scan 4 (counted 0 tail)).map units)
      else Json.null
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("tail", units tail), ("skip", toJson (skipProbe tail)),
      ("fields", fields)])
  IO.println (toJson steps).compress

/-- Before the table exists the guard reads the whole normalized suffix.
The table expectation is a fixture for the real parser after rejection. -/
private def provisional (chunks : List Text) (table := false) : IO Unit := do
  let mut state := Incremental.Normalize.initial
  let mut steps := #[]
  for chunk in chunks do
    state := Incremental.Normalize.write state chunk
    let line := if Incremental.Blocks.pipeLine state.text then units state.text else Json.null
    steps := steps.push (Json.mkObj [("chunk", units chunk), ("line", line)])
  IO.println (Json.mkObj [("provisional", toJson steps), ("table", toJson table)]).compress

def main : IO Unit := do
  for ending in ["\n", "\r", "\r\n"] do
    provisional [bmp "|", bmp " 名称 ", bmp "|", bmp " Value |",
      bmp (ending ++ "| --- | ---: |")] true
    provisional [bmp "| H |", bmp ending, bmp "| --- |"] true
  provisional [bmp "| A | B |", bmp "\r", bmp "\n|:-|-:|\n| x | y |"] true
  provisional [bmp "| A | B |", bmp "\n|---|"]
  provisional [bmp "|", [0xd83d], [0xde00], bmp " | 20% | \t"]
  provisional [bmp " | indented |"]
  for u in bmp "\\`*_[~<@&" ++ [0x2028, 0x2029] do
    provisional [bmp "| A", [u]]
  provisional [bmp "| W", bmp "wW", bmp ".example.org"]
  provisional [bmp "| https:", bmp "/", bmp "/example.org"]
  provisional [bmp "| + | # ! ] > |", bmp "\nordinary prose"]
  -- Split consecutive runs across writes. The second pipe always has
  -- the opposite parity. Test lengths on both sides of the cache limit.
  for n in List.range 17 ++ [31, 32, 63, 64, 127, 128, 255, 256, 511, 512] do
    let chunks := [bmp "|a", List.replicate (n / 2) 92, List.replicate (n - n / 2) 92,
      bmp "|b", List.replicate (n + 1) 92, bmp "|c", bmp "|d"]
    emit (chunks.filter (fun s => !s.isEmpty)) true
  emit [bmp "|", bmp "|", bmp "\r", bmp "\n|a\r\n|b", bmp "\n|c\n"]
  emit [bmp "|# heading\n|> quote\n|- item\n|~~~\n|---"]
  emit [bmp "|", [0xd83d], [0xde00, 10, 124], bmp "中\n|猫"]
  for next in ["  | b", "a|b", "# title", "- item", "> quote", "~~~"] do
    emit [bmp next]
    emit [bmp "|x", bmp ("\n" ++ next)]
  -- Unicode line separators break the dot match inside the GFM table rule.
  for u in [0x2028, 0x2029] do
    emit [bmp "|a" ++ [u] ++ bmp "b|c"]
    emit [bmp "|a", [u]]
    emit [bmp "|a\r", bmp "\n|b" ++ [u] ++ bmp "c"]
    emit [bmp "|x\n|a", [u] ++ bmp "b\n|c"]
