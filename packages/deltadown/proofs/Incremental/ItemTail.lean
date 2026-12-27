import Incremental.List
import Incremental.Rich

/-!
# Rich inline updates to the final item in an ordinary list

The enclosing list, its mode, the confirmed last marker and earlier
siblings remain fixed. The last item consists of one physical line with
a single text or paragraph child. The caller excludes task effects,
crossing references and inherited inline state. The only trailing
whitespace allowed is U+0020. Grammar recognition and deciding when
to delegate a whole list are outside this transition.

Each step supplies the observed inline cut. It can advance between
writes. Agreement with the reference depends on Rich.LocalLaw and
the same stable cut premise as the paragraph model.
-/
namespace Incremental.ItemTail
open ListTail (Text)

variable {α σ : Type}

structure State (α : Type) where
  line : ListTail.State
  spans : List α

structure Step where
  keep : Nat
  pending : Text
  chunk : Text

def full (lex : Text → List α) (src : Text) : State α :=
  let line := ListTail.full src
  ⟨line, lex line.body⟩

/-- Only newly visible text goes into the synthetic paragraph. A
whitespace-only write can change the outer tokens without touching it. -/
def write (lex : Text → List α) (state : State α) (step : Step) : State α :=
  let change := ListTail.full (state.line.spaces ++ step.chunk)
  let spans := if change.body.isEmpty then state.spans
    else state.spans.take step.keep ++ lex (step.pending ++ change.body)
  ⟨ListTail.write state.line step.chunk, spans⟩

def Valid (lex : Text → List α) (src : Text) (step : Step) : Prop :=
  let line := ListTail.full src
  let change := ListTail.full (line.spaces ++ step.chunk)
  ∃ fixed, line.body = fixed ++ step.pending ∧ step.keep = (lex fixed).length ∧
    Paragraph.Stable lex fixed step.pending ∧
    10 ∉ step.pending ++ change.body ∧ 60 ∉ step.pending ++ change.body

variable (raw : α → Text) (read : Text → Text → Option α)
    (reference : Text → Text → List α)

theorem write_correct (law : Rich.LocalLaw raw read reference)
    (src : Text) (step : Step) (ok : Valid (reference []) src step) :
    write (Rich.resolve raw read reference []) (full (reference []) src) step =
      full (reference []) (src ++ step.chunk) := by
  obtain ⟨fixed, body, keep, stable, line, clean⟩ := ok
  unfold write full
  dsimp only
  rw [← ListTail.write_correct src step.chunk]
  unfold ListTail.write
  dsimp only
  split
  · rename_i empty
    rw [List.isEmpty_iff.mp empty, List.append_nil]
  · rw [body, keep, Rich.pending_correct raw read reference law stable line clean]

def ValidSteps (lex : Text → List α) (src : Text) : List Step → Prop
  | [] => True
  | step :: rest => Valid lex src step ∧ ValidSteps lex (src ++ step.chunk) rest

theorem every_prefix (law : Rich.LocalLaw raw read reference)
    (src : Text) (steps : List Step) (n : Nat) (ok : ValidSteps (reference []) src steps) :
    (steps.take n).foldl (write (Rich.resolve raw read reference [])) (full (reference []) src) =
      full (reference []) (src ++ (steps.take n).flatMap Step.chunk) := by
  induction steps generalizing n src with
  | nil => simp
  | cons step steps ih =>
    obtain ⟨head, tail⟩ := ok
    cases n with
    | zero => simp
    | succ n =>
      rw [List.take_succ_cons, List.foldl_cons,
        write_correct raw read reference law src step head, ih _ _ tail]
      simp

/-- The sibling payload is opaque. Its raw includes the separator. -/
structure Frame (σ : Type) where
  siblings : List (Text × σ)
  marker : Text
  loose : Bool

structure Child (α : Type) where
  paragraph : Bool
  raw : Text
  text : Text
  spans : List α

structure Snapshot (σ α : Type) where
  raw : Text
  siblings : List (Text × σ)
  loose : Bool
  itemRaw : Text
  itemText : Text
  itemLoose : Bool
  child : Child α
  spacer : Option Text

def snapshot (frame : Frame σ) (state : State α) : Snapshot σ α :=
  let body := state.line.body
  let (shown, spacer) := ListTail.visible state.line
  ⟨frame.siblings.flatMap Prod.fst ++ frame.marker ++ shown,
    frame.siblings, frame.loose, frame.marker ++ body, body, frame.loose,
    ⟨frame.loose, body, body, state.spans⟩, spacer⟩

/-- A single trailing space belongs only to the displayed outer raw. The
pending spaces recover the source exactly, including between writes. -/
theorem snapshot_fields (frame : Frame σ) (lex : Text → List α) (src : Text) :
    let state := full lex src
    let out := snapshot frame state
    let body := (ListTail.full src).body
    let shown := ListTail.visible (ListTail.full src)
    out.siblings = frame.siblings ∧ out.loose = frame.loose ∧
    out.raw = frame.siblings.flatMap Prod.fst ++ frame.marker ++ shown.1 ∧
    out.spacer = shown.2 ∧ out.itemRaw ++ state.line.spaces = frame.marker ++ src ∧
    out.itemText = body ∧ out.itemLoose = frame.loose ∧
    out.child = ⟨frame.loose, body, body, lex body⟩ := by
  have restore : (ListTail.full src).body ++ (ListTail.full src).spaces = src := by
    simpa using (ListTail.every_prefix src [] 0).1
  simp [snapshot, full, List.append_assoc, restore]

end Incremental.ItemTail
