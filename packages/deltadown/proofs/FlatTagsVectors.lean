import Lean
import Incremental.FlatTags

open Lean Incremental.TagMask Incremental.FlatTags

private def slotJson (t : Slot) : Json :=
  match t.payload with
  | .pending => Json.mkObj [("type", "text"), ("pending", true), ("raw", t.raw), ("text", t.raw)]
  | .tag name text done fields => Json.mkObj [
    ("type", "tag"), ("name", name), ("text", text), ("raw", t.raw), ("done", done),
    ("attributes", Json.mkObj (fields.map fun (k, v) => (k, toJson v)))]

private def token : View → Json
  | .word s => Json.mkObj [("type", "text"), ("raw", s), ("text", s), ("escaped", false)]
  | .html s => Json.mkObj [("type", "html"), ("raw", s), ("text", s),
      ("inLink", false), ("inRawBlock", false), ("block", false)]
  | .slot t => slotJson t
  | _ => Json.null

-- These examples contain only BMP characters and two letter-led prefixes.
private def unicode : Incremental.Plain.Unicode where
  letter c := c == '甲'.toNat || c == 'G'.toNat
  number _ := false
  mark _ := false

private def output (r : Run) : IO Unit := do
  let body := tree r
  let src := spell Slot.raw body
  let line := finalLine unicode (src.toList.map (·.val.toUInt16))
  let input := leaves (masked body)
  let result := direct r
  let slots := result.filterMap fun v => match v with
    | .slot t => some t
    | _ => none
  let lookup := fun key => slots.find? (fun t => t.marker == key)
  let expand := fun s : String => slots.foldl (fun str t => str.replace t.marker t.raw) s
  unless input.map (restore lookup expand) = result ∧ String.join (result.map raw) = src do
    throw (IO.userError src)
  IO.println (Json.mkObj [
    ("source", src), ("line", toJson line), ("masked", spell Slot.marker body),
    ("maskedTokens", toJson (input.map token)), ("tokens", toJson (result.map token))]).compress

private def stock (n : Nat) : Slot := ⟨n, "<stock>XYZ</stock>", .tag "stock" "XYZ" true []⟩

private def reference (n : Nat) (done : Bool) : Slot :=
  let text := "字**[x](y) & 2"
  let closing := if done then "</reference>" else "</ref"
  ⟨n, "<reference url='/doc'>" ++ text ++ closing, .tag "reference" text done [("url", "/doc")]⟩

def main : IO Unit := do
  for gap in ["", "甲 ", "Growth为"] do
    for tail in ["", "，结束", " next"] do
      output (.last gap (stock 0) tail)
      output (.last gap ⟨0, "<stock/>", .tag "stock" "" true []⟩ tail)
      output (.last gap (reference 0 true) tail)
      output (.more gap (stock 0) (.last "" (reference 1 true) tail))
      output (.more gap (stock 0) (.more " 和 " (stock 1) (.last "" (stock 2) tail)))
    for partialTag in [reference 0 false, ⟨0, "<st", .pending⟩,
        ⟨0, "<reference url='/doc", .pending⟩] do
      output (.last gap partialTag "")
      output (.more gap (stock 0) (.last "" { partialTag with index := 1 } ""))
