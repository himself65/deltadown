import Incremental.Boundary
import Incremental.Checkpoint
import Incremental.Rebind
import Incremental.Rich

/-!
# Recovering link state from nested Marked tokens

The caller supplies a trace of the block's inline jobs and tag operations
in source order. In particular, normal lists must preserve item order and
tables must queue the header before rows in row-major order. Inline tags
report the state after their operation. Link and image labels temporarily
force inLink, then restore the incoming bit. A lazy blockquote can leave
jobs absent from its final tree, so its result is deliberately unknown.

The model assumes stock tag recognition, faithful job order outside
quotes, stable block inputs and independent checks for earlier labels
or unfinished titles. The queue resets raw HTML before every job. Before Marked 18.4.5
an open anchor reached the next job. `carry` says whether it does, and every theorem
holds for both.
-/
namespace Incremental.Anchor

open Incremental.Rich.Queue
open Checkpoint (Text)

structure State where
  inLink : Bool
  inRawBlock : Bool

def neutral : State := ⟨false, false⟩
def prepare (carry : Bool) (s : State) : State := ⟨carry && s.inLink, false⟩

variable (carry : Bool)

def linkAfter (active : Bool) (tag : Text) : Bool :=
  if active then !([60, 47, 97, 62].isPrefixOf tag || [60, 47, 65, 62].isPrefixOf tag)
  else [60, 97, 32].isPrefixOf tag || [60, 65, 32].isPrefixOf tag

/-- A normalized operation tree. A pair represents siblings in any
transparent container. The caller supplies the raw HTML bit after a tag
and the actual final link bit of a potentially incomplete quote tree. -/
inductive Trace where
  | empty
  | tag (raw : Text) (rawAfter : Bool)
  | pair (left right : Trace)
  | label (body : Trace)
  | quote (active : Bool)
  | job (body : Trace)

/-- The scanner sees token metadata, not job boundaries or hidden jobs. -/
inductive Tree where
  | empty
  | tag (raw : Text) (after : State)
  | pair (left right : Tree)
  | label (body : Tree)
  | quote

def emit : Trace → State → Tree × State
  | .empty, s => (.empty, s)
  | .tag raw rawAfter, s =>
    let next : State := ⟨linkAfter s.inLink raw, rawAfter⟩
    (.tag raw next, next)
  | .pair left right, s =>
    let (l, mid) := emit left s
    let (r, next) := emit right mid
    (.pair l r, next)
  | .label body, s =>
    let (children, next) := emit body { s with inLink := true }
    (.label children, { next with inLink := s.inLink })
  | .quote active, _ => (.quote, ⟨active, false⟩)
  | .job body, s => emit body (prepare carry s)

/-- Skip link and image labels. Reject a quote even if followed by a
closing tag, as the visible tokens need not cover every queued job. -/
def visit : Tree → Bool → Option Bool
  | .empty, active | .label _, active => some active
  | .tag _ after, _ => some after.inLink
  | .pair left right, active => (visit left active).bind (visit right)
  | .quote, _ => none

/-- The scanner does not see where a job starts, so it can report a link that has ended.
It never misses one that is still open. -/
theorem traversal_correct (t : Trace) (s : State) (active found : Bool)
    (known : s.inLink = true → active = true)
    (ok : visit (emit carry t s).1 active = some found) :
    (emit carry t s).2.inLink = true → found = true := by
  induction t generalizing s active found with
  | pair left right ihl ihr =>
    simp only [emit, visit, Option.bind_eq_some_iff] at ok
    obtain ⟨mid, l, r⟩ := ok
    exact ihr _ mid found (ihl s active mid known l) r
  | job body ih =>
    refine ih (prepare carry s) active found (fun h => known ?_) ok
    simp only [prepare, Bool.and_eq_true] at h
    exact h.2
  | empty | tag | label | quote => simp [emit, visit] at ok ⊢ <;> simp_all

structure Block where
  raw : Text
  isOpaque : Bool
  trace : Trace

/-- Top-level HTML, code and definitions have no queued inline work. -/
def events (b : Block) := if b.isOpaque then Trace.empty else b.trace

def previous (b : Block) : Bool := b.isOpaque || Checkpoint.safe b.raw

@[simp] theorem prepare_neutral : prepare carry neutral = neutral := by simp [prepare, neutral]

def allowed (b : Block) : Bool :=
  previous b || visit (emit carry (events b) neutral).1 false == some false

def step (s : State) (b : Block) := (emit carry (events b) (prepare carry s)).2

/-- Even after de-indenting and tab expansion, an anchor that survives
from neutral must have had a literal <a or <A prefix in block raw. -/
def Origin (b : Block) : Prop :=
  (step carry neutral b).inLink = true → Checkpoint.safe b.raw = false

