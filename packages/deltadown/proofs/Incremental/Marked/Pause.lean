import Incremental.Marked.Alone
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

theorem space_gap (anew : Anew rest) : space (10 :: 10 :: rest) = [10, 10] := by
  have run : (10 :: 10 :: rest).takeWhile blankUnit = [10, 10] := by
    rw [takeWhile_cons_of_pos (by decide), takeWhile_cons_of_pos (by decide)]
    cases rest with
    | nil => rfl
    | cons u more => rw [takeWhile_cons, anew u rfl]; rfl
  unfold space
  dsimp only
  rw [run]
  split <;> rfl

/-- The blank line is one token. -/
theorem step_gap (anew : Anew rest) :
    step unicode lexer context last (10 :: 10 :: rest) = some (single [10, 10] .space) := by
  rw [step_iff]
  left
  unfold spaceStep
  rw [space_gap anew]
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
variable {context : Context} {unicode : Unicode} {raw rest : Text} {s : Step}

/-- The first block of `raw ++ after` is this one, and it takes all of `raw`. The lexer can read it
in several steps, for instance the lines of a text in an item. -/
def First (context : Context) (unicode : Unicode) (raw after : Text) (info : Info) (children : List Token) : Prop :=
  let lexer := level unicode (raw ++ after).length
  run unicode lexer context none (raw ++ after) = run unicode lexer context (some (.node raw info children)) after

variable {info : Info} {children : List Token}

theorem First.of_step {after : Text} (more : raw ≠ [])
    (made : step unicode (level unicode (raw ++ after).length) context none (raw ++ after) =
      some (single raw info children)) : First context unicode raw after info children := by
  unfold First
  dsimp only
  rw [run_takes (by simp [more]) made, show (single raw info children).size = raw.length from rfl, drop_left]
  rfl

theorem First.blocks {ending : Text} (first : First context unicode raw ending info children)
    (ends : ending = [] ∨ ending = [10]) :
    Marked.blocks context unicode (raw ++ ending) = ([.node (raw ++ ending) info children], []) := by
  unfold Marked.blocks
  rw [first]
  rcases ends with rfl | rfl
  · rw [run_nil, append_nil]; rfl
  · exact run_lf _

theorem First.alone {ending : Text} (first : First context unicode raw ending info children)
    (ends : ending = [] ∨ ending = [10]) (links : Links) :
    parse context unicode links (raw ++ ending) = [fill (inline unicode links) (.node (raw ++ ending) info children)] ∧
      definitions context unicode (raw ++ ending) = [] := by
  rw [parse, definitions, first.blocks ends]
  exact ⟨rfl, rfl⟩

/-- After a blank line the lexer goes on as in a new text. -/
theorem First.gap (first : First context unicode raw ([10, 10] ++ rest) info children) (anew : Anew rest)
    (none : definitions context unicode rest = []) (links : Links) :
    parse context unicode links (raw ++ ([10, 10] ++ rest)) =
      fill (inline unicode links) (.node raw info children) :: spaceToken [10, 10] :: parse context unicode links rest ∧
      definitions context unicode (raw ++ ([10, 10] ++ rest)) = [] := by
  have read : Marked.blocks context unicode (raw ++ ([10, 10] ++ rest)) =
      (.node raw info children :: spaceToken [10, 10] :: (Marked.blocks context unicode rest).1,
        (Marked.blocks context unicode rest).2) := by
    rw [blocks_level unicode (n := (raw ++ ([10, 10] ++ rest)).length) (src := rest)
      (by simp only [length_append]; omega)]
    unfold Marked.blocks
    rw [first]
    exact run_gap anew _
  exact ⟨by rw [parse, read]; rfl, by rw [definitions, read]; exact none⟩

end

theorem space_lead {s : Text} (some : Quick.blankLines s ≠ []) : space s = Quick.blankLines s := by
  have units : (fun u => Quick.blank u || u == 10) = blankUnit := by
    funext u
    simp [Quick.blank, blankUnit]
  have pads : Quick.blank = spaceTab := by
    funext u
    simp [Quick.blank, spaceTab, HtmlGap.horizontal]
  unfold Quick.blankLines at some ⊢
  unfold space trimEnd
  rw [units, pads] at some ⊢
  dsimp only at some ⊢
  split at some
  · contradiction
  · rename_i short
    rw [ite_eq_right short, ite_eq_right (by simpa using short)]

/-! ## Behind a block that is no prose -/

/-- Trimming stops at a unit that stays. -/
theorem trimEnd_behind {p : UInt16 → Bool} {a b : Text} (h : ∃ u ∈ b, p u = false) :
    trimEnd p (a ++ b) = a ++ trimEnd p b := by
  obtain ⟨u, member, keep⟩ := h
  have some : b.reverse.dropWhile p ≠ [] := fun none => by
    have all := takeWhile_append_dropWhile (p := p) (l := b.reverse)
    rw [none, append_nil] at all
    have inside : u ∈ b.reverse.takeWhile p := by rw [all]; exact mem_reverse.mpr member
    have := all_eq_true.mp all_takeWhile u inside
    rw [keep] at this; contradiction
  unfold trimEnd
  rw [reverse_append, dropWhile_append, ite_eq_right (by rwa [isEmpty_iff])]
  simp

