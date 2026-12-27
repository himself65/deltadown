import Lean
import Incremental.ProseBreak

open Lean Incremental.ProseBreak
open Incremental.Continuation (Text view)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def string (t : Text) := String.ofList (t.map fun u => Char.ofNat u.toNat)
private def letter (u : UInt16) : Bool :=
  (65 <= u && u <= 90) || (97 <= u && u <= 122) || [0x7532, 0x00c9].contains u

private def span (t : Token) : Json :=
  let kind := match t with | .text _ => "text" | .br _ => "br"
  Json.mkObj [("type", toJson kind), ("raw", toJson (string t.raw))]

private def emit (fixed initial : String) (chunks : List String) : IO Unit := do
  let mut prior := view (bmp initial)
  let mut steps := #[]
  for chunk in chunks do
    let more := bmp chunk
    let some next := Incremental.Continuation.write letter prior more
      | throw (IO.userError "Expected a letter-led continuation")
    let old := scan prior.text
    let fresh := scan (old.last ++ delta prior.raw more)
    let all := old.done ++ tokens fresh
    unless all == tokens (scan next.text) && all.flatMap Token.raw == next.text do
      throw (IO.userError "Inconsistent break ownership")
    steps := steps.push (Json.mkObj [
      ("chunk", toJson chunk), ("raw", toJson (fixed ++ string next.raw)),
      ("text", toJson (fixed ++ string next.text)), ("kept", toJson old.done.length),
      ("spans", toJson (all.map span))])
    prior := next
  IO.println (Json.mkObj [
    ("first", toJson (fixed ++ initial)), ("fixed", toJson fixed), ("steps", toJson steps)]).compress

def main : IO Unit := do
  for (fixed, initial) in [("", "One"), ("A **plan**", " currently"), ("A **plan**", "  ")] do
    for pad in ["", " ", "  ", "    "] do
      -- Split both before and after the first LF. The last case can
      -- turn the entire pending string after a strong span into a break.
      for start in [[pad ++ "\nBeta"], [pad ++ "\n", "Beta"], [pad, "\n", "", "Beta"]] do
        emit fixed initial (start ++ [" today.", " ", " ", "\nGamma.", " \n甲",
          "  \nÉté\nDelta   \nEcho", "  \n", "End"])
