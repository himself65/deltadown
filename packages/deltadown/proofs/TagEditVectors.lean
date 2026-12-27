import Lean
import Incremental.TagEdit

open Lean Incremental.TagEdit
open Incremental.Tag (Text)

-- All fixture strings are BMP. The consumer runs the actual paragraph
-- parser on the masked input carried in the generic prior field.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def step (f : Frame) (s : Snapshot Text) : Json :=
  Json.mkObj [
    ("source", str (f.before ++ s.paragraph)), ("raw", str s.paragraph), ("masked", str s.prior),
    ("tag", Json.mkObj [
      ("type", "tag"), ("name", s.tag.name), ("raw", str s.tag.raw), ("text", str s.tag.text),
      ("done", s.tag.done), ("attributes", Json.mkObj (s.tag.fields.map fun (k, v) => (k, toJson v)))])]

private def emit (f : Frame) : IO Unit := do
  let mut s := full id f (bmp "report")
  let mut steps := #[step f s]
  for text in ["reports", "报告", "数据", "final report", "A", "", "report"] do
    let body := bmp text
    let input := f.input body
    s := replace f s input
    unless s = full id f body ∧ f.before ++ s.paragraph = input do
      throw (IO.userError (str input))
    steps := steps.push (step f s)
  IO.println (Json.arr steps).compress

def main : IO Unit := do
  for before in ["", "Intro\n\n", "Intro\r\n\r\n"] do
    for lead in ["See ", "Use `alpha` in ", "参考 `a` 和 `b` 来源 "] do
      let frame : Frame :=
        ⟨bmp before, bmp lead, bmp "<miq0>", bmp "<ref>", bmp "/ref>", "ref", []⟩
      emit frame
      emit { frame with
        opening := bmp "<reference url=\"x\">"
        name := "reference"
        afterLt := bmp "/reference>"
        fields := [("url", "x")] }
