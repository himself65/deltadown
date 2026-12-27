import Lean
import Incremental

/-! Emit actual computed states of the proved transition functions. No Markdown
parser is implemented here. A single unpadded literal cell makes 'id' an
observable row parser. JSON arrays preserve split UTF-16 surrogate pairs. -/

open Lean Incremental
abbrev Text := List UInt16

private def splits : Text → List (List Text)
  | [] => [[]]
  | u :: rest => (splits rest).flatMap fun parts =>
    match parts with
    | [] => [[[u]]]
    | part :: more => [[u] :: parts, (u :: part) :: more]

private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

private def vector (chunks : List Text) : Json := Id.run do
  let mut table := Stream.wholeTable id [] []
  let mut fence := Fence.parseOpen [] []
  let mut steps := #[]
  for chunk in chunks do
    let delta := Normalize.write ⟨[], table.previousCR⟩ chunk
    table := Stream.write id table chunk
    fence := Fence.write fence delta.text
    let raw := table.table.raw.map (fun c => c.getD Normalize.lf)
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("raw", units raw),
      ("rows", toJson (table.table.rows.map units)), ("code", units fence.text)])
  return Json.arr steps

private def listVector (chunks : List Text) : Json := Id.run do
  let mut state := ListTail.full [45, 32, 65] -- "- A"
  let mut steps := #[]
  for chunk in chunks do
    state := ListTail.write state chunk
    let (raw, spacer) := ListTail.visible state
    steps := steps.push (Json.mkObj [
      ("chunk", units chunk), ("raw", units raw), ("spacer", units (spacer.getD []))])
  return Json.mkObj [("list", Json.arr steps)]

def main : IO Unit := do
  let inputs : List Text := [
    [65, 13, 10, 66, 67, 10, 68, 13],
    [0xd83d, 0xde03, 13, 0x4e00, 13, 10, 0x4e8c],
    [88, 10, 89, 13, 90, 13, 10]]
  for xs in inputs do
    for chunks in splits xs do
      IO.println (vector ([] :: chunks.flatMap (fun c => [c, []]))).compress
  for chunks in splits [32, 32, 66, 32, 0x4e00, 32, 32, 32] do
    IO.println (listVector ([] :: chunks.flatMap (fun c => [c, []]))).compress
