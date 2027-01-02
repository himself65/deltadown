import Incremental.Marked.Fresh

/-!
# The cut theorem for the model of Marked

If the rule for a cut accepts a place, then the tokens above it stay the same for every
text that can follow, and the text below it is read like a text of its own.
-/
namespace Incremental.Marked
open List
open Cut (raws)

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {X Z : Text}
  {tokens rest : List Token} {fenced : Token → Nat} {leaks : Token → Bool}

theorem ready_none (src : Text) : Ready none src := fun _ h => by simp at h

theorem final_some (last : Option Token) (s : Step) (steps : List Step) :
    ∃ t, final last (s :: steps) = some t := by
  induction steps generalizing last s with
  | nil => exact ⟨_, rfl⟩
  | cons s' steps ih => exact ih (some s.token) s'

/-- If the first step does not look at the block above, no step does. -/
theorem run_fresh {t : Token} (ready : Ready (some t) Z)
    (same : Z ≠ [] → step unicode lexer context (some t) Z = step unicode lexer context none Z) :
    run unicode lexer context (some t) Z =
      (t :: (run unicode lexer context none Z).1, (run unicode lexer context none Z).2) := by
  by_cases more : Z = []
  · subst more; rw [run_nil, run_nil]; rfl
  · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context) (last := none) more
    have alone : s.amends = false := by
      cases amends : s.amends with
      | false => rfl
      | true =>
        obtain ⟨_, no, _⟩ := (step_took (ready_none Z) more h).amended amends
        contradiction
    rw [run_step ready more ((same more).trans h), run_step (ready_none Z) more h, alone]
    rfl

/-- The cut theorem for the blocks. `Z` is the new text below the cut, or nothing. -/
theorem run_cut (steady : lexer.Steady) (plain : context.column = none)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (h : Cut.splits Token.kind Token.raw leaks Token.isDefinition fenced tokens
      (rest.head?.map Token.kind) X = true)
    (next : Next (raws Token.raw tokens) X Z)
    (free : Cut.closed (raws Token.raw tokens) = true ∨ Cut.fits Z = true) :
    (run unicode lexer context none (raws Token.raw tokens)).1 = tokens ∧
    run unicode lexer context none (raws Token.raw tokens ++ Z) =
      (tokens ++ (run unicode lexer context none Z).1,
        (run unicode lexer context none (raws Token.raw tokens)).2 ++ (run unicode lexer context none Z).2) := by
  obtain ⟨steps, reads, made, _⟩ := reads_cut (ready_none _) (fun _ h => by simp at h) shown
    (by simp [rawOf, raws])
  have rule := h
  simp only [Cut.splits, Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at rule
  obtain ⟨⟨⟨lf, _⟩, labels⟩, _⟩ := rule
  have rows : Rows (raws Token.raw tokens) := rows_iff.mpr (.inr lf)
  have mode := mode_splits steady plain shown h next
  have old := (mode_splits steady plain shown h (Z := []) (.inl rfl)).reads plain rows shown labels (.inr (by decide))
    reads made
  have new := mode.reads plain rows shown labels free reads made
  obtain ⟨t, last⟩ : ∃ t, final none steps = some t := by
    cases steps with
    | nil =>
      have : raws Token.raw tokens = [] := reads
      rw [this] at lf; contradiction
    | cons s steps => exact final_some none s steps
  have split : tokens = before none steps ++ [t] := by
    rw [← made, Marked.made, last]; rfl
  have tidy := tidy_reads (ready_none _) (fun _ h => by simp at h) reads
  rw [last] at tidy
  -- The text above the cut alone
  have one := (run_reads (ready_none _) old).1
  rw [append_nil, last, run_nil] at one
  -- The text above the cut, and the new text
  obtain ⟨two, ready⟩ := run_reads (ready_none _) new
  rw [last] at two ready
  rw [run_fresh ready fun more => fresh_step plain shown h next mode.z more
    (by rw [split, getLast?_concat]) tidy] at two
  refine ⟨by rw [one]; exact split.symm, ?_⟩
  rw [two, one]
  conv => rhs; rw [split]
  simp

end

end Incremental.Marked
