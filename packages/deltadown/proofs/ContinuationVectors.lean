import Lean
import Incremental.Continuation

open Lean Incremental.Continuation

-- Only the letter and whitespace classes used by these BMP examples.
private def letter (u : UInt16) : Bool :=
  (65 <= u && u <= 90) || (97 <= u && u <= 122) || [0x7532, 0x4e59, 0x00c9].contains u

private def space (u : UInt16) : Bool := [9, 10, 32, 0x3000].contains u
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def string (t : Text) := String.ofList (t.map fun u => Char.ofNat u.toNat)

private def emit (fixed initial : String) (chunks : List String) : IO Unit := do
  let first := fixed ++ initial
  let mut state := view (bmp first)
  let mut steps := #[]
  for chunk in chunks, i in [:chunks.length] do
    let delta := bmp chunk
    -- A completed indented word can be admitted as one lookahead.
    -- Only instantiate the more permissive predicate when all the
    -- spaces at this line start are followed by a visible letter.
    let after := if state.afterLF then delta else delta.drop 1
    let padded := (state.afterLF || delta.head? == some 10) && after.head? == some 32 &&
      (after.dropWhile (· == 32)).head?.any letter
    let confirmed := fun u => letter u || (padded && u == 32)
    let next := write confirmed state delta
    unless next = full confirmed (state.raw ++ delta) do
      throw (IO.userError "Resuming the line guard changed the result")
    let project := fun (kind : String) (raw text rest : Text) => Json.mkObj [
      ("kind", toJson kind), ("chunk", toJson chunk), ("raw", toJson (string raw)),
      ("text", toJson (string text)), ("pending", toJson (string (text.drop fixed.length))),
      ("rest", toJson (string rest))]
    match next with
    | some s =>
      steps := steps.push (project "append" s.raw s.text [])
      state := s
    | none =>
      unless i + 1 = chunks.length do throw (IO.userError "Expected an open paragraph")
      match close confirmed space state delta with
      | some (extra, rest) =>
        let text := state.text ++ extra
        steps := steps.push (project "close" text text rest)
      | none =>
        steps := steps.push (Json.mkObj [("kind", toJson "delegate"), ("chunk", toJson chunk)])
  IO.println (Json.mkObj [
    ("first", toJson first), ("fixed", toJson fixed), ("steps", toJson steps)]).compress

def main : IO Unit := do
  for (fixed, initial) in [("", "One"), ("**Plan:**", " here"), ("A *word*", " here")] do
    -- Hard breaks and all three cross-line inline constructs require
    -- replacing earlier tokens when the next line or closer arrives.
    for body in [["\n", "Beta", " gamma"], ["!\n甲", "乙"], ["\nÉté\nBeta", "\nGamma"],
        ["  \n", "Beta", " more"], ["\\\nBeta", "!"], ["\nOne  \nTwo", " more"],
        ["\nTry *a", "\nb*", " now"], ["\nTry `a", "\nb`", " now"],
        ["\nTry [a", "\nb](/u)", " now"], ["\nwww.", "example.org"]] do
      for ending in [["\n\nNext"], ["\n", "\nNext"], [" done\n\nNext"]] do
        emit fixed initial (body ++ ending)
    for rest in ["-", "===", ":-", "|-|", "  |-|", "- item", "1. item", "> quote",
        "# Title", "```", "  body", "\tbody", "A<open", "A\u2028x", "A\u2029x",
        "\n Next", "\n\nNext"] do
      emit fixed initial ["\nBeta", "\n" ++ rest]
      emit fixed initial ["\nBeta\n", rest]
