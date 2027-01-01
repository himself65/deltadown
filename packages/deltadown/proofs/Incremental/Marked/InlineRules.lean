import Incremental.Marked.Definition
import Incremental.Marked.Rules

/-!
# Rules for the text in blocks

Like the rules for blocks these are functions on the text from one place on. Most
of them give the size of their match, or zero or `none` without one.
-/
namespace Incremental.Marked
open List

/-! ## Code points

Some rules have the flag `u`. Half of a surrogate pair is then a point of its own. -/

/-- The code point at the start and its size. -/
def point : Text → Option (Nat × Nat)
  | [] => none
  | [u] => some (u.toNat, 1)
  | u :: v :: _ => some (if Plain.high u && Plain.low v then (Plain.pair u v, 2) else (u.toNat, 1))

/-- `String.fromCodePoint` -/
def fromPoint (c : Nat) : Text :=
  if c < 65536 then [c.toUInt16] else [(0xd800 + (c - 65536) / 1024).toUInt16, (0xdc00 + (c - 65536) % 1024).toUInt16]

/-- The code point at the end. -/
def lastPoint (s : Text) : Option Nat :=
  match s.reverse with
  | [] => none
  | [v] => some v.toNat
  | v :: u :: _ => some (if Plain.high u && Plain.low v then Plain.pair u v else v.toNat)

/-- `\s` -/
def whitePoint (n : Nat) : Bool := n < 65536 && white n.toUInt16

/-- `[\p{P}\p{S}]` -/
def Unicode.isMark (unicode : Unicode) (n : Nat) : Bool := unicode.punctuation n || unicode.symbol n

/-! ## Escapes, code and breaks -/

/-- `br`: a hard break. It needs more text after it. -/
def breakSize (s : Text) : Nat :=
  let n := if s.head? == some 92 then 1 else if 2 ≤ indent s then indent s else 0
  match s.drop n with
  | 10 :: after => if n == 0 || after.all blankUnit then 0
    else n + 1 + (after.takeWhile spaceTab).length
  | _ => 0

/-- How many times the unit stands at the start. -/
def runOf (u : UInt16) (s : Text) : Nat := (s.takeWhile (· == u)).length

/-- `findCodeCloser`: the place of the first run of exactly `n` backticks. -/
def codeCloser (n : Nat) : (place run : Nat) → Text → Option Nat
  | place, run, [] => if run == n then some (place - n) else none
  | place, run, u :: s =>
    if u == 96 then codeCloser n (place + 1) (run + 1) s
    else if run == n then some (place - n)
    else codeCloser n (place + 1) 0 s

/-- `inlineCode`: the size of the run and the place where the closing run starts, both
from the start of the text. -/
def codeSpan (s : Text) : Option (Nat × Nat) :=
  let n := runOf 96 s
  if n == 0 then none else (codeCloser n 0 0 (s.drop n)).map fun k => (n, n + k)

/-! ## HTML and autolinks -/

/-- `tag` -/
def tagSize (s : Text) : Option Nat :=
  let size (after : Text) := s.length - after.length
  let to (mark : Text) (inner : Text) := (find mark inner).map fun i =>
    size (inner.drop (i + mark.length))
  let nameUnit := fun u => letter u || digit u || u == 45
  match s with
  | 60 :: 33 :: 45 :: 45 :: inner =>
    if inner.head? == some 62 then some 5
    else if (units "->").isPrefixOf inner then some 6
    else to (units "-->") inner
  | 60 :: 33 :: inner =>
    if (units "[CDATA[").isPrefixOf inner then to (units "]]>") (inner.drop 7)
    else if inner.head?.any letter then to (units ">") inner else none
  | 60 :: 63 :: inner => to (units "?>") inner
  | 60 :: 47 :: inner =>
    if !inner.head?.any letter then none
    else match (inner.dropWhile nameUnit).dropWhile white with
      | 62 :: after => some (size after)
      | _ => none
  | 60 :: inner =>
    if !inner.head?.any letter then none
    else (attributes white s.length (inner.dropWhile nameUnit)).map size
  | _ => none

/-- `[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?`, one part of a domain. -/
def domainPart (s : Text) : Bool :=
  s.length ≤ 63 && s.head?.any alphanumeric && s.getLast?.any alphanumeric &&
    s.all fun u => alphanumeric u || u == 45

