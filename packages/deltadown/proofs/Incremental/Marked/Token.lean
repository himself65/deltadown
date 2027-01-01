import Incremental.Affected
import Incremental.Plain
import Incremental.Marked.Text

/-!
# Tokens

One tree for blocks and for inline tokens. The block phase leaves a job in each
token that has text, and `fill` puts in what the inline phase reads in it. Marked
does the same with its `inlineQueue`.
-/
namespace Incremental.Marked
open List

inductive Align where
  | none | left | center | right
  deriving DecidableEq, Repr

/-- What a token has besides its source and its children. -/
inductive Info where
  | space
  /-- Without `lang` this is indented code. -/
  | code (text : Text) (lang : Option Text)
  | heading (depth : Nat) (text : Text)
  | hr
  | quote (text : Text)
  | list (start : Option Nat) (loose : Bool)
  | item (text : Text) (task : Bool) (checked : Option Bool) (loose : Bool)
  | checkbox (checked : Bool)
  | html (text : Text) (pre : Bool)
  | definition (label href : Text) (title : Option Text)
  | table (align : List Align)
  | row
  | cell (text : Text) (header : Bool) (align : Align)
  | paragraph (text job : Text)
  | textBlock (text job : Text)
  /-- The inline tokens. -/
  | escape (text : Text)
  | tag (text : Text) (inLink inRaw : Bool)
  /-- `auto` is the field `autolink`. -/
  | link (image auto : Bool) (href : Text) (title : Option Text) (text : Text)
  /-- Plain text. The field `escaped` is missing in some tokens. -/
  | words (text : Text) (escaped : Option Bool)
  | strong (text : Text)
  | em (text : Text)
  | codespan (text : Text)
  | br
  | del (text : Text)
  deriving DecidableEq, Repr

inductive Token where
  | node (raw : Text) (info : Info) (children : List Token)
  deriving Repr

namespace Token

def raw : Token → Text
  | node raw _ _ => raw

def info : Token → Info
  | node _ info _ => info

def children : Token → List Token
  | node _ _ children => children

end Token

/-- The text that the inline phase reads. -/
def Info.job : Info → Option Text
  | .heading _ text => some text
  | .cell text _ _ => some text
  | .paragraph _ job => some job
  | .textBlock _ job => some job
  | _ => none

mutual
/-- Put the results into all jobs. Only a checkbox can stand before them. -/
def fill (read : Text → List Token) : Token → Token
  | .node raw info children => match info.job with
    | some job => .node raw info (children ++ read job)
    | none => .node raw info (fillAll read children)

def fillAll (read : Text → List Token) : List Token → List Token
  | [] => []
  | t :: tokens => fill read t :: fillAll read tokens
end

theorem fillAll_eq (read : Text → List Token) (tokens : List Token) :
    fillAll read tokens = tokens.map (fill read) := by
  induction tokens with
  | nil => rw [fillAll]; rfl
  | cons t tokens ih => rw [fillAll, ih]; rfl

/-- Definitions in the order of the source. The first one of a label counts. -/
abbrev Links := Affected.Dict

/-- Tables of Unicode that Marked takes from the JavaScript engine. -/
structure Unicode extends Plain.Unicode where
  /-- `\p{P}` -/
  punctuation : Nat → Bool
  /-- `\p{S}` -/
  symbol : Nat → Bool
  /-- `\p{Cf}` -/
  format : Nat → Bool
  /-- `toLowerCase().toUpperCase().toLowerCase()`, except for U+0131 -/
  fold : Text → Text

/-- `[ \t\r\n]+` becomes one space. -/
def collapse : Text → Text
  | [] => []
  | u :: rest =>
    if blankUnit u || u == 13 then
      match rest with
      | v :: _ => if blankUnit v || v == 13 then collapse rest else 32 :: collapse rest
      | [] => [32]
    else u :: collapse rest

def normalizeLabel (unicode : Unicode) (label : Text) : Text :=
  unicode.fold (collapse (trim label))

end Incremental.Marked
