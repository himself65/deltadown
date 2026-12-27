import Lean
import Incremental.TagMask

open Lean Incremental.TagMask

private def value (t : Slot) : Json :=
  match t.payload with
  | .pending => Json.mkObj [("type", "text"), ("pending", true), ("raw", t.raw), ("text", t.raw)]
  | .tag name text done fields => Json.mkObj [
    ("type", "tag"), ("name", name), ("text", text), ("raw", t.raw), ("done", done),
    ("attributes", Json.mkObj (fields.map fun (k, v) => (k, toJson v)))]

private def tokens : View → Bool → List Json
  | .word s, _ => [Json.mkObj [("type", "text"), ("raw", s), ("text", s), ("escaped", false)]]
  | .slot t, _ => [value t]
  | .html s, link => [Json.mkObj [
      ("type", "html"), ("raw", s), ("text", s), ("inLink", link),
      ("inRawBlock", false), ("block", false)]]
  | .pair a b, link => tokens a link ++ tokens b link
  | .span k raw text child, link =>
    let (kind, extra) : String × List (String × Json) := match k with
      | .em => ("em", [])
      | .strong => ("strong", [])
      | .del => ("del", [])
      | .link href => ("link", [("href", href), ("title", Json.null)])
    [Json.mkObj ([("type", toJson kind), ("raw", toJson raw), ("text", toJson text),
      ("tokens", toJson (tokens child (link || kind == "link")))] ++ extra)]

private def slots : Body → List Slot
  | .word _ => []
  | .slot t => [t]
  | .pair a b => slots a ++ slots b
  | .span _ child => slots child

private def output (body : Body) : IO Unit := do
  let atoms := slots body
  let lookup := fun key => atoms.find? (fun a => a.marker == key)
  let expand := fun raw : String => atoms.foldl (fun s a => s.replace a.marker a.raw) raw
  let src := spell Slot.raw body
  let maskedSrc := spell Slot.marker body
  unless expand maskedSrc = src ∧ restore lookup expand (masked body) = original body do
    throw (IO.userError src)
  IO.println (Json.mkObj [
    ("source", src), ("masked", maskedSrc), ("maskedTokens", toJson (tokens (masked body) false)),
    ("tokens", toJson (tokens (original body) false))]).compress

private def stock (index : Nat) (text : String) : Body :=
  .slot ⟨index, "<stock>" ++ text ++ "</stock>", .tag "stock" text true []⟩

private def cite (text : String) : Body :=
  .slot ⟨0, "<reference url=\"/r\">" ++ text ++ "</reference>",
    .tag "reference" text true [("url", "/r")]⟩

private def wrap (k : Kind) (body : Body) : Body :=
  .span k (.pair (.word "甲 ") (.pair body (.word " 乙")))

def main : IO Unit := do
  for k in [Kind.em, .strong, .del, .link "/doc"] do
    for text in ["a* b", "a** b", "a~~ b", "b](c)", "https://example.org/a *[x]"] do
      output (wrap k (cite text))
    output (wrap k (.pair (cite "x**") (.pair (.word " and ") (stock 1 "y](z)"))))
  output (wrap .strong (wrap (.link "/doc") (cite "x](a)**")))
  output (wrap (.link "/doc") (wrap .del (wrap .em (stock 0 "* ~~ ](a)"))))
  output (.pair (.word "[甲 ") (.pair (cite "b](c)") (.word " 乙")))
  output (.pair (.word "A *甲 ") (.slot ⟨0, "<stock>**x", .tag "stock" "**x" false []⟩))
  for raw in ["<refe", "<reference url=\"https://a.co"] do
    output (.pair (.word "A *甲 ") (.slot ⟨0, raw, .pending⟩))
    output (.pair (wrap .strong (stock 0 "a** b")) (.pair (.word " ") (.slot ⟨1, raw, .pending⟩)))
