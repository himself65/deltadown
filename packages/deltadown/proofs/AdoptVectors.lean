import Lean
import Incremental.Adopt

open Lean Incremental.Adopt
open Incremental.CodeLabels (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def raws (s : String) := if s.isEmpty then [] else [s, "\n\n"]

-- Each prior/extra block is followed by a space token. The consumer
-- checks those raw spans against Marked before using the predicted cut.
private def emit (body : String) (prior := "")
    (rest := "[ref]: /one") (more := ["2", " \"Title\"", "x", "\n\n[ref]: /back"])
    (independent := true) : IO Unit := do
  let stable := raws prior
  let extra := raws body
  let offset := (bmp (String.join extra)).length
  let src := bmp (String.join extra ++ rest)
  let adopt := accept extra.length src offset
  let saved := stable.length + (if adopt then extra.length else 0)
  let live := if adopt then src.drop offset else src
  IO.println (Json.mkObj [
    ("stable", toJson stable), ("extra", toJson extra), ("rest", toJson rest),
    ("more", toJson more), ("adopt", toJson adopt), ("saved", toJson saved),
    ("live", toJson live.length), ("independent", toJson independent)]).compress

def main : IO Unit := do
  let table := "| Name | [ref] |\n|-|-|\n| [ref] | [other] |\n| plain | [other] |"
  for body in [table, "Text [ref]", "# [ref]", "[open", "[open\\]"] do
    emit body
    emit body (rest := "[ref]:") (more := [" /one", "\n  \"Title\"", " more"])
  emit table (prior := "Earlier [ref]")
  emit table (prior := "[base]: /old")
  -- A collision in the suffix cannot shadow a settled destination or title.
  emit table (prior := "[REF]: /old \"Winner\"")
  let mixed := "| [base] | [ref] |\n|-|-|\n| [ref] | [base] |\n| plain | [base] |"
  emit mixed (prior := "[BASE]: /old \"Winner\"")
  emit mixed (prior := "[base]: /old") (rest := "[BASE]: /shadow")
    (more := ["2", " \"Title\"", "x", "\n\n[ref]: /new"])
  emit ""
  emit "Literal [tag]: here"
  -- An open label or title before the cut rejects it. The final quote closes
  -- neither, because neither crosses a blank line.
  for body in ["[open", "[open\\]"] do
    emit body (rest := "end]: /dest \"unfinished") (more := ["\""])
  emit "[a]: /u \"unfinished" (more := ["\""])
  -- The split is valid but a changed dictionary needs a fresh pass.
  emit "| <a href=\"x\"> | [ref] |\n|-|-|\n| www.example.org | </a> |"
    (more := ["2"]) (independent := false)
