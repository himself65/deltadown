import Lean
import Incremental

/-! Emit actual computed states of the proved transition functions. The rich span scanner
implements a small subset of ASCII markup. A single unpadded literal cell makes 'id' an
observable row parser. JSON arrays preserve split UTF-16 surrogate pairs. -/

open Lean Incremental
abbrev Text := List UInt16

private def splits : Text → List (List Text)
  | [] => [[]]
  | u :: rest => (splits rest).flatMap fun parts =>
    match parts with
    | [] => [[[u]]]
    | part :: more => [[u] :: parts, (u :: part) :: more]

private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

private def vector (chunks : List Text) : Json := Id.run do
  let mut table := Stream.wholeTable id [] []
  let mut fence := Fence.parseOpen [] []
  let mut steps := #[]
  for chunk in chunks do
    let delta := Normalize.write ⟨[], table.previousCR⟩ chunk
    table := Stream.write id table chunk
    fence := Fence.write fence delta.text
    let raw := table.table.raw.map (fun c => c.getD Normalize.lf)
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("raw", units raw),
      ("rows", toJson (table.table.rows.map units)), ("code", units fence.text)])
  return Json.arr steps

private def listVector (chunks : List Text) : Json := Id.run do
  let mut state := ListTail.full [45, 32, 65] -- "- A"
  let mut steps := #[]
  for chunk in chunks do
    state := ListTail.write state chunk
    let (raw, spacer) := ListTail.visible state
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("raw", units raw), ("spacer", units (spacer.getD []))])
  return Json.mkObj [("list", Json.arr steps)]

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

-- Each body ends at its first full run. The last write either supplies
-- an exact provisional closing line or hands control back to Marked.
private def guardVector (width : Nat) (chunks : List Text) : Json := Id.run do
  let mut state := some (Fence.whole 126 [] [])
  let mut steps := #[]
  for chunk in chunks do
    let pos := chunk.length - width
    let direct := state.bind fun s =>
      Closing.candidate 126 width s (chunk.take pos) (chunk.drop pos)
    state := state.bind fun s => Fence.guardedWrite 126 width s chunk
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("width", toJson width), ("accepted", toJson state.isSome),
      ("direct", toJson direct.isSome),
      ("run", toJson (state.map (·.count))), ("code", toJson (state.map (units ·.token.text)))])
  return Json.mkObj [("guard", Json.arr steps)]

-- The split is a candidate index from the caller. Both sides are checked
-- by exactClose, including the two units between the code and its sibling.
private def closingVector (marker : UInt16) (width : Nat) (info body delta : Text) : IO Json := do
  let some s := Fence.directOpen marker width info body
    | throw (IO.userError "Expected direct fence open")
  let chunk := delta ++ List.replicate width marker ++ bmp "\n\nNext"
  let some out := Fence.exactClose marker width (fun u => [9, 10, 11, 12, 13, 32].contains u)
      s chunk delta.length
    | throw (IO.userError "Expected exact fence close")
  return Json.mkObj [("closing", Json.mkObj [
    ("first", units s.token.raw), ("visible", units s.token.text), ("chunk", units chunk),
    ("raw", units out.raw), ("text", units out.text), ("rest", units out.rest)])]

-- A fixture lexer recognizes a fixed sequence of formatted spans and
-- treats the rest as a single text token. The live suffix starts with
-- space or comma, so it cannot itself match the fixed prefix.
private def fixtureInline (spans : List Text) (src : Text) : List Text :=
  let fixed := spans.flatten
  if fixed.isPrefixOf src then
    let tail := src.drop fixed.length
    if tail.isEmpty then spans else spans ++ [tail]
  else [src]

private def paragraphVector (spans : List String) (tail : String)
    (parts : List Text) (ending : Text) : IO Json := do
  let fixed := (spans.map bmp).flatten
  let lexInline := fixtureInline (spans.map bmp)
  let mut before := #[]
  let mut source : Text := []
  for part in (fixed ++ bmp tail) :: parts.dropLast do
    source := source ++ part
    before := before.push (Json.mkObj [
      ("chunk", units part), ("spans", toJson ((lexInline source).map units))])
  let committed := (lexInline source).take (lexInline fixed).length
  let pending := bmp tail ++ parts.dropLast.flatten
  let chunk := parts.getLast?.getD [] ++ ending
  let some (raw, tokens, rest) := Paragraph.close
      (fun u => [9, 10, 11, 12, 13, 32].contains u) lexInline
      committed source pending (Normalize.whole chunk)
    | throw (IO.userError "Expected paragraph completion")
  return Json.mkObj [("paragraph", Json.mkObj [
    ("before", Json.arr before), ("chunk", units chunk),
    ("raw", units raw), ("spans", toJson (tokens.map units)), ("rest", units rest)])]

private def richVector (chunks : List Text) : Json := Id.run do
  let mut steps := #[]
  let mut src : Text := []
  for chunk in chunks do
    src := src ++ chunk
    let spans := (Rich.Simple.parse src).map (fun ts => ts.map (fun t =>
      Json.mkObj [("type", toJson t.kind), ("raw", units t.raw)]))
    steps := steps.push (Json.mkObj [("chunk", units chunk), ("spans", toJson spans)])
  return Json.mkObj [("rich", Json.arr steps)]

