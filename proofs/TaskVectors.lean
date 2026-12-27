import Lean
import Incremental.Tasks

open Lean Incremental.Tasks

private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

private def itemJson (item : Item) : Json :=
  Json.mkObj [
    ("raw", units item.raw), ("box", units item.box),
    ("checked", toJson item.checked), ("text", units item.text)]

private def step (bullet : UInt16) (rows : List Row) (ending : Ending) : IO Json := do
  let src := body bullet rows
  let some block := parse bullet src ending
    | throw (IO.userError "Expected an eligible task list")
  return Json.mkObj [
    ("input", units (src ++ ending.units)), ("raw", units block.raw),
    ("items", toJson (block.items.map itemJson)), ("space", units block.space),
    ("rest", units block.rest)]

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

def main : IO Unit := do
  let marks := [Mark.blank, Mark.lower, Mark.upper]
  for bullet in [45, 43, 42] do
    for a in marks do
      for b in marks do
        for c in marks do
          let rows : List Row := [⟨a, bmp "Alpha"⟩, ⟨b, bmp "第二"⟩, ⟨c, bmp "Level 3"⟩]
          let steps ← [1, 2, 3].mapM fun n => step bullet (rows.take n) .stop
          IO.println (toJson steps).compress
          for ending in [Ending.terminal, .gap [], .gap (bmp "Next")] do
            let last ← step bullet rows ending
            IO.println (toJson (steps ++ [last])).compress
