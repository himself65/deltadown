import Lean
import Incremental.ListEdit

open Lean Incremental Incremental.ListEdit
open Incremental.BlockCuts (Text)

private def units (s : String) : Text := s.toList.flatMap fun c =>
  if c.toNat < 0x10000 then [c.val.toUInt16] else
    let scalar := c.toNat - 0x10000
    [(0xd800 + scalar / 1024).toUInt16, (0xdc00 + scalar % 1024).toUInt16]

-- Finite subset of the Unicode letter and number test. The supplementary
-- letters differ only at their second UTF-16 unit.
private def letter (word : Text) :=
  ["A", "交", "第", "7", "𝒜", "𝒞"].any (fun c => units c == word)

private def word (body : Text) :=
  ["交付量效应", "7", "days", "𝒜", "new", "ABC", "中文"].any (fun w => units w == body)

private def emit (fixed tail edit : String) (list := true) (valid := true) : IO Unit := do
  let input := fixed ++ edit
  let listCut := keep letter valid list (units fixed) (units tail) (units input)
  let body := if listCut then label word (read (units tail)).marker (units edit) else none
  let kept := listCut || Rewind.keepStrong letter valid list (units fixed) (units tail) (units input)
  IO.println (Json.mkObj [
    ("fixed", toJson fixed), ("tail", toJson tail), ("edit", toJson edit),
    ("kept", toJson kept), ("body", toJson (body.map (·.map UInt16.toNat)))]).compress

def main : IO Unit := do
  let title := "### 具体拆解\n\n"
  let context := "See <stock>ABC</stock>.\n\n|A|B|\n|:-|-:|\n|1|2|\n\n" ++ title
  for fixed in [title, context] do
    for marker in ["- ", "+ ", "* ", "1. ", "3) ", "123456789. "] do
      for (old, fresh) in [("**交付**", "**交付量效应**"), ("A old", "A new"),
          ("**7**", "**7 days**"), ("**𝒜**", "**𝒜 new**"),
          ("**𝒜**", "**𝒞 new**"), ("**交付**", "**A new**"), ("A old", "**A**")] do
        emit fixed (marker ++ old) (marker ++ fresh)
  for marker in ["-  ", "- _", "- ***", "- !", "1234567890. ", "  - "] do
    emit title (marker ++ "A old") (marker ++ "A new")
  emit title "1. A old" "2. A new"
  emit title "+ A old" "- A new"
  emit "# Title\n" "- A old" "- A new"
  emit "# Title\r\n\r\n" "- A old" "- A new"
  emit "[id]: /earlier\n\n" "- A old" "- A new" true false
  emit title "1.A old" "1.A new" false
  for next in ["**ABC 中文**", "**ABC  中文**", "**ABC-中文**",
      "**ABC 中文*", "**ABC 中文** tail", "**ABC 中文**\n2. next"] do
    emit context "1. **A**" ("1. " ++ next)
  -- A non-list tail may begin with the same provisional strong span.
  for fixed in [title, context] do
    for (old, fresh) in [("**第一**", "**第一段落**"), ("**A**", "**A new**"),
        ("**7**", "**7 days**"), ("**𝒜**", "**𝒜 new**"), ("**𝒜**", "**𝒞 new**"),
        ("**交**", "**A new**"), ("***A**", "***A new**"), ("**!**", "**! new**"),
        ("** A**", "** A new**")] do
      emit fixed old fresh false
  emit "See [link]\n\n" "**第一**" "**第一段落**" false
  emit "# Title\n" "**A**" "**A new**" false
  emit "# Title\r\n\r\n" "**A**" "**A new**" false
  emit "[id]: /earlier\n\n" "**A**" "**A new**" false false
