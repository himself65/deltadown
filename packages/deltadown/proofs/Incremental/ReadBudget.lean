import Incremental.Normalize

/-!
# Block lexer input per write

The dispatch assumption is one optional probe before the final pass.
A child either replaces the parent path or spends the one probe
before an enclosing list changes shape and must be replayed. Lengths
count normalized UTF-16 units passed to the block lexer. Inline jobs,
table recognition regexes and the cost of processing a unit are outside
this model.
-/
namespace Incremental.ReadBudget

open Normalize (State Text write)

inductive Trace where
  | fast
  | single (skip : Nat)
  | probe (header omitted : Nat) (finalSkip : Option Nat)
  | child (removed : Nat) (inner : Trace)

/-- A probe uses a disjoint header and live suffix. For a sibling or
local recovery the header is empty. Offsets have slice semantics. -/
def reads (n : Nat) : Trace → List Nat
  | .fast => []
  | .single skip => [n - skip]
  | .probe header omitted last =>
    (min n header + (n - (header + omitted))) :: last.toList.map (n - ·)
  | .child removed inner => reads (n - removed) inner

/-- A rejected sibling has already spent the probe. Only a write
without that attempt may try the local tail before a full replay. -/
def recovery (tail : Nat) (failedSibling : Option Nat) (rejectLocal : Bool) : Trace :=
  match failedSibling with
  | some skip => .probe 0 skip (some 0)
  | none => .probe 0 tail (if rejectLocal then some 0 else none)

/-- Changing the outer list from tight to loose spends the final pass.
The projected child gets one pass over its dedented input. -/
def childReplay (removed : Nat) : Trace := .probe 0 removed (some 0)

theorem childReplay_reads (n removed : Nat) :
    reads n (childReplay removed) = [n - removed, n] := by
  simp [childReplay, reads]

theorem write_bound (n : Nat) (t : Trace) :
    (reads n t).length ≤ 2 ∧ (∀ k ∈ reads n t, k ≤ n) ∧ (reads n t).sum ≤ 2 * n := by
  induction t generalizing n with
  | fast => simp [reads]
  | single skip => simp [reads]; omega
  | probe header omitted last =>
    cases last <;> simp [reads] <;> omega
  | child removed inner ih =>
    obtain ⟨len, each, total⟩ := ih (n - removed)
    exact ⟨len, fun k hk => Nat.le_trans (each k hk) (Nat.sub_le ..), by rw [reads]; omega⟩

/-- One row per write, including empty deltas and split CRLFs. -/
def rows (s : State) : List (Text × Trace) → List (Nat × List Nat)
  | [] => []
  | (chunk, t) :: rest =>
    let next := write s chunk
    let n := next.text.length
    (n, reads n t) :: rows next rest

/-- Charge each write against its own normalized prefix, not against
the final document length. -/
theorem stream_bound (s : State) (writes : List (Text × Trace)) :
    let steps := rows s writes
    (steps.flatMap Prod.snd).length ≤ 2 * writes.length ∧
      (steps.flatMap Prod.snd).sum ≤ 2 * (steps.map Prod.fst).sum := by
  induction writes generalizing s with
  | nil => simp [rows]
  | cons head rest ih =>
    obtain ⟨chunk, t⟩ := head
    have prior := ih (write s chunk)
    have step := write_bound (write s chunk).text.length t
    simp only [rows, List.flatMap_cons, List.length_append, List.length_cons,
      List.sum_append, List.map_cons, List.sum_cons]
    dsimp only at prior
    omega

end Incremental.ReadBudget
