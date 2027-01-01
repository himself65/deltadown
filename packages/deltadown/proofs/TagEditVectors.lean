import Lean
import Incremental.TagEdit
import Incremental.Edits

open Lean Incremental.TagEdit
open Incremental.Tag (Text)

-- All fixture strings are BMP. The consumer runs the actual paragraph
-- parser on the masked input carried in the generic prior field.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def step (f : Frame) (s : Snapshot Text) (checkedClose : Option Text) : Json :=
  Json.mkObj [
    ("checkedClose", toJson (checkedClose.map str)),
    ("source", str (f.before ++ s.paragraph)), ("raw", str s.paragraph), ("masked", str s.prior),
    ("tag", Json.mkObj [
      ("type", "tag"), ("name", s.tag.name), ("raw", str s.tag.raw), ("text", str s.tag.text),
      ("done", s.tag.done), ("attributes", Json.mkObj (s.tag.fields.map fun (k, v) => (k, toJson v)))])]

private def emit (f : Frame) (earlier : Array Json) : IO Unit := do
  let names := ["ref", "reference", "stock"].map bmp
  -- No fixture begins with a sign that needs Unicode classification.
  let unicode : Incremental.Plain.Unicode := ⟨fun _ => false, fun _ => false, fun _ => false⟩
  unless Incremental.Edits.tagged unicode names f.lead f.opening f.close do
    throw (IO.userError (str f.lead))
  let mut s := full id f (bmp "report")
  let mut steps := #[step f s none]
  -- The first successful edit establishes the closer for the next one.
  let mut checkedClose : Option Text := none
  for text in ["reports", "报告", "数据", "final report", "A", "", "report"] do
    let body := bmp text
    let input := f.input body
    let close := checkedClose.getD f.close
    unless Checked id f s close ∧ Incremental.Edits.literal body = true do
      throw (IO.userError (str input))
    s := replace f s input
    unless Checked id f s close ∧ s.tag.text = body ∧ f.before ++ s.paragraph = input do
      throw (IO.userError (str input))
    steps := steps.push (step f s checkedClose)
    checkedClose := some close
  IO.println (Json.mkObj [("earlier", Json.arr earlier), ("steps", Json.arr steps)]).compress

private def line (before lead : String) (pairs : List (String × String × String) := []) :
    IO Unit := do
  let mut raw := lead
  let mut masked := lead
  let mut earlier := #[]
  for (name, body, gap) in pairs do
    let token := s!"<{name}>{body}</{name}>"
    raw := raw ++ token ++ gap
    masked := masked ++ s!"<miq{earlier.size}>" ++ gap
    earlier := earlier.push (Json.mkObj [
      ("type", "tag"), ("name", name), ("raw", token), ("text", body),
      ("attributes", Json.mkObj []), ("done", true)])
  let frame : Frame :=
    ⟨bmp before, bmp raw, bmp masked, bmp s!"<miq{earlier.size}>", bmp "<ref>", bmp "/ref>", "ref", []⟩
  emit frame earlier
  emit { frame with
    opening := bmp "<reference url=\"x\">"
    name := "reference"
    afterLt := bmp "/reference>"
    fields := [("url", "x")] } earlier

def main : IO Unit := do
  for before in ["", "Intro\n\n", "Intro\r\n\r\n"] do
    for lead in ["See ", "Use `alpha` in ", "参考 `a` 和 `b` 来源 "] do
      line before lead
    line before "观察 " [("stock", "ABC", " ")]
    line before "" [("stock", "ABC", ""), ("stock", "XYZ", "")]
    line before "See " [("ref", "甲", " and "), ("stock", "乙", " ")]
