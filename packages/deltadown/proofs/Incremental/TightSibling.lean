import Incremental.ItemTail
import Incremental.MarkerPrefix

/-!
# Starting a tight sibling or replacing the last item

The caller identifies a top-level tight list, one normalized LF, a fixed
bullet followed by one space, and two ordinary one-line bodies. The new
item has the same grammar in isolation. No link, task, inherited inline
state or other grammar decision crosses the cut. Earlier items here are
single-line text jobs. The only trailing whitespace is ASCII space.
A verified stable prefix may contain a closed link, with no inherited
definition or recovery. The list and new write have no opening bracket.
-/
namespace Incremental.TightSibling
open ListTail (Text)
open ItemTail (Child)

structure Input where
  closed : List Text
  active : Text

structure Step where
  finish : ItemTail.Step
  next : Text

def Input.source (marker : Text) (src : Input) : Text :=
  src.closed.flatMap (fun line => marker ++ line ++ [10]) ++ marker ++ src.active

def Step.chunk (marker : Text) (step : Step) : Text :=
  step.finish.chunk ++ [10] ++ marker ++ step.next

def advance (src : Input) (step : Step) : Input :=
  ⟨src.closed ++ [src.active ++ step.finish.chunk], step.next⟩

theorem partition (marker : Text) (src : Input) (step : Step) :
    (advance src step).source marker = src.source marker ++ step.chunk marker := by
  simp [advance, Input.source, Step.chunk, List.append_assoc]

variable {α : Type}

structure State (α : Type) where
  closed : List (Text × Child α)
  active : ItemTail.State α

def snapshot (marker : Text) (s : State α) : ItemTail.Snapshot (Child α) α :=
  ItemTail.snapshot ⟨s.closed, marker, false⟩ s.active

def full (marker : Text) (lex : Text → List α) (src : Input) : State α :=
  let items := src.closed.map fun body =>
    (marker ++ body ++ [10], Child.mk false body body (lex body))
  ⟨items, ItemTail.full lex src.active⟩

/-- An empty left delta preserves even unsettled inline tokens. Otherwise
only the pending inline job is replayed. A trailing space on the previous
line would move into its text when a sibling arrives, so reject it. -/
def push (marker : Text) (resume fresh : Text → List α) (s : State α)
    (step : Step) : Option (State α) :=
  let done := if step.finish.chunk.isEmpty then s.active
    else ItemTail.write resume s.active step.finish
  if done.line.spaces.isEmpty then
    let item := ItemTail.snapshot (σ := Unit) ⟨[], marker, false⟩ done
    some ⟨s.closed ++ [(item.itemRaw ++ [10], item.child)], ItemTail.full fresh step.next⟩
  else none

private theorem restore (src : Text) :
    (ListTail.full src).body ++ (ListTail.full src).spaces = src := by
  simpa using (ListTail.every_prefix src [] 0).1

/-- A single trailing space belongs to the displayed list. A longer run
belongs to a separate token. Both forms preserve the normalized source. -/
theorem source_exact (marker : Text) (lex : Text → List α) (src : Input) :
    let out := snapshot marker (full marker lex src)
    out.raw ++ out.spacer.getD [] = src.source marker := by
  have shown (line : ListTail.State) :
      (ListTail.visible line).1 ++ (ListTail.visible line).2.getD [] =
        line.body ++ line.spaces := by
    unfold ListTail.visible
    split <;> simp_all
  simp [snapshot, full, ItemTail.snapshot, ItemTail.full, Input.source,
    List.flatMap_map, List.append_assoc, shown, restore]

/-- The implementation appends the isolated list raw to the finished
line, leaving a separate spacer in the isolated lexer's output. -/
theorem splice (marker : Text) (lex : Text → List α) (src : Input) (step : Step) :
    let out := snapshot marker (full marker lex (advance src step))
    let fresh := snapshot marker (full marker lex ⟨[], step.next⟩)
    out.raw = src.source marker ++ step.finish.chunk ++ [10] ++ fresh.raw ∧
      out.spacer = fresh.spacer ∧ out.child = fresh.child := by
  simp [snapshot, full, ItemTail.snapshot, advance, Input.source, List.flatMap_map,
    List.append_assoc]

/-- The old list ends exactly at the last item's raw. The previous
siblings already own their line feeds. -/
def beforeLast (old : ItemTail.Snapshot (Child α) α) : Text :=
  old.raw.take (old.raw.length - old.itemRaw.length)

