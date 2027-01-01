import Lean
import Incremental.Marked.Recall

/-!
Reads streams from standard input and gives their chunks to `Recall.step`. For each write it prints
which path gives the least text to the block lexer, and how many units this is.

The first line has the classes of Unicode for the characters in the streams, see `Tables`, and the
answer to it are the names of all paths. Every other line is a stream: its chunks as lists of
UTF-16 units.
-/
open Lean Incremental Marked List

deriving instance FromJson for Tables

/-- A path of the stream, and how many units it gives to the block lexer if it takes this text. It
never gives less than `least`, which is known without a try. -/
structure Way where
  name : String
  path : Whole.Path Token Links
  units : Text → Whole.Cursor Token Links → Text → Nat
  least : Text → Whole.Cursor Token Links → Text → Nat := fun _ _ _ => 0

section
variable (t : Tables) (context : Context) (plain : context.column = none)

abbrev lawsOf := laws context plain t.sound Recall.fenced
abbrev cursorsOf (depth : Nat) := cursors t.sound Recall.fenced (Recall.memory t.sound) depth context plain

/-- What the lexer reads of a text behind a cut. The laws give the tokens of an open block, and of
simple blocks with blank lines between them. -/
def cost (src : Text) : Nat :=
  let p := lawsOf t context plain
  let found := ((Recall.memory t.sound).pieces context plain src).filter fun (pieces, ending) =>
    (Blocks.assemble _ p.parts p.lists p.blocks [] ending pieces).any (·.1 == src)
  let rest := match found.map (·.2) with
    | none => src
    | some (.stop ..) => []
    | some (.marked rest) => rest
    | some (.pending bullet _ last more) => Tasks.line bullet last ++ more
  if (Recall.block t.unicode rest).isSome || Blocks.pipeLine rest then 0 else rest.length

/-- The text below a blank line -/
def belowGap : Text → Text
  | 10 :: 10 :: rest => rest
  | _ => []

/-- A reader with its name, and how many units it gives to the lexer for this old and new text. -/
structure Reader where
  name : String
  read : Whole.Quick Token Links
  units : Text → Text → Nat

/-- The readers in the theorem. `inside` are the units of a stream in a quote or in an item. -/
def readers (depth : Nat) (inside : (context : Context) → context.column = none → Text → Text → Nat) :
    List Reader :=
  let g := grammarIn context plain t.sound Recall.fenced
  let p := lawsOf t context plain
  let c := cursorsOf t context plain depth
  let f := c.finders
  let cost := cost t context plain
  let list (old chunk : Text) := (c.restart old chunk).elim 0 fun r => (r.tail ++ chunk).length
  [⟨"afterCloser", Quick.afterCloser g p.parts f.ended, fun old chunk =>
      (f.ended old).elim 0 fun e => cost (belowGap (old.drop e.raw.length ++ chunk))⟩,
    ⟨"closeFence", Quick.closeFence g p.parts f.block f.start, fun old chunk =>
      (Recall.fenceHead old).elim 0 fun (_, width, _) =>
        cost (belowGap ((chunk.drop (f.start old chunk)).drop width))⟩,
    ⟨"growProse", Quick.growProse g p.parts f.texts, fun _ _ => 0⟩,
    ⟨"closeProse", Quick.closeProse g p.parts f.texts, fun old chunk =>
      (Paragraph.split BlockCuts.space (Quick.heldLF old ++ chunk)).elim 0 fun (_, rest) => cost rest⟩,
    ⟨"growTable", Quick.growTable g p.parts f.grid, fun _ _ => 0⟩,
    ⟨"closeTable", Quick.closeTable g p.parts f.grid, fun _ chunk =>
      (Paragraph.split BlockCuts.space chunk).elim 0 fun (_, rest) => cost rest⟩,
    ⟨"restTable", Quick.restTable g p.parts f.grid, fun old chunk =>
      (f.grid old).elim 0 fun table => (table.header ++ table.pending ++ chunk).length⟩] ++
  c.quoted.map (fun q => ⟨"growQuote", Lists.growQuote g p.lists q, fun old chunk =>
      match QuoteLines.scan .first old, QuoteLines.scan .first (old ++ chunk) with
      | some (_, before), some (_, text) =>
        inside { context with top := true, inQuote := true } plain before text
      | _, _ => 0⟩) ++
  c.inner.flatMap (fun q =>
    [⟨"growItem", Lists.growItem g p.lists c.rows q, fun old chunk => match c.rows old with
      | some ⟨_, [row], tail, _⟩ =>
        let more := (ItemBody.trim (tail.drop row.raw.length ++ chunk)).body
        let text := p.lists.text row.raw
        (ItemBody.project (LastItem.width row.raw) 0 more).elim 0 fun out =>
          inside { context with top := false } plain text (text ++ out)
      | _ => 0⟩,
    ⟨"nextItem", Lists.nextItem g p.lists c.rows q, fun old chunk => match c.rows old with
      | some ⟨_, _, _ :: 32 :: text, _⟩ =>
        -- The next marker and its line, and the line of the old item
        ((text ++ chunk).dropWhile (· != 10)).length - 1 + inside { context with top := false } plain
          (text.takeWhile (· != 10)) ((text ++ chunk).takeWhile (· != 10))
      | _ => 0⟩]) ++
  [⟨"resumeList", Lists.resumeList g p.lists c.restart, list⟩,
    ⟨"simple", Blocks.simple g p.parts p.lists p.blocks c.pieces, fun old chunk => cost (old ++ chunk)⟩,
    ⟨"pipe", Blocks.pipe g, fun _ _ => 0⟩,
    ⟨"resumeTasks", Blocks.resumeTasks g p.lists c.restart, list⟩]

