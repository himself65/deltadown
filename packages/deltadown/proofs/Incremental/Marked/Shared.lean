import Incremental.Marked.Parse

/-!
# The allowance that all items share

In `Parse` each item is read as if no other item had drawn on the shared part of what can be
lexed ahead. Here is the lexer that shares it, which is the one of Marked.
-/
namespace Incremental.Marked
open List

/-- The lexer of a document counts what is left of the shared part. -/
def Counter.shared (unicode : Unicode) : Counter Allowance where
  opens inQuote := Allowance.opens (lexAhead unicode inQuote)
  close count := { count with lexed := 0 }
  spend _ count := some count
  ahead := false

/-- The blocks of a document and its definitions, like `blocks`. -/
def sharedBlocks (unicode : Unicode) (src : Text) (spare : Nat := 20000) : List Token × Links :=
  (((Counter.shared unicode).level unicode (src.length + 1)).run {} [] src { spare }).elim ([], []) Prod.fst

/-- `lex` in Lexer.ts: the tokens of a document and its definitions. -/
def lexShared (unicode : Unicode) (src : Text) (spare : Nat := 20000) : List Token × Links :=
  let (tokens, links) := sharedBlocks unicode src spare
  (tokens.map (fill (inline unicode links)), links)

end Incremental.Marked
