import Lean
import Incremental.BlockCuts

open Lean Incremental.BlockCuts

-- All examples use BMP characters. The parser receives both LF and
-- CRLF encodings of each normalized vector.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

private def emit (name raw tail : String) (cut : Bool) : IO Unit :=
  IO.println (Json.mkObj [
    ("kind", toJson name), ("raw", toJson raw), ("tail", toJson tail),
    ("cut", toJson cut)]).compress

private def gap (tail : String) : IO Unit :=
  emit "list" "- A\n\n" tail (afterList (bmp tail))

private def single (kind : Kind) (raw tail : String) : IO Unit := do
  let name := match kind with
    | .heading => "heading"
    | .hr => "hr"
    | .other => "other"
  let cut := fixed kind (bmp raw) (bmp tail)
  if cut then
    let body := (bmp raw).dropLast
    let rest := bmp (tail ++ " now\n# Next")
    unless scan id id (bmp raw ++ rest) = some (bmp raw, body, rest) do
      throw (IO.userError "Unexpected line ownership")
  emit name raw tail cut

def main : IO Unit := do
  for tail in ["", "text", ">", "> quote", "- - -", "---", "***", "++", "１.", "一",
      " ", "\t", "\u00a0", "\u2003word", "\u2028x", "\u2029x", "\ufeffx"] do
    gap tail
  for marker in ["*", "+", "-"] do
    for after in ["", " ", "\t", "\u00a0", "x", "."] do
      gap (marker ++ after)
  for digits in ["0", "12", "12345678", "123456789", "1234567890", "000000000000"] do
    gap digits
    gap (digits ++ "x")
    for punct in [".", ")"] do
      for after in ["", " ", "\t", "x", "after a long run"] do
        gap (digits ++ punct ++ after)
  for hashes in ["#", "##", "######"] do
    for indent in ["", "   "] do
      for body in ["", " Title", "\tTitle", " Header ###"] do
        single .heading (indent ++ hashes ++ body ++ "\n") "Next"
      single .other (indent ++ hashes ++ "\u00a0标题\n") "Next"
  for rule in ["---", "***", "___", "- - -", "   * * * ", "_\t_\t_"] do
    single .hr (rule ++ "\n") "Next"
  for tail in ["", " x", "\tword", "\u00a0word", "\u3000x", "\ufeffx", "> q", "1. item"] do
    single .heading "# Title\n" tail
    single .hr "---\n" tail
  single .heading "Title\n===\n" "Next"
  single .heading "#tag\n---\n" "Next"
  single .heading "# Title" ""
  single .hr "---" ""
  single .other "    # Heading\n" "Next"
  single .other "####### text\n" "Next"
