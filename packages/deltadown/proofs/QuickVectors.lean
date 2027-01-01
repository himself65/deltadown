import Lean
import Incremental.Blocks

/-! The premises of the laws in `Quick.Parts` on complete inputs. -/
open Lean Incremental

private abbrev Text := Whole.Text
private def utf16 (s : String) : Text := s.toList.flatMap fun c =>
  if c.toNat < 65536 then [c.val.toUInt16]
  else
    let rest := c.toNat - 65536
    [(55296 + rest / 1024).toUInt16, (56320 + rest % 1024).toUInt16]
/-- Only for parts of inputs without surrogate pairs. -/
private def string (t : Text) := String.ofList (t.map fun u => Char.ofNat u.toNat)

/-- Surrogate pairs are joined again. -/
private def string? : Text → String
  | u :: v :: rest =>
    if Plain.high u && Plain.low v then
      String.singleton (Char.ofNat (Plain.pair u v)) ++ string? rest
    else String.singleton (Char.ofNat u.toNat) ++ string? (v :: rest)
  | [u] => String.singleton (Char.ofNat u.toNat)
  | [] => ""

private def unicode : Plain.Unicode where
  letter c := (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122) || "é猫𝒳".toList.any (·.toNat == c)
  mark c := c == 769
  number c := (48 ≤ c && c ≤ 57) || c == 1635

/-- Every list of up to `n` pieces. -/
private def sequences (pieces : List String) : Nat → List (List String)
  | 0 => [[]]
  | n + 1 => [] :: pieces.flatMap fun p => (sequences pieces n).map (p :: ·)
private def texts (pieces : List String) (n : Nat) := (sequences pieces n).map String.join

private def emit (law : String) (fields : List (String × Json)) : IO Unit :=
  IO.println (Json.mkObj (("law", toJson law) :: fields)).compress

/-- Texts after a gap. The model tells which of them start a block of their own. -/
private def rests : List (String × Bool) :=
  ["", "x", "# h\n", "- a\n", "```\ny", "\n", " z", "\tq", "\u00a0w", "> q", "|a|\n|-|", "[a]", "1. b\n\nc",
    "<div>", "\u2028", "==="].map fun s => (s, match utf16 s with
      | [] => true
      | u :: _ => !BlockCuts.space u)

def main : IO Unit := do
  for (marker, width, info) in [('`', 3, "js"), ('~', 4, "a`b")] do
    let header := String.ofList (List.replicate width marker) ++ info ++ "\n"
    let m := String.singleton marker
    let mut inners := #[]
    for inner in texts [m, m ++ m ++ m, "x", "\n", " ", "[a]: /b\n"] 4 do
      let units := utf16 inner
      let line := (utf16 header ++ units).getLast? == some 10
      if line && !FenceEnd.closes marker.val.toUInt16 width units then
        inners := inners.push (inner, string (Fence.parseOpen (utf16 header) units).text)
    emit "fence" [("header", toJson header),
      ("run", toJson (String.ofList (List.replicate width marker))),
      ("inners", toJson inners), ("rests", toJson rests)]
  let pieces := ["a", "é", "𝒳", " ", "*", "_", "`", "[b]", "(c)", "1", ".", "|", "-", "=", "#", ">", "<",
    "\t", "\u2028", ":", "\n", "+", "~", ")", "\u00a0"]
  for first in ["", "a", " ", "𝒳", "a\n", "a\n ", "a\n\t", "*b*\nc", "    ", "[b", "[b] ", "a\n[b\\]", "a\n    ", "**", "1",
      "\x01", "\x01\u2028", "[b]: c ", "[b\\]]: c d", "a\n[b]: c d"] do
    let mut lines := #[]
    let mut other := #[]
    for s in texts pieces 3 do
      let units := utf16 (first ++ s)
      let whole := Quick.prose unicode units
      let gap := Quick.prose unicode (units ++ [10]) && !units.contains 60 && units.getLast? != some 10
      if whole || gap then
        lines := lines.push (first ++ s, string? (Quick.text units), whole, gap, Quick.flush units)
      if !whole then
        -- Outside prose, the whole suffix can still be a provisional pipe
        -- line. The consumer appends a literal x to test the next read.
        other := other.push (first ++ s, Blocks.pipeLine (units ++ [120]))
    emit "prose" [("lines", toJson lines), ("other", toJson other), ("rests", toJson rests)]
  let mut below := #[]
  for first in ["\n", " \n", "\n\n", "\t\n ", "\n  "] do
    for s in texts ["\n", " ", "\t", "a", "- b", "1. ", "\u00a0", "[k]: /u", "[k]", "# h", "```", "===", "|a|\n|-|", "<b>",
        "> q", "\x0c"] 3 do
      let gap := Quick.blankLines (utf16 (first ++ s))
      if gap != [] then below := below.push (string gap, string ((utf16 (first ++ s)).drop gap.length))
  emit "lead" [("texts", toJson below)]
  for header in ["|a|b|\n|-|-|\n", "a\n:-:|\n", "a | *b*\n--|:--\n"] do
    let bodies := (texts ["|", "x", "\n", "\\", " ", "**y**", "`", "- ", "\u00a0"] 4).map fun s =>
      let units := utf16 s
      let rows := Table.scan [] (Stream.lines units)
      let shown := rows.complete ++ if rows.pending.isEmpty then [] else [rows.pending]
      -- The consumer asks Marked about lines without a pipe.
      let known := s.isEmpty || Pipes.skipProbe units
      (s, shown.map string, known, known && !s.isEmpty && units.getLast? != some 10)
    emit "table" [("header", toJson header), ("bodies", toJson bodies), ("rests", toJson rests)]
