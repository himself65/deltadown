import Incremental.BlockCuts
import Incremental.Plain

/-!
# Where a paragraph can be cut

`advance` in src/inline.ts looks at the spans of a paragraph and finds the last cut
before which no later text can change anything. This file spells out its rules, so that
the law `resume` in Quick.lean is about a definite cut. That Marked follows this law is
an assumption, checked by a test.
-/
namespace Incremental.Settle
open List

abbrev Text := List UInt16

inductive Kind where
  | text | em | strong | del | code | escape | br | html | link | image | other
  deriving DecidableEq

/-- What the rules read from a span. -/
structure Span where
  kind : Kind
  raw : Text
  text : Text
  href : Text
  title : Text
  autolink : Bool
  /-- An anchor or a raw element is open after this tag. -/
  inside : Bool
  children : List Span

variable (unicode : Plain.Unicode)

/-- One of these can open a span: a backslash, backtick, bracket, star, underscore,
tilde or angle bracket. -/
def opens (u : UInt16) : Bool := ([92, 96, 91, 42, 95, 126, 60] : Text).contains u

/-- Marked reads one unit before an underscore. -/
def wordUnit : Option UInt16 → Bool
  | some u => !Plain.high u && !Plain.low u && (unicode.letter u.toNat || unicode.number u.toNat)
  | none => false

/-- A complete letter or number, or a space. -/
def afterSlash : Text → Bool
  | u :: rest => u == 32 || wordUnit unicode (some u) || match rest with
    | v :: _ => Plain.high u && Plain.low v &&
        (unicode.letter (Plain.pair u v) || unicode.number (Plain.pair u v))
    | [] => false
  | [] => false

/-- The length of a bracket that stays text: no opener in it, and after it a unit that
starts neither a destination nor another label. -/
def bracket (before : UInt16) : Text → Option Nat
  | 93 :: next :: _ => if next == 40 || next == 91 then none else some 1
  | u :: rest =>
    if (u == 95 && wordUnit unicode (some before)) || !(u == 93 || opens u) then
      (bracket u rest).map (· + 1)
    else none
  | [] => none

/-- How many units at the start cannot open a span, whatever follows. Zero if one can. -/
def inert (before : Option UInt16) : Text → Nat
  | [] => 0
  | u :: rest =>
    let run := (rest.takeWhile (· == u)).length + 1
    let next := (rest.dropWhile (· == u)).head?
    if !opens u then 1
    else if u == 95 && wordUnit unicode before && next.any (· != 42) then run
    else if (u == 42 || u == 95 || u == 126) && next.any BlockCuts.space then run
    else if u == 92 && afterSlash unicode rest then 1
    else if u == 60 && rest.head? == some 32 then 1
    else if u == 91 then ((bracket unicode u rest).map (· + 1)).getD 0
    else 0

/-- Position of the first unit that could still open a span, or the length. -/
def firstOpener : Nat → Option UInt16 → Text → Nat
  | 0, _, _ => 0
  | fuel + 1, before, raw =>
    match inert unicode before raw with
    | 0 => 0
    | n => n + firstOpener fuel (raw.take n).getLast? (raw.drop n)

/-- Two units with the start of a word between them. -/
def word (u v : UInt16) : Bool :=
  ((u == 32 || u == 10) && !BlockCuts.space v) ||
    (([0xff0c, 0x3002, 0x3001, 0xff1a, 0xff1b, 0xff01, 0xff1f, 0xff08, 0xff09, 0x300a, 0x300b,
        0x201c, 0x201d] : Text).contains u &&
      !(0xfe00 ≤ v && v ≤ 0xfe0f) && v != 119 && v != 87 && !BlockCuts.space v && !opens v)

/-- The last start of a word up to this position, or 0. -/
def lastWord (raw : Text) : Nat → Nat
  | 0 => 0
  | n + 1 => match raw.drop n with
    | u :: v :: _ => if word u v then n + 1 else lastWord raw n
    | _ => lastWord raw n

/-- No space and no parentheses, except pairs without another one inside. -/
def paired : Bool → Text → Bool
  | inside, [] => !inside
  | inside, u :: rest =>
    if u == 40 then !inside && paired true rest
    else if u == 41 then inside && paired false rest
    else (inside || !BlockCuts.space u) && paired inside rest

def free (units text : Text) : Bool := !text.any units.contains

