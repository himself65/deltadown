import Incremental.Checkpoint
import Incremental.TightSibling

/-!
# Resuming an ordinary list at a confirmed sibling

The caller recognizes an immutable cut in normalized source and a nonempty
suffix of the same list. Its first bullet can no longer form a rule. The
item raws partition the trimmed list and include all internal separators.
The separately supplied ending is Marked's outer raw adjustment, including
a single trailing space. The caller verifies neutral reference context, including
any use during recovery, and excludes task or anchor effects without
literal source markers. Outside recovery, the final old raw may be
a single bullet if the updated suffix at exactly that offset now passes
the same non-rule test. The caller verifies a preceding LF and a positive
offset before delegating to the suffix lexer.

A row witnesses looseness through a blank before its successor or a direct
multi-line spacer. These witnesses must be stable in the retained prefix.
After those grammar decisions each item's output may depend on its row
and the list-wide mode. It must be independent of other inline jobs.
-/
namespace Incremental.Siblings
open List
open Checkpoint (Text)

def clear (src : Text) : Bool :=
  Checkpoint.safe src &&
    decide (¬ ([91, 32, 93] <:+: src ∨ [91, 120, 93] <:+: src ∨ [91, 88, 93] <:+: src))

theorem clear_context (src : Text) (ok : clear src = true) :
    ¬ Checkpoint.opener src ∧
      ∀ u ∈ ([32, 120, 88] : Text), ¬ [91, u, 93] <:+: src := by
  obtain ⟨anchor, boxes⟩ := Bool.and_eq_true_iff.mp ok
  refine ⟨Checkpoint.no_anchor src anchor, ?_⟩
  have absent := of_decide_eq_true boxes
  simp only [List.mem_cons, List.not_mem_nil, or_false]
  rintro u (rfl | rfl | rfl) found
  · exact absent (.inl found)
  · exact absent (.inr (.inl found))
  · exact absent (.inr (.inr found))

structure Row where
  raw : Text
  blank : Bool

def raw (rows : List Row) : Text := rows.flatMap Row.raw
def witness (row : Row) : Bool := decide ([10, 10] <:+ row.raw)
def loose (rows : List Row) : Bool := rows.any fun row => row.blank || witness row

/-- Start at the trimmed block length and subtract old items from the end. -/
def rewind (rows : List Row) (endPos : Nat) : Nat :=
  rows.foldr (fun row pos => pos - row.raw.length) endPos

theorem rewind_correct (kept old : List Row) :
    rewind old (raw (kept ++ old)).length = (raw kept).length := by
  suffices h : ∀ n, rewind old (n + (raw old).length) = n by
    simpa [raw] using h (raw kept).length
  induction old with
  | nil => simp [raw, rewind]
  | cons r rs ih =>
    intro n
    have len : (raw (r :: rs)).length = r.raw.length + (raw rs).length := by simp [raw]
    rw [len, ← Nat.add_assoc]
    change rewind rs (n + r.raw.length + (raw rs).length) - r.raw.length = n
    rw [ih, Nat.add_sub_cancel]

/-- If the fresh suffix agrees with the *old whole list*, no retained
witness can make the recombined mode differ from either one. -/
theorem same_mode (kept old fresh : List Row)
    (same : loose (kept ++ old) = loose fresh) :
    loose (kept ++ fresh) = loose fresh := by
  simp only [loose, List.any_append] at same ⊢
  rw [← same]
  simp

/-- The sufficient witness is deliberately narrower than all separators
which can make a list loose. Every retained row has a following sibling. -/
theorem retained_loose (kept fresh : List Row) (seen : kept.any witness = true) :
    loose (kept ++ fresh) = true := by
  obtain ⟨row, mem, hit⟩ := List.any_eq_true.mp seen
  exact List.any_eq_true.mpr ⟨row, List.mem_append_left _ mem, by simp [hit]⟩

structure Block (α : Type) where
  start : Option Nat
  raw : Text
  loose : Bool
  items : List α

variable {α : Type}

def render (emit : Bool → Row → α) (start : Option Nat) (rows : List Row)
    (ending : Text) : Block α :=
  ⟨start, raw rows ++ ending, loose rows, rows.map (emit (loose rows))⟩

/-- Grammar premise for ordinary, non-task items. Marked sets the item
flag and converts direct text children to paragraphs. Nested children,
inline payloads and raw text must be independent of this operation. -/
def PromotionLaw (emit : Bool → Row → α) (promote : α → α) : Prop :=
  ∀ row, promote (emit false row) = emit true row

theorem promote_correct (emit : Bool → Row → α) (promote : α → α)
    (law : PromotionLaw emit promote) (fresh : List Row) :
    (fresh.map (emit false)).map promote = fresh.map (emit true) := by
  exact (List.map_map ..).trans (congrArg (fun f => fresh.map f) (funext law))

def compatible (kept : List Row) (prior tail : Bool) : Bool :=
  prior == tail || (prior && kept.any witness)

def resume (promote : α → α) (src : Text) (offset : Nat) (kept : List Row)
    (prior tail : Block α) : Option (Block α) :=
  if clear src && prior.start.isSome == tail.start.isSome &&
      compatible kept prior.loose tail.loose then
    let items := if prior.loose == tail.loose then tail.items else tail.items.map promote
    some ⟨prior.start, src.take offset ++ tail.raw, prior.loose,
      prior.items.take kept.length ++ items⟩
  else none

