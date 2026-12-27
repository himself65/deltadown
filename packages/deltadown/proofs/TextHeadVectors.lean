import Lean
import Incremental.TextHead

open Lean Incremental.TextHead

private def bmp (s : String) := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) := String.ofList (xs.map fun c => Char.ofNat c.toNat)

private def literal (src : String) (escaped := some false) : Span :=
  .text ⟨bmp src, bmp src, escaped⟩

private def atom (kind src : String) : Span := .atom kind (bmp src)
private def entity : Span := .text ⟨bmp "&#65;", bmp "A", some false⟩

private def span : Span → Json
  | .text t => Json.mkObj ([
      ("type", toJson "text"), ("raw", toJson (str t.raw)), ("text", toJson (str t.text))] ++
      t.escaped.toList.map fun flag => ("escaped", toJson flag))
  | .atom k src => Json.mkObj [("type", toJson k), ("raw", toJson (str src))]

-- The last visible word follows an ASCII space or soft LF in these fixtures.
-- Each supplied suffix includes the old word, so the cut is checked separately.
-- Indentation belongs to the raw of the paragraph only. The model runs on the
-- text without it, and pad puts it back into the source.
private def emit (fixed old : String) (flag : Option Bool)
    (writes : List (List Span)) (pad := "") : IO Unit := do
  let source := fun (s : String) => s.replace "\n" ("\n" ++ pad)
  let mut state : State := ⟨[], bmp old, flag⟩
  let mut steps := #[]
  for pieces in writes do
    let word := (state.pending.reverse.takeWhile (fun u => u != 32 && u != 10)).reverse
    let s := advance state (state.pending.length - word.length)
    let src := pieces.flatMap Span.raw
    unless s.pending == word && !word.isEmpty && !s.head.isEmpty && word.isPrefixOf src do
      throw (IO.userError "invalid word boundary")
    let delta := src.drop word.length
    let joined := resume s (coalesce pieces)
    unless joined.flatMap Span.raw == s.source ++ delta &&
        joined == coalesce (.text ⟨s.head, s.head, s.escaped⟩ :: pieces) do
      throw (IO.userError "invalid suffix replay")
    steps := steps.push (Json.mkObj [("chunk", toJson (source (str delta))),
      ("units", toJson src.length), ("spans", toJson (joined.map span))])
    state := match joined with
      | [.text _] => { s with pending := src }
      | _ => match joined.getLast? with
        | some (.text last) => ⟨[], last.raw, last.escaped⟩
        | _ => ⟨[], [], none⟩
  IO.println (Json.mkObj [("first", toJson (source (fixed ++ old))), ("steps", toJson steps)]).compress

def main : IO Unit := do
  for pad in ["", " ", "  ", "   "] do
    emit "" ("{\n\"user_id\": 123,\n\"age\": 1") (some false)
      [[literal ("12,\n\"next_id\": 2")],
       [literal ("2,\n\"last_id\": 3")],
       [literal "34,", literal ("\n\"end_id\": 5\n}")]] pad
    emit "**Bold**" (" user_id\nfirst") (some false)
      [[literal "first_name next"], [literal "next_name ", entity]] pad
  for fixed in ["**Bold**", "**First** x_y\n**Bold**"] do
    emit fixed " user_id last" (some false)
      [[literal "last\n", atom "strong" "**Next**", literal " a_b more"],
       [literal "more\n", atom "strong" "**End**", literal " first_id end"],
       [literal "end_here"]]
    emit fixed " user_id next_url" (some false) [[atom "link" "next_url@xyz.com"]]
    emit fixed " user_id www" (some false) [[atom "link" "www.example.com"]]
    emit fixed " names [x]" (some false) [[literal "[x] foo_bar" none]]
  for label in ["x", "Key 1", "a-b"] do
    emit "" ("[" ++ label ++ "] hi me") none
      [[literal "me again_name"], [literal "again_name ", entity]]