/-- A link or an image with a simple label, destination and title. -/
def simpleLink (s : Span) (text raw : Text) : Bool :=
  if s.kind == .link && s.autolink then free [92, 96, 91, 42, 95, 126, 60] raw
  else
    free [91, 93, 92, 96, 60] text && paired false s.href &&
    free [91, 93, 92, 96, 60, 62] s.href && free [40, 41, 91, 93, 92, 96, 60, 62, 34] s.title &&
    raw == (if s.kind == .image then [33] else []) ++ [91] ++ text ++ [93, 40] ++ s.href ++
      (if s.title.isEmpty then [] else [32, 34] ++ s.title ++ [34]) ++ [41]

/-- `</name>` or `<name>` without attributes. -/
def bareTag (raw : Text) : Bool :=
  let name := (match raw.drop 1 with | 47 :: rest => rest | rest => rest).dropLast
  let ascii (u : UInt16) := (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)
  raw.head? == some 60 && raw.getLast? == some 62 && name.head?.any ascii &&
    name.all fun u => ascii u || BlockCuts.digit u || u == 45

/-- No later text can change this span, and it changes no later one. -/
def selfContained (s : Span) : Bool :=
  let simple := free [92, 96, 91, 42, 95, 126, 60]
  match s.kind with
  | .em | .strong | .del => simple s.text || (s.kind == .em && match s.children with
      | [c] => c.kind == .strong && s.raw.head? == s.text.head? && c.raw == s.text && simple c.text
      | _ => false)
  | .code | .escape | .br => true
  | .html => !s.inside && bareTag s.raw
  | .link => match s.children with
    | [c] =>
      if c.kind == .image && s.text == c.raw then
        simpleLink c c.text c.raw && simpleLink s [] (s.raw.take 1 ++ s.raw.drop (c.raw.length + 1))
      else simpleLink s s.text s.raw
    | _ => simpleLink s s.text s.raw
  | .image => simpleLink s s.text s.raw
  | .text | .other => false

def mark (u : UInt16) : Bool := ([46, 44, 33, 63, 59, 58] : Text).contains u

/-- A space, optionally after punctuation. -/
def spaced : Text → Bool
  | 32 :: _ => true
  | u :: 32 :: _ => mark u
  | _ => false

/-- A complete character that opens nothing. -/
def solid : Text → Bool
  | u :: rest => (Plain.high u && rest.head?.any Plain.low) ||
      !(BlockCuts.space u || opens u || Plain.high u || Plain.low u)
  | [] => false

/-- The text after a span shows that the span has ended. -/
def settles (next : Text) : Bool :=
  spaced next || solid next || (next.head? == some 10 && solid (next.drop 1))

/-- A unit of the local part of an address. -/
def address (u : UInt16) : Bool :=
  (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122) || BlockCuts.digit u ||
    ([46, 95, 43, 64, 45] : Text).contains u

structure Place where
  /-- How many spans are final. -/
  index : Nat
  /-- The settled start of the text after them. -/
  head : Text
  /-- The length of both. -/
  cut : Nat
  deriving DecidableEq

/-- `advance` from the span with this index, which starts at this offset. `known` is the
settled start of the first span, if this is a text. -/
def advance (index offset : Nat) (known : Text) (found : Place) : List Span → Place
  | [] => found
  | s :: rest =>
    if s.kind == .text then
      let raw := s.raw.drop known.length
      let limit := firstOpener unicode raw.length none raw
      let word := if s.text == s.raw then lastWord raw (min limit (raw.length - 1)) else 0
      let found := if word = 0 then found else ⟨index, known ++ raw.take word, offset + word⟩
      if limit < raw.length then found
      else advance (index + 1) (offset + raw.length) [] found rest
    else match rest with
      | [] => found
      | next :: _ =>
        let ended := offset + s.raw.length
        if !selfContained s || (s.raw.getLast?.any address && next.raw.head?.any address) then found
        else if if s.kind == .link && s.autolink then spaced next.raw else settles next.raw then
          advance (index + 1) ended [] ⟨index + 1, [], ended⟩ rest
        else if s.kind == .html then advance (index + 1) ended [] found rest
        else found

/-- The start of the paragraph. -/
def Place.zero : Place := ⟨0, [], 0⟩

/-- The last cut in these spans of the whole paragraph. The search starts at an earlier one. -/
def Place.next (p : Place) (spans : List Span) : Place :=
  advance unicode p.index p.cut p.head p (spans.drop p.index)

end Incremental.Settle
