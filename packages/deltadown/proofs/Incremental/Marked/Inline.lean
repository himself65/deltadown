import Incremental.Marked.Emphasis

/-!
# The inline lexer

`inlineTokens` in Lexer.ts. What one span holds is read by the lexer of the next
level, and `inline` has enough levels for the whole text.
-/
namespace Incremental.Marked
open List

/-- The fields of `state` that inline tokenizers read. -/
structure State where
  inLink : Bool := false
  /-- `inRawBlock` -/
  inRaw : Bool := false
  /-- `linkEmitted` -/
  emitted : Bool := false

/-- The function for the text in a span. -/
abbrev Nested := State → Text → List Token × State

/-- One token of the source. -/
structure Piece where
  token : Token
  size : Nat
  state : State
  /-- `prevChar` for the next token. It is none if this token is not plain text. -/
  before : Option Nat := none

section
variable (unicode : Unicode) (find : Text → Option Affected.Target) (nested : Nested)
variable (state : State) (s : Text)

/-- Plain text, which is joined to the text before it. -/
def plainRun (size : Nat) (before : Option Nat) : Piece :=
  let raw := s.take size
  { token := .node raw (.words raw (some state.inRaw)) [], size, state, before }

def escapePiece : Option Piece :=
  match s with
  | 92 :: u :: _ => if punctuation u then some { token := .node [92, u] (.escape [u]) [], size := 2, state }
    else none
  | _ => none

/-- `^<name[\s>]` for the names of the two rules for raw text, after `<` or `</`. -/
def rawName (s : Text) : Bool :=
  let name := (s.takeWhile letter).map lower
  [units "pre", units "code", units "kbd", units "script"].contains name &&
    (s.drop name.length).head?.any fun u => white u || u == 62

def tagPiece : Option Piece :=
  (tagSize s).map fun size =>
    let raw := s.take size
    let fold := raw.map lower
    let inLink := if state.inLink then !(units "</a>").isPrefixOf fold else (units "<a ").isPrefixOf fold
    let inRaw := if state.inRaw then !((units "</").isPrefixOf raw && rawName (raw.drop 2))
      else rawName (raw.drop 1)
    { token := .node raw (.tag raw inLink inRaw) [], size, state := { state with inLink, inRaw } }

/-- `outputLink` -/
def outputLink (b : Bracket) (target : Affected.Target) : Option Piece :=
  let (children, after) := nested { state with inLink := true, emitted := false } b.label
  if !b.isImage && after.emitted then none
  else some {
    token := .node (s.take b.size) (.link b.isImage false target.href
      (target.title.filter (!·.isEmpty)) (unescapeLabel b.label.length b.label)) children
    size := b.size
    state := { state with
      inRaw := if b.isImage then state.inRaw else after.inRaw
      emitted := if b.isImage then state.emitted else true } }

/-- The label ends inside of HTML or an autolink. -/
def Bracket.isCut (b : Bracket) : Bool :=
  endsInTag (b.label.length + 1) b.label.length (s.drop (if b.isImage then 2 else 1))

def linkPiece : Option Piece :=
  (linkRule s).bind fun b =>
    if b.isCut s then none
    else
      let href := if b.href.head? == some 60 then (b.href.drop 1).dropLast else b.href
      outputLink nested state s b ⟨unescape href, b.title.map unescape⟩

def refPiece : Option Piece :=
  (refRule s).bind fun b =>
    if b.isCut s then none
    else match find b.ref with
      | some target => outputLink nested state s b target
      | none =>
        let raw := s.take 1
        some { token := .node raw (.words raw (if state.inRaw then some true else none)) [], size := 1, state }

def spanPiece (info : Text → Info) (size outer : Nat) : Piece :=
  let raw := s.take size
  let text := (raw.drop outer).take (raw.length - 2 * outer)
  let (children, after) := nested state text
  { token := .node raw (info text) children, size, state := after }

/-- The fast path for a run without a partner. It also changes `prevChar`. -/
def surplusPiece (masked : Text) (mails : List (Nat × Nat)) (before : Option Nat) : Option Piece :=
  let u := s.headD 0
  if u != 42 && u != 95 && u != 126 then none
  else
    let place := masked.length - s.length
    let run := runOf u s
    let inMail := u == 95 && !state.inLink &&
      (mails.find? fun (_, stop) => place < stop).any fun (start, _) => start ≤ place
    if inMail then none
    else if lastCloser u masked ≤ place then some (plainRun state s run (some u.toNat))
    else
      let partners := (((closers u masked.length 0 true masked).filter fun (start, _) =>
        place + run ≤ start).map (·.2)).sum
      if u == 126 || run ≤ 2 || run ≤ partners then none
      else some (plainRun state s (run - partners) (if u == 95 then before else some u.toNat))

def emphasisPiece (masked : Text) (before : Option Nat) : Option Piece :=
  let u := s.headD 0
  if u == 42 || u == 95 then
    (emphasis unicode masked before s).map fun (size, outer) =>
      spanPiece nested state s (if outer == 1 then .em else .strong) size outer
  else if u == 126 then
    (deleted unicode masked before s).map fun (size, outer) => spanPiece nested state s .del size outer
  else none

