import Lean
import Incremental.Phrases

open Lean Incremental.Phrases

private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

private def spanJson (s : Span) : Json :=
  let kind := match s.kind with
    | .text => "text"
    | .strong => "strong"
    | .em => "em"
    | .del => "del"
    | .code => "codespan"
    | .link _ => "link"
  let href := match s.kind with
    | .link dest => units dest
    | _ => Json.null
  Json.mkObj [
    ("type", toJson kind), ("raw", units s.raw), ("text", units s.body), ("href", href)]

private def emit (line : String) (expected : Bool) : IO Unit := do
  -- Each example uses BMP characters, hence one UTF-16 unit per scalar.
  let src := line.toList.map (fun c => c.val.toUInt16)
  let parsed := parse src
  unless parsed.isSome == expected do
    throw (IO.userError ("Unexpected phrase grammar result for " ++ line))
  IO.println (Json.mkObj [
    ("input", units src), ("spans", toJson (parsed.map (·.map spanJson)))]).compress

def main : IO Unit := do
  for before in ["从", "庭の", "カ", "한국", "提示：", "Read "] do
    for after in ["再走", "！", ""] do
      for token in ["**中间那一页**", "*花园*", "~~旧 方案~~", "`p03-A`", "`12 × 18 cm`",
          "[图例](/map?lang=zh)"] do
        emit (before ++ token ++ after) true
  for line in [
      "从**中间那一页**开始", "使用`p03-A` ", "完成 *花园*。", "庭の**花**と、*空*。",
      "看~~旧方案~~，再读**新 方案**。", "测试*한국어*를", "保持**Café 42**继续",
      "文章：**七**、*甲*；~~冗余~~！", "记录[编号 示意](/album/labels?lang=zh)完成",
      "开始**数字 12**，*条目*，`p03-A`，看[图](/path?lang=zh)。", "看[图例](/map)？",
      "猫*庭*カ", "Read **state-of-the-art** again", "比较*一对-多*结果",
      "提示：~~pre-2025 方案~~！", "Mix **Café-42** now"] do
    emit line true
  for line in [
      "从** 中间**开始", "看*一  二*。", "测试~~未闭合", "看` 开头`字", "看`a-`字",
      "看[图](map)", "看[图](/map?k=)", "看[图](/map?k=v&x=y)", "看[图](/map",
      "A**中间**字", "中**一**Z", "看**加*粗*。", "Read **-word**", "Read **word-**",
      "看*a--b*。", "看**a -b**。", "看~~a- b~~。", "Read [a-b](/docs)"] do
    emit line false
  -- The old text remains provisional, including the opening run.
  for lead in ["从", "庭の", "カ", "한국", "提示：", "Read "] do
    let left := lead.toList.map (·.val.toUInt16)
    for k in [Kind.strong, .em, .del, .code] do
      for word in ["消息", "花", "한국", "Café 42", "東-西"] do
        let body := word.toList.map (·.val.toUInt16)
        let some t := preview left k body | throw (IO.userError "missing provisional text")
        IO.println (Json.mkObj [("preview", spanJson t), ("close", units (closing k))]).compress
    for k in [Kind.em, .strong] do
      let some t := preview left k [] | throw (IO.userError "bare stars")
      IO.println (Json.mkObj [
        ("preview", spanJson t), ("close", units ([0x4e2d] ++ closing k))]).compress
    for word in ["消息", "花", "한국", "Café 42"] do
      let body := word.toList.map (·.val.toUInt16)
      let some ts := cjkPartial true (32 :: left) body | throw (IO.userError "CJK suffix")
      IO.println (Json.mkObj [
        ("cjkPartial", toJson (ts.map spanJson)),
        ("left", units (32 :: left)), ("body", units body)]).compress
