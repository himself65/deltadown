import Lean
import Incremental.Rewind

open Lean Incremental.Rewind

private def units (s : String) := s.toList.map (fun c => c.val.toUInt16)

private def emit (fixed tail edit : String) (valid := true) : IO Unit := do
  let input := fixed ++ edit
  let kept := accept valid (units fixed) (units tail) (units input)
  IO.println (Json.mkObj [
    ("old", toJson (fixed ++ tail)), ("input", toJson input),
    ("kept", toJson kept)]).compress

def main : IO Unit := do
  for fixed in ["# Title\n\n", "See [link]\n\n", "- A\n- B\n\n"] do
    for start in ["A", "甲", "<stock>", "<reference url=\"x\">", "[", "_", "`", "|", ">", "#"] do
      emit fixed (start ++ "before") (start ++ "after")
      emit fixed (start ++ "before") "changed"
  for fixed in ["# Title\n", "# Title\n\n"] do
    for start in ["- item", "* item", "+ item", "2. item", "> note"] do
      emit fixed (start ++ "\nbefore") (start ++ "\nafter")
      emit fixed (start ++ "\nbefore") (start ++ "more")
      emit fixed (start ++ " text") (start ++ " repair")
  for row in ["|A|\n|-|\n", "A | B\n--- | ---\n"] do
    emit "Intro\n" (row ++ "before") (row ++ "after")
    emit "Intro\n" (row ++ "before") "A | B\n--- | x\nafter"
  emit "Title\r\n\r\n" "Next" "New"
  emit "[link]: /a\n\n" "Next" "New" false
  emit "</x\n\n" ">b" ">"
