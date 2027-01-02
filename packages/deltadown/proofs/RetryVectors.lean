import Lean
import Incremental.Retry

open Lean Incremental.Retry

-- BMP fixtures. Use normalized source as a transparent cache and a
-- conspicuously unrelated value when the lexer fails partway through.
private def units (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) := String.ofList (xs.map (fun u => Char.ofNat u.toNat))
private def stale := some (units "stale")

private def emit (calls : List (Call Text)) : IO Unit := do
  let mut state : State Text := reset id
  let mut seen : Seen := {}
  let mut steps := #[]
  for call in calls do
    let (op, arg, retry, unchanged) := match call with
      | .append chunk _ => ("write", chunk, state.failed, false)
      | .snapshot src _ => ("update", src, state.failed && slicedPrefix src state.source,
          !state.failed && src == state.source)
      | .clear => ("reset", [], false, false)
    state := match call with
      | .snapshot src failure => directUpdate id (· ++ ·) state src failure
      | _ => step id (· ++ ·) state call
    seen := seen.next call
    let normalized := if state.failed then Incremental.Normalize.whole state.source else state.cache
    steps := steps.push (Json.mkObj [
      ("op", toJson op), ("arg", toJson (str arg)), ("retry", toJson retry),
      ("source", toJson (str state.source)), ("normalized", toJson (str normalized)),
      ("shown", toJson (str seen.shown)),
      ("failed", toJson state.failed), ("unchanged", toJson unchanged)])
  IO.println (Json.arr steps).compress

def main : IO Unit := do
  -- Numeric units preserve lone surrogates at snapshot boundaries.
  for n in [0, 1, 256, 4096] do
    let p : Text := List.replicate n 97
    for (prior, src) in ([
        ([], []), ([], [0x4e2d]), ([65], []), ([65], [66, 67]),
        ([13], [13]), ([0xd83d], [0xd83d]),
        ([13], [13, 10, 65]), ([13], [10, 65]),
        ([0xd83d], [0xd83d, 0xde00]),
        ([0xd83d, 0xde00], [0xd83d, 0xde01])] : List (Text × Text)) do
      IO.println (Json.mkObj [
        ("pad", toJson n),
        ("prior", toJson (prior.map UInt16.toNat)), ("src", toJson (src.map UInt16.toNat)),
        ("appends", toJson (slicedPrefix (p ++ src) (p ++ prior)))]).compress
  for (shown, lost) in [
      ("First.\r\n\r\nSecond.", "\r\n\r\nThird <b>one</b>\r"),
      ("~~~js\nconst a = 1;", "\n~~~\n\nSee <b>this</b>\r"),
      ("|x|y|\n|-|-|\n|**a**|", "www.example.org|\r"),
      ("[x]: /early\n\nSee [x]", " and <b>more</b>\r"),
      ("See [x]", "\n\n[x]: /late\r"),
      ("**Plan:** read ", "www.example.org")] do
    let src := units (shown ++ lost)
    let next := src ++ units "\nNext"
    for fail in [Call.append (units lost) stale, .snapshot src stale] do
      let start := [Call.append (units shown) none, fail]
      for tail in ([
          [.append [] none, .append [10] none],
          [.append [10] none, .append [10] none],
          -- The first identical snapshot retries. The second must keep the CR carry.
          [.snapshot src none, .snapshot src none, .snapshot next none],
          [.append [] stale, .append [10, 33] stale, .append [63, 13, 10] none],
          [.snapshot (units "Other\r") none, .append (units "\nChanged") none],
          [.clear, .append (units "\nFresh") none],
          [.snapshot next stale, .snapshot next none]] : List (List (Call Text))) do
        emit (start ++ tail ++ [.append (units " and *more*") none])
    -- The new text keeps the cut or reads everything again. Nothing of the old one is left.
    for other in [(units shown).dropLast ++ units "\n~~~\n<b>?</b>", units "Other www.example.org\r"] do
      for tail in ([
          [.append (units "\nNext") none],
          [.append [] stale, .append [10, 33] none],
          [.append [10] stale, .snapshot src stale, .snapshot src none],
          [.snapshot src stale, .append [] none],
          [.snapshot [] stale, .append src none],
          [.clear, .append src stale, .append [] none]] : List (List (Call Text))) do
        emit ([.append (units shown) none, .snapshot other stale] ++ tail)