-- The fixture provides the current binding of [x] independently of the
-- projection. A second definition leaves the first destination in force.
private def projectX (href : Option String) (input : Text) : Text × Option String :=
  (input, if input == bmp "See [x]" then href else none)

private def rebindVector (isQuote : Bool) (word : String) : IO Json := do
  let plain := bmp "Stable text"
  let link := bmp "See [x]"
  let first := if isQuote then bmp "> " ++ link else link
  let child : Rebind.Forest Unit := .cons ⟨link, link⟩ () .nil .nil
  let dependent := if isQuote then Rebind.Forest.cons ⟨first, []⟩ () child .nil else child
  let stable := Rebind.Forest.cons ⟨plain, plain⟩ () .nil
    (.cons ⟨[10, 10], []⟩ () .nil dependent)
  let complete := some ("/" ++ word)
  let writes : List (Text × Option String) := [
    (plain ++ [10, 10] ++ first ++ bmp "\n\n[x]", none), (bmp ": ", none),
    (bmp "/", some "/"), (bmp word, complete), ([10, 10], complete),
    (bmp "[x]: /other", complete)]
  let mut old : Option String := none
  let mut cached := Rebind.resolve projectX old stable
  let mut steps := #[]
  for (chunk, dict) in writes do
    cached := Rebind.rebind projectX old dict cached
    old := dict
    let .cons _ (unchanged, _) _ (.cons _ _ _ (.cons _ value children _)) := cached
      | throw (IO.userError "Expected a stable prefix with two blocks")
    let href := match children with
      | .nil => value.2
      | .cons _ inner _ _ => inner.2
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("plain", units unchanged),
      ("quote", toJson isQuote), ("href", toJson href)])
  return Json.mkObj [("rebind", Json.arr steps)]

def main : IO Unit := do
  let inputs : List Text := [
    [65, 13, 10, 66, 67, 10, 68, 13],
    [0xd83d, 0xde03, 13, 0x4e00, 13, 10, 0x4e8c],
    [88, 10, 89, 13, 90, 13, 10]]
  for xs in inputs do
    for chunks in splits xs do
      IO.println (vector ([] :: chunks.flatMap (fun c => [c, []]))).compress
  let guards : List (Nat × Text) := [
    (3, bmp "~A~~\n~~~"), (4, bmp "~~~\n~~~~"), (3, bmp "~~\n\n ~~~"),
    (3, [0xd83d, 0xde03] ++ bmp "~\n~~~")]
  for (width, body) in guards do
    for chunks in splits body do
      IO.println (guardVector width chunks).compress
  for marker in [96, 126] do
    for width in [3, 4] do
      let run := List.replicate (width - 1) marker
      let short := run ++ [10]
      let bodies : List (Text × Text) := [
        ([], []), (bmp "a\n", []), ([10], [10]), (bmp "a", [10]),
        ([10, 10], bmp "b\n"), ([0xd83d], [0xde03, 10]), (short, []), ([10], short),
        (run, bmp "x\n")]
      for info in [[], bmp " ts "] do
        for (body, delta) in bodies do
          IO.println (← closingVector marker width info body delta).compress
  for chunks in splits [32, 32, 66, 32, 0x4e00, 32, 32, 32] do
    IO.println (listVector ([] :: chunks.flatMap (fun c => [c, []]))).compress
  let formats := [
    (["Read ", "**one**"], " and "), (["Use ", "_one_", " and ", "`two`"], ", "),
    (["See ", "[one](/a)"], " for "), (["留 ", "~~一~~"], " 及 ")]
  let bodies : List (Text × Text) := [
    (bmp "more", bmp "\n\nNext"),
    ([0x4e00, 32, 0xd83d, 0xde03], bmp "\r\n\r\n# Next")]
  for (spans, tail) in formats do
    for (body, ending) in bodies do
      for parts in splits body do
        IO.println (← paragraphVector spans tail parts ending).compress

  for span in ["*one*", "**ok**", "~~no~~", "`hi`", "[x](/a)"] do
    for parts in splits (bmp span) do
      IO.println (richVector (bmp "Read " :: parts ++ [bmp " ", bmp "and *ok*"])).compress
  for src in [
    "Read **two words** then *one* and ~~gone~~ with `code` or [some label](/a/1) today",
    "Use **one** and [foo](/a-b/2) here",
    "Try *a* and **nested *words* here**",
    "Try *one* then \\*two*",
    "Go **now** to <b>HTML</b>",
    "See `one` and www.example.org",
    "Read ~~one~~ then [no](https://example.org)",
    "Try *one* then **incomplete"] do
    IO.println (richVector [bmp src]).compress
    IO.println (richVector ((bmp src).map (fun u => [u]))).compress

  for isQuote in [false, true] do
    for word in ["one", "two"] do
      IO.println (← rebindVector isQuote word).compress
