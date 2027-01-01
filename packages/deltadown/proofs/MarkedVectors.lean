import Lean
import Incremental.Marked.Html
import Incremental.Marked.Tables

/-!
Reads documents from standard input and lexes them with the Lean model of Marked.

The first line has the tables of Unicode for the characters in the documents. Every other line has
a number and a document. Marked has 20000 as this number, which is what all items of a document
share for the lookahead in lists. JSON for Lean cannot have half of a surrogate pair, so both sides
write the unit `u` of a pair as the character `0x100000 + u`.

The answer has the tokens, the definitions and the HTML, and then whether an item draws on that
part, and whether the tokens are others than without a limit for all items.
-/
open Lean Incremental Marked

private def encode (t : Text) : Json := Json.str (String.ofList (t.map fun u =>
  Char.ofNat (if Plain.high u || Plain.low u then 0x100000 + u.toNat else u.toNat)))

private def decode (s : String) : Text := s.toList.map fun c =>
  (if 0x100000 ≤ c.toNat then c.toNat - 0x100000 else c.toNat).toUInt16

private def option {α : Type} (f : α → Json) : Option α → Json
  | none => .null
  | some a => f a

private def side : Align → Json
  | .none => .null
  | .left => "left"
  | .center => "center"
  | .right => "right"

private def row (name : String) (fields : List Json) : Json := .arr (Json.str name :: fields).toArray

private def info : Info → Json
  | .space => row "space" []
  | .code text lang => row "code" [encode text, option encode lang]
  | .heading depth text => row "heading" [toJson depth, encode text]
  | .hr => row "hr" []
  | .quote text _ => row "blockquote" [encode text]
  | .list start loose => row "list" [option toJson start, toJson loose]
  | .item text task checked loose _ =>
    row "list_item" [encode text, toJson task, option toJson checked, toJson loose]
  | .checkbox checked => row "checkbox" [toJson checked]
  | .html text pre => row "html" [encode text, toJson pre]
  | .definition label href title => row "def" [encode label, encode href, option encode title]
  | .table aligns => row "table" [.arr (aligns.map side).toArray]
  | .row => row "row" []
  | .cell text header a => row "cell" [encode text, toJson header, side a]
  | .paragraph text job => row "paragraph" [encode text, encode job]
  | .textBlock text job => row "text" [encode text, encode job]
  | .escape text => row "escape" [encode text]
  | .tag text inLink inRaw => row "tag" [encode text, toJson inLink, toJson inRaw]
  | .link image auto href title text => row (if image then "image" else "link")
    [toJson auto, encode href, option encode title, encode text]
  | .words text escaped => row "words" [encode text, option toJson escaped]
  | .strong text => row "strong" [encode text]
  | .em text => row "em" [encode text]
  | .codespan text => row "codespan" [encode text]
  | .br => row "br" []
  | .del text => row "del" [encode text]

private partial def token : Token → Json
  | .node raw i children => .arr #[encode raw, info i, .arr (children.map token).toArray]

deriving instance FromJson for Tables

def main : IO Unit := do
  let stdin ← IO.getStdin
  let first ← stdin.getLine
  let tables ← match Json.parse first >>= fromJson? (α := Tables) with
    | .ok t => pure t
    | .error e => throw (IO.userError e)
  let unicode := tables.unicode
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? (α := Nat × String) with
    | .error e => throw (IO.userError e)
    | .ok (limit, source) =>
      let source := decode source
      let (tokens, links) := lexShared unicode source limit
      let html := encode (htmlAll tokens)
      let tokens := Json.arr (tokens.map token).toArray
      let links := links.map fun (label, target) =>
        Json.arr #[encode label, encode target.href, option encode target.title]
      let alone := lex unicode source
      IO.println (Json.arr #[tokens, .arr links.toArray, html, toJson (drawnAny alone),
        toJson (Json.arr (alone.map token).toArray != tokens)]).compress
