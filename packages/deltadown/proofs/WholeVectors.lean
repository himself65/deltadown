import Lean
import Incremental.Whole

open Lean Incremental
open Whole (Text Cursor Path Block)

private def utf16 (s : String) : Text := s.toList.flatMap fun c =>
  if c.toNat < 65536 then [c.val.toUInt16]
  else
    let rest := c.toNat - 65536
    [(55296 + rest / 1024).toUInt16, (56320 + rest % 1024).toUInt16]

private def characters : Text → List Char
  | u :: v :: rest =>
    if Plain.high u then Char.ofNat (Plain.pair u v) :: characters rest
    else Char.ofNat u.toNat :: characters (v :: rest)
  | [u] => [Char.ofNat u.toNat]
  | [] => []

private def string (t : Text) := String.ofList (characters t)

/-- The classes of the few code points that these vectors use. -/
private def unicode : Plain.Unicode where
  letter c := (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122) || "é猫𝒳".toList.any (·.toNat == c)
  mark c := c == 769
  number c := (48 ≤ c && c ≤ 57) || c == 1635

/-- Every list of up to `n` pieces. -/
private def sequences (pieces : List String) : Nat → List (List String)
  | 0 => [[]]
  | n + 1 => [] :: pieces.flatMap fun p => (sequences pieces n).map (p :: ·)

/-- The connected paths. A cursor of this type can only show open blocks. -/
private def paths : List (Path Unit Unit) := [Whole.fenceAppend, Whole.rawHtmlAppend,
  Whole.htmlGapAppend, Whole.plainAppend unicode, Whole.asciiAppend,
  Whole.headingAppend unicode].map Whole.within

private def shown (c : Cursor Unit Unit) : Option (Text × Text) :=
  match c.live with
  | .pending _ _ | .tail _ _ => none
  | .block b => match b with
  | .fence _ _ _ s => some (s.token.raw, s.token.text)
  | .rawHtml s => some (s.raw, s.raw)
  | .htmlGap s => some (s.raw, s.text)
  | .plain s => some (s.raw, s.raw)
  | .ascii raw _ => some (raw, raw)
  | .heading marker s => some (ListTail.heading marker s.tail)

/-- Follow one open block until a path declines. -/
private def emit (first : String) (block : Block) (chunks : List String) : IO Unit := do
  let mut source := Normalize.reference (utf16 first)
  let mut cursor := ⟨[], (), (), Cut.Labels.first true source.text, true, .block block⟩
  let mut steps := #[]
  for chunk in chunks do
    let next := Normalize.write source (utf16 chunk)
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
  emit header (.fence unit width (utf16 header) (Fence.whole unit (utf16 header) [])) chunks

private def rawHtml (first : String) (chunks : List String) : IO Unit := do
  let start := Normalize.whole (utf16 first)
  unless RawHtml.isOpen start do throw (IO.userError "Not an open block")
  emit first (.rawHtml (RawHtml.full start)) chunks

private def gapOpen (src : Text) : Bool :=
  HtmlOpener.opener src && (HtmlGap.scan false src).isSome

private def htmlGap (first : String) (streams : List (List String)) : IO Unit := do
  let start := Normalize.whole (utf16 first)
  match HtmlOpener.opener start, HtmlGap.full start with
  | true, some s => for chunks in streams do emit first (.htmlGap s) chunks
  | _, _ => throw (IO.userError s!"Not an open block: {first}")

private def plain (first : String) (streams : List (List String)) : IO Unit := do
  unless Plain.line unicode (utf16 first) do throw (IO.userError s!"Not a plain line: {first}")
  for chunks in streams do
    emit first (.plain (Plain.full (utf16 first))) chunks

private def ascii (first : String) (streams : List (List String)) : IO Unit := do
  unless Tilde.valid (utf16 first) do throw (IO.userError s!"Not an ASCII line: {first}")
  for chunks in streams do
    emit first (.ascii (utf16 first) (Tilde.cursor (utf16 first))) chunks

/-- One paragraph with one text token, by either of the two laws. -/
private def isLine (src : Text) : Bool := Plain.line unicode src || Tilde.valid src

private def heading (marker text : String) (streams : List (List String)) : IO Unit := do
  unless Heading.title unicode (utf16 marker) (utf16 text) do
    throw (IO.userError s!"Not a plain heading: {marker}{text}")
  for chunks in streams do
    emit (marker ++ text) (.heading (utf16 marker)
      (Heading.full (utf16 marker) (utf16 text))) chunks

/-- Some split into a marker and a text is a plain heading. -/
private def isHeading (src : Text) : Bool :=
  (List.range (src.length + 1)).any fun i => Heading.title unicode (src.take i) (src.drop i)

