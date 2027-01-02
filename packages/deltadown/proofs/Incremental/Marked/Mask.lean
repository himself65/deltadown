import Incremental.Marked.InlineRules

/-!
# The mask for emphasis

Delimiters in links, code, HTML and escapes do not count for emphasis. Marked makes
a second text of the same length for this, in which other units take their place.
`has` tells whether a label has a definition.
-/
namespace Incremental.Marked
open List

/-- `[aaa]` of this size -/
def cover (size : Nat) : Text := 91 :: replicate (size - 2) 97 ++ [93]

/-- `(?!\s*\])(?:\\[\s\S]|[^\[\]\\]){1,999}\]`: the size without the bracket. `most` is what
is left of 999. -/
def searchLabel (s : Text) : Option Nat :=
  let rec go : (most : Nat) → Text → Option Nat
    | _, [] => none
    | _, [u] => if u == 93 then some 0 else none
    | 0, u :: _ => if u == 93 then some 0 else none
    | most + 1, u :: v :: s =>
      if u == 93 then some 0
      else if u == 91 then none
      else if u == 92 then (go most s).map (· + 2)
      else (go most (v :: s)).map (· + 1)
  (go 999 s).bind fun n => if (s.take n).all white then none else some n

/-- One match of `reflinkSearch` at the start of the text. -/
def searchSize (s : Text) : Option Nat :=
  (bracketStart s).bind fun (isImage, inner) =>
    let start := if isImage then 2 else 1
    ((labelEnds inner.length 999 0 inner).findSome? fun k =>
      match inner.drop (k + 1) with
      | 91 :: ref => (searchLabel ref).map fun n => start + k + n + 3
      | _ => none) <|>
    (searchLabel inner).bind fun n =>
      let after := inner.drop (n + 1)
      if (units "[]").isPrefixOf after && (after.drop 2).head? != some 40 then some (start + n + 3)
      else if after.head? != some 40 then some (start + n + 1) else none

/-- The reference in a match: where its bracket is, and its label. -/
def searchRef (found : Text) : Nat × Text :=
  let label := (found.reverse.takeWhile (· != 91)).reverse
  (found.length - label.length - 1, label.dropLast)

