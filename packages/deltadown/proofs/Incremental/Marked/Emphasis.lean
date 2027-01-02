import Incremental.Marked.Mask

/-!
# Emphasis and deleted text

`emStrong` and `del` look for a closing run in the mask. The regular expressions
for closing runs have one case for each kind of character before and after the run.
Here `delimiters` lists all runs of a text, and `pair` is the loop over them.
-/
namespace Incremental.Marked
open List

/-- How a character next to a run counts. -/
inductive Side where
  | space | mark | other
  deriving DecidableEq

/-- With `tilde` the character `~` is an ordinary one, as in the rules for `*`. -/
def Unicode.side (unicode : Unicode) (tilde : Bool) (c : Nat) : Side :=
  if whitePoint c then .space
  else if !(tilde && c == 126) && unicode.isMark c then .mark else .other

/-- What a run can do. -/
inductive Role where
  | opens | closes | either
  deriving DecidableEq

/-- The six cases. In the rule for `_` a run inside of a word does nothing. -/
def role (inWord : Bool) : (before after : Side) → Option Role
  | .space, .space => none
  | _, .space => some .closes
  | .space, _ => some .opens
  | .other, .mark => some .closes
  | .mark, .mark => some .either
  | .mark, .other => some .opens
  | .other, .other => if inWord then some .either else none

structure Delimiter where
  /-- The place of the character before the run, and its size. -/
  place : Nat
  width : Nat
  length : Nat
  role : Role

/-- All runs of `u`. `before` is the place, the code and the size of the last character. -/
def delimiters (unicode : Unicode) (u : UInt16) :
    Nat → (place : Nat) → (before : Option (Nat × Nat)) → Text → List Delimiter
  | 0, _, _, _ => []
  | n + 1, place, before, s =>
    match point s with
    | none => []
    | some (c, size) =>
      if c != u.toNat then delimiters unicode u n (place + size) (some (c, size)) (s.drop size)
      else
        let length := runOf u s
        let after := s.drop length
        -- Before the next character the rule for `*` skips `~`.
        let seen := if u == 42 then after.dropWhile (· == 126) else after
        let side := match point seen with
          | some (c, _) => unicode.side false c
          | none => .space
        let here := before.bind fun (c, width) =>
          (role (u != 95) (unicode.side (u == 42) c) side).map fun role =>
            { place := place - width, width, length, role }
        here.toList ++ delimiters unicode u n (place + length) (some (c, 1)) after

/-- The first case of the two rules skips a run inside of a span of the other kind. -/
def orphan (u other : UInt16) (s : Text) : Nat :=
  let plain := fun v => v != 42 && v != 95
  let first := s.takeWhile plain
  let double := [other, other]
  let inner := s.drop (first.length + 2)
  let second := inner.takeWhile plain
  let third := (inner.drop (second.length + 1)).takeWhile plain
  if double.isPrefixOf (s.drop first.length) && (inner.drop second.length).head? == some u &&
      double.isPrefixOf (inner.drop (second.length + 1 + third.length))
    then first.length + 2 + second.length + 1 + third.length else 0

/-- `[ \t\n\r\f]` -/
def asciiSpace (u : UInt16) : Bool := blankUnit u || u == 13 || u == 12

/-- All runs of `u` that do not follow a space: where they start and how long they are. -/
def closers (u : UInt16) : Nat → (place : Nat) → (spaced : Bool) → Text → List (Nat × Nat)
  | 0, _, _, _ => []
  | n + 1, place, spaced, s =>
    match s with
    | [] => []
    | v :: after =>
      if v == u then
        let length := runOf u s
        (if spaced then [] else [(place, length)]) ++ closers u n (place + length) false (s.drop length)
      else closers u n (place + 1) (asciiSpace v) after

/-- `lastPossibleEmStrongCloserIndex` and `lastPossibleDelCloserIndex` -/
def lastCloser (u : UInt16) (masked : Text) : Int :=
  match (closers u masked.length 0 true masked).getLast? with
  | some (place, _) => place
  | none => -1

/-- The variables of the loop in `emStrong`. -/
structure Pairing where
  /-- `delimTotal` -/
  total : Int
  /-- `midDelimTotal` -/
  mid : Int := 0
  /-- `midOpenTotal` -/
  opened : Int := 0
  /-- `midOpenLength` -/
  openedLast : Int := 0
  /-- `lastPossibleEmStrongCloserIndexInWindow` -/
  limit : Int

/-- What does not change in the loop. -/
structure Opener where
  mark : UInt16
  /-- `lLength` -/
  length : Int
  /-- `runLength` -/
  whole : Int
  /-- `openerCanClose` -/
  canClose : Bool
  /-- `midRun` -/
  inRun : Bool
  /-- The mask after the run. -/
  window : Text

