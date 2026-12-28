import Lean
import Incremental.ListEdit

open Lean Incremental Incremental.Rewind

private def units (s : String) := s.toList.map (fun c => c.val.toUInt16)

private def emit (fixed tail edit : String) (valid := true) (list := false) : IO Unit := do
  let input := fixed ++ edit
  -- The sole first list character in these existing vectors is i.
  let kept := accept valid (units fixed) (units tail) (units input) ||
    ListEdit.keep (· == units "i") valid list (units fixed) (units tail) (units input)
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
      let list := !start.startsWith ">"
      emit fixed (start ++ "\nbefore") (start ++ "\nafter") (list := list)
      emit fixed (start ++ "\nbefore") (start ++ "more") (list := list)
      emit fixed (start ++ " text") (start ++ " repair") (list := list)
  for row in ["|A|\n|-|\n", "A | B\n--- | ---\n"] do
    emit "Intro\n" (row ++ "before") (row ++ "after")
    emit "Intro\n" (row ++ "before") "A | B\n--- | x\nafter"
  emit "Title\r\n\r\n" "Next" "New"
  emit "[link]: /a\n\n" "Next" "New" false
  emit "</x\n\n" ">b" ">"