/-- `autolink`: the size, and whether it is an address. Its source has a `^` among the marks of an
address too, but Marked drops it when it puts the rule together. -/
def autolinkSize (s : Text) : Option (Nat × Bool) :=
  match s with
  | 60 :: inner =>
    let scheme := inner.takeWhile fun u => alphanumeric u || (units "+.-").contains u
    let after := inner.drop scheme.length
    let name := inner.takeWhile fun u => alphanumeric u || (units ".!#$%&'*+/=?_`{|}~-").contains u
    if inner.head?.any letter && 2 ≤ scheme.length && scheme.length ≤ 32 && after.head? == some 58 then
      let whole := inner.takeWhile fun u => 32 < u && u != 60 && u != 62
      if (inner.drop whole.length).head? == some 62 then some (whole.length + 2, false) else none
    else match inner.drop name.length with
      | 64 :: domain =>
        let domain := domain.takeWhile fun u => alphanumeric u || u == 45 || u == 46
        let parts := domain.splitOn 46
        let size := name.length + 1 + domain.length
        if !name.isEmpty && 2 ≤ parts.length && parts.all domainPart &&
          (inner.drop size).head? == some 62 then some (size + 2, true) else none
      | _ => none
  | _ => none

/-! ## Links without brackets -/

/-- `(?:[A-Za-z0-9._+-]|\\[._+-])*` -/
def localSize : Text → Nat
  | [] => 0
  | [u] => if alphanumeric u || (units "._+-").contains u then 1 else 0
  | u :: v :: s =>
    if alphanumeric u || (units "._+-").contains u then 1 + localSize (v :: s)
    else if u == 92 && (units "._+-").contains v then 2 + localSize s
    else 0

/-- `[\w-]` -/
def domainUnit (u : UInt16) : Bool := wordUnit u || u == 45

/-- `(?:char+dot)+char*[a-zA-Z0-9](?!char|dot)`. `dots` tells whether there was a dot, and
`last` whether the unit before this place is a letter or a digit. `start` is the start of a part. -/
def domainSize : Nat → (dots last start : Bool) → Text → Option Nat
  | 0, _, _, _, _ => none
  | n + 1, dots, last, start, s =>
    let go (k : Nat) (dots last start : Bool) := (domainSize n dots last start (s.drop k)).map (· + k)
    match s with
    | 92 :: 46 :: u :: _ => if alphanumeric u && !start then go 2 true false true
        else if dots && last then some 0 else none
    | 46 :: u :: _ => if alphanumeric u && !start then go 1 true false true
        else if dots && last then some 0 else none
    | 92 :: u :: _ => if u == 45 || u == 95 then go 2 dots false false
        else if dots && last then some 0 else none
    | u :: _ => if domainUnit u then go 1 dots (alphanumeric u) false
        else if dots && last then some 0 else none
    | [] => if dots && last then some 0 else none

/-- `(?:[A-Za-z0-9._+-]|\\[._+-])+@domain` -/
def emailSize (s : Text) : Option Nat :=
  let n := localSize s
  match s.drop n with
  | 64 :: domain => if n == 0 then none
    else (domainSize (domain.length + 1) false false true domain).map (· + n + 1)
  | _ => none

/-- `(?:protocol):\/\/` -/
def protocolSize (s : Text) : Nat :=
  let name := (s.takeWhile letter).map lower
  if [units "http", units "https", units "ftp"].contains name &&
    (units "://").isPrefixOf (s.drop name.length) then name.length + 3 else 0

/-- `(?:mailto|xmpp):` -/
def mailStart (s : Text) : Bool := (units "mailto:").isPrefixOf s || (units "xmpp:").isPrefixOf s

/-- `invalidDomain`: an underscore in one of the last two parts. Marked looks at eleven. -/
def invalidDomain : Nat → Text → Bool
  | 0, _ => false
  | n + 1, s =>
    let goesOn (s : Text) := s.head? == some 46 && (s.drop 1).head?.any domainUnit
    let part := s.takeWhile domainUnit
    let after := s.drop part.length
    let tail := (part.dropWhile (· != 95)).drop 1
    (part.contains 95 && (if goesOn after
      then !goesOn ((after.drop 1).dropWhile domainUnit)
      else !tail.isEmpty || after.head?.any fun u => !white u && u != 60)) ||
    (!part.isEmpty && after.head? == some 46 && invalidDomain n (after.drop 1))

inductive Bare where
  | email | www | other
  deriving DecidableEq

