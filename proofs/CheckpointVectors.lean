import Lean
import Incremental.Checkpoint

open Lean Incremental.Checkpoint

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

private instance (raw : Text) : Decidable (opener raw) := by
  unfold opener
  infer_instance

def main : IO Unit := do
  for tag in ["<img src=\"/i\">", "<span>", "<pre>", "</a>", "<abbr>",
      "<A href=\"/upper\">", "<a href=\"/lower\">"] do
    let raw := "prefix " ++ tag
    IO.println (Json.mkObj [
      ("kind", toJson "inline"), ("raw", toJson raw),
      ("safe", toJson (safe (bmp raw))), ("anchor", toJson (decide (opener (bmp raw))))]).compress
  for indent in [" ", "  ", "   "] do
    for (content, closing) in [("[y]: /y", " data"), ("\"unfinished", "\""),
        ("'unfinished", "'"), ("(unfinished", ")")] do
      let rest := indent ++ content
      IO.println (Json.mkObj [
        ("kind", toJson "definition"), ("rest", toJson rest), ("closing", toJson closing),
        ("safe", toJson (indented (bmp rest))),
        ("titleStart", toJson (title (bmp (rest ++ "\n\nMore" ++ closing))))]).compress
