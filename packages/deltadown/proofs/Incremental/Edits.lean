import Incremental.Quick

/-!
# Another body for the last closed tag

An application can declare tags whose body is literal. Some models complete a tag
before they fill its body, so a snapshot replaces text in front of the closing tag.
`editTagBody` in src/inline.ts then keeps the paragraph and changes only the tag.

One law says how Marked reads a paragraph that ends with such a tag: the spans
before the tag do not depend on its body.
-/
namespace Incremental.Edits
open List
open Whole (Text Grammar)

/-- One line: prose, the opening tag, the body and the closing tag. -/
structure Line where
  lead : Text
  opening : Text
  body : Text
  close : Text

def Line.raw (l : Line) : Text := l.lead ++ l.opening ++ l.body ++ l.close

/-- `unsafeBody` in src/inline.ts. The last alternative is the name of a mask. -/
def literal (body : Text) : Bool :=
  !(body.any fun u => ([60, 96, 13, 10, 0x2028, 0x2029, 91, 93, 124, 92] : Text).contains u) &&
    decide (¬ [109, 105, 113] <:+: body)

/-- Where a unit of an opening tag stands. -/
inductive Place where
  | gap | space | key | named | value | quoted (mark : UInt16) | bare

/-- Attributes: `key`, `key=value`, `key="value"` or `key='value'`, each after a space.
Spaces can stand around the equals sign. -/
def attributes : Place → Text → Bool
  | .value, [] | .quoted _, [] => false
  | _, [] => true
  | .gap, u :: rest => Quick.blank u && attributes .space rest
  | .space, u :: rest =>
    if Quick.blank u then attributes .space rest
    else (HtmlOpener.letter u || u == 58 || u == 95) && attributes .key rest
  | .key, u :: rest =>
    if Quick.blank u then attributes .named rest
    else if u == 61 then attributes .value rest
    else (HtmlOpener.letter u || HtmlOpener.digit u || [58, 95, 46, 45].contains u) &&
      attributes .key rest
  | .named, u :: rest =>
    if Quick.blank u then attributes .named rest
    else if u == 61 then attributes .value rest
    else (HtmlOpener.letter u || u == 58 || u == 95) && attributes .key rest
  | .value, u :: rest =>
    if Quick.blank u then attributes .value rest
    else if u == 34 || u == 39 then attributes (.quoted u) rest
    else !BlockCuts.space u && attributes .bare rest
  | .quoted mark, u :: rest => attributes (if u == mark then .gap else .quoted mark) rest
  | .bare, u :: rest =>
    if Quick.blank u then attributes .space rest
    else !BlockCuts.space u && attributes .bare rest

/-- `<name attributes>` for this name. -/
def opens (name opening : Text) : Bool :=
  let inside := (opening.drop (name.length + 1)).dropLast
  opening == 60 :: name ++ inside ++ [62] && attributes .gap inside &&
    !inside.any fun u => ([60, 62, 10, 13, 0x2028, 0x2029, 91] : Text).contains u

/-- The text after the next run of exactly `n` backticks. -/
def closes (n : Nat) : Nat → Text → Option Text
  | 0, _ => none
  | fuel + 1, text =>
    let ticks := text.dropWhile (· != 96)
    let rest := ticks.dropWhile (· == 96)
    if ticks.isEmpty then none
    else if (ticks.takeWhile (· == 96)).length == n then some rest
    else closes n fuel rest

/-- No code span that starts in this text ends in the tag after it. -/
def spansEnd (opening : Text) : Nat → Text → Bool
  | 0, text => text.isEmpty
  | _ + 1, [] => true
  | fuel + 1, u :: rest =>
    if u == 92 then spansEnd opening fuel (rest.drop 1)
    else if u == 96 then
      let n := (rest.takeWhile (· == 96)).length + 1
      let more := rest.dropWhile (· == 96)
      match closes n (more.length + 1) more with
      | some after => spansEnd opening fuel after
      | none => (closes n (opening.length + 1) opening).isNone && spansEnd opening fuel more
    else spansEnd opening fuel rest

/-- The original single-tag guard. The last backslash does not escape
the tag, and a code span cannot end inside it. -/
private def proseLead (unicode : Plain.Unicode) (lead opening : Text) : Bool :=
  Quick.prose unicode (lead ++ [60]) && lead.head? != some 32 &&
    !lead.any (fun u => ([60, 91, 10, 13, 0x2028, 0x2029] : Text).contains u) &&
    (lead.reverse.takeWhile (· == 92)).length % 2 == 0 &&
    spansEnd opening lead.length lead

/-- Split at every '<'. Each earlier pair has a bare opening, a literal
body, the exact close and a literal gap before the next opening. -/
private def pairs (names : List Text) : List Text → Bool
  | [] => true
  | [_] => false
  | first :: last :: more =>
    let name := first.takeWhile (· != 62)
    let close := 47 :: name ++ [62]
    names.contains name && first[name.length]? == some 62 &&
      literal (first.drop (name.length + 1)) && close.isPrefixOf last &&
      literal (last.drop close.length) && pairs names more

def tagged (unicode : Plain.Unicode) (names : List Text) (lead opening close : Text) : Bool :=
  let earlier := match lead.splitOn 60 with
    | gap :: first :: rest =>
        (gap.isEmpty || (Quick.prose unicode (gap ++ [60]) && gap.head? != some 32)) &&
          literal gap && pairs names (first :: rest)
    | _ => false
  (proseLead unicode lead opening || earlier) &&
    names.any fun name => opens name opening && close == [60, 47] ++ name ++ [62]

structure Laws {Token Links : Type} (g : Grammar Token Links) where
  /-- The names that the application declared. -/
  names : List Text
  paragraph : Text → List Token → Token
  tag : Text → Text → Text → Token
  /-- The spans of the prose before the tag. -/
  lead : Links → Text → List Token
  line : ∀ links (l : Line), tagged g.unicode names l.lead l.opening l.close = true →
    literal l.body = true →
    g.parse links l.raw =
      [paragraph l.raw (lead links l.lead ++ [tag l.opening l.body l.close])] ∧
    g.defs l.raw = g.empty

variable {Token Links : Type} (g : Grammar Token Links) (p : Laws g)

/-- `find` is the cursor of the open paragraph. -/
def editTag (find : Text → Option Line) : Whole.Quick Token Links := fun links old _ text =>
  (find old).bind fun l =>
    let start := l.lead ++ l.opening
    let body := (text.take (text.length - l.close.length)).drop start.length
    let next : Line := { l with body }
    if tagged g.unicode p.names l.lead l.opening l.close = true ∧ literal body = true ∧ next.raw = text then
      some [p.paragraph text (p.lead links l.lead ++ [p.tag l.opening body l.close])]
    else none

theorem editTag_swaps (find : Text → Option Line) : Whole.Swaps g (editTag g p find) := by
  intro links old text out _ hit
  obtain ⟨l, _, hit⟩ := Option.bind_eq_some_iff.mp hit
  dsimp only at hit
  split at hit
  · rename_i ok
    obtain ⟨declared, safe, same⟩ := ok
    have law := p.line links ⟨l.lead, l.opening,
      (text.take (text.length - l.close.length)).drop (l.lead ++ l.opening).length, l.close⟩
      declared safe
    rw [same] at law
    exact ⟨(Option.some.inj hit).symm.trans law.1.symm, law.2⟩
  · contradiction

end Incremental.Edits
