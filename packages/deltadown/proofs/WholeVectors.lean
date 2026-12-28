import Lean
import Incremental.Whole

open Lean Incremental
open Whole (Text Cursor Path)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def string (t : Text) := String.ofList (t.map fun u => Char.ofNat u.toNat)

/-- Every list of up to `n` pieces. -/
private def sequences (pieces : List String) : Nat → List (List String)
  | 0 => [[]]
  | n + 1 => [] :: pieces.flatMap fun p => (sequences pieces n).map (p :: ·)

/-- The connected paths. A cursor of this type can only show open blocks. -/
private def paths : List (Path Unit Unit) := [Whole.fencePath, Whole.rawHtmlPath, Whole.htmlGapPath]

private def shown (c : Cursor Unit Unit) : Option (Text × Text) :=
  match c.live with
  | .closed _ => none
  | .fence _ _ _ s => some (s.token.raw, s.token.text)
  | .rawHtml s => some (s.raw, s.raw)
  | .htmlGap s => some (s.raw, s.text)

/-- Follow one open block until a path declines. -/
private def emit (first : String) (start : Cursor Unit Unit) (chunks : List String) : IO Unit := do
  let mut source := Normalize.reference (bmp first)
  let mut cursor := start
  let mut steps := #[]
  for chunk in chunks do
    let next := Normalize.write source (bmp chunk)
    let delta := next.text.drop source.text.length
    source := next
    -- The stream returns the old snapshot if normalization leaves nothing.
    let result := if delta.isEmpty then some cursor else paths.findSome? fun p => p cursor delta
    let token := result.bind shown
    steps := steps.push (Json.mkObj [("chunk", toJson chunk),
      ("raw", toJson (token.map (string ·.1))), ("text", toJson (token.map (string ·.2)))])
    match result with
    | some c => cursor := c
    | none => break
  IO.println (Json.mkObj [("first", toJson first), ("steps", Json.arr steps)]).compress

private def fence (marker : Char) (width : Nat) (info : String) (chunks : List String) : IO Unit := do
  let header := String.ofList (List.replicate width marker) ++ info ++ "\n"
  let unit := marker.val.toUInt16
  emit header ⟨[], (), .fence unit width (bmp header) (Fence.whole unit (bmp header) [])⟩ chunks

private def rawHtml (first : String) (chunks : List String) : IO Unit := do
  let start := Normalize.whole (bmp first)
  unless RawHtml.isOpen start do throw (IO.userError "Not an open block")
  emit first ⟨[], (), .rawHtml (RawHtml.full start)⟩ chunks

private def gapOpen (src : Text) : Bool :=
  HtmlOpener.opener src && (HtmlGap.scan false src).isSome

private def htmlGap (first : String) (streams : List (List String)) : IO Unit := do
  let start := Normalize.whole (bmp first)
  match HtmlOpener.opener start, HtmlGap.full start with
  | true, some s => for chunks in streams do emit first ⟨[], (), .htmlGap s⟩ chunks
  | _, _ => throw (IO.userError s!"Not an open block: {first}")

/-- The premises of the grammar laws on complete bodies. -/
private def law (kind first : String) (rows : List (String × Bool)) : IO Unit :=
  IO.println (Json.mkObj [("law", toJson kind), ("first", toJson first), ("bodies",
    Json.arr (rows.map fun (body, isOpen) => Json.arr #[toJson body, toJson isOpen]).toArray)]).compress

def main : IO Unit := do
  let fenceBodies := (sequences ["`", "```", " ", "    ", "\t", "\n", "x", "~"] 4).map String.join
  law "code" "```js\n" (fenceBodies.map fun b => (b, !FenceEnd.closes 96 3 (bmp b)))
  let tildeBodies := (sequences ["~", "~~~~", "   ", "\t", "\n", "x", "`"] 4).map String.join
  law "code" "~~~~a`b\n" (tildeBodies.map fun b => (b, !FenceEnd.closes 126 4 (bmp b)))
  for first in ["<pre>", "<SCRIPT\n", "  <style a='b'>", "<textarea\t"] do
    let bodies := (sequences ["</", "script>", "PRE>", "style", ">", " \t", "\n", "x"] 4).map String.join
    law "html" first (bodies.map fun b => (b, RawHtml.isOpen (bmp (first ++ b))))

  for (marker, width, info) in [('`', 3, "js"), ('~', 3, ""), ('~', 4, "a`b")] do
    let m := String.singleton marker
    for chunks in sequences [m, m ++ m, "x", "\n", " ", "\r", "[a]: /b\n"] 4 do
      fence marker width info ("let a\n" :: chunks)
  let names := ["script", "pre", "style", "textarea"]
  for name in names do
    for close in names do
      let tag := "</" ++ close ++ ">"
      rawHtml ("<" ++ name ++ ">") (["\nx\n"] ++ tag.toList.map String.singleton)
      rawHtml ("<" ++ name.toUpper ++ " a>") ["\r", "\nx", tag.toUpper]
      rawHtml ("   <" ++ name ++ "\t") ["x</", close.dropEnd 1 |>.toString, "\n", "</" ++ close ++ " >", tag]
  for chunks in sequences ["\n", "\r", " ", "\t", "x", "</div>", "</scr", "ipt>"] 4 do
    rawHtml "<pre>\nx" chunks

  let gapOpeners := ["<div>", "  </P ", "<h3/>", "<TABLE\t", "<think>\n", "   </a >\t\n",
    "</script>\n", "<a href='>' b=\"/\" c = d/>\n"]
  for first in gapOpeners do
    let bodies := (sequences ["x", " ", "\t", "\n", "\u00a0", "</pre>", ">"]
      (if first.length > 12 then 2 else 4)).map String.join
    law "html" first (bodies.map fun b => (b, gapOpen (bmp (first ++ b))))
  -- Tags in pieces. Most of these are no block at all.
  for first in ["<", "<a", "</", "  <", "    <"] do
    let pieces := ["a", "div", "pre", " ", "k", "='>'", "=", "\"", "/", ">", "\n"]
    let tags := (sequences pieces 3).map String.join
    law "html" first (tags.flatMap fun b => ["", "\nx", ">\nx"].map fun after =>
      let body := b ++ after
      (body, gapOpen (bmp (first ++ body)) ||
        -- The law of raw HTML covers <pre>. An unfinished name is no opening for it.
        ((first == "<" || first == "  <") && ["pre ", "pre\n", "pre>"].any (fun p => body.startsWith p) &&
          RawHtml.isOpen (bmp (first ++ body)))))
  for first in ["<", "</"] do
    let bodies := HtmlOpener.blockNames.flatMap fun name =>
      [">x", " x", "\tx", "/>x", "\nx", "z>x", "-x", "", "/x"].flatMap fun after =>
        [string name ++ after, (string name).toUpper ++ after]
    law "html" first (bodies.map fun b => (b, gapOpen (bmp (first ++ b))))
  for first in gapOpeners do
    htmlGap first (sequences ["\n", "\r", " ", " \t\n", "x", "</div>", "\u00a0"] 4)
