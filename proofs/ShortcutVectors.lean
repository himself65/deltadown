import Lean
import Incremental.Shortcut

open Lean Incremental.Shortcut
open Incremental.Affected (Dict Target)
open Incremental.Rebind (Text)

private def bmp (s : String) := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) := String.ofList (xs.map fun c => Char.ofNat c.toNat)

private def literal (l : Incremental.Shortcut.Literal) := Json.mkObj ([
  ("type", toJson "text"), ("text", toJson (str l.text)), ("raw", toJson (str l.text))] ++
  l.escaped.toList.map fun flag => ("escaped", toJson flag))

private def span : Span → Json
  | .text t => literal t
  | .link raw href title child => Json.mkObj [
    ("type", toJson "link"), ("raw", toJson (str raw)), ("text", toJson (str child.text)),
    ("href", toJson (str href)), ("title", toJson (title.map str)),
    ("tokens", toJson [literal child])]

private def jobsFor (name : String) : List String :=
  let tag := "[" ++ name ++ "]"
  [tag ++ ": plain text", tag ++ ", answer", tag ++ "; extra ]", tag ++ ". 数字 23",
   tag ++ "!  details", tag ++ "? ", "[Stable], see " ++ name]

private def emit (name : String) : IO Unit := do
  let inputs := jobsFor name
  let some jobs := inputs.mapM (fun s => parse (bmp s)) | throw (IO.userError "bad shortcut")
  let some first := jobs.head? | throw (IO.userError "missing shortcut")
  let key := first.key
  let marker := "[" ++ str key ++ "]"
  let bind := fun (href : String) (title : Option String) =>
    (key, Target.mk (bmp href) (title.map bmp))
  let winner := bind "/final" none
  let writes : List (String × Dict) := [
    (String.intercalate "\n\n" inputs ++ "\n\n" ++ marker, []),
    (": /one", [bind "/one" none]), ("2", [bind "/one2" none]),
    (" \"\"", [bind "/one2" (some "")]), ("x", []),
    ("\n\n" ++ marker ++ ": <new path> \"Title\"", [bind "new path" (some "Title")]),
    ("x", []), ("\n\n" ++ marker ++ ": /final", [winner]),
    ("\n\n" ++ marker ++ ": /ignored", [winner, bind "/ignored" none])]
  let mut prior : Dict := []
  let mut cached := jobs.map fun j => reference j prior
  let mut steps := #[]
  for (chunk, fresh) in writes do
    cached := jobs.zipWith (fun j old => rebind j prior fresh old) cached
    unless cached == jobs.map (fun j => reference j fresh) do
      throw (IO.userError "Rebinding changed the reference result")
    steps := steps.push (Json.mkObj [
      ("chunk", toJson chunk), ("tokens", toJson (cached.map fun values => values.map span))])
    prior := fresh
  IO.println (Json.mkObj [("key", toJson (str key)), ("inputs", toJson inputs),
    ("steps", Json.arr steps)]).compress

def main : IO Unit := do
  for name in ["Label", "ABC123", "a-B 7", "No 1", "0", "WWW", "constructor", "A Z-4 C"] do
    emit name
  for (src, key) in [("[x  y], text", "x y"), ("[x--y], text", "x--y"),
      ("[x.1], text", "x.1"), ("[你好], text", "你好"), ("[x] plain", "x"),
      ("[x],next", "x"), ("[x]?[y]", "x"), ("[x](/url), text", "x"),
      ("[x], a\nb", "x"), ("[x], <b>", "x"), ("[x], [y]", "x"),
      ("[x], \\*", "x"), ("[x], `y`", "x"), ("[x], *y*", "x"), ("[x], _y_", "x"),
      ("[x], ~~y~~", "x"), ("[x], a@b.io", "x"), ("[x], &amp;", "x"),
      ("[x], https://a.b", "x"), ("[x], WwW.example.com", "x")] do
    unless (parse (bmp src)).isNone do throw (IO.userError "Accepted fallback")
    IO.println (Json.mkObj [("key", toJson key), ("reject", toJson src)]).compress
