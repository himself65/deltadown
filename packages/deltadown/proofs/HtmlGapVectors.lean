import Lean
import Incremental.HtmlGap
import Incremental.Normalize

open Lean Incremental.HtmlGap

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def string (t : Text) := String.ofList (t.map fun u => Char.ofNat u.toNat)

private def emit (first : String) (chunks : List String) : IO Unit := do
  let mut original := bmp first
  let mut source := Incremental.Normalize.reference original
  let mut state := full source.text
  let mut steps := #[]
  for chunk in chunks do
    if state.isNone then throw (IO.userError "Already delegated")
    original := original ++ bmp chunk
    let next := Incremental.Normalize.write source (bmp chunk)
    let delta := next.text.drop source.text.length
    state := write state delta
    source := next
    unless state = full (Incremental.Normalize.whole original) do
      throw (IO.userError "HTML scan disagreed with whole input")
    steps := steps.push (Json.mkObj [
      ("chunk", toJson chunk), ("raw", toJson (state.map fun s => string s.raw)),
      ("text", toJson (state.map fun s => string s.text)),
      ("pending", toJson (state.map State.pendingLF))])
  IO.println (Json.mkObj [("first", toJson first), ("steps", Json.arr steps)]).compress

-- Stock Marked 18.4.5 type-6 names, with h[1-6] expanded.
private def names := [
  "address", "article", "aside", "base", "basefont", "blockquote", "body", "caption",
  "center", "col", "colgroup", "dd", "details", "dialog", "dir", "div", "dl", "dt",
  "fieldset", "figcaption", "figure", "footer", "form", "frame", "frameset", "h1", "h2",
  "h3", "h4", "h5", "h6", "head", "header", "hr", "html", "iframe", "legend", "li",
  "link", "main", "menu", "menuitem", "meta", "nav", "noframes", "ol", "optgroup",
  "option", "p", "param", "search", "section", "summary", "table", "tbody", "td",
  "tfoot", "th", "thead", "title", "tr", "track", "ul"]

def main : IO Unit := do
  for name in names do
    emit ("<" ++ name ++ ">") ["text", "\n", " \t", "\nNext"]
  for first in ["<DIV/>", "   </TaBlE>", "  <P ", "</div\t", "<div class='x'>",
      "<article>\n\t", " </H6/>"] do
    emit first ["body", "\n", " ", "", "\t", "more", "\n\t\n# Next"]
    emit first ["x\r", "\n", " \t", "\r\nNext"]
    emit first ["x\n", "\u00a0", "\n", "\t", "\n"]
    emit first ["x\n   ", "z", "\n\n\nNext"]
    emit first ["x\n \ty", "\n  ", "\t", "\n# Heading"]
  emit "<div>\n " ["\t", " ", "\n"]
  emit "<div>\r" ["\n", "\t", "\r"]
  emit "<div>" ["</div>", "\n", "<p>", "\n\n"]
  emit "<div>" ["\n\u2028\n\u2029\n", "\t", "\n"]
  emit "<div>" ["text", "\n", "  ", " \t", "still open"]

  for tag in ["<think>", "   <think a='b' />", "<a href=\"u\">", "</a>",
      "<MiX-ed>", "  </span  >", "<img/>", "<span t='>'>  \t"] do
    emit (tag ++ "\n") ["body", "\n", " \t", "next", "\n\n# after"]
    emit (tag ++ "\r") ["\n", "\t", "\r\nnext"]
    emit (tag ++ "\nfirst") ["<tag>", "\n ", "\t", "\n"]
