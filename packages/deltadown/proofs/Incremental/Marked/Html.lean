import Incremental.Marked.Shared
import Incremental.Normalize

/-!
# From tokens to HTML

Parser.ts with the renderer that Marked has by default. Parser.ts has a loop for blocks and a loop
for the tokens in a line. Only a checkbox can be in both, and it is the same there, so here one
function writes all kinds of tokens.
-/
namespace Incremental.Marked
open List

/-- `escapeReplacements` -/
def entity (u : UInt16) : Option Text :=
  if u == 38 then some (units "&amp;")
  else if u == 60 then some (units "&lt;")
  else if u == 62 then some (units "&gt;")
  else if u == 34 then some (units "&quot;")
  else if u == 39 then some (units "&#39;")
  else none

/-- `escapeHtmlEntities(html, true)` -/
def escapeAll (s : Text) : Text := s.flatMap fun u => (entity u).getD [u]

/-- What can follow an `&` that stays: `(#\d{1,7}|#[Xx][a-fA-F0-9]{1,6}|\w+);`. -/
def named (s : Text) : Bool :=
  let run (p : UInt16 → Bool) (most : Nat) (s : Text) : Bool :=
    let name := s.takeWhile p
    !name.isEmpty && name.length ≤ most && (s.drop name.length).head? == some 59
  match s with
  | 35 :: u :: rest =>
    if u == 88 || u == 120 then run hexDigit 6 rest else run digit 7 (u :: rest)
  | _ => run wordUnit s.length s

/-- `escapeHtmlEntities(html)` -/
def escapeHtml : Text → Text
  | [] => []
  | u :: rest => (if u == 38 && named rest then [u] else (entity u).getD [u]) ++ escapeHtml rest

/-- The bytes of a character in UTF-8. -/
def utf8 (c : Nat) : List Nat :=
  if c < 0x80 then [c]
  else if c < 0x800 then [0xc0 + c / 0x40, 0x80 + c % 0x40]
  else if c < 0x10000 then [0xe0 + c / 0x1000, 0x80 + c / 0x40 % 0x40, 0x80 + c % 0x40]
  else [0xf0 + c / 0x40000, 0x80 + c / 0x1000 % 0x40, 0x80 + c / 0x40 % 0x40, 0x80 + c % 0x40]

/-- The characters that `encodeURI` keeps, and `%`. -/
def urlUnit (u : UInt16) : Bool := wordUnit u || (units "-.!~*'();/?:@&=+$,#%").contains u

/-- `encodeURI` for one character. -/
def urlBytes (c : Nat) : Text := (utf8 c).flatMap fun byte =>
  [37, (Nat.digitChar (byte / 16)).toUpper.toNat.toUInt16, (Nat.digitChar (byte % 16)).toUpper.toNat.toUInt16]

/-- `cleanUrl`. `encodeURI` throws if half of a surrogate pair stands alone. -/
def cleanUrl : Text → Option Text
  | [] => some []
  | [u] => if urlUnit u then some [u] else if Plain.high u || Plain.low u then none else some (urlBytes u.toNat)
  | u :: v :: rest =>
    if urlUnit u then (cleanUrl (v :: rest)).map (u :: ·)
    else if Plain.high u then
      if Plain.low v then (cleanUrl rest).map (urlBytes (Plain.pair u v) ++ ·) else none
    else if Plain.low u then none
    else (cleanUrl (v :: rest)).map (urlBytes u.toNat ++ ·)

/-- ` title="…"`. An empty title is like none. -/
def titleHtml (title : Option Text) : Text :=
  match title.getD [] with
  | [] => []
  | title => units " title=\"" ++ escapeHtml title ++ [34]

mutual
/-- `imageTextTokens` and then TextRenderer.ts: the text of an image for its `alt`. -/
def Token.alt (literal : Bool) : Token → Text
  | .node raw info children => match info with
    | .escape text | .codespan text => escapeAll text
    | .words text _ => if literal then escapeAll text else text
    | .tag text .. => text
    | .br => [10]
    | .checkbox _ => raw
    | .link _ auto .. => altAll (literal || auto) children
    | _ => altAll literal children

def altAll (literal : Bool) : List Token → Text
  | [] => []
  | t :: tokens => t.alt literal ++ altAll literal tokens
end

/-- Code ends with an LF, if there is any. -/
def finishCode (text : Text) : Text := if text = [] ∨ text.getLast? = some 10 then text else text ++ [10]

/-- Renderer.ts: the tags of `code` -/
def codeTags (lang : Option Text) (inner : Text) : Text :=
  let name := (trim (lang.getD [])).takeWhile (!white ·)
  units "<pre><code" ++ (if name.isEmpty then [] else units " class=\"language-" ++ escapeHtml name ++ [34]) ++
    [62] ++ inner ++ units "</code></pre>\n"