/-- `(?<a>`+)[^`]+\k<a>(?!`)`: code without other backticks in it. -/
def simpleCode (s : Text) : Option (Nat × Nat) :=
  let run := runOf 96 s
  let inner := ((s.drop run).takeWhile (· != 96)).length
  if run != 0 && inner != 0 && runOf 96 (s.drop (run + inner)) == run
    then some (run, 2 * run + inner) else none

/-- The link in `blockSkip`, after its first bracket: what follows `](`. -/
def skipText : Nat → Text → Option Text
  | 0, _ => none
  | n + 1, s =>
    match s with
    | [] => none
    | u :: after =>
      if u == 93 then if after.head? == some 40 then some (after.drop 1) else none
      else if u == 91 then none
      else if u == 96 then (simpleCode s).bind fun (_, size) => skipText n (s.drop size)
      else skipText n after

/-- The destination in `blockSkip`: what follows its last parenthesis. -/
def skipTarget : (inner : Bool) → Text → Option Text
  | _, [] => none
  | inner, [u] => if u == 41 && !inner then some [] else none
  | inner, u :: v :: s =>
    if u == 92 then skipTarget inner s
    else if u == 40 then if inner then none else skipTarget true (v :: s)
    else if u == 41 then if inner then skipTarget false (v :: s) else some (v :: s)
    else skipTarget inner (v :: s)

inductive Skip where
  | link (size : Nat)
  /-- The size of its first run, and its size. -/
  | code (run size : Nat)
  /-- HTML, or a single `<` with another one after it. -/
  | angle (size : Nat)

/-- One match of `blockSkip` at the start of the text. `tick` tells whether a backtick stands
before it. -/
def skip (tick : Bool) (s : Text) : Option Skip :=
  match s with
  | 91 :: inner => ((skipText s.length inner).bind (skipTarget false)).map fun after =>
      .link (s.length - after.length)
  | 96 :: _ => if tick then none else (simpleCode s).map fun (run, size) => .code run size
  | 60 :: inner =>
    if inner.head? == some 32 then none
    else
      let text := inner.takeWhile fun u => u != 60 && u != 62
      (inner.drop text.length).head?.map fun u => .angle (if u == 62 then text.length + 2 else 1)
  | _ => none

def Skip.size : Skip → Nat
  | .link n | .code _ n | .angle n => n

/-- A link stands in the matches of `blockSkip`. `before` is the unit before this place. -/
def linkInSkips : Nat → (before : Option UInt16) → Text → Bool
  | 0, _, _ => false
  | n + 1, before, s =>
    match s with
    | [] => false
    | u :: after =>
      match skip (before == some 96) s with
      | some found =>
        let text := s.take found.size
        ((linkRule text).isSome && before != some 33) ||
          linkInSkips n text.getLast? (s.drop found.size)
      | none => linkInSkips n (some u) after

/-- The rest of `#linkInText`: a reference that is a link. `inside` is the function for
the text of this reference. -/
def linkInRefs (has : Text → Bool) (inside : Text → Bool) : Nat → Text → Bool
  | 0, _ => false
  | n + 1, s =>
    match s with
    | [] => false
    | _ :: after =>
      match searchSize s with
      | some size =>
        let found := s.take size
        let (place, label) := searchRef found
        (found.head? != some 33 && has label && !(1 < place && inside ((found.take (place - 1)).drop 1))) ||
          linkInRefs has inside n (s.drop size)
      | none => linkInRefs has inside n after

/-- `#linkInText`, for texts with up to `n` links in each other -/
def linkInText (has : Text → Bool) : Nat → Text → Bool
  | 0, _ => false
  | n + 1, s => linkInSkips s.length none s || linkInRefs has (linkInText has n) s.length s

/-- The loop of `maskReflinks`. `slashes` tells whether an odd number of backslashes stands
before this place. -/
def maskRefs (has : Text → Bool) (linked : Text → Bool) (inside : Text → Text) :
    Nat → (slashes : Bool) → Text → Text
  | 0, _, s => s
  | n + 1, slashes, s =>
    match s with
    | [] => []
    | u :: after =>
      let go := maskRefs has linked inside n
      match searchSize s with
      | some size =>
        let found := s.take size
        let (place, label) := searchRef found
        if u == 91 && slashes then u :: go false after
        else (if !has label then found
          else
            let text := (found.take (place - 1)).drop 1
            if 1 < place && u != 33 && linked text
              then 91 :: inside text ++ 93 :: cover (size - place) else cover size) ++
            go false (s.drop size)
      | none => u :: go (u == 92 && !slashes) after

/-- `maskReflinks` -/
def maskReflinks (has : Text → Bool) : Nat → Text → Text
  | 0, s => s
  | n + 1, s => maskRefs has (linkInText has s.length) (maskReflinks has n) s.length false s

/-- `maskEscapes` -/
def maskEscapes (unicode : Unicode) : Nat → Text → Text
  | 0, s => s
  | n + 1, s =>
    match s with
    | [] => []
    | u :: after =>
      if u == 92 then match point after with
        | some (c, size) => if unicode.isMark c
            then replicate (size + 1) 43 ++ maskEscapes unicode n (after.drop size)
            else u :: maskEscapes unicode n after
        | none => [u]
      else if u == 96 then
        match codeSpan s with
        | some (run, close) => s.take run ++
            (((s.take close).drop run).map fun u => if u == 96 then 43 else u) ++
            (s.drop close).take run ++ maskEscapes unicode n (s.drop (close + run))
        | none => s.take (runOf 96 s) ++ maskEscapes unicode n (s.drop (runOf 96 s))
      else u :: maskEscapes unicode n after

/-- `#maskBlocks`. The original text goes along with the masked one. -/
def maskBlocks : Nat → (tick : Bool) → (s original : Text) → Text
  | 0, _, s, _ => s
  | n + 1, tick, s, original =>
    match s with
    | [] => []
    | u :: after =>
      let keep (k : Nat) := s.take k ++ maskBlocks n ((s.take k).getLast? == some 96) (s.drop k) (original.drop k)
      let hide (k : Nat) := cover k ++ maskBlocks n ((s.take k).getLast? == some 96) (s.drop k) (original.drop k)
      match skip tick s with
      | none => u :: maskBlocks n (u == 96) after (original.drop 1)
      | some (.link size) => hide size
      | some (.code run size) => if original[size - run - 1]? == some 96 then keep run else hide size
      | some (.angle _) => match tagSize original <|> (autolinkSize original).map (·.1) with
        | some size => hide size
        | none => keep 1

/-- `#maskSrc` -/
def mask (unicode : Unicode) (has : Text → Bool) (s : Text) : Text :=
  let t := if s.contains 91 then maskReflinks has s.length s else s
  maskBlocks s.length false (maskEscapes unicode s.length t) s

end Incremental.Marked