/-- `url`: the size and the kind. -/
def urlSize (s : Text) : Option (Nat × Bare) :=
  let mail :=
    if (units "mailto:").isPrefixOf s then (emailSize (s.drop 7)).map (· + 7)
    else if (units "xmpp:").isPrefixOf s then (emailSize (s.drop 5)).map fun n =>
      let after := s.drop (n + 5)
      let path := (after.drop 1).takeWhile fun u => alphanumeric u || u == 64 || u == 46
      n + 5 + if after.head? == some 47 && !path.isEmpty then path.length + 1 else 0
    else none
  let isWww := (units "www.").isPrefixOf s
  let start := if isWww then 4 else protocolSize s
  let domain := s.drop start
  mail.map (·, .other) <|>
  (if start != 0 && !invalidDomain 11 domain &&
      domain.head?.any (fun u => alphanumeric u || u == 45)
    then some (start + (domain.takeWhile fun u => !white u && u != 60).length,
      if isWww then .www else .other)
    else none) <|>
  (emailSize s).map (·, .email)

/-- `urlStart` -/
def urlStart (s : Text) : Bool :=
  protocolSize s != 0 || mailStart s ||
    ((units "www.").isPrefixOf s && (s.drop 4).head?.any fun u => alphanumeric u || u == 45)

/-- `findAutolinkEnd` on the reversed link -/
def trimLink : Nat → Text → Text
  | 0, s => s
  | n + 1, s =>
    match s with
    | [] => []
    | u :: after =>
      if u == 41 then if s.count 41 ≤ s.count 40 then s else trimLink n after
      else if u == 93 then if s.count 93 ≤ s.count 91 then s else trimLink n after
      else if u == 59 then
        let name := after.takeWhile alphanumeric
        let before := after.drop name.length
        trimLink n (if !name.isEmpty && before.head? == some 38 then before.drop 1 else after)
      else if (units "?!.,:*_'\"~").contains u then trimLink n after
      else s

/-- All matches of the rule `bare` for addresses: where the local part starts and ends.
`first` is the start of the text. -/
def emails : Nat → (place : Nat) → (first : Bool) → Text → List (Nat × Nat)
  | 0, _, _, _ => []
  | n + 1, place, first, s =>
    let here (k : Nat) := (emailSize (s.drop k)).map fun _ => (k, k + localSize (s.drop k))
    match s with
    | [] => []
    | u :: after =>
      let separates := !(alphanumeric u || (units "._+-").contains u || u == 92) ||
        (u == 92 && !after.head?.any (units "._+-").contains)
      match (if first then here 0 else none) <|> (if separates then here 1 else none) with
      | some (start, stop) => (place + start, place + stop) :: emails n (place + stop) false (s.drop stop)
      | none => emails n (place + 1) false after

/-! ## Plain text -/

/-- ` {2,}\n` -/
def hardBreak (s : Text) : Bool := 2 ≤ indent s && (s.drop (indent s)).head? == some 10

/-- The lazy part of the rule `text`, after the unit `before`. -/
def wordsRest : (before : UInt16) → Text → Nat
  | _, [] => 0
  | before, u :: s =>
    if (units "\\<![`*~_").contains u || (!letter before && protocolSize (u :: s) != 0) ||
      ((white before || (units "*_~(").contains before) && (units "www.").isPrefixOf (u :: s)) then 0
    else if (u != 32 && hardBreak s) || (!alphanumeric u && mailStart s) then 1
    else 1 + wordsRest u s

/-- The rule `text` -/
def wordsSize (s : Text) : Nat :=
  match s with
  | [] => 0
  | u :: after =>
    if !alphanumeric u && mailStart after then 1
    else
      let n := if u == 96 || u == 126 then runOf u s else 1
      let after := s.drop n
      if after.head?.any (fun v => v == 96 || v == 126) || hardBreak after then n
      else n + wordsRest u after

def hexDigit (u : UInt16) : Bool := digit u || (97 ≤ lower u && lower u ≤ 102)

/-- `&#(?:(\d{1,7})|[Xx]([A-Fa-f0-9]{1,6}));`: its value and its size. -/
def reference (s : Text) : Option (Nat × Nat) :=
  match s with
  | 38 :: 35 :: after =>
    let isHex := after.head?.any fun u => u == 120 || u == 88
    let inner := if isHex then after.drop 1 else after
    let digits := inner.takeWhile (if isHex then hexDigit else digit)
    let value := digits.foldl (fun n u => (if isHex then 16 else 10) * n +
      (if digit u then u.toNat - 48 else (lower u).toNat - 87)) 0
    if !digits.isEmpty && digits.length ≤ (if isHex then 6 else 7) &&
        (inner.drop digits.length).head? == some 59
      then some (value, 3 + (if isHex then 1 else 0) + digits.length) else none
  | _ => none

