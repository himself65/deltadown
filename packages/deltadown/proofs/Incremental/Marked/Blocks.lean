import Incremental.Marked.Ahead

/-!
# The block lexer

`blockTokens` in Lexer.ts tries the tokenizers in a fixed order, and the first
one that matches makes a token. The lexer for what is inside of lists and quotes is
one level below, and `blocks` has enough levels for the whole text.
-/
namespace Incremental.Marked
open List

section
variable (unicode : Unicode) (lexer : Lexer) (context : Context) (last : Option Token) (src : Text)

def quoteStep : Option Step :=
  (quoteToken lexer context src).map fun (token, defs) => { token, size := token.raw.length, defs }

def listStep : Option Step :=
  (listToken lexer context last src).map fun (token, defs) =>
    { token, size := token.raw.length, defs }

/-- The first tokenizer that matches. -/
def step : Option Step :=
  spaceStep last src <|> codeStep last src <|> fenceStep context src <|> headingStep src <|>
  hrStep src <|> quoteStep lexer context src <|> listStep lexer context last src <|>
  htmlStep last src <|> definitionStep unicode last src <|> tableStep context src <|>
  setextStep context last src <|> paragraphStep context last src <|> textStep context last src
end

/-- The tokens of the text, from `last` on, and the definitions in them. -/
def run (unicode : Unicode) (lexer : Lexer) (context : Context) (last : Option Token) (src : Text) :
    List Token × Links :=
  if _h : src = [] then (last.toList, [])
  else match step unicode lexer context last src with
    | none => (last.toList, [])
    | some s =>
      let (tokens, defs) := run unicode lexer context (some s.token) (src.drop (s.size - 1 + 1))
      (if s.amends then tokens else last.toList ++ tokens, s.defs ++ defs)
termination_by src.length
decreasing_by
  have := length_pos_iff.mpr _h
  simp only [length_drop]
  omega

/-- The lexer with `n` levels of containers. -/
def level (unicode : Unicode) : Nat → Lexer
  | 0 =>
    { run := fun _ tokens _ => (tokens, []), list := fun _ _ _ => none, quote := fun _ _ => none
      ahead := lexAhead unicode }
  | n + 1 =>
    let inner := level unicode n
    { run := fun context tokens src =>
        let (more, defs) := run unicode inner context tokens.getLast? src
        (tokens.dropLast ++ more, defs)
      list := listToken inner
      quote := quoteToken inner
      ahead := lexAhead unicode }

/-- The blocks of a text in this context, with their jobs, and its definitions. -/
def blocks (context : Context) (unicode : Unicode) (src : Text) : List Token × Links :=
  run unicode (level unicode src.length) context none src

end Incremental.Marked