/-- After a stable block cut the replacement must preserve every UTF-16
unit through the previous sibling's LF. Parse the last line in isolation
and keep its own trailing spacer, even when that spacer changes length. -/
def replaceLast (prior marker : Text) (lex : Text → List α)
    (old : ItemTail.Snapshot (Child α) α) (input : Text) :
    Option (ItemTail.Snapshot (Child α) α) :=
  let kept := beforeLast old
  let line := input.drop (prior.length + kept.length)
  if (prior ++ kept).isPrefixOf input && marker.isPrefixOf line then
    let fresh := snapshot marker (full marker lex ⟨[], line.drop marker.length⟩)
    some { fresh with raw := kept ++ fresh.raw, siblings := old.siblings }
  else none

theorem edit_partition (prior marker : Text) (lex : Text → List α) (src : Input) (next : Text)
    (clear : (ListTail.full src.active).spaces = []) :
    let old := snapshot marker (full marker lex src)
    let kept := beforeLast old
    let input := prior ++ (Input.mk src.closed next).source marker
    old.raw = kept ++ old.itemRaw ∧
      input = prior ++ kept ++ (marker ++ next) ∧
      input.drop (prior.length + kept.length) = marker ++ next := by
  have body := restore src.active
  rw [clear, List.append_nil] at body
  have visible : (ListTail.visible (ListTail.full src.active)).1 = src.active := by
    simp [ListTail.visible, clear, body]
  simp [beforeLast, snapshot, full, ItemTail.snapshot, ItemTail.full, Input.source,
    List.flatMap_map, List.append_assoc, visible, body]

/-- The old and new documents have the same closed items, with arbitrary
inline parses of their bodies. Only the final body needs a fresh parse. -/
theorem edit_correct (prior marker : Text) (lex : Text → List α) (src : Input) (next : Text)
    (clear : (ListTail.full src.active).spaces = []) :
    let old := snapshot marker (full marker lex src)
    let revised := Input.mk src.closed next
    replaceLast prior marker lex old (prior ++ revised.source marker) =
      some (snapshot marker (full marker lex revised)) := by
  obtain ⟨_, shared, line⟩ := edit_partition prior marker lex src next clear
  dsimp only [replaceLast]
  rw [line, shared]
  simp [List.isPrefixOf_iff_prefix, beforeLast, snapshot, full, ItemTail.snapshot,
    ItemTail.full, ListTail.visible, clear, List.append_assoc]

variable (raw : α → Text) (read : Text → Text → Option α)
    (reference : Text → Text → List α)

def Cut (lex : Text → List α) (src : Input) (step : Step) : Prop :=
  step.finish.chunk ≠ [] → ItemTail.Valid lex src.active step.finish

theorem push_correct (law : Rich.LocalLaw raw read reference)
    (marker : Text) (src : Input) (step : Step) (cut : Cut (reference []) src step) :
    push marker (Rich.resolve raw read reference []) (reference [])
      (full marker (reference []) src) step =
        if (ListTail.full (src.active ++ step.finish.chunk)).spaces.isEmpty then
          some (full marker (reference []) (advance src step))
        else none := by
  have finish :
      (if step.finish.chunk.isEmpty then ItemTail.full (reference []) src.active else
        ItemTail.write (Rich.resolve raw read reference [])
          (ItemTail.full (reference []) src.active) step.finish) =
          ItemTail.full (reference []) (src.active ++ step.finish.chunk) := by
    split
    · rename_i empty
      rw [List.isEmpty_iff.mp empty, List.append_nil]
    · rename_i more
      exact ItemTail.write_correct raw read reference law _ _ (cut (by simpa using more))
  simp only [push, full, finish]
  simp only [ItemTail.full]
  by_cases clear : (ListTail.full (src.active ++ step.finish.chunk)).spaces = []
  · have keep := restore (src.active ++ step.finish.chunk)
    rw [clear, List.append_nil] at keep
    simp [clear, advance, ItemTail.snapshot, keep, List.append_assoc]
  · simp [clear]

def Valid (lex : Text → List α) (src : Input) : List Step → Prop
  | [] => True
  | step :: rest =>
    Cut lex src step ∧ (ListTail.full (src.active ++ step.finish.chunk)).spaces = [] ∧
      Valid lex (advance src step) rest