/-- The character with this number, or U+FFFD if there is none. -/
def character (n : Nat) : Text :=
  if n == 0 || 0x10ffff < n || (0xd800 ≤ n && n ≤ 0xdfff) then [0xfffd]
  else if n == 38 then units "&amp;" else fromPoint n

/-- The loop of `decodeNumericCharacterReferences` -/
def decodeAll : Nat → Text → Text
  | 0, s => s
  | n + 1, s =>
    match s with
    | [] => []
    | u :: after =>
      if u != 38 then u :: decodeAll n after
      else match reference s with
        | some (value, size) => character value ++ decodeAll n (s.drop size)
        | none =>
          let name := after.takeWhile wordUnit
          if !name.isEmpty && (after.drop name.length).head? == some 59
            then u :: decodeAll n after else units "&amp;" ++ decodeAll n after

def hasReference : Text → Bool
  | [] => false
  | u :: s => (reference (u :: s)).isSome || hasReference s

/-- `decodeNumericCharacterReferences` -/
def decode (s : Text) : Text := if hasReference s then decodeAll s.length s else s

/-! ## Labels and destinations -/

/-- `\[(?:brackets|\\[\s\S]|[^\[\]\\])*\]`: the size of a group with one more level in it. -/
def groupSize : (level : Nat) → Text → Option Nat
  | _, [] => none
  | level, [u] => if u == 93 && level == 1 then some 1 else none
  | level, u :: v :: s =>
    if u == 92 then (groupSize level s).map (· + 2)
    else if u == 91 then if level == 2 then none else (groupSize (level + 1) (v :: s)).map (· + 1)
    else if u == 93 then if level ≤ 1 then some 1 else (groupSize (level - 1) (v :: s)).map (· + 1)
    else (groupSize level (v :: s)).map (· + 1)

/-- `_inlineLabel`: all places of a `]` that can end the text of a link, in the order in
which Marked tries them. `most` limits the parts that are not single characters. -/
def labelEnds : Nat → (most place : Nat) → Text → List Nat
  | 0, _, _, _ => []
  | n + 1, most, place, s =>
    let go (k : Nat) := labelEnds n (most - 1) (place + k) (s.drop k)
    match s with
    | [] => []
    | u :: after =>
      if u == 93 then [place]
      else if u == 91 then if most == 0 then [] else ((groupSize 0 s).map go).getD []
      else if u == 92 then if most == 0 || after.isEmpty then [] else go 2
      else if u == 96 then
        let run := runOf 96 s
        let inner := (s.drop run).takeWhile (· != 96)
        let close := runOf 96 (s.drop (run + inner.length))
        if most == 0 then []
        else (if close == 0 then [] else go (run + inner.length + close)) ++
          if 2 ≤ run && (s.drop run).head? == some 93 then [place + run] else []
      else labelEnds n most (place + 1) after

/-- `_bareHrefChar`: its size. -/
def hrefUnit : Text → Nat
  | [] => 0
  | u :: after =>
    if u == 92 then match after with
      | v :: _ => if 32 < v then 2 else if blankUnit v then 1 else 0
      | [] => 0
    else if 32 < u && u != 40 && u != 41 then 1 else 0

/-- `(?:char|parens)*` with this many levels of parentheses. -/
def hrefSize : Nat → (level : Nat) → Text → Nat
  | 0, _, _ => 0
  | n + 1, level, s =>
    let k := hrefUnit s
    if k != 0 then k + hrefSize n level (s.drop k)
    else if level == 0 || s.head? != some 40 then 0
    else
      let inner := hrefSize n (level - 1) (s.drop 1)
      if (s.drop (inner + 1)).head? == some 41
        then inner + 2 + hrefSize n level (s.drop (inner + 2)) else 0

/-- A title after its first quote, up to the last one. -/
def quoted (close : UInt16) : Text → Option (Text × Text)
  | [] => none
  | [u] => if u == close then some ([], []) else none
  | u :: v :: s =>
    if u == close then some ([], v :: s)
    else if close == 41 && u == 40 then none
    else if u == 92 then (quoted close s).map fun (text, after) => (u :: v :: text, after)
    else (quoted close (v :: s)).map fun (text, after) => (u :: text, after)

