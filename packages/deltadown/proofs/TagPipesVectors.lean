import Lean
import Incremental.TagPipes

open Lean Incremental Incremental.TagPipes

-- All examples are BMP. Ranges are half-open UTF-16 intervals, and
-- 'x' is deliberately also present in the unmasked source.
private def str (xs : Pipes.Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def emit (width : Nat) (parts : List (Bool × String)) : IO Unit := do
  let mut row : Row := []
  let mut ranges : Array (Nat × Nat) := #[]
  for (inside, text) in parts do
    if inside then ranges := ranges.push (row.length, row.length + text.length)
    row := row ++ text.toList.map (fun c => mark inside c.val.toUInt16)
  let masked := fill 120 row
  let expected := classify 0 row
  let cells := Cells.scan width (restore (positions expected) (Pipes.decode masked))
  unless cells == Cells.split width (logical 124 expected) do throw (IO.userError "cell mismatch")
  IO.println (Json.mkObj [
    ("row", toJson (str (fill 124 row))), ("width", toJson width),
    ("ranges", toJson ranges), ("masked", toJson (str masked)),
    ("cells", toJson (cells.map str))]).compress

def main : IO Unit := do
  let cite := "<reference url=\"/x\">甲 | 乙</reference>"
  let stock := "<stock>X|Y</stock>"
  emit 2 [(false, "| 收入 | "), (true, cite), (false, " |")]
  emit 2 [(false, "x | "), (true, stock)]
  emit 3 [(false, "| "), (true, cite), (false, " | x | "), (true, stock), (false, " |")]
  emit 2 [(false, "| x | "), (true, cite), (false, " and "), (true, stock), (false, " |")]
  emit 3 [(false, "| x | "), (true, stock), (false, " |")]
  emit 2 [(false, "| x | "), (true, stock), (false, " | omitted |")]
  emit 2 [(false, "| x | "), (true, "<reference url=\"a|b\">x||x</reference>"), (false, " |")]
  emit 3 [(false, "| x || "), (true, "<stock>||</stock>"), (false, " |")]
  emit 3 [(false, "| a\\|b | x | y |")]
  for n in [0:6] do
    let slashes := String.ofList (List.replicate n '\\')
    emit 3 [(false, "| x" ++ slashes ++ "|y | "), (true, cite), (false, " | z |")]
    emit 3 [(false, "| a | "), (true, "<stock>x" ++ slashes ++ "|y</stock>"),
      (false, " | x" ++ slashes ++ "|y |")]
    emit 3 [(false, "| a\\|b | "), (true, "<stock>x" ++ slashes ++ "|y</stock>"),
      (false, " | z |")]
