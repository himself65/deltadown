import Lean
import Incremental.Label

open Lean Incremental.Label

-- These examples use BMP scalars only. The word predicate recognizes the
-- ASCII alphanumerics and a small set of additional fixture characters.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) := String.ofList (xs.map (fun u => Char.ofNat u.toNat))
private def word (xs : Text) := xs.all fun u =>
  (48 <= u && u <= 57) || (65 <= u && u <= 90) || (97 <= u && u <= 122) ||
    (bmp "é阅读한국").contains u

-- Keep the inline job as raw text. JS checks its result against Marked.
private def job (xs : Text) := [xs]
private def step (line pending rest : Text) : Json := Json.mkObj [
  ("line", toJson (str line)), ("pending", toJson (str pending)), ("rest", toJson (str rest))]

private def emit (label first : String) (chunks : List String) (last : String) : IO Unit := do
  let src := bmp ("**" ++ label ++ "**" ++ first)
  let some c := parse word src | throw (IO.userError ("Rejected label " ++ label))
  let initial := direct word job raw (fun _ jobs => jobs) (fun _ => []) src
  unless initial == [raw c.body, c.pending] do
    throw (IO.userError "Initial label did not preserve the pending job")
  let mut pending := c.pending
  let mut steps := #[step src pending []]
  for chunk in chunks do
    pending := pending ++ bmp chunk
    steps := steps.push (step (raw c.body ++ pending) pending [])
  let chunk := bmp (last ++ "\n\nNext")
  let close := Incremental.Paragraph.close (fun u => u == 32 || u == 10) job
    [raw c.body] (raw c.body ++ pending) pending chunk
  let some (line, [fixed, tail], rest) := close | throw (IO.userError "Label close failed")
  steps := steps.push (step line tail rest)
  IO.println (Json.mkObj [("body", toJson (str c.body)), ("raw", toJson (str fixed)),
    ("steps", toJson steps)]).compress

def main : IO Unit := do
  for name in ["A", "Next 2", "2026", "阅读", "Café", "한국"] do
    for colon in ["", ":", "："] do
      let label := name ++ colon
      emit label " " ["plain", " *more*", " details"] "!"
      emit label " [ref" ["](/map", " \"Map\")", " and `x`"] " "
      emit label " www." ["example", ".com", " **more** "] ""
  for line in ["**Key**", "**Key**. tail", "***Key*** tail", "**Key**tail", "**A  B** go",
      "**Key :** tail", "**Key::** tail", "**A-B** tail", "**Key**\tx", "**Key** x",
      "**Key** <em>x", "**Key** word\nnext", "> **Key** go", "** Key** go", "**Key ** go",
      "**A*B** go", "**:** x", "**A**: x"] do
    unless (parse word (bmp line)).isNone do
      throw (IO.userError ("Unexpectedly accepted " ++ line))
    IO.println (Json.mkObj [("rejected", toJson line)]).compress
