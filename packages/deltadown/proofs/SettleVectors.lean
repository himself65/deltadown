import Lean
import Incremental.Quick

/-! Where the model cuts the paragraphs that the consumer reads with Marked. -/
open Lean Incremental

private abbrev Text := Settle.Text

private def unicode : Plain.Unicode where
  letter c := (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122) || "é猫𝒳".toList.any (·.toNat == c)
  mark c := c == 769
  number c := (48 ≤ c && c ≤ 57) || c == 1635

private def kind : String → Settle.Kind
  | "text" => .text | "em" => .em | "strong" => .strong | "del" => .del
  | "codespan" => .code | "escape" => .escape | "br" => .br | "html" => .html
  | "link" => .link | "image" => .image | _ => .other

private def units (json : Json) (key : String) : Except String Text := do
  return (← json.getObjValAs? (List Nat) key).map Nat.toUInt16

private partial def span (json : Json) : Except String Settle.Span := do
  return {
    kind := kind (← json.getObjValAs? String "kind"), raw := ← units json "raw"
    text := ← units json "text", href := ← units json "href", title := ← units json "title"
    autolink := ← json.getObjValAs? Bool "autolink", inside := ← json.getObjValAs? Bool "inside"
    children := ← (← json.getObjValAs? (List Json) "children").mapM span }

/-- Stock rows omit the three options. -/
private def rules (json : Json) : Except String Settle.Rules := do
  match (json.getObjVal? "rules").toOption with
  | none => return {}
  | some row =>
    let [cjk, doubleTilde, cjkUrlBoundary] ← fromJson? (α := List Bool) row
      | throw "expected three inline options"
    return ⟨cjk, doubleTilde, cjkUrlBoundary⟩

/-- For each line `{index, head, cut, raw, spans, rules?}`: whether this is prose, and the next cut. -/
partial def main : IO Unit := do
  let input ← IO.getStdin
  let output ← IO.getStdout
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let row := do
      let json ← Json.parse line
      let start : Settle.Place :=
        ⟨← json.getObjValAs? Nat "index", ← units json "head", ← json.getObjValAs? Nat "cut"⟩
      let spans ← (← json.getObjValAs? (List Json) "spans").mapM span
      let place := start.next unicode (← rules json) spans
      return toJson (Quick.prose unicode (← units json "raw"), [place.index, place.head.length,
        place.cut])
    match row with
    | .ok row => output.putStrLn row.compress
    | .error message => throw (IO.userError message)