/-- Behind white space there is no more of it. -/
theorem space_once (s : Text) : space (s.drop (space s).length) = [] := by
  by_cases shown : ∃ u ∈ s, blankUnit u = false
  · exact space_empty (space_rest shown)
  · have all : s.takeWhile blankUnit = s := takeWhile_all fun u h => by
      cases b : blankUnit u with
      | true => rfl
      | false => exact (shown ⟨u, h, b⟩).elim
    have : space s = s := by
      unfold space
      dsimp only
      rw [all]
      simp
    rw [this, drop_length]
    rfl

/-- Blank lines at the start are one token, and the text below them is read like a text of its own. -/
theorem lead_law (context : Context) (unicode : Unicode) (links : Links) {gap rest : Text} (some : gap ≠ [])
    (all : Quick.blankLines (gap ++ rest) = gap) :
    parse context unicode links (gap ++ rest) = spaceToken gap :: parse context unicode links rest ∧
      definitions context unicode (gap ++ rest) = definitions context unicode rest := by
  have white : space (gap ++ rest) = gap := (space_lead (by rwa [all])).trans all
  have more : gap ++ rest ≠ [] := by simp [some]
  have read : blocks context unicode (gap ++ rest) =
      (spaceToken gap :: (blocks context unicode rest).1, (blocks context unicode rest).2) := by
    rw [blocks_level unicode (n := (gap ++ rest).length) (src := rest) (by simp)]
    unfold blocks
    generalize level unicode (gap ++ rest).length = lexer
    have first : step unicode lexer context none (gap ++ rest) = Option.some (single gap .space) := by
      rw [step_iff]
      left
      unfold spaceStep
      rw [white]
      simp [some]
    have below : space rest = [] := by
      have := space_once (gap ++ rest)
      rwa [white, drop_left] at this
    rw [run_takes more first, show (single gap .space).size = gap.length from rfl, drop_left]
    have next : run unicode lexer context (Option.some (single gap .space).token) rest =
        (spaceToken gap :: (run unicode lexer context none rest).1, (run unicode lexer context none rest).2) := by
      refine run_fresh ?_ fun _ => step_plain rfl below
      have := (step_took (ready_none _) more first).ready
      rwa [show (single gap .space).size = gap.length from rfl, drop_left] at this
    rw [next]
    rfl
  exact ⟨by rw [parse, read]; rfl, by rw [definitions, read]; rfl⟩

/-- The space or LF for the raw of the block, the next tokens and the definitions. -/
def behind (context : Context) (unicode : Unicode) (z : Text) : Text × List Token × Links :=
  let gap := space z
  let next := blocks context unicode (z.drop gap.length)
  if gap.length ≤ 1 then (gap, next) else ([], spaceToken gap :: next.1, next.2)

theorem run_behind {context : Context} {unicode : Unicode} {z : Text} {n : Nat} {t : Token}
    (plain : t.takes = false) (start : blank (line z) = true)
    (long : z.length ≤ n) : run unicode (level unicode n) context (some t) z =
      (.node (t.raw ++ (behind context unicode z).1) t.info t.children :: (behind context unicode z).2.1,
        (behind context unicode z).2.2) := by
  obtain ⟨old, info, children⟩ := t
  by_cases none : z = []
  · subst none
    rw [run_nil]
    simp [behind, space, blocks, run_nil, Token.raw, Token.info, Token.children]
  have some : space z ≠ [] := fun empty => by
    have := space_nil empty none
    rw [start] at this
    contradiction
  have size := length_pos_iff.mpr some
  have ready : Ready (Option.some (.node old info children)) z := fun _ _ => .inl start
  have later := space_once z
  have shorter : (z.drop (space z).length).length ≤ n := by rw [length_drop]; omega
  -- The step takes all white space. The one after it is the first step of a text.
  have go {s : Step} (made : step unicode (level unicode n) context (Option.some (.node old info children)) z = Option.some s)
      (all : s.size = (space z).length) (other : s.token.takes = false) :
      run unicode (level unicode n) context (Option.some (.node old info children)) z =
        ((if s.amends then [] else [.node old info children]) ++ s.token :: (blocks context unicode (z.drop (space z).length)).1,
          s.defs ++ (blocks context unicode (z.drop (space z).length)).2) := by
    have took := step_took ready none made
    have next := run_fresh (unicode := unicode) (lexer := level unicode n) (context := context) took.ready fun _ =>
      step_plain other (by rw [all]; exact later)
    rw [run_step ready none made, next, all, ← blocks_level unicode shorter]
    rfl
  have gap : (space z).isEmpty = false := by rwa [Bool.eq_false_iff, ne_eq, isEmpty_iff]
  unfold behind
  dsimp only
  by_cases one : (space z).length = 1
  · rw [ite_eq_left (by omega)]
    refine (go (s := { token := .node (old ++ space z) info children, size := 1, amends := true })
      (step_iff.mpr (.inl ?_)) one.symm plain).trans rfl
    simp [spaceStep, gap, one]
  · rw [ite_eq_right (by omega)]
    refine (go (s := single (space z) .space) (step_iff.mpr (.inl ?_)) rfl rfl).trans (by
      simp [single, spaceToken, Token.raw, Token.info, Token.children])
    simp [spaceStep, gap, one]

end Incremental.Marked
