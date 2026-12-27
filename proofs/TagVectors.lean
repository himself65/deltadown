import Lean
import Incremental.Tag

open Lean Incremental.Tag

-- Fixtures use only BMP scalars, with plain double-quoted attributes.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def emit (name : String) (allow : List String) (fields : Fields)
    (chunks : List String) : IO Unit := do
  let attrs := fields.map (fun (k, v) => " " ++ k ++ "=\"" ++ v ++ "\"")
  let opening := "<" ++ name ++ String.join attrs ++ ">"
  let closing := bmp ("</" ++ name ++ ">")
  let accepted := Json.mkObj ((project allow fields).map fun (k, v) => (k, toJson v))
  let mut src := []
  let mut cut := Incremental.Tag.split closing []
  let mut steps := #[]
  for chunk in "" :: chunks do
    src := src ++ bmp chunk
    cut := push closing cut (bmp chunk)
    unless cut == Incremental.Tag.split closing src do throw (IO.userError chunk)
    let raw := cut.raw (bmp opening) closing
    unless raw ++ cut.rest.getD [] == bmp opening ++ src do throw (IO.userError name)
    steps := steps.push (Json.mkObj [
      ("raw", toJson (str raw)), ("text", toJson (str cut.text)),
      ("done", toJson cut.rest.isSome), ("attributes", accepted)])
  IO.println (Json.mkObj [
    ("chunks", toJson (opening :: chunks)), ("name", toJson name),
    ("steps", toJson steps)]).compress

def main : IO Unit := do
  for (name, allowed, attrs) in [
      ("stock", [], []),
      ("reference", ["url", "href"], [("url", "https://example.org/a"), ("extra", "drop")]),
      ("reference", ["url", "href"], [("href", "/local"), ("other", "drop"),
        ("url", "https://example.org/b")])] do
    let close := "</" ++ name ++ ">"
    emit name allowed attrs [close, "after", close]
    emit name allowed attrs ["示例", " **plain**", " [x](y)", close ++ " tail", " later"]
    emit name allowed attrs ["X</", "wrong>", " Y", close, " after"]
    emit name allowed attrs ["A", "B", "</"]
    for i in [1:close.length] do
      emit name allowed attrs ["ABC" ++ (close.take i).toString,
        (close.drop i).toString ++ " tail", close]
  emit "stock" [] [] ["XYZ", "</stock> and <reference href=\"/next\">", "Y</reference>"]
  emit "reference" ["url", "href"] [("href", "/a"), ("extra", "omit")]
    ["Source", "</reference>", "<stock>XYZ</stock>"]
  emit "stock" [] [] ["ABC", "</sto", "r", ">", "</st", "ock>"]
  emit "reference" ["url", "href"] [("href", "/a")]
    ["X<", "/", "re", "f", " </", "reference", "> tail"]
