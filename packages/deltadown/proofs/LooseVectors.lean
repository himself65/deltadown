import Lean
import Incremental.Loose

open Lean Incremental.Tasks Incremental.Loose

private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

private def fieldsJson (f : Fields) : Json :=
  Json.mkObj [
    ("raw", units f.raw), ("text", units f.text), ("paragraph", toJson f.paragraph),
    ("childRaw", units f.childRaw), ("childText", units f.childText),
    ("checkbox", units f.checkbox), ("checked", toJson f.checked), ("literal", units f.literal)]

private def step (bullet : UInt16) (ps : List Followed) (last : Row)
    (ending : Ending) : IO Json := do
  let src := source bullet ps last
  let some block := Incremental.Loose.parse bullet src ending
    | throw (IO.userError "Expected recognized task list")
  let emitted := match ps.reverse with
    | [] => block.items
    | p :: before => update bullet before.reverse p.row [p] last
  unless emitted = block.items do throw (IO.userError "Loose prefix reuse disagreed with scan")
  return Json.mkObj [
    ("input", units (src ++ ending.units)), ("raw", units block.raw),
    ("loose", toJson block.loose), ("items", toJson (emitted.map fieldsJson)),
    ("space", units block.space), ("rest", units block.rest)]

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

def main : IO Unit := do
  let marks := [Mark.blank, Mark.lower, Mark.upper]
  for bullet in [45, 43, 42] do
    for mark in marks do
      let first : Row := ⟨mark, bmp "Alpha"⟩
      let second : Row := ⟨.blank, bmp "第二"⟩
      let third : Row := ⟨.upper, bmp "Level 3"⟩
      let last : Row := ⟨.lower, bmp "Last"⟩
      for a in [false, true] do
        for b in [false, true] do
          for c in [false, true] do
            let ps : List Followed := [⟨first, a⟩, ⟨second, b⟩, ⟨third, c⟩]
            let steps := [← step bullet [] first .stop,
              ← step bullet (ps.take 1) second .stop, ← step bullet (ps.take 2) third .stop]
            let ends ← [Ending.stop, .terminal, .gap [], .gap (bmp "Next")].mapM (step bullet ps last)
            IO.println (toJson (steps ++ ends)).compress
