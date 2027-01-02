import Incremental.Marked.Token

/-!
# Link reference definitions

The rule `def`. A label ends at the first bracket without a backslash, a bare
destination at the first space, and a title at its closing quote. A title that is
not complete leaves a definition without one.
-/
namespace Incremental.Marked
open List

/-- The label up to its `]`, and what follows that bracket. -/
def labelEnd : Text → Option (Text × Text)
  | [] => none
  | [u] => if u == 93 then some ([], []) else none
  | u :: v :: s =>
    if u == 93 then some ([], v :: s)
    else if u == 91 then none
    else if u == 92 then (labelEnd s).map fun (label, after) => (u :: v :: label, after)
    else if u == 10 && blank (line (v :: s)) && !(rest (v :: s)).isEmpty then none
    else (labelEnd (v :: s)).map fun (label, after) => (u :: label, after)

/-- `[^\x00-\x20\x7f]` -/
def bareUnit (u : UInt16) : Bool := 32 < u && u != 127

/-- `(?:\\.|[^\n<>\\])*>`: the text before the `>` and what follows it. -/
def angleEnd : Text → Option (Text × Text)
  | [] => none
  | [u] => if u == 62 then some ([], []) else none
  | u :: v :: s =>
    if u == 62 then some ([], v :: s)
    else if u == 10 || u == 60 then none
    else if u == 92 then
      if terminator v then none
      else (angleEnd s).map fun (inner, after) => (u :: v :: inner, after)
    else (angleEnd (v :: s)).map fun (inner, after) => (u :: inner, after)

/-- The destination as it is written, and what follows it. -/
def destination (s : Text) : Option (Text × Text) :=
  match s with
  | 60 :: inner => (angleEnd inner).map fun (text, after) => (60 :: text ++ [62], after)
  | _ =>
    let text := s.takeWhile bareUnit
    if text.isEmpty then none else some (text, s.drop text.length)

/-- A title after its first quote, up to the last one. A parenthesis may not stand in
a title of that kind without a backslash. -/
def titleEnd (close : UInt16) : Text → Option (Text × Text)
  | [] => none
  | [u] => if u == close then some ([], []) else none
  | u :: v :: s =>
    if u == close then some ([], v :: s)
    else if close == 41 && u == 40 then none
    else if u == 92 && v != 10 then
      (titleEnd close s).map fun (text, after) => (u :: v :: text, after)
    else if u == 10 && blank (line (v :: s)) && !(rest (v :: s)).isEmpty then none
    else (titleEnd close (v :: s)).map fun (text, after) => (u :: text, after)

/-- `[ \t]*(?:\n[ \t]*)?`: what follows. -/
def skipLine (s : Text) : Text :=
  match s.dropWhile spaceTab with
  | 10 :: after => after.dropWhile spaceTab
  | after => after

/-- A title after the destination, and the rest of its line. -/
def title (s : Text) : Option (Text × Text) :=
  let after := skipLine s
  if after.length == s.length then none
  else match after with
    | u :: inner =>
      let close : Option UInt16 := if u == 34 || u == 39 then some u else if u == 40 then some 41 else none
      close.bind fun close => (titleEnd close inner).bind fun (text, after) =>
        if blank (line after) then some (text, rest after) else none
    | [] => none

structure Definition where
  /-- The source of the definition without the line ends after it. -/
  raw : Text
  label : Text
  destination : Text
  title : Option Text

/-- The rule `def` -/
def definition (s : Text) : Option Definition :=
  let n := indent s
  match s.drop n with
  | 91 :: inner =>
    if 3 < n then none
    else (labelEnd inner).bind fun (label, after) =>
      -- A label needs more than white space: `(?!\s*\])`.
      if label.all white then none
      else match after with
        | 58 :: after => (destination (skipLine after)).bind fun (target, after) =>
          let whole (left : Text) := s.take (s.length - left.length)
          match title after with
          | some (text, left) => some ⟨whole left, label, target, some text⟩
          | none => if blank (line after) then some ⟨whole (rest after), label, target, none⟩ else none
        | _ => none
  | _ => none

/-- `findClosingBracket(text, '()') === -1` -/
def balanced : (level : Nat) → Text → Bool
  | level, [] => level == 0
  | level, [u] => if u == 40 then false else if u == 41 then level == 1 else level == 0
  | level, u :: v :: s =>
    if u == 92 then balanced level s
    else if u == 40 then balanced (level + 1) (v :: s)
    else if u == 41 then level != 0 && balanced (level - 1) (v :: s)
    else balanced level (v :: s)

/-- `replace(hrefBrackets, '$1')` -/
def dropBrackets (s : Text) : Text :=
  if 2 ≤ s.length && s.head? == some 60 && s.getLast? == some 62 && !s.contains 10
  then (s.drop 1).dropLast else s

def definitionToken (unicode : Unicode) (s : Text) : Option Token :=
  (definition s).bind fun d =>
    if d.destination.head? != some 60 && !balanced 0 d.destination then none
    else
      let href := unescape (dropBrackets d.destination)
      some (.node d.raw (.definition (normalizeLabel unicode d.label) href
        (d.title.map unescape)) [])

end Incremental.Marked