/-- `[ \t\n]*\)`: what follows. -/
def linkClose (s : Text) : Option Text :=
  match s.dropWhile blankUnit with
  | 41 :: after => some after
  | _ => none

/-- The title, if there is one, and what follows the link. -/
def linkTail (s : Text) : Option (Option Text × Text) :=
  let after := skipLine s
  let withTitle := if after.length == s.length then none
    else match after with
      | u :: inner =>
        let close : Option UInt16 :=
          if u == 34 || u == 39 then some u else if u == 40 then some 41 else none
        close.bind fun close => (quoted close inner).bind fun (text, after) =>
          (linkClose after).map (some text, ·)
      | [] => none
  withTitle <|> (linkClose s).map (none, ·)

/-- From the destination on: destination, title and what follows. -/
def linkTarget (s : Text) : Option (Text × Option Text × Text) :=
  let s : Text := s.dropWhile blankUnit
  let href : Option (Text × Text) := match s with
    | 60 :: inner => (angleEnd inner).map fun (text, after) => (60 :: text ++ [62], after)
    | s => some (s.take (hrefSize s.length 3 s), s.drop (hrefSize s.length 3 s))
  href.bind fun (href, after) => (linkTail after).map fun (title, after) => (href, title, after)

structure Bracket where
  isImage : Bool
  /-- The text of the link. -/
  label : Text
  /-- What decides the target. -/
  ref : Text := []
  href : Text := []
  title : Option Text := none
  size : Nat

/-- `!?\[`: what follows. -/
def bracketStart : Text → Option (Bool × Text)
  | 33 :: 91 :: inner => some (true, inner)
  | 91 :: inner => some (false, inner)
  | _ => none

/-- The rule `link` -/
def linkRule (s : Text) : Option Bracket :=
  (bracketStart s).bind fun (isImage, inner) =>
    (labelEnds inner.length inner.length 0 inner).findSome? fun k =>
      match inner.drop (k + 1) with
      | 40 :: target => (linkTarget target).map fun (href, title, after) =>
        { isImage, label := inner.take k, href, title, size := s.length - after.length }
      | _ => none

/-- `_blockLabel` and its `]`: the label and what follows. -/
def blockLabel (s : Text) : Option (Text × Text) :=
  (labelEnd s).bind fun (label, after) => if label.all white then none else some (label, after)

/-- The rules `reflink` and `nolink` -/
def refRule (s : Text) : Option Bracket :=
  (bracketStart s).bind fun (isImage, inner) =>
    ((labelEnds inner.length inner.length 0 inner).findSome? fun k =>
      match inner.drop (k + 1) with
      | 91 :: ref => (blockLabel ref).map fun (ref, after) =>
        { isImage, label := inner.take k, ref, size := s.length - after.length }
      | _ => none) <|>
    (blockLabel inner).map fun (label, after) =>
      { isImage, label, ref := label
        size := s.length - after.length + if (units "[]").isPrefixOf after then 2 else 0 }

/-- `unescapeLinkLabel`: outside of code a backslash before a bracket goes. -/
def unescapeLabel : Nat → Text → Text
  | 0, s => s
  | n + 1, s =>
    match s with
    | [] => []
    | u :: after =>
      if u == 92 then match after with
        | v :: after => (if v == 91 || v == 93 then [v] else [u, v]) ++ unescapeLabel n after
        | [] => [u]
      else if u == 96 then
        let size := match codeSpan s with
          | some (run, close) => close + run
          | none => runOf 96 s
        s.take size ++ unescapeLabel n (s.drop size)
      else u :: unescapeLabel n after

/-- `isLabelEndInsideToken`. `left` is what is left of the label at the start of `s`. -/
def endsInTag : Nat → (left : Nat) → Text → Bool
  | 0, _, _ => false
  | n + 1, left, s =>
    let go (k : Nat) := endsInTag n (left - k) (s.drop k)
    if left == 0 then false
    else match s with
      | [] => false
      | u :: _ =>
        if u == 92 then go 2
        else if u == 96 then
          let label := s.take left
          go (match codeSpan label with
            | some (run, close) => close + run
            | none => runOf 96 label)
        else if u == 60 then
          match tagSize s <|> (autolinkSize s).map (·.1) with
          | some size => left < size || go size
          | none => go 1
        else go 1

end Incremental.Marked
