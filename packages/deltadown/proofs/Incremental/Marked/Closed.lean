import Incremental.Marked.ProseLaws

/-!
# A code fence with its closing line

The stream keeps the text of an open fence. Once a line closes it, one LF after this line
belongs to the fence, and after a blank line the lexer goes on as in a new text.
-/
namespace Incremental.Marked
open List

section
variable {unicode : Unicode} {marker : UInt16} {width : Nat} {header inner : Text}

theorem closed_step {lexer : Lexer} {context : Context} {last : Option Token} {after : Text}
    (opener : Whole.FenceOpener marker width header) (ended : (header ++ inner).getLast? = some 10)
    (still : FenceEnd.closes marker width inner = false) (ends : after = [] ∨ ∃ x, after = 10 :: x) :
    step unicode lexer context last (header ++ inner ++ replicate width marker ++ after) =
      some (single (header ++ inner ++ replicate width marker) (codeToken header (header ++ inner ++ replicate width marker)
        (Fence.parseOpen header inner).text).info) := by
  have lf : marker ≠ 10 := by rcases opener.1 with rfl | rfl <;> decide
  have space : marker ≠ 32 := by rcases opener.1 with rfl | rfl <;> decide
  have pos : 0 < width := by have := opener.2.1; omega
  have rows : Rows inner := by
    rw [rows_iff]
    by_cases none : inner = []
    · exact .inl none
    · right
      rw [getLast?_append] at ended
      cases last : inner.getLast? with
      | none => exact absurd (getLast?_eq_none_iff.mp last) none
      | some u => rw [last] at ended; exact ended
  have read := fenceBody_closed (a := []) lf space pos rfl rows still ends
  have := fence_step (unicode := unicode) (lexer := lexer) (context := context) (last := last) opener read
  simpa only [append_assoc] using this

theorem closed_more (opener : Whole.FenceOpener marker width header) :
    header ++ inner ++ replicate width marker ≠ [] := by
  obtain ⟨info, rfl, _⟩ := opener.2.2
  simp

theorem closed_first {context : Context} {after : Text} (opener : Whole.FenceOpener marker width header)
    (ended : (header ++ inner).getLast? = some 10) (still : FenceEnd.closes marker width inner = false)
    (ends : after = [] ∨ ∃ x, after = 10 :: x) :
    First context unicode (header ++ inner ++ replicate width marker) after
      (codeToken header (header ++ inner ++ replicate width marker) (Fence.parseOpen header inner).text).info [] :=
  .of_step (closed_more opener) (closed_step opener ended still ends)

/-- One LF after the closing line belongs to the raw. -/
theorem closed_law (context : Context) (links : Links) {after : Text} (opener : Whole.FenceOpener marker width header)
    (ended : (header ++ inner).getLast? = some 10) (still : FenceEnd.closes marker width inner = false)
    (ends : after = [] ∨ after = [10]) :
    parse context unicode links (header ++ inner ++ replicate width marker ++ after) =
      [codeToken header (header ++ inner ++ replicate width marker ++ after) (Fence.parseOpen header inner).text] ∧
    definitions context unicode (header ++ inner ++ replicate width marker ++ after) = [] :=
  (closed_first opener ended still (ends.imp_right fun h => ⟨[], h⟩)).alone ends links

/-- After a blank line the lexer goes on as in a new text. -/
theorem closed_gap_law (context : Context) (links : Links) {rest : Text}
    (opener : Whole.FenceOpener marker width header)
    (ended : (header ++ inner).getLast? = some 10) (still : FenceEnd.closes marker width inner = false)
    (next : rest = [] ∨ Quick.visible rest) (none : definitions context unicode rest = []) :
    parse context unicode links (header ++ inner ++ replicate width marker ++ ([10, 10] ++ rest)) =
      codeToken header (header ++ inner ++ replicate width marker) (Fence.parseOpen header inner).text ::
        spaceToken [10, 10] :: parse context unicode links rest ∧
    definitions context unicode (header ++ inner ++ replicate width marker ++ ([10, 10] ++ rest)) = [] :=
  (closed_first opener ended still (.inr ⟨10 :: rest, rfl⟩)).gap (anew_visible next) none links

end

end Incremental.Marked