/-- The loop in `emStrong`: how much of the window the span has, and the length of its
closing run. -/
def pair (o : Opener) : Pairing → List Delimiter → Option (Int × Int)
  | _, [] => none
  | p, d :: more =>
    if p.limit < d.place then none
    else
      let length : Int := d.length
      let closesRun := p.total - o.length < length
      let closesMid := length ≤ p.opened &&
        ((p.openedLast + length) % 3 != 0 || !(p.openedLast % 3 != 0 || length % 3 != 0)) &&
        !(o.window.take d.place).contains (if o.mark == 42 then 95 else 42)
      if d.role == .opens then pair o { p with total := p.total + length } more
      else if (d.role == .either || (o.canClose && closesRun)) &&
          o.whole % 3 != 0 && (o.whole + length) % 3 == 0 then
        if o.inRun && d.role == .either then none
        else if closesMid then
          pair o { p with mid := p.mid - length, opened := p.opened - length } more
        else if d.role == .either then
          pair o { p with mid := p.mid + length, opened := p.opened + length, openedLast := length } more
        else pair o { p with mid := p.mid + length } more
      else
        let stop := d.place + d.width + d.length
        if closesMid && p.total ≤ length then
          if length != p.opened || p.limit < stop then none
          else pair o { p with
            opened := 0, mid := p.mid - length
            limit := if (o.window.drop stop).contains o.mark
              then stop + (o.window.drop stop).idxOf o.mark else -1 } more
        else
          let total := p.total - length
          if 0 < total then
            pair o { p with total, opened := if closesRun then 0 else p.opened } more
          else some ((d.place + d.width : Nat), min length (length + total + p.mid))

/-- `inline.punctuation`: a space or punctuation, but not `*` or `_`. -/
def Unicode.isBorder (unicode : Unicode) (c : Nat) : Bool :=
  c != 42 && c != 95 && (whitePoint c || unicode.isMark c)

/-- `emStrong`: how long the span is, and how many delimiters of it are not its text.
`before` is `prevChar`. -/
def emphasis (unicode : Unicode) (masked : Text) (before : Option Nat) (s : Text) : Option (Nat × Nat) :=
  let u := s.headD 0
  let start := masked.length - s.length
  let last := lastCloser u masked
  let length := runOf u s
  (point (s.drop length)).bind fun (c, _) =>
    let prior := masked.take start
    let earlier := runOf u prior.reverse
    let runBefore := lastPoint (prior.take (prior.length - earlier))
    let isMark (c : Option Nat) := c.any fun c => c == 42 || c == 95 || unicode.isBorder c
    let inRun := before == some u.toNat
    let before := if earlier != 0 then runBefore else before
    let next := unicode.side true c
    let isWord := before.any fun c =>
      unicode.letter c || unicode.number c || unicode.mark c || unicode.format c
    if last ≤ start || next == .space || (u == 95 && next == .other && isWord) ||
        !(next != .mark || before.isNone || isMark before) || last < start + length then none
    else
      let window := masked.drop (start + length)
      let o : Opener := {
        mark := u, length, whole := earlier + length, inRun, window
        canClose := runBefore.any (fun c => !whitePoint c) &&
          (next == .mark || (u == 42 && !isMark runBefore)) }
      let skipped := orphan u (if u == 42 then 95 else 42) window
      (pair o { total := length, limit := last - (start + length) }
        (delimiters unicode u window.length skipped none (window.drop skipped))).map fun (size, close) =>
          ((length + size + close).toNat, if min (length : Int) close % 2 != 0 then 1 else 2)

/-- The loop in `del`. Its rules match no run of three or more, and `length` is one or two. -/
def pairDel (length : Nat) (limit : Int) : (total : Int) → List Delimiter → Option Nat
  | _, [] => none
  | total, d :: more =>
    if limit < d.place then none
    else if d.length != length then pairDel length limit total more
    else if d.role == .opens then pairDel length limit (total + length) more
    else if 0 < total - length then pairDel length limit (total - length) more
    else some (d.place + d.width)

/-- `del`, like `emphasis` -/
def deleted (unicode : Unicode) (masked : Text) (before : Option Nat) (s : Text) : Option (Nat × Nat) :=
  let start := masked.length - s.length
  let last := lastCloser 126 masked
  let length := runOf 126 s
  (point (s.drop length)).bind fun (c, _) =>
    let next := unicode.side false c
    if last ≤ start || length == 0 || 2 < length || next == .space ||
        !(next != .mark || before.isNone || before.any (fun c => c == 42 || c == 95 || unicode.isBorder c) ||
          (masked.take start).getLast? == some 95) || last < start + length then none
    else
      let window := masked.drop (start + length)
      (pairDel length (last - (start + length)) length (delimiters unicode 126 window.length 0 none window)).map
        fun size => (length + size + length, length)

end Incremental.Marked
