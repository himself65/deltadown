import Lean
import Incremental.MarkerPrefix

open Lean Incremental.CodeLabels

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

def main : IO Unit := do
  for left in ["", "[x]: v ", "[:]: ", "[a] ", "]: ", "\\[p]: v ", "[\\] "] do
    for right in ["[key: string]:", "xs[1:]:", "a]:", "\\[a]:", "[a]b]:",
        "[[]:", "[a\\b]:", "[a]: [b]:", "[a]: b]:", "[a\nb]:", "[]:", "[a\\]:"] do
      let raw := bmp ("~~~ts\n" ++ left ++ right ++ "\n~~~")
      IO.println (Json.mkObj [
        ("raw", toJson (raw.map UInt16.toNat)),
        ("detect", toJson (Incremental.MarkerPrefix.detect [] [] raw)),
        ("accept", toJson (check ⟨false, false⟩ raw))]).compress
