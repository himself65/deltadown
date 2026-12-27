import Lean
import Incremental.QuoteLines

open Lean Incremental.QuoteLines

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def string (t : Text) := String.ofList (t.map fun u => Char.ofNat u.toNat)

-- The executable child records the units it received. The TS consumer
-- compares the actual nested tokens against Marked on those same units.
private def emit (chunks : List String) (reject : Option String := none)
    (retain := "") : IO Unit := do
  let mut state : Incremental.QuoteLines.Quote UInt16 := ⟨[], [], .first, []⟩
  let mut steps := #[]
  let advance := fun (_ : Text) (seen delta : Text) => seen ++ delta
  for chunk in chunks do
    let more := bmp chunk
    let some next := write advance state more
      | throw (IO.userError "Expected an explicit quote continuation")
    unless some next = full id (state.raw ++ more) do
      throw (IO.userError "Child input disagrees with full projection")
    steps := steps.push (Json.mkObj [
      ("chunk", toJson chunk), ("raw", toJson (string next.raw)),
      ("text", toJson (string next.text)),
      ("delta", toJson (string (next.tokens.drop state.tokens.length)))])
    state := next
  if let some last := reject then
    unless (write advance state (bmp last)).isNone &&
        (full id (state.raw ++ bmp last)).isNone do
      throw (IO.userError "Expected the quote guard to reject")
  IO.println (Json.mkObj [("steps", toJson steps), ("retain", toJson retain),
    ("reject", toJson reject)]).compress

def main : IO Unit := do
  for first in [">", "> ", ">Alpha", "> Alpha"] do
    emit [first, "\n", ">", " ", " ", "Beta", "\n>", "\n", ">", " ", "\n"]
    emit [first, "\n>One\n> Two  ", "\n>Three", "\n>   ", "\n> Écho", "\n>甲"]
    emit [first, "\n>", " ", "-", "--", "\n>", " ", "next"]
    emit [first, "\n", "> ", "*one", "\n>", "two*", "\n>", "", "\n> `three`"]
  emit ["> Alpha", "\n>\n> Beta", " tail", "\n", ">", " Gamma"] none "paragraph"
  emit ["> - first", "\n> - second", " tail", "\n>", " - third", "\n"] none "item"
  emit ["> 1. one", "\n> 2.", " two", "\n>    - sub", "\n>\n> 3. end"]
  emit ["> # Title", "\n>", "\n>     code", "\n>     ", "more", "\n>"]
  emit ["> ```js", "\n> const n = 1", "\n>", " ``", "`", "\n>\n> next"]
  emit ["> |a|b|", "\n> |-", "|-:|", "\n> |1|2|", "\n> |3", "|4|", "\n"]
  emit ["> Alpha", "\n>\n> See [id]", " or <b>", "x</b> <a hr", "ef=\"u\">", "\n> www.a.io"]
  emit ["> Alpha", "\n>> nested", " text", "\n>", " > more", "\n> lazy", "\n>\n>", ">", " > deep"]
  for next in ["lazy", " ---", "\nOutside", " > indent", ">\tTabbed", "> X\u2028Y",
      "> X\u2029Y"] do
    emit ["> Start", " text", "\n"] (some next)
    emit ["> Start", "\n> More"] (some ("\n" ++ next))
