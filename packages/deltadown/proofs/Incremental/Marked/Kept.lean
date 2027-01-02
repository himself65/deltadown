import Incremental.Marked.Parse
import Incremental.Marked.Steps

/-!
# No text gets lost

The raws of the tokens together are the text. Everything that finds a place in the
source from the lengths of the raws depends on this.
-/
namespace Incremental.Marked
open List

theorem fill_raw (read : Text → List Token) (t : Token) : (fill read t).raw = t.raw := by
  cases t
  unfold fill
  split <;> rfl

theorem parse_raws (context : Context) (unicode : Unicode) (links : Links) (src : Text) :
    ((parse context unicode links src).map Token.raw).flatten = src := by
  have same : Token.raw ∘ fill (inline unicode links) = Token.raw := funext (fill_raw _)
  rw [parse, map_map, same]
  exact run_raws (fun _ none => by simp at none)

theorem lex_raws (unicode : Unicode) (src : Text) :
    ((lex unicode src).map Token.raw).flatten = src := parse_raws {} unicode _ src

end Incremental.Marked