/-- All paths in the theorem -/
def paths (depth : Nat) (inside : (context : Context) → context.column = none → Text → Text → Nat) : List Way :=
  let g := grammarIn context plain t.sound Recall.fenced
  let cursors := cursorsOf t context plain depth
  let readers := readers t context plain depth inside
  let free (name : String) (append : Whole.Append) : Way :=
    { name, path := Whole.within append, units := fun _ _ _ => 0 }
  let all (_ : Text) (c : Whole.Cursor Token Links) (chunk : Text) := (c.text g ++ chunk).length
  let higher (src : Text) (c : Whole.Cursor Token Links) :=
    let whole := Whole.rewind g src c
    Whole.moveCuts g cursors.relinkable whole.live.count src whole
  [free "fence" Whole.fenceAppend, free "rawHtml" Whole.rawHtmlAppend, free "htmlGap" Whole.htmlGapAppend,
    free "plain" (Whole.plainAppend t.unicode.toUnicode), free "ascii" Whole.asciiAppend,
    free "heading" (Whole.headingAppend t.unicode.toUnicode)] ++
  readers.map (fun r =>
    { name := r.name, path := Whole.reading g r.read, units := fun _ c chunk => r.units (c.text g) chunk }) ++
  readers.map (fun r =>
    { name := "below", path := Whole.reading g (Quick.below r.read),
      units := fun _ c chunk => r.units ((c.text g).drop (Quick.blankLines (c.text g)).length) chunk }) ++
  [{ name := "tail", path := Whole.reading g (Whole.readTail g),
     units := fun _ c chunk => cost t context plain (c.text g ++ chunk) },
    { name := "again", path := Whole.again g, units := all, least := all },
    { name := "earlier", path := Whole.earlier g cursors.relinkable,
      units := fun src c chunk => all src (higher src c) chunk, least := all }]

/-- No path is missing here, and there is none without a proof. -/
theorem paths_all (depth : Nat) (inside : (context : Context) → context.column = none → Text → Text → Nat) :
    (paths t context plain depth inside).map (·.path) =
      Complete.paths (lawsOf t context plain) (cursorsOf t context plain depth) := by
  cases depth <;> rfl

end

/-- The first path that gives the least text to the lexer, and how much this is. Without a path the
whole text is read. -/
def cheapest (t : Tables) : Nat → (context : Context) → (plain : context.column = none) →
    Text → Whole.Cursor Token Links → Text → String × Nat
  | depth, context, plain, src, c, chunk =>
    let inside (context : Context) (plain : context.column = none) (old text : Text) : Nat :=
      match depth with
      | 0 => 0
      | depth + 1 =>
        let more := text.drop old.length
        let p := lawsOf t context plain
        let c := cursorsOf t context plain depth
        let s := Complete.step p c (Complete.start p c) (.append old none)
        if more.isEmpty then 0 else (cheapest t depth context plain old s.cache.2 more).2
    (paths t context plain depth inside).foldl (init := ("fresh", (src ++ chunk).length)) fun best way =>
      if best.2 ≤ way.least src c chunk || (way.path src c chunk).isNone then best else
        let units := way.units src c chunk
        if units < best.2 then (way.name, units) else best
termination_by depth => depth

/-- The cheapest path for each chunk. The whole text is read if an item draws on what all items
share, and in the write after that. -/
def answer (t : Tables) (depth : Nat) (chunks : List Text) : List (String × Nat) := Id.run do
  let mut s := Recall.start t.sound depth
  let mut rows := []
  for chunk in chunks do
    let input := Retry.input s chunk
    let next := Recall.step t.sound depth s (.append chunk none)
    rows := (
      if next.failed || s.failed then
        (if next.failed then "shared" else "retry", (Normalize.whole next.source).length)
      else if input.text.isEmpty then ("none", 0)
      else cheapest t depth {} rfl s.cache.1 s.cache.2 input.text) :: rows
    s := next
  return rows.reverse

def main : IO Unit := do
  let stdin ← IO.getStdin
  let first ← stdin.getLine
  let tables ← match Json.parse first >>= fromJson? (α := Tables) with
    | .ok t => pure t
    | .error e => throw (IO.userError e)
  let names := (paths tables {} rfl 1 fun _ _ _ _ => 0).map (·.name) ++ ["shared", "retry"]
  IO.println (toJson names.eraseDups).compress
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? (α := List (List Nat)) with
    | .error e => throw (IO.userError e)
    | .ok chunks =>
      IO.println (toJson (answer tables 50 (chunks.map (·.map Nat.toUInt16)))).compress
