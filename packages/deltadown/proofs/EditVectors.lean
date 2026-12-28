import Lean
import Incremental.Edits

/-! The premises of the law in `Edits.Laws` on complete inputs. -/
open Lean Incremental

private abbrev Text := Whole.Text
/-- All fixture strings are BMP. -/
private def units (s : String) : Text := s.toList.map fun c => c.val.toUInt16

private def unicode : Plain.Unicode where
  letter c := (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122) || c == 0x732b
  mark _ := false
  number c := 48 ≤ c && c ≤ 57

/-- One line for each input line `[lead, [opening, [close, bodies]]]`: is it tagged, and
which of the bodies are literal. -/
partial def main : IO Unit := do
  let input ← IO.getStdin
  let output ← IO.getStdout
  let names := ["ref", "note-x"].map units
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let row := do
      let (lead, opening, close, bodies) ← fromJson? (α := String × String × String × List String)
        (← Json.parse line)
      return toJson (Edits.tagged unicode names (units lead) (units opening) (units close),
        bodies.map fun body => Edits.literal (units body))
    match row with
    | .ok row => output.putStrLn row.compress
    | .error message => throw (IO.userError message)