/-- A rejected cut delegates to a whole-list pass. On success the fresh
suffix may begin at a different ordinal and contain any number of items.
Only the old ordinal and the completed prefix are taken from the cache. -/
theorem resume_correct (emit : Bool → Row → α) (promote : α → α)
    (law : PromotionLaw emit promote) (start next : Option Nat)
    (kept old fresh : List Row) (before ending rest : Text) :
    let src := raw (kept ++ fresh) ++ rest
    let prior := render emit start (kept ++ old) before
    let tail := render emit next fresh ending
    let offset := rewind old (raw (kept ++ old)).length
    resume promote src offset kept prior tail =
      if clear src && start.isSome == next.isSome &&
          compatible kept (loose (kept ++ old)) (loose fresh) then
        some (render emit start (kept ++ fresh) ending)
      else none := by
  dsimp only [resume, render]
  rw [rewind_correct]
  split
  · rename_i accepted
    have mode := (Bool.and_eq_true_iff.mp accepted).2
    by_cases eq : loose (kept ++ old) = loose fresh
    · rw [same_mode kept old fresh eq, eq]
      simp [raw, List.append_assoc]
    · simp [compatible, eq] at mode
      obtain ⟨prior, seen⟩ := mode
      have tight : loose fresh = false := Bool.eq_false_iff.mpr (fun yes => eq (prior.trans yes.symm))
      rw [retained_loose kept fresh (List.any_eq_true.mpr seen), prior, tight]
      simp [raw, List.append_assoc, promote_correct emit promote law]
  · rfl

/-- The same list as soon as its mode stays. The complete rows keep their items. -/
def splice (promote : α → α) (kept : List Row) (prior tail : Block α) : Block α :=
  ⟨prior.start, raw kept ++ tail.raw, prior.loose, prior.items.take kept.length ++
    if prior.loose = tail.loose then tail.items else tail.items.map promote⟩

theorem splice_correct (emit : Bool → Row → α) (promote : α → α)
    (law : PromotionLaw emit promote) (start next : Option Nat)
    (kept old fresh : List Row) (before ending : Text)
    (mode : loose (kept ++ old) = loose (kept ++ fresh)) :
    splice promote kept (render emit start (kept ++ old) before) (render emit next fresh ending) =
      render emit start (kept ++ fresh) ending := by
  simp only [splice, render, mode]
  have items : (if loose (kept ++ fresh) = loose fresh then fresh.map (emit (loose fresh))
      else (fresh.map (emit (loose fresh))).map promote) = fresh.map (emit (loose (kept ++ fresh))) := by
    split
    · rename_i eq; rw [eq]
    · rename_i eq
      have both : loose (kept ++ fresh) = (loose kept || loose fresh) := List.any_append
      cases tight : loose fresh
      · have all : loose (kept ++ fresh) = true := by simpa [tight] using eq
        rw [all, promote_correct emit promote law]
      · simp [both, tight] at eq
  rw [items]
  simp [raw, List.append_assoc]

/-- The rule of `resume` is enough for this. -/
theorem compatible_mode {kept old fresh : List Row}
    (ok : compatible kept (loose (kept ++ old)) (loose fresh) = true) :
    loose (kept ++ old) = loose (kept ++ fresh) := by
  by_cases eq : loose (kept ++ old) = loose fresh
  · rw [same_mode kept old fresh eq, eq]
  · simp only [compatible, beq_eq_false_iff_ne.mpr eq, Bool.false_or, Bool.and_eq_true] at ok
    rw [retained_loose kept fresh ok.2, ok.1]

/-- Some versions of Marked look for the box of a task in all texts of the list. So it may stand
in one of the two parts only. An anchor may stand in neither. -/
def apart (kept more : Text) : Bool :=
  Checkpoint.safe (kept ++ more) && (clear kept || clear more)

/-- When the last item was exactly one unit, rewind that unit as well.
The fresh source still begins with that marker. The old token's empty
body is discarded, and the original mode and promotion checks apply. -/
theorem bare_correct (emit : Bool → Row → α) (promote : α → α)
    (law : PromotionLaw emit promote) (kept fresh : List Row) (marker : UInt16)
    (delta ending rest : Text) (same : raw fresh ++ rest = marker :: delta) :
    let old : List Row := [⟨[marker], false⟩]
    let before := raw (kept ++ old)
    let src := before ++ delta
    let offset := before.length - 1
    src.drop offset = marker :: delta ∧
      resume promote src offset kept (render emit none (kept ++ old) [])
        (render emit none fresh ending) =
        if clear src && compatible kept (loose (kept ++ old)) (loose fresh) then
          some (render emit none (kept ++ fresh) ending)
        else none := by
  dsimp only
  constructor
  · simp [raw]
  · have source : raw (kept ++ [⟨[marker], false⟩]) ++ delta = raw (kept ++ fresh) ++ rest := by
      simpa [raw, List.append_assoc] using congrArg (raw kept ++ ·) same.symm
    rw [source]
    simpa [rewind] using resume_correct emit promote law none none kept
      [⟨[marker], false⟩] fresh [] ending rest

/-- When the stream pauses just after the separator, the LF already
belongs to the list. Stamp the previous item once, then expose the
new line with its own trailing-space projection. TightSibling supplies
the item-level reconstruction under the same tight, independent cut. -/
theorem pause_correct (marker : Text) (lex : Text → List α)
    (src : TightSibling.Input) (step : TightSibling.Step) :
    let before := src.source marker ++ step.finish.chunk ++ [10]
    let fresh := TightSibling.snapshot marker (TightSibling.full marker lex ⟨[], step.next⟩)
    let next := TightSibling.advance src step
    let out := TightSibling.snapshot marker (TightSibling.full marker lex next)
    next.source marker = before ++ marker ++ step.next ∧
      out.raw = before ++ fresh.raw ∧ out.spacer = fresh.spacer := by
  refine ⟨?_, (TightSibling.splice marker lex src step).1,
    (TightSibling.splice marker lex src step).2.1⟩
  simp [TightSibling.partition, TightSibling.Step.chunk, List.append_assoc]

end Incremental.Siblings
