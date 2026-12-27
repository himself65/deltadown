import Lean
import Incremental.Adjacent

open Lean Incremental.Adjacent
open Incremental.BlockCuts (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

-- The consumer independently checks each supplied top-level shape.
private def emit (raw next : String) (ordered : Bool) (independent := true) (gap := "")
    (more := ["x", " more", "\n  later", "\n- Next", "\n\nDone"]) : IO Unit := do
  let some prev := opener (bmp raw) | throw (IO.userError "Invalid fixture")
  let accepted := accept independent prev.ordered ordered (bmp raw) (bmp gap) (bmp next)
  let mut suffix := next
  for chunk in more do
    suffix := suffix ++ chunk
    if accepted && opener (bmp suffix) != opener (bmp next) then
      throw (IO.userError "Unstable opener")
  IO.println (Json.mkObj [
    ("raw", toJson raw), ("gap", toJson gap), ("next", toJson next),
    ("ordered", toJson ordered), ("independent", toJson independent),
    ("accepted", toJson accepted), ("more", toJson more)]).compress

def main : IO Unit := do
  for next in ["- B", " - B", "  - B", "   - B", "   + Two", "* Three", "- [link](/a)"] do
    emit "10. A\n" next false
  for next in ["11. B", " 11. B", "9) Nine", "123456789. Nine", "11. **Label**",
      " 11)   **Label**", "9. -", "7. _", "2. 中"] do
    emit "- A\n" next true
  for gap in [" \n", "  \n", "\t\n", "\n\n", "\n \n", "\n\n\n"] do
    emit "- A" "11. **Label**" true (gap := gap)
    emit "10. A" "   - B" false (gap := gap)
  emit "10. A\n" "   -" false (more := ["x", " more"])
  emit "- A\n" "11." true (more := ["x", " more"])
  emit "- A\n" "11. " true (more := ["B", " extra"])
  emit "10. A\n" "   - -" false (more := [" -", "x"])
  emit "10. A\n" "   -\tB" false
  emit "10. A\n" "   - **Label**" false
  emit "10. A\n" "   - _word_" false
  emit "- A\n" "+ other" false
  emit "- A\n" "* other" false
  emit "10. A\n" "20) ordinal" true
  for next in ["    - B", "\t- B", "   ---", "   - - -", "   -x"] do
    emit "10. A\n" next false false
  emit "1. A\n" "   - B" false false
  emit "- A\n" "  11. B" true false
  emit "- A\n" "1234567890. B" true false
  emit "- A\n" "11.x" true false
  emit "10. A\n" "11. B" true false
