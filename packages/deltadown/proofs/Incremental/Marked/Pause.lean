import Incremental.Marked.Reader
import Incremental.Quick

/-!
# A blank line below a block

After a blank line the lexer goes on as in a new text. So if the first block does not read
the blank line, it stays as it is, whatever comes next.
-/
namespace Incremental.Marked
open List

/-- Blank lines between two blocks. -/
def spaceToken (raw : Text) : Token := .node raw .space []

/-- No text, or text that starts a block of its own. -/
def Anew (rest : Text) : Prop := ∀ u, rest.head? = some u → blankUnit u = false

theorem anew_visible {rest : Text} (h : rest = [] ∨ Quick.visible rest) : Anew rest := by
  rintro u first
  rcases h with rfl | ⟨v, more, rfl, seen⟩
  · simp at first
  · obtain rfl : v = u := by simpa using first
    rw [Bool.eq_false_iff]
    intro blank
    simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at blank
    rcases blank with (rfl | rfl) | rfl <;> revert seen <;> decide

theorem anew_space {rest : Text} (anew : Anew rest) : space rest = [] := by
  cases rest with
  | nil => rfl
  | cons u more =>
    unfold space
    dsimp only
    rw [takeWhile_cons, anew u rfl]
    rfl

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token} {raw rest : Text} {s : Step}

/-- The blank line is one token. -/
theorem step_gap (anew : Anew rest) :
    step unicode lexer context last (10 :: 10 :: rest) = some (single [10, 10] .space) := by
  have run : (10 :: 10 :: rest).takeWhile blankUnit = [10, 10] := by
    rw [takeWhile_cons_of_pos (by decide), takeWhile_cons_of_pos (by decide)]
    cases rest with
    | nil => rfl
    | cons u more => rw [takeWhile_cons, anew u rfl]; rfl
  have all : space (10 :: 10 :: rest) = [10, 10] := by
    unfold space
    dsimp only
    rw [run]
    split <;> rfl
  rw [step_iff]
  left
  unfold spaceStep
  rw [all]
  rcases last with _ | ⟨_, _, _⟩ <;> rfl

/-- The text after the blank line is read like a text of its own. -/
theorem run_gap (anew : Anew rest) (t : Token) :
    run unicode lexer context (some t) (10 :: 10 :: rest) =
      (t :: spaceToken [10, 10] :: (run unicode lexer context none rest).1,
        (run unicode lexer context none rest).2) := by
  rw [run_takes (by simp) (step_gap anew)]
  have alone : run unicode lexer context (some (spaceToken [10, 10])) rest =
      (spaceToken [10, 10] :: (run unicode lexer context none rest).1, (run unicode lexer context none rest).2) := by
    refine run_fresh (fun t h => ?_) fun _ => step_plain rfl (anew_space anew)
    cases h
    exact .inr rfl
  change ([t] ++ (run unicode lexer context (some (spaceToken [10, 10])) rest).1,
    [] ++ (run unicode lexer context (some (spaceToken [10, 10])) rest).2) = _
  rw [alone]
  rfl

theorem run_lf (t : Token) : run unicode lexer context (some t) [10] =
    ([.node (t.raw ++ [10]) t.info t.children], []) := by
  have first : step unicode lexer context (some t) [10] =
      some { token := .node (t.raw ++ [10]) t.info t.children, size := 1, amends := true } := by
    rw [step_iff]
    left
    cases t
    rfl
  rw [run_takes (by simp) first]
  change ([] ++ (run unicode lexer context _ []).1, [] ++ (run unicode lexer context _ []).2) = _
  rw [run_nil]
  rfl

end

section
variable {unicode : Unicode} {raw rest : Text} {s : Step}

/-- The first block ends before the blank line. -/
theorem blocks_gap (more : raw ≠ []) (anew : Anew rest)
    (first : step unicode (level unicode (raw ++ ([10, 10] ++ rest)).length) {} none (raw ++ ([10, 10] ++ rest)) = some s)
    (size : s.size = raw.length) :
    blocks unicode (raw ++ ([10, 10] ++ rest)) =
      (s.token :: spaceToken [10, 10] :: (blocks unicode rest).1, s.defs ++ (blocks unicode rest).2) := by
  rw [blocks_level unicode (n := (raw ++ ([10, 10] ++ rest)).length) (src := rest)
    (by simp only [length_append]; omega)]
  unfold blocks
  rw [run_takes (by simp [more]) first, size, drop_left]
  change ((if s.amends then [] else []) ++ (run unicode _ _ (some s.token) (10 :: 10 :: rest)).1,
    s.defs ++ (run unicode _ _ (some s.token) (10 :: 10 :: rest)).2) = _
  rw [run_gap anew, ite_self]
  rfl

/-- One LF after the block belongs to its source. -/
theorem blocks_lf (more : raw ≠ [])
    (first : step unicode (level unicode (raw ++ [10]).length) {} none (raw ++ [10]) = some s)
    (size : s.size = raw.length) :
    blocks unicode (raw ++ [10]) = ([.node (s.token.raw ++ [10]) s.token.info s.token.children], s.defs) := by
  unfold blocks
  rw [run_takes (by simp [more]) first, size, drop_left, run_lf]
  simp

end

end Incremental.Marked
