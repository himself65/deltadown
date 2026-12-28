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

/-- The two connected paths. A cursor of this type can only show open blocks. -/
private def paths : List (Path Unit Unit) := [Whole.fencePath, Whole.rawHtmlPath]

private def shown (c : Cursor Unit Unit) : Option (Text × Text) :=
  match c.live with
  | .closed _ => none
  | .fence _ _ _ s => some (s.token.raw, s.token.text)
  | .rawHtml s => some (s.raw, s.raw)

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

/-- The premises of the two grammar laws on complete bodies. -/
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
