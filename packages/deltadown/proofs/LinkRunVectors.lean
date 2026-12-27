import Lean
import Incremental.LinkRun

open Lean Incremental.LinkRun

-- The fixtures only use BMP scalars, one UTF-16 unit each.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) := String.ofList (xs.map (fun u => Char.ofNat u.toNat))
private def asJson (xs : Text) := toJson (str xs)

private def literal (s : Text) : Json :=
  Json.mkObj [("type", "text"), ("text", asJson s), ("raw", asJson s), ("escaped", false)]

private def node (kind : String) (raw body href : Text) (child : Json) : Json :=
  Json.mkObj [("type", toJson kind), ("raw", asJson raw), ("href", asJson href),
    ("title", Json.null), ("text", asJson body), ("tokens", Json.arr #[child])]

private def token : Token → Json
  | .text text => literal text
  | .image label href => node "image" (Token.image label href).raw label href (literal label)
  | .link child href => node "link" (Token.link child href).raw child.raw href (token child)

private def step (r : Run) (t : Tail) (ending : Ending) : Json :=
  if !t.valid then Json.null else
  let f := frame (r.body ++ t.raw) ending
  Json.mkObj [
    ("source", asJson (f.raw ++ f.space ++ f.rest)), ("raw", asJson f.raw),
    ("text", asJson f.text), ("space", asJson f.space), ("rest", asJson f.rest),
    ("prefix", toJson (r.tokens.map token)), ("tail", asJson t.raw)]

def main : IO Unit := do
  let link := Entry.link (bmp "Read") (bmp "https://a")
  let image := Entry.image (bmp "Photo") (bmp "http://b/p.png")
  let badge := Entry.badge (bmp "Status") (bmp "https://c/img") (bmp "https://d")
  let starts := [Run.last link, Run.last image, Run.more badge .line (.last link)]
  for stable in starts do
    for gap in [Gap.space, Gap.line, Gap.pipe] do
      for final in [link, image, badge] do
        let complete := join stable gap (.last final)
        let mut steps := #[step stable .done .eof]
        -- Split the separator itself, including a bare terminal LF.
        match gap with
        | .line => steps := steps.push (step stable .done .terminal)
        | .space => steps := steps.push (step stable (.pending .space []) .eof)
        | .pipe =>
          steps := steps.push (step stable (.pending .space []) .eof)
          steps := steps.push (step stable (.pending .space [124]) .eof)
          steps := steps.push (step stable (.pending .pipe []) .eof)
        -- Include the bare '!' and every cut inside both URLs.
        for i in [1:final.raw.length] do
          steps := steps.push (step stable (.pending gap (final.raw.take i)) .eof)
        steps := steps.push (step complete .done .eof)
        steps := steps.push (step complete .done .terminal)
        steps := steps.push (step complete .done (.gap (bmp "Next")))
        IO.println (Json.arr steps).compress