/-- Renderer.ts: `code` -/
def codeHtml (text : Text) (lang : Option Text) : Text := codeTags lang (escapeAll (finishCode text))

/-- Renderer.ts: the tags of `blockquote` -/
def quoteTags (inner : Text) : Text := units "<blockquote>\n" ++ inner ++ units "</blockquote>\n"

/-- Renderer.ts: the tags of `list` -/
def listTags (start : Option Nat) (inner : Text) : Text := match start with
  | none => units "<ul>\n" ++ inner ++ units "</ul>\n"
  | some n => units "<ol" ++ (if n = 1 then [] else units s!" start=\"{n}\"") ++ units ">\n" ++ inner ++
    units "</ol>\n"

/-- Renderer.ts: the tags of `listitem` -/
def itemTags (inner : Text) : Text := units "<li>" ++ inner ++ units "</li>\n"

/-- Renderer.ts: the tags of `paragraph` -/
def paragraphTags (inner : Text) : Text := units "<p>" ++ inner ++ units "</p>\n"

/-- Renderer.ts: `link` -/
def linkHtml (auto : Bool) (href : Text) (title : Option Text) (inner : Text) : Text :=
  match cleanUrl href with
  | none => inner
  | some href => units "<a href=\"" ++ (if auto then escapeAll else escapeHtml) href ++ [34] ++
    titleHtml title ++ [62] ++ inner ++ units "</a>"

/-- Renderer.ts: `image` -/
def imageHtml (href : Text) (title : Option Text) (alt : Text) : Text :=
  match cleanUrl href with
  | none => escapeHtml alt
  | some src => units "<img src=\"" ++ escapeHtml src ++ units "\" alt=\"" ++ escapeHtml alt ++ [34] ++
    titleHtml title ++ [62]

/-- Renderer.ts: the tag of `tablecell` -/
def cellTag (header : Bool) (align : Align) : Text :=
  units (if header then "<th" else "<td") ++ units (match align with
    | .none => ">"
    | .left => " align=\"left\">"
    | .center => " align=\"center\">"
    | .right => " align=\"right\">")

/-- Renderer.ts: the tags of `table` -/
def tableTags (head body : Text) : Text :=
  units "<table>\n<thead>\n" ++ head ++ units "</thead>\n" ++
    (if body.isEmpty then [] else units "<tbody>" ++ body ++ units "</tbody>") ++ units "</table>\n"

mutual
/-- Renderer.ts: what a token writes. -/
def Token.html : Token → Text
  | .node _ info children => match info with
    | .space | .definition .. => []
    | .code text lang => codeHtml text lang
    | .heading depth _ =>
      let level := units (toString depth)
      units "<h" ++ level ++ [62] ++ htmlAll children ++ units "</h" ++ level ++ units ">\n"
    | .hr => units "<hr>\n"
    | .quote .. => quoteTags (htmlAll children)
    | .list start _ => listTags start (htmlAll children)
    | .item .. => itemTags (htmlAll children)
    | .checkbox checked =>
      units (if checked then "<input checked=\"\" " else "<input ") ++ units "disabled=\"\" type=\"checkbox\"> "
    | .html text _ | .tag text .. => text
    | .table _ => match children with
      | [] => tableTags [] []
      | head :: rows => tableTags head.html (htmlAll rows)
    | .row => units "<tr>\n" ++ htmlAll children ++ units "</tr>\n"
    | .cell _ header align => cellTag header align ++ htmlAll children ++ units (if header then "</th>\n" else "</td>\n")
    | .paragraph .. => paragraphTags (htmlAll children)
    | .textBlock .. => htmlAll children
    | .escape text => escapeHtml text
    | .words text escaped => if escaped = some true then text else escapeHtml text
    | .link image auto href title text =>
      if image then imageHtml href title (altAll false children)
      else linkHtml auto href title (if auto then escapeAll text else htmlAll children)
    | .strong _ => units "<strong>" ++ htmlAll children ++ units "</strong>"
    | .em _ => units "<em>" ++ htmlAll children ++ units "</em>"
    | .codespan text => units "<code>" ++ escapeAll text ++ units "</code>"
    | .br => units "<br>"
    | .del _ => units "<del>" ++ htmlAll children ++ units "</del>"

def htmlAll : List Token → Text
  | [] => []
  | t :: tokens => t.html ++ htmlAll tokens
end

/-- `marked.parse`: the HTML of a document. -/
def toHtml (unicode : Unicode) (src : Text) (spare : Nat := 20000) : Text :=
  htmlAll (lexShared unicode (Normalize.whole src) spare).1

end Incremental.Marked
