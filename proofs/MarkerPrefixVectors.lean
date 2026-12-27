import Lean
import Incremental.MarkerPrefix

open Lean Incremental.MarkerPrefix
open Incremental.Normalize (Text whole)
open Incremental.Fence (firstBracket trackBracket)
open Incremental.MarkerOwnership (positions keepPrefix)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) := toJson (xs.map UInt16.toNat)
private def wire (nl xs : Text) : Text := xs.flatMap fun u => if u = 10 then nl else [u]

-- The first write ends in a live tail with zero prior markers. Stable
-- block raws are explicit so the consumer can validate the partition.
private def emit (blocks : List Text) (prior chunk : Text) : IO Unit := do
  let old := whole prior
  let tail := old.drop blocks.flatten.length
  let emitted := delta prior chunk
  let window := tail ++ emitted
  let total := old.length + emitted.length
  let first := trackBracket (firstBracket old) old.length emitted
  let offsets := (positions window).map (absolute total window.length)
  let hits := (positions window).map fun i => absent total first window i
  let bit := detect blocks tail emitted
  IO.println (Json.mkObj [
    ("prior", units prior), ("chunk", units chunk), ("stable", toJson (blocks.map units)),
    ("window", units window), ("offsets", toJson offsets), ("first", toJson first),
    ("absent", toJson hits), ("closed", toJson (closed blocks)),
    ("previous", toJson (Incremental.LabelEnd.detect tail emitted)), ("detect", toJson bit),
    ("whole", toJson (bit && (blocks.isEmpty || !keepPrefix window)))]).compress

def main : IO Unit := do
  let gap := bmp "\n\n"
  for earlier in [[], ["Intro"], ["[ref]"], ["[ref]", "Old prose"], ["[open"],
      ["[open\\]"], ["[ref] [open"], ["[open", "close]"], ["[open", "close\\]"],
      ["[open", "]"]] do
    let blocks := earlier.flatMap fun s => [bmp s, gap]
    for nl in [[10], [13, 10], [13]] do
      let start := wire nl blocks.flatten
      for (left, right) in [("End", ": /dest"), ("Use `", ":` now"),
          ("End", ": /dest [later]"), ("End", ": /dest\n\n[late]: /another"),
          ("[now", ": /dest"), ("Text [fake", ": /dest"), ("Text \\[maybe", ": /dest")] do
        for split in [false, true] do
          emit blocks (start ++ bmp left ++ (if split then [93] else []))
            ((if split then [] else [93]) ++ wire nl (bmp right))
    -- A split CRLF emits only the marker, even though the raw delta
    -- starts with an LF. The next example splits a surrogate pair.
    let start := wire [13, 10] blocks.flatten
    emit blocks (start ++ bmp "Line\r") (bmp "\n]: /dest")
    emit blocks (start ++ [0xd83d]) ([0xdca1] ++ bmp "]: /dest [later]")
