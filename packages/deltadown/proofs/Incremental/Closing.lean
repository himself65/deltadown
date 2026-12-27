import Incremental.Fence

/-!
# Exact closing lines at a provisional end of input

The caller supplies the first candidate run and the normalized units before
it. The earlier fence is known to be open, and its language is fixed.
A single trailing LF belongs to the code raw only while it is the last
unit. The cached code always stops at the delimiter. After invalidation
the whole current tail goes back to the caller, including any hidden LF.
-/

namespace Incremental.Closing
open Fence
open List

structure Code where
  raw : Text
  text : Text
  deriving Repr, DecidableEq

private def atLine (token : State) (delta : Text) : Bool :=
  if delta = [] then token.afterLF || token.text.isEmpty else delta.getLast? == some 10

/-- A run split across chunks, an earlier run or a mid-line delimiter
cannot take this path. The following units are checked separately. -/
def candidate (marker : UInt16) (width : Nat) (s : Guarded) (delta run : Text) : Option Code :=
  if (s.count = 0 ∨ (delta ++ run).head? ≠ some marker) ∧
      (scan marker width s.count delta).isSome ∧ atLine s.token delta ∧
      run = replicate width marker then
    let text := if delta = [] then s.token.text
      else s.token.text ++ (if s.token.afterLF then [10] else []) ++ delta.dropLast
    some ⟨s.token.raw ++ delta ++ run, text⟩
  else none

/-- The same whole-body reference as Fence.exact_close_correct applies
before any decision about the delimiter's trailing whitespace. -/
theorem candidate_correct (marker : UInt16) (width : Nat) (header body delta run : Text)
    (code : Code) (openingLF : header.getLast? = some 10) (short : trailing marker body < width)
    (accepted : candidate marker width (whole marker header body) delta run = some code) :
    (header ++ body ++ delta).getLast? = some 10 ∧
    (trailing marker body = 0 ∨ (delta ++ run).head? ≠ some marker) ∧
    ¬ replicate width marker <:+: delta ∧
    run = replicate width marker ∧
    code.raw = header ++ body ++ delta ++ run ∧
    code.text = (parseOpen header (body ++ delta)).text := by
  unfold candidate whole at accepted
  split at accepted
  · rename_i guards
    obtain ⟨apart, clear, line, matched⟩ := guards
    have first : ¬ replicate width marker <:+: delta := by
      intro found
      rw [scan_guard marker width _ delta short, ite_eq_left (Or.inl found)] at clear
      contradiction
    cases Option.some.inj accepted
    refine ⟨?_, apart, first, matched, rfl, ?_⟩
    · have start := line_start_correct header body delta
        (by change (header.getLast? == some 10) = true; simp [openingLF])
      apply beq_iff_eq.mp
      exact start.symm.trans line
    · rw [← write_correct]
      unfold Fence.write
      by_cases empty : delta = []
      · simp [empty]
      · simp only [ite_eq_right empty]
        unfold atLine at line
        rw [ite_eq_right empty] at line
        change _ = _ ++ _ ++ (if delta.getLast? == some 10 then delta.dropLast else delta)
        rw [ite_eq_left line]
        rfl
  · contradiction

inductive Pending where
  | zero | one | two
  deriving Repr, DecidableEq

def Pending.units : Pending → Text
  | .zero => []
  | .one => [10]
  | .two => [10, 10]

/-- The second component is the raw of a separate space token, if any. -/
def visible (code : Code) : Pending → Code × Text
  | .zero => (code, [])
  | .one => ({ code with raw := code.raw ++ [10] }, [])
  | .two => (code, [10, 10])

theorem pending_alignment (code : Code) (p : Pending) :
    (visible code p).1.text = code.text ∧
    (visible code p).1.raw ++ (visible code p).2 = code.raw ++ p.units ∧
    (code.raw ++ p.units).drop code.raw.length = p.units := by
  cases p <;> simp [visible, Pending.units]

inductive Step where
  | pending (p : Pending)
  | stable (rest : Text)
  | delegate (tail : Text)
  deriving Repr, DecidableEq

def decideGap (space : UInt16 → Bool) (code : Code) (gap : Text) : Step :=
  match gap with
  | [] => .pending .zero
  | [10] => .pending .one
  | [10, 10] => .pending .two
  | 10 :: 10 :: u :: rest =>
    if space u then .delegate (code.raw ++ gap) else .stable (u :: rest)
  | _ => .delegate (code.raw ++ gap)

/-- The raw of the previous visible code can include one extra LF.
Use the unmodified delimiter end when slicing the normalized tail. -/
def resume (space : UInt16 → Bool) (recovering : Bool) (code : Code)
    (tail delta : Text) : Step :=
  if recovering then .delegate (tail ++ delta)
  else decideGap space code (tail.drop code.raw.length ++ delta)

def Step.source (code : Code) : Step → Text
  | .pending p => (visible code p).1.raw ++ (visible code p).2
  | .stable rest => code.raw ++ [10, 10] ++ rest
  | .delegate tail => tail

/-- Rendering, committing or discarding a provisional end all preserve
exactly the previous source followed by the new normalized input. -/
theorem resume_correct (space : UInt16 → Bool) (recovering : Bool) (code : Code)
    (p : Pending) (delta : Text) :
    let tail := (visible code p).1.raw ++ (visible code p).2
    Step.source code (resume space recovering code tail delta) = tail ++ delta := by
  dsimp only
  rw [(pending_alignment code p).2.1]
  unfold resume
  split
  · rfl
  rw [(pending_alignment code p).2.2, append_assoc]
  generalize p.units ++ delta = gap
  unfold decideGap
  split
  · exact (pending_alignment code .zero).2.1
  · exact (pending_alignment code .one).2.1
  · exact (pending_alignment code .two).2.1
  · split
    · rfl
    · simp [Step.source]
  · rfl

/-- Drop all provisional tokens, including a possible spacer. The newly
parsed suffix starts exactly two units beyond the delimiter. The caller
checks that the suffix lexer is independent at this boundary. -/
theorem stable_splice {α : Type} (space : UInt16 → Bool) (recovering : Bool)
    (code : Code) (p : Pending) (delta rest : Text)
    (kept prior : List α) (emit : Code → α) (spacer : α) (lex : Text → List α)
    (accepted : resume space recovering code (code.raw ++ p.units) delta = .stable rest) :
    recovering = false ∧ p.units ++ delta = [10, 10] ++ rest ∧
    (∃ u tail, rest = u :: tail ∧ space u = false) ∧
    (kept ++ prior).take kept.length ++ [emit code, spacer] ++ lex rest =
      kept ++ [emit code, spacer] ++ lex ((code.raw ++ p.units ++ delta).drop
        (code.raw.length + 2)) := by
  unfold resume at accepted
  cases recovering
  · simp only [Bool.false_eq_true, ite_false, (pending_alignment code p).2.2] at accepted
    unfold decideGap at accepted
    split at accepted <;> try contradiction
    rename_i u tail gap
    split at accepted
    · contradiction
    · rename_i plain
      cases Step.stable.inj accepted
      refine ⟨rfl, gap, ⟨u, tail, rfl, Bool.eq_false_iff.mpr plain⟩, ?_⟩
      rw [append_assoc code.raw, gap, ← drop_drop]
      simp
  · contradiction

theorem recovery (space : UInt16 → Bool) (code : Code) (tail delta : Text) :
    resume space true code tail delta = .delegate (tail ++ delta) := rfl

end Incremental.Closing