/-- The premises of the grammar laws on complete bodies. -/
private def law (kind first : String) (rows : List (String × Bool)) : IO Unit :=
  IO.println (Json.mkObj [("law", toJson kind), ("first", toJson first), ("bodies",
    Json.arr (rows.map fun (body, isOpen) => Json.arr #[toJson body, toJson isOpen]).toArray)]).compress

def main : IO Unit := do
  let fenceBodies := (sequences ["`", "```", " ", "    ", "\t", "\n", "x", "~"] 4).map String.join
  law "code" "```js\n" (fenceBodies.map fun b => (b, !FenceEnd.closes 96 3 (utf16 b)))
  let tildeBodies := (sequences ["~", "~~~~", "   ", "\t", "\n", "x", "`"] 4).map String.join
  law "code" "~~~~a`b\n" (tildeBodies.map fun b => (b, !FenceEnd.closes 126 4 (utf16 b)))
  for first in ["<pre>", "<SCRIPT\n", "  <style a='b'>", "<textarea\t"] do
    let bodies := (sequences ["</", "script>", "PRE>", "style", ">", " \t", "\n", "x"] 4).map String.join
    law "html" first (bodies.map fun b => (b, RawHtml.isOpen (utf16 (first ++ b))))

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
    law "html" first (bodies.map fun b => (b, gapOpen (utf16 (first ++ b))))
  -- Tags in pieces. Most of these are no block at all.
  for first in ["<", "<a", "</", "  <", "    <"] do
    let pieces := ["a", "div", "pre", " ", "k", "='>'", "=", "\"", "/", ">", "\n"]
    let tags := (sequences pieces 3).map String.join
    law "html" first (tags.flatMap fun b => ["", "\nx", ">\nx"].map fun after =>
      let body := b ++ after
      (body, gapOpen (utf16 (first ++ body)) ||
        -- The law of raw HTML covers <pre>. An unfinished name is no opening for it.
        ((first == "<" || first == "  <") && ["pre ", "pre\n", "pre>"].any (fun p => body.startsWith p) &&
          RawHtml.isOpen (utf16 (first ++ body)))))
  for first in ["<", "</"] do
    let bodies := HtmlOpener.blockNames.flatMap fun name =>
      [">x", " x", "\tx", "/>x", "\nx", "z>x", "-x", "", "/x"].flatMap fun after =>
        [string name ++ after, (string name).toUpper ++ after]
    law "html" first (bodies.map fun b => (b, gapOpen (utf16 (first ++ b))))
  for first in gapOpeners do
    htmlGap first (sequences ["\n", "\r", " ", " \t\n", "x", "</div>", "\u00a0"] 4)

  let pieces := ["a", "W", "ww", ".", " ", "1", ",", "(", "**", "~~", "`", "_", "é", "猫", "𝒳", "\u0301",
    "٣", "？", "\n", "\t", "<", "&", "@"]
  for first in ["", "a ", "wW", "x **"] do
    let texts := (sequences pieces 3).map String.join
    law "paragraph" first (texts.map fun b => (b, isLine (utf16 (first ++ b))))
  let texts := (sequences ["a", " ", "*", "**", "~~", "`", ".", "1"] 4).map String.join
  law "paragraph" "z" (texts.map fun b => (b, isLine (utf16 ("z" ++ b))))
  for first in ["w", "a wWw", "𝒳é", "Total **", "x ~~3 ", "k `", "猫 *"] do
    plain first (sequences ["w", "WW", ".", " ", "x？", "**", "𝒳\u0301", "\n", "\r"] 3)

  let pieces := ["#", " ", "\t", "\u000b", "\u00a0", "a", "W", "www", ".", "1", ",", "*", "`", "é", "𝒳",
    "\u0301", "\n", "\u2028"]
  for first in ["#", "# ", "###### a", "##\tb ", "####### ", " # c"] do
    let texts := (sequences pieces 3).map String.join
    law "heading" first (texts.map fun b => (b, isHeading (utf16 (first ++ b))))
  for (marker, text) in [("# ", "w"), ("###### ", "a wWw"), ("##\t \u000b", "𝒳é"), ("### ", "Two 1")] do
    heading marker text (sequences ["w", ".", " ", "  ", "x？ ", "#", "𝒳\u0301", "\n", "\r"] 4)

  let pieces := ["a", "7", " ", "~", "_", "&", "/", "-", ".", "www", ";", "amp"]
  for first in ["a", "b ~c", "d_"] do
    let texts := (sequences pieces 4).map String.join
    law "paragraph" first (texts.map fun b => (b, isLine (utf16 (first ++ b))))
  for first in ["a_b", "to ~5", "c &", "x/w", "e ~"] do
    ascii first (sequences ["~", "_", " ", "w", "ww", ".", "&", "~~", "é", "\n", "\r"] 3)
