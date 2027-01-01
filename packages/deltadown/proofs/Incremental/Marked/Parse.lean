import Incremental.Marked.Blocks
import Incremental.Marked.Inline

/-!
# The complete lexer

`lex` in Lexer.ts reads all blocks first. Then it reads the text in them, when it
knows all definitions. So the blocks do not depend on the links.
-/
namespace Incremental.Marked
open List

/-- The tokens of a text, if these are the links. -/
def parse (unicode : Unicode) (links : Links) (src : Text) : List Token :=
  (blocks unicode src).1.map (fill (inline unicode links))

/-- The definitions of a text. -/
def definitions (unicode : Unicode) (src : Text) : Links := (blocks unicode src).2

/-- `lex`: the links are the definitions of the text itself. -/
def lex (unicode : Unicode) (src : Text) : List Token :=
  parse unicode (definitions unicode src) src

end Incremental.Marked
