import Lean
import Incremental.DefinitionRun

open Lean Incremental.DefinitionRun
open Incremental.Affected (Dict Target)
open Incremental.Checkpoint (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) := String.ofList (xs.map fun u => Char.ofNat u.toNat)
private def link (tag href : String) (title : Option String := none) : Text × Target :=
  (bmp tag, ⟨bmp href, title.map bmp⟩)

private def item (raw tag href : String) (title : Option String := none) : Block :=
  ⟨bmp raw, some (link tag href title)⟩

private def bindings (d : Dict) : Json :=
  toJson (d.map fun (k, v) => Json.mkObj [
    ("tag", toJson (str k)), ("href", toJson (str v.href)), ("title", toJson (v.title.map str))])

-- Each step describes the fresh definitions in the live suffix. The
-- older paragraph or definition, if present, is saved by a setup write.
private def emit (defs : List Block) (rest : String) (steps : List (String × Dict))
    (prior := "") (old : Dict := []) : IO Unit := do
  let blocks := if rest.isEmpty then defs else defs ++ [⟨bmp rest, none⟩]
  let src := blocks.flatMap Block.raw
  let (saved, live) := scan blocks src
  let links := seed old saved
  let changes := steps.map fun (append, suffix) => Json.mkObj [
    ("append", toJson append), ("links", bindings (suffix.foldl insertFirst links))]
  IO.println (Json.mkObj [
    ("prior", toJson prior), ("start", toJson (str src)),
    ("raws", toJson (defs.map fun d => str d.raw)), ("defs", bindings (defs.filterMap Block.binding)),
    ("initial", bindings (seed old defs)), ("count", toJson saved.length),
    ("live", toJson (str live)), ("steps", toJson changes)]).compress

def main : IO Unit := do
  let a := item "[a]: /one\n" "a" "/one"
  let duplicate := item " [A]: /ignored\n" "a" "/ignored"
  let b := item "  [b]: </two> \"Guide\"\n" "b" "/two" (some "Guide")
  let steps : List (String × Dict) := [
    ("]: /last", [link "c" "/last"]),
    (" \"Title\"", [link "c" "/last" (some "Title")]),
    ("x", []), ("\n\n[c]: /back", [link "c" "/back"])]
  for indent in ["", " ", "  ", "   "] do
    for defs in [[a], [a, b], [a, duplicate, b]] do
      let rest := indent ++ "[c"
      emit defs rest steps
      emit defs rest steps "See [a], [b] and [c]\n\n"
      emit defs rest steps "[a]: /old 'First'\n" [link "a" "/old" (some "First")]
  -- A complete final definition is still live. Its value must not be
  -- seeded on the next write, even when it has a valid destination.
  emit [a, item "[c]: /live" "c" "/live"] "" [
    ("2", [link "c" "/live2"]), (" \"More\"", [link "c" "/live2" (some "More")]), ("x", [])]
  emit [a, duplicate] "[a" [("]: /also-ignored", [link "a" "/also-ignored"])]
  emit [item "[__proto__]: /one\n" "__proto__" "/one",
        item "[constructor]: /two\n" "constructor" "/two"] "[c" steps
  -- A failed guard stops the run even if later definitions are safe.
  for bad in [item "[x]: /tw\\*o\n" "x" "/tw*o", item "[x]: <one\\*>\n" "x" "one*"] do
    let after := [("]: /last", [bad, b].filterMap Block.binding ++ [link "c" "/last"])]
    emit [bad, b] "[c" after
    emit [a, bad, b] "[c" after
  for (openChar, closeChar) in [("\"", "\""), ("'", "'"), ("(", ")")] do
    emit [a] ("  " ++ openChar ++ "unfinished") [
      (closeChar, [link "a" "/one" (some "unfinished")])]
  for indent in ["    ", "\t"] do
    emit [a] (indent ++ "[b") [("]: /code", [link "a" "/one"])]
