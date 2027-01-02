import Lean
import Incremental.Interrupt

open Lean Incremental.Interrupt
open Incremental.BlockCuts (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def name : Above → String
  | .paragraph => "paragraph"
  | .text => "text"
  | .list => "list"
  | .table => "table"
  | .heading => "heading"
  | .hr => "hr"
  | .code => "code"
  | .other => "other"

-- The consumer independently verifies the observed top-level boundary.
/-- `prior` is text above the block, and how many tokens it has. The block is `alone` if
none of them is open prose. With `item` all of it stands in a list item. -/
private def emit (above : Above) (raw next : String) (table := false)
    (gap := "") (more := ["x", " more", "\nNext", "\n---", "\n\nDone"])
    (changes := false) (prior : Option (String × Nat) := none) (alone := prior.isNone)
    (item := false) : IO Unit := do
  let (prior, tokens) := prior.getD ("", 0)
  let before := bmp (prior ++ raw ++ gap)
  let accepted := accept above alone table before (bmp next)
  if accepted && changes then throw (IO.userError "Unsafe counterexample")
  let mut tail := next
  for chunk in more do
    tail := tail ++ chunk
    if accepted && !accept above alone table before (bmp tail) then
      throw (IO.userError "The witness disappeared")
  IO.println (Json.mkObj [
    ("item", toJson item), ("prior", toJson prior), ("tokens", toJson tokens),
    ("above", toJson (name above)), ("raw", toJson raw), ("gap", toJson gap),
    ("next", toJson next), ("table", toJson table), ("more", toJson more),
    ("accepted", toJson accepted), ("changes", toJson changes)]).compress

def main : IO Unit := do
  for (above, raw) in [(Above.paragraph, "a\nb\n"), (.text, "a\nb\n"), (.list, "10) List\n"),
      (.table, "|A|\n|-|\n|v|\n"), (.heading, "Title\n===\n"), (.hr, "---\n"),
      (.code, "    code\n")] do
    for next in ["# ", "#\t", "###\n", "   ###### Title", "  ##\tTitle\n", "~~~\n", "  ~~~~x`\n",
        " ```js\n", "   ```` js\n", "- **A", "  * __A", "   + *_*B", "  1.    C", "- [id]"] do
      emit above raw next (item := above == .text)
  for gap in ["\n \n", "\n\t\n"] do
    emit .paragraph "a" "# Heading\n" (gap := gap)
    emit .list "- A" "2) **B**" (gap := gap)
  -- Same ordered status but a different marker tests the number rule
  -- independently of the separate rule for adjacent lists.
  for next in ["0) A", "2) x", "11) ***", "  2) :", "   123456789) -", "09)   文"] do
    emit .list "10. A\n" next
  for next in ["|A|\n|-|\n", "A\n-|\n", "  A|B\n  :--|--:\n", "A | B\n| - | - |\n",
      "Header\n|:-|\nrow"] do
    emit .paragraph "a\n" next true
  -- A shape alone is insufficient. Here the second token is a list.
  emit .paragraph "a\n" "2. header\n|-|\n"
  -- An underline further down takes a paragraph with all that stands below it.
  for marker in ["2.", "03."] do
    emit .list (marker ++ " b|c\n-|-|-\n") "3) d\n" (more := ["===\n"])
      (changes := true) (prior := some ("a\n", 1))
  emit .paragraph "|-|-|\nb\n" "|c|\n|-|\n" true (more := ["===\n"])
    (changes := true) (prior := some ("a\n+\n", 2))
  -- In an item the text above is no paragraph, and it ends at every table.
  emit .list "2. e\n" "3) f\n" (more := ["===\n"]) (changes := true) (item := true)
    (prior := some ("a\n|b|c|\n|-|\n|d|\n|-|\n", 2))
  emit .text "a\n|b|c|\n|-|\n" "|d|\n|-|\n" true (more := ["===\n"]) (changes := true)
    (item := true)
  -- A quote is no prose. Its source has the lines below it, but it gives them back. Like a
  -- comment or a blank line, it also closes the prose above it.
  for prior in [("> # h\n", 1), ("> ```\n", 1), ("> ---\n", 1), ("p\n> q\n>\n", 2),
      ("p\n<!-- c -->\n", 2), ("p\n \n", 2)] do
    emit .list "- a\n" "2) x" (prior := some prior) (alone := true)
    emit .paragraph "a\n" "|A|\n|-|\n" true (prior := some prior) (alone := true)
  for next in ["- -", "- ***", "- \tB", "- ****x"] do
    emit .paragraph "a\n" next
  -- In every negative control the very next write changes the first
  -- token, although Marked can see a separate block at this prefix.
  -- Before Marked 18.4.5 a line separator turned this heading back into text.
  emit .paragraph "a\n" "# A" (more := ["\u2028x"])
  emit .paragraph "a\n" "|H|\n|-|" true (more := ["x"]) (changes := true)
  emit .paragraph "a\n" "```x" (more := ["`"]) (changes := true)
  -- Isolating this table lets a late definition erase the interruption.
  emit .paragraph "a\n" "[\n-|\n" true (more := ["]:>"])
  -- These headers are rows only because they cannot interrupt the paragraph.
  for header in ["    A", "\tA", "<b>A</b>", "[A"] do
    emit .paragraph "a\n" (header ++ "\n-|\n") true