theorem final_reset (b : Block) (origin : Origin carry b) (ok : allowed carry b = true) :
    prepare carry (step carry neutral b) = neutral := by
  have inactive : (step carry neutral b).inLink = false := by
    rcases Bool.or_eq_true_iff.mp ok with old | visited
    · rcases Bool.or_eq_true_iff.mp old with isOpaque | absent
      · simp [step, events, isOpaque, emit, prepare, neutral]
      · exact Bool.eq_false_iff.mpr fun hit => Bool.noConfusion (absent.symm.trans (origin hit))
    · exact Bool.eq_false_iff.mpr fun hit => Bool.noConfusion
        (traversal_correct carry (events b) (prepare carry neutral) false false
          (by simp [prepare, neutral]) (by simpa using visited) hit)
  rw [prepare, inactive, Bool.and_false]
  rfl

/-- Only this guard's contribution to rebinding. Other syntax may still
force full recovery. Reject bracketed potential anchors even in a single
paragraph: a new link can hide a formerly visible closing tag. -/
def rebindAllowed (b : Block) : Bool := previous b || !b.raw.contains 91

/-- With stable input, trace extraction on an entire raw block is
independent of the dictionary when it contains no opening bracket.
This includes the assumption that children cannot invent a bracket. -/
theorem unchanged {δ : Type} (project : δ → Text → Trace)
    (independent : Rebind.Independent project) (old new : δ) (b : Block)
    (checked : rebindAllowed b = true) (needsScan : previous b = false) :
    project old b.raw = project new b.raw := by
  apply independent
  simpa [rebindAllowed, needsScan] using checked

theorem rebind_safe {δ : Type} (project : δ → Text → Trace)
    (independent : Rebind.Independent project) (old new : δ) (b : Block)
    (checked : rebindAllowed b = true)
    (accepted : allowed carry { b with trace := project old b.raw } = true) :
    allowed carry { b with trace := project new b.raw } = true := by
  cases h : previous b with
  | true => exact Bool.or_eq_true_iff.mpr (.inl h)
  | false =>
    rw [← unchanged project independent old new b checked h]
    exact accepted

theorem neutral_prefix (blocks : List Block) (law : ∀ b ∈ blocks, Origin carry b)
    (ok : blocks.all (allowed carry) = true) :
    prepare carry (blocks.foldl (step carry) neutral) = neutral := by
  suffices allStates : ∀ s, prepare carry s = neutral →
      prepare carry (blocks.foldl (step carry) s) = neutral from allStates neutral (prepare_neutral carry)
  induction blocks with
  | nil => exact fun _ h => h
  | cons b bs ih =>
    intro s h
    simp only [List.all_cons, Bool.and_eq_true] at ok
    rw [List.foldl_cons]
    apply ih (fun item mem => law item (by simp [mem])) ok.2
    rw [step, h]
    simpa only [step, prepare_neutral] using final_reset carry b (law b (by simp)) ok.1

/-- With no next job the final raw bit may differ, so only the
observable outputs of the suffix are compared. -/
theorem resume_correct {τ : Type} (stock : Step State τ)
    (blocks : List Block) (law : ∀ b ∈ blocks, Origin carry b)
    (ok : blocks.all (allowed carry) = true) (jobs : List (Job τ)) :
    (run (prepare carry) stock (blocks.foldl (step carry) neutral) jobs).1 =
      (run (prepare carry) stock neutral jobs).1 := by
  cases jobs with
  | nil => rfl
  | cons job jobs =>
    rw [run, run, neutral_prefix carry blocks law ok, prepare_neutral]

/-- Apply the HTML check to every block before a candidate. All other
constraints, including raw matching and list continuation, stay fixed. -/
def eligible (blocks : List Block) (other : Nat → Bool) (guard : Block → Bool) (i : Nat) :=
  other i && (blocks.take i).all guard

theorem preserves_cut (blocks : List Block) (other : Nat → Bool) (space : UInt16 → Bool)
    (src : Text) (n : Nat) :
    Boundary.scan space (eligible blocks other previous) (blocks.map Block.raw) src n ≤
      Boundary.scan space (eligible blocks other (allowed carry)) (blocks.map Block.raw) src n := by
  have monotone (i : Nat) :
      Boundary.candidate space (eligible blocks other previous) (blocks.map Block.raw) src i = true →
      Boundary.candidate space (eligible blocks other (allowed carry)) (blocks.map Block.raw) src i = true := by
    simp only [Boundary.candidate, eligible, Bool.and_eq_true, List.all_eq_true]
    rintro ⟨⟨⟨⟨remain, old⟩, matched⟩, gap⟩, next⟩
    exact ⟨⟨⟨⟨remain, fun b mem => by simp [allowed, old b mem]⟩, matched⟩, gap⟩, next⟩
  suffices strong : Boundary.scan space (eligible blocks other previous) (blocks.map Block.raw) src n ≤
      Boundary.scan space (eligible blocks other (allowed carry)) (blocks.map Block.raw) src n ∧
      Boundary.scan space (eligible blocks other previous) (blocks.map Block.raw) src n ≤ n from strong.1
  induction n with
  | zero => exact ⟨Nat.le_refl _, Nat.le_refl _⟩
  | succ n ih =>
    rw [Boundary.scan, Boundary.scan]
    split
    · rename_i hit
      rw [ite_eq_left (monotone _ hit)]
      exact ⟨Nat.le_refl _, Nat.le_refl _⟩
    · split <;> omega

end Incremental.Anchor