def codePiece : Option Piece :=
  (codeSpan s).map fun (run, close) =>
    let text := ((s.take close).drop run).map fun u => if u == 10 then 32 else u
    let text := if text.any (· != 32) && text.head? == some 32 && text.getLast? == some 32
      then (text.drop 1).dropLast else text
    { token := .node (s.take (close + run)) (.codespan text) [], size := close + run, state }

def breakPiece : Option Piece :=
  let size := breakSize s
  if size == 0 then none else some { token := .node (s.take size) .br [], size, state }

/-- A link that shows its own address. -/
def autoPiece (size : Nat) (raw text href : Text) : Piece :=
  { token := .node raw (.link false true href none text) [.node text (.words text none) []], size, state }

def autolinkPiece : Option Piece :=
  (autolinkSize s).map fun (size, isMail) =>
    let text := (s.take (size - 1)).drop 1
    autoPiece state size (s.take size) text (if isMail then units "mailto:" ++ text else text)

def urlPiece : Option Piece :=
  (urlSize s).map fun (size, kind) =>
    let raw := if kind == .email then s.take size
      else (trimLink size (s.take size).reverse).reverse
    let isProtocol := protocolSize s != 0
    let text := if kind == .www || isProtocol then raw else unescape raw
    autoPiece state raw.length raw text (match kind with
      | .email => units "mailto:" ++ text
      | .www => units "http://" ++ text
      | .other => text)

def wordsPiece (before : Option Nat) : Piece :=
  let size := wordsSize s
  let raw := s.take size
  { token := .node raw (.words (if state.inRaw then raw else decode raw) (some state.inRaw)) []
    size, state, before := if raw.getLast? == some 95 then before else lastPoint raw }

/-- `url` or plain text. Plain text stops before an address. -/
def plainPiece (length : Nat) (mails : List (Nat × Nat)) (before : Option Nat) : Piece :=
  let place := length - s.length
  let mail := if state.inLink then none else mails.find? fun (_, stop) => place < stop
  let isMail := mail.any fun (start, _) => start ≤ place
  let url := if !state.inLink && (isMail || (s.head?.any ((units "hHfFwmx").contains) && urlStart s))
    then urlPiece state s else none
  url.getD (wordsPiece state (match mail with
    | some (start, _) => if place < start then s.take (start - place) else s
    | none => s) before)

/-- The first tokenizer that matches. -/
def piece (masked : Text) (mails : List (Nat × Nat)) (before : Option Nat) : Piece :=
  (escapePiece state s <|> tagPiece state s <|> linkPiece nested state s <|>
    refPiece find nested state s <|> surplusPiece state s masked mails before <|>
    emphasisPiece unicode nested state s masked before <|> codePiece state s <|> breakPiece state s <|>
    autolinkPiece state s).getD (plainPiece state s masked.length mails before)
end

/-- Two tokens of plain text become one, if they agree on `escaped`. -/
def Token.join (last t : Token) : Option Token :=
  match last, t with
  | .node raw (.words text escaped) children, .node raw' (.words text' escaped') _ =>
    if escaped.getD false == escaped'.getD false
      then some (.node (raw ++ raw') (.words (text ++ text') escaped) children) else none
  | _, _ => none

/-- The loop of `#tokenizeInlines` -/
def pass (unicode : Unicode) (find : Text → Option Affected.Target) (nested : Nested)
    (masked : Text) (mails : List (Nat × Nat)) :
    State → (before : Option Nat) → (last : Option Token) → Text → List Token × State
  | state, before, last, s =>
    if _h : s = [] then (last.toList, state)
    else
      let p := piece unicode find nested state s masked mails before
      let more t := pass unicode find nested masked mails p.state p.before (some t) (s.drop (p.size - 1 + 1))
      match last.bind (·.join p.token) with
      | some t => more t
      | none => let (tokens, state) := more p.token; (last.toList ++ tokens, state)
termination_by _ _ _ s => s.length
decreasing_by
  have := length_pos_iff.mpr _h
  simp only [length_drop]
  omega

/-- `inlineTokens` for texts with up to `n` spans in each other. -/
def inlineAt (unicode : Unicode) (find : Text → Option Affected.Target) : Nat → Nested
  | 0, state, _ => ([], state)
  | n + 1, state, s => pass unicode find (inlineAt unicode find n)
      (mask unicode (fun label => (find label).isSome) s) (emails s.length 0 true s) state none none s

/-- The target of a label. -/
def Links.find (unicode : Unicode) (links : Links) (label : Text) : Option Affected.Target :=
  links.lookup (normalizeLabel unicode label)

/-- The tokens of one text. -/
def inline (unicode : Unicode) (links : Links) (s : Text) : List Token :=
  (inlineAt unicode (links.find unicode) s.length {} s).1

end Incremental.Marked