/-- At any prefix of admitted writes the closed children, open tail and
pending spaces agree with a fresh parse of all the rows. -/
theorem every_prefix (law : Rich.LocalLaw raw read reference)
    (marker : Text) (src : Input) (steps : List Step) (n : Nat)
    (ok : Valid (reference []) src steps) :
    (steps.take n).foldlM (push marker (Rich.resolve raw read reference []) (reference []))
      (full marker (reference []) src) =
        some (full marker (reference []) ((steps.take n).foldl advance src)) := by
  induction steps generalizing src n with
  | nil => simp
  | cons step steps ih =>
    obtain ⟨cut, clear, rest⟩ := ok
    cases n with
    | zero => simp
    | succ n =>
      rw [List.take_succ_cons, List.foldlM_cons, List.foldl_cons,
        push_correct raw read reference law marker src step cut, clear]
      exact ih _ _ rest

/-- A previously closed link cannot open a label at any offset through
the new sibling. In that fixed block context, prefixing the incremental
snapshot gives the same tokens as prefixing a fresh parse. -/
theorem prefixed_correct {Token : Type} (prior : List Token) (tokenRaw : Token → Text)
    (emit : ItemTail.Snapshot (Child α) α → List Token)
    (law : Rich.LocalLaw raw read reference) (marker : Text) (src : Input) (step : Step)
    (cut : Cut (reference []) src step)
    (clear : (ListTail.full (src.active ++ step.finish.chunk)).spaces = [])
    (closed : MarkerPrefix.closed (prior.map tokenRaw) = true)
    (clean : 91 ∉ src.source marker ++ step.chunk marker) :
    (∀ i pending, ¬ Fence.OpenLabel ((prior.map tokenRaw).flatten ++
      (src.source marker ++ step.chunk marker).take i) pending) ∧
    (push marker (Rich.resolve raw read reference []) (reference [])
      (full marker (reference []) src) step).map (fun s => prior ++ emit (snapshot marker s)) =
        some (prior ++ emit (snapshot marker (full marker (reference []) (advance src step)))) := by
  constructor
  · intro i pending
    exact MarkerPrefix.closed_safe _ _ closed (fun h => clean (List.mem_of_mem_take h)) pending
  · rw [push_correct raw read reference law marker src step cut, clear]
    rfl

/-- A tight list can end with one LF (owned by list.raw) or a
two-LF spacer and an independent literal paragraph. The caller
checks this shape, the last item's cut, and absence of task, label
or indentation effects. Earlier siblings retain their own markers. -/
def finishLine {σ : Type} (frame : ItemTail.Frame σ) (resume : Text → List α)
    (state : ItemTail.State α) (step : ItemTail.Step) (paragraph : Option Text) :
    Option (ItemTail.Snapshot σ α × Text) :=
  let done := if step.chunk.isEmpty then state else ItemTail.write resume state step
  let out := ItemTail.snapshot frame done
  if done.line.spaces.isEmpty then
    match paragraph with
    | none => some ({ out with raw := out.raw ++ [10] }, [])
    | some text => some (out, [10, 10] ++ text)
  else none

theorem finish_correct {σ : Type} (law : Rich.LocalLaw raw read reference)
    (frame : ItemTail.Frame σ) (src : Text) (step : ItemTail.Step) (paragraph : Option Text)
    (cut : step.chunk ≠ [] → ItemTail.Valid (reference []) src step)
    (clear : (ListTail.full (src ++ step.chunk)).spaces = []) :
    let out := ItemTail.snapshot frame (ItemTail.full (reference []) (src ++ step.chunk))
    let (lf, rest) := match paragraph with
      | none => (([10] : Text), ([] : Text))
      | some text => ([], [10, 10] ++ text)
    finishLine frame (Rich.resolve raw read reference []) (ItemTail.full (reference []) src)
      step paragraph = some ({ out with raw := out.raw ++ lf }, rest) ∧
      out.raw ++ lf ++ rest = frame.siblings.flatMap Prod.fst ++ frame.marker ++
        src ++ step.chunk ++ [10] ++ (paragraph.map (fun text => 10 :: text)).getD [] := by
  have finish :
      (if step.chunk.isEmpty then ItemTail.full (reference []) src else
        ItemTail.write (Rich.resolve raw read reference []) (ItemTail.full (reference []) src)
          step) = ItemTail.full (reference []) (src ++ step.chunk) := by
    split
    · rename_i empty
      rw [List.isEmpty_iff.mp empty, List.append_nil]
    · rename_i more
      exact ItemTail.write_correct raw read reference law _ _ (cut (by simpa using more))
  have body := restore (src ++ step.chunk)
  rw [clear, List.append_nil] at body
  unfold finishLine
  rw [finish]
  cases paragraph <;>
    simp [ItemTail.snapshot, ItemTail.full, ListTail.visible, clear, body, List.append_assoc]

end Incremental.TightSibling
