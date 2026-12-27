import Incremental.ItemTail

/-!
# Reopening a provisional last item before any inline cut is stable

Assume the same fixed one-line list frame as ItemTail, with no task,
reference or HTML context and only ASCII spaces as trailing whitespace.
The block guard selecting that frame belongs to the implementation.
The first inline span can change completely, for instance when a second
closing star turns a lone star followed by emphasis into a strong span.
-/
namespace Incremental.ItemReopen
open ListTail (Text)
open ItemTail (State Step full write)

variable {α : Type}

/-- Discard every provisional inline span on a visible append. Use the
stored body, never the list's displayed raw with its synthetic newline. -/
def reopen (lex : Text → List α) (state : State α) (chunk : Text) : State α :=
  write lex state ⟨0, state.line.body, chunk⟩

variable (raw : α → Text) (read : Text → Text → Option α)
    (reference : Text → Text → List α)

/-- No independence of an old inline prefix is required. Even a scanner
miss can use the full inline resolver without touching the list frame. -/
theorem reopen_correct (law : Rich.LocalLaw raw read reference) (src chunk : Text) :
    reopen (Rich.resolve raw read reference []) (full (reference []) src) chunk =
      full (reference []) (src ++ chunk) := by
  unfold reopen write full
  dsimp only
  rw [← ListTail.write_correct src chunk]
  unfold ListTail.write
  dsimp only
  split
  · rename_i empty
    rw [List.isEmpty_iff.mp empty, List.append_nil]
  · simp only [List.take_zero, List.nil_append, Rich.resolve_correct raw read reference law]

theorem every_prefix (law : Rich.LocalLaw raw read reference)
    (src : Text) (chunks : List Text) (n : Nat) :
    (chunks.take n).foldl (reopen (Rich.resolve raw read reference [])) (full (reference []) src) =
      full (reference []) (src ++ (chunks.take n).flatten) := by
  induction chunks generalizing src n with
  | nil => simp
  | cons chunk chunks ih =>
    cases n with
    | zero => simp
    | succ n =>
      rw [List.take_succ_cons, List.foldl_cons,
        reopen_correct raw read reference law src chunk, ih _ _]
      simp

/-- Once a cut settles, use the ordinary rich-item cursor. Stability is
required only for these later cuts. Equality of the entire state also
preserves the pending spaces for the next write. -/
theorem handoff (law : Rich.LocalLaw raw read reference)
    (src : Text) (chunks : List Text) (steps : List Step) (n : Nat)
    (ok : ItemTail.ValidSteps (reference []) (src ++ chunks.flatten) steps) :
    let resolve := Rich.resolve raw read reference []
    let initial := chunks.foldl (reopen resolve) (full (reference []) src)
    (steps.take n).foldl (write resolve) initial =
      full (reference []) (src ++ chunks.flatten ++ (steps.take n).flatMap Step.chunk) := by
  have ready := every_prefix raw read reference law src chunks chunks.length
  rw [List.take_length] at ready
  dsimp only
  rw [ready, ItemTail.every_prefix raw read reference law _ _ _ ok]

end Incremental.ItemReopen
