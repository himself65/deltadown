import Incremental.Tasks

/-!
# Resuming a tight list of tasks with or without nested bullets

The caller validates the unindented parents, child lines and tightly
partitioned suffix. A complete parent owns its following LF. Exactly one
matching inline job per task is essential: a Setext reinterpretation can
contribute a matching job without a corresponding task and must fall back.
-/
namespace Incremental.Nested
open Tasks

structure Parent where
  row : Row
  children : List Text

def raw (bullet : UInt16) (p : Parent) : Text :=
  line bullet p.row ++ p.children.flatMap (fun t => [10, 32, 32, 45, 32] ++ t)

variable {α : Type}

structure Item (α : Type) where
  source : Text
  value : α

def closed (bullet : UInt16) (emit : Parent → α) (p : Parent) : Item α :=
  ⟨raw bullet p ++ [10], emit p⟩

def render (bullet : UInt16) (emit : Parent → α) (stable : List Parent)
    (last : Parent) : List (Item α) :=
  stable.map (closed bullet emit) ++ [⟨raw bullet last, emit last⟩]

theorem partition (bullet : UInt16) (emit : Parent → α) (stable : List Parent)
    (last : Parent) :
    (render bullet emit stable last).flatMap Item.source =
      [10].intercalate (stable.map (raw bullet) ++ [raw bullet last]) := by
  unfold render
  induction stable with
  | nil => simp
  | cons p ps ih =>
    rw [List.map_cons, List.cons_append, List.flatMap_cons, ih]
    cases ps <;> simp [List.intercalate_cons_cons, closed]

/-- The rescanned continuation includes at least one parent. In a partial
sibling case the caller cuts before its confirmed predecessor. -/
theorem reuse_prefix (bullet : UInt16) (emit : Parent → α) (stable old fresh : List Parent)
    (previous last : Parent) :
    (render bullet emit (stable ++ old) previous).take stable.length ++
      render bullet emit fresh last = render bullet emit (stable ++ fresh) last := by
  have took : (render bullet emit (stable ++ old) previous).take stable.length =
      stable.map (closed bullet emit) := by
    unfold render
    rw [List.map_append, List.append_assoc]
    simp
  rw [took]
  simp [render]

/-- For general provisional items the caller supplies the exact reference
decomposition whenever the context and both structural checks succeed. -/
def splice (accept : Bool) (keep : Nat) (before tail full : List α) : List α :=
  if accept then before.take keep ++ tail else full

theorem guarded_splice (accept : Bool) (kept prior tail ref full : List α)
    (localOK : accept = true → tail = ref)
    (independent : accept = true → full = kept ++ ref) :
    splice accept kept.length (kept ++ prior) tail full = full := by
  cases accept <;> simp [splice, localOK, independent]

/-- Jobs are in reverse enqueue order. A matching job carries its value
after removing the task marker. Nonmatching jobs keep their payload. -/
structure Job (α : Type) where
  eligible : Bool
  value : α

def cleared (j : Job α) : Job α := ⟨false, j.value⟩

def consume : List (Job α) → List (Job α)
  | [] => []
  | j :: js => cleared j :: (if j.eligible then js else consume js)

def run : Nat → List (Job α) → List (Job α)
  | 0, js => js
  | n + 1, js => run n (consume js)

private theorem bypass (n : Nat) (j : Job α) (js : List (Job α)) :
    run n (cleared j :: js) = cleared j :: run n js := by
  induction n generalizing js with
  | zero => rfl
  | succ n ih =>
    rw [run, consume]
    change run n (cleared j :: consume js) = _
    rw [ih, run]

/-- The matching job count equals the number of tasks consumed. Thus no
task-looking job from an earlier block is touched. Ineligible jobs in the
local segment keep their value and their original false flag. -/
theorem reverse_queue (jobs earlier : List (Job α)) (tasks : Nat)
    (balanced : tasks = jobs.countP Job.eligible) :
    run tasks (jobs ++ earlier) = jobs.map cleared ++ earlier := by
  subst tasks
  induction jobs with
  | nil => rfl
  | cons j js ih =>
    cases h : j.eligible
    · have e : j = cleared j := by
        cases j with
        | mk flag val => change flag = false at h; subst flag; rfl
      rw [List.countP_cons, ite_eq_right (by simp [h]), Nat.add_zero]
      rw [List.cons_append, e, bypass, ih]
      simp [cleared]
    · rw [List.countP_cons, ite_eq_left h, List.cons_append, run, consume, ite_eq_left h, bypass, ih]
      simp

/-- A flat suffix has no child jobs. Formatting inside the body is
opaque here. The recognizer must check that every row owns a checkbox. -/
theorem flat_jobs (rows : List α) (earlier : List (Job α)) :
    run rows.length (rows.map (Job.mk true) ++ earlier) =
      rows.map (Job.mk false) ++ earlier := by
  induction rows with
  | nil => rfl
  | cons row rows ih =>
    rw [List.length_cons, List.map_cons, List.cons_append, run, consume,
      ite_eq_left rfl, bypass, ih]
    rfl

end Incremental.Nested
