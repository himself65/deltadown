import Lean
import Incremental.Anchor

open Lean Incremental.Anchor

-- The fixtures use BMP text. Marked supplies the actual block shape,
-- order of inline jobs and tag classification, checked by the consumer.
private def bmp (s : String) := s.toList.map (fun c => c.val.toUInt16)
-- Marked 18.4.5 starts every job outside a link.
private def carry := false
private def tag (s : String) (rawAfter : Bool := false) : Trace := .tag (bmp s) rawAfter

-- A quote may hide operations from the tree. For those fixtures compare
-- the suffix behavior and require rejection instead of projecting tags.
private def flags : Tree → Option (List Json)
  | .empty => some []
  | .quote => none
  | .tag raw s => some [Json.mkObj [
      ("raw", toJson (raw.map UInt16.toNat)),
      ("inLink", toJson s.inLink), ("inRawBlock", toJson s.inRawBlock)]]
  | .label child => flags child
  | .pair l r => do return (← flags l) ++ (← flags r)

private def vector (kind raw : String) (jobs : Trace) : IO Unit := do
  let b : Block := ⟨bmp raw, kind == "code" || kind == "html", jobs⟩
  let (tree, state) := emit carry (events b) neutral
  IO.println (Json.mkObj [
    ("kind", toJson kind), ("raw", toJson raw), ("tags", toJson (flags tree)),
    ("inLink", toJson (prepare carry state).inLink), ("old", toJson (previous b)),
    ("accept", toJson (allowed carry b)), ("rebind", toJson (rebindAllowed b))]).compress

def main : IO Unit := do
  let lower := "<a href=\"/x\">"
  let start := "Text " ++ lower
  let a := tag lower
  let close := tag "</a>"
  let both := Trace.pair a close
  for head in [lower, "<A href='/X'>"] do
    for last in ["</a>", "</A>"] do
      let text := "Text " ++ head ++ "文字" ++ last
      let job := Trace.job (.pair (tag head) (tag last))
      vector "paragraph" text job
      vector "heading" ("# " ++ text ++ " ###") job
      vector "heading" (text ++ "\n---") job
  vector "paragraph" (start ++ "<pre>x</a>") (.job (.pair a (.pair (tag "<pre>" true) (tag "</a>" true))))
  vector "paragraph" "Text <abbr>x</abbr>" (.job (.pair (tag "<abbr>") (tag "</abbr>")))
  vector "paragraph" "Text <a\tx> [r]" (.job (tag "<a\tx>"))
  for body in ["x\ny</a>", "[r]</a>", "x</a> ", "**x</a>**", "*x</a>*", "~~x</a>~~"] do
    vector "paragraph" (start ++ body) (.job both)
  vector "heading" ("# " ++ start ++ "\\[r</a>") (.job both)
  for body in ["x", "x\\</a>", "x`</a>`"] do
    vector "paragraph" (start ++ body) (.job a)
  for last in ["</a >", "<!--</a>-->"] do
    vector "paragraph" (start ++ "x" ++ last) (.job (.pair a (tag last)))
  for last in ["<br>", "<a id='y'>"] do
    vector "paragraph" (start ++ "x</a>" ++ last) (.job (.pair both (tag last)))
  vector "paragraph" ("Text `" ++ lower ++ "`") (.job .empty)
  for marker in ["[", "!["] do
    vector "paragraph" ("Text " ++ marker ++ lower ++ "x](u)") (.job (.label a))
    vector "paragraph" (start ++ " " ++ marker ++ "**x</a>**](u)") (.job (.pair a (.label close)))
    -- A later definition puts the closing tag in a scope that restores inLink.
    vector "paragraph" (start ++ " " ++ marker ++ "x</a>][r]") (.job both)
  vector "paragraph" (start ++ " [x</a>](u) <br>") (.job (.pair a (.pair (.label close) (tag "<br>"))))
  vector "list" ("- " ++ start ++ "x</a>") (.job both)
  for text in ["b", "b [r]"] do
    vector "list" ("- " ++ start ++ "\n- " ++ text ++ " </a>") (.pair (.job a) (.job close))
  vector "list" ("- " ++ start ++ "\n- b") (.pair (.job a) (.job .empty))
  vector "table" ("| " ++ lower ++ " | b |\n|-|-|\n| y | </a> |")
    (.pair (.job a) (.pair (.job .empty) (.pair (.job .empty) (.job close))))
  let table := "| a | b |\n|-|-|\n| " ++ lower ++ " | y |"
  let rows := Trace.pair (.pair (.job .empty) (.job .empty)) (.pair (.job a) (.job .empty))
  vector "table" table rows
  vector "table" (table ++ "\n| y | </a> |") (.pair rows (.pair (.job .empty) (.job close)))
  vector "table" (table ++ "\n| </a> | " ++ lower ++ " |") (.pair rows (.pair (.job close) (.job a)))
  vector "blockquote" ("> " ++ start ++ "x</a>") (.quote false)
  for raw in ["> - `<a x>\nlazy`", "> > `<a x>\nlazy`"] do
    vector "blockquote" raw (.quote true)
  vector "list" "- > - `<a x>\n  lazy`" (.quote true)
  vector "paragraph" "Text <b>x</b>" (.job (.pair (tag "<b>") (tag "</b>")))
  vector "code" ("~~~\n" ++ start ++ "x\n~~~") .empty
  vector "html" ("<div>" ++ start ++ "x") .empty
