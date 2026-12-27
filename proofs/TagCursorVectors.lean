import Lean
import Incremental.TagCursor

open Lean Incremental.TagCursor
open Incremental.Tag (Text)

-- BMP fixture text. The caller identifies openings after the last completed tag.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def step (chunk : String) (s : Cursor) (direct : Bool) : Json :=
  Json.mkObj [
    ("chunk", chunk), ("direct", direct), ("raw", str s.current.raw),
    ("text", str s.current.text), ("held", str s.cut.held), ("done", s.cut.rest.isSome),
    ("completed", toJson (s.completed.map fun e => str e.raw))]

private def emit (prior : List Entry) (name : String) (chunks : List String) : IO Unit := do
  let gap := if prior.isEmpty then "See " else " text "
  let opening := if name == "stock" then "<stock>" else "<reference url=\"x\">"
  let closing := bmp ("</" ++ name ++ ">")
  let mut s := start prior (bmp gap) (bmp opening) closing (bmp "正文")
  let mut src := s.source
  let mut steps := #[step (str src) s false]
  for chunk in chunks do
    src := src ++ bmp chunk
    let before := s.cut.rest.isNone
    s := push s (bmp chunk)
    unless s.source = src do throw (IO.userError chunk)
    steps := steps.push (step chunk s (before && (s.cut.rest.getD []).isEmpty))
  unless s.cut.rest.isSome do throw (IO.userError name)
  -- Hand over any text after this closer to the next tag without making
  -- an identity claim about that text.
  let next := " <stock>C"
  s := beginNext (push s (bmp " ")) (bmp "<stock>") (bmp "</stock>") (bmp "C")
  src := src ++ bmp next
  unless s.source = src do throw (IO.userError next)
  steps := steps.push (step next s false)
  for chunk in ["D", "</st", "ock>"] do
    src := src ++ bmp chunk
    s := push s (bmp chunk)
    unless s.source = src do throw (IO.userError chunk)
    steps := steps.push (step chunk s true)
  IO.println (Json.mkObj [("steps", toJson steps)]).compress

def main : IO Unit := do
  let earlier : List Entry := [
    ⟨bmp "See ", bmp "<stock>A</stock>", bmp "A"⟩,
    ⟨bmp " ", bmp "<reference url=\"x\">B</reference>", bmp "B"⟩]
  for prior in [[], earlier] do
    for name in ["stock", "reference"] do
      let close := "</" ++ name ++ ">"
      for i in [1:close.length] do
        emit prior name ["甲", "乙", " 一", "文", (close.take i).toString, (close.drop i).toString]
      emit prior name (["a", " *b* ", "c"] ++ close.toList.map String.singleton)
      emit prior name ["甲", " body" ++ close]
      emit prior name ["乙", close ++ " and more"]
