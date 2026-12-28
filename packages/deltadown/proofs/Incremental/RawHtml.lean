import Incremental.HtmlGap
import Incremental.Lookback

/-!
# Open raw HTML blocks: script, pre, style and textarea

Marked ends such a block at the end tag of any of the four elements, whatever
its own name is. Case is ignored for ASCII letters. If the input ends in two
blank lines, Marked can move them into a token of their own, so the local path
gives up there. Input is normalized UTF-16.

An end tag can be split over any number of writes. `write` keeps ten units,
all but the last of `</textarea>`, and one bit for a final blank line.
-/
namespace Incremental.RawHtml
open List

abbrev Text := List UInt16

def lower (u : UInt16) : UInt16 := if 65 ≤ u && u ≤ 90 then u + 32 else u

def names : List Text := [
  [115, 99, 114, 105, 112, 116],            -- script
  [112, 114, 101],                          -- pre
  [115, 116, 121, 108, 101],                -- style
  [116, 101, 120, 116, 97, 114, 101, 97]]   -- textarea

def closers : List Text := names.map fun name => [60, 47] ++ name ++ [62]

def ended (src : Text) : Bool := closers.any fun tag => decide (tag <:+: src.map lower)

/-- The opening of the stock rule. The unit after the name has to be there already. -/
def Opener (src : Text) : Prop :=
  ∃ pad name u rest, pad < 4 ∧ map lower name ∈ names ∧
    (u = 62 ∨ u = 32 ∨ u = 9 ∨ u = 10) ∧ src = replicate pad 32 ++ [60] ++ name ++ u :: rest

theorem opener_append (src chunk : Text) (h : Opener src) : Opener (src ++ chunk) := by
  obtain ⟨pad, name, u, rest, small, known, sep, rfl⟩ := h
  exact ⟨pad, name, u, rest ++ chunk, small, known, sep, by simp⟩

/-- How many blank lines end the input, up to two. -/
def step (count : Nat) (u : UInt16) : Nat :=
  if u == 10 then min (count + 1) 2 else if HtmlGap.horizontal u then count else 0

def blanks (src : Text) : Nat := src.foldl step 0

def isOpen (src : Text) : Bool := !ended src && blanks src != 2

structure State where
  raw : Text
  lookbehind : Text
  blank : Bool
  deriving DecidableEq

def full (src : Text) : State := ⟨src, Lookback.keep 10 src, blanks src == 1⟩

/-- The `html` case of extendLiteral in src/literals.ts. -/
def write (s : State) (chunk : Text) : Option State :=
  let joined := s.lookbehind ++ chunk
  let lines := if s.blank then 10 :: chunk else chunk
  if ended joined || blanks lines == 2 then none
  else some ⟨s.raw ++ chunk, Lookback.keep 10 joined, blanks lines == 1⟩

private theorem keep_map (n : Nat) (xs : Text) :
    (Lookback.keep n xs).map lower = Lookback.keep n (xs.map lower) := by
  simp [Lookback.keep, map_drop]

private theorem closer_size {tag : Text} (h : tag ∈ closers) : tag.length ≤ 10 + 1 := by
  revert tag
  decide

/-- Ten units of the old input decide about an end tag of any name. -/
theorem ended_append (old chunk : Text) (clean : ended old = false) :
    ended (old ++ chunk) = ended (Lookback.keep 10 old ++ chunk) := by
  apply Bool.eq_iff_iff.mpr
  simp only [ended, any_eq_true, decide_eq_true_eq, map_append, keep_map]
  have absent : ∀ tag ∈ closers, ¬ tag <:+: old.map lower := by
    intro tag known found
    apply Bool.eq_false_iff.mp clean
    simp only [ended, any_eq_true, decide_eq_true_eq]
    exact ⟨tag, known, found⟩
  constructor
  · rintro ⟨tag, known, found⟩
    exact ⟨tag, known, (Lookback.detect _ (absent tag known) 10 (closer_size known)).mp found⟩
  · rintro ⟨tag, known, found⟩
    exact ⟨tag, known, (Lookback.detect _ (absent tag known) 10 (closer_size known)).mpr found⟩

private theorem step_bound (n : Nat) (u : UInt16) (h : n ≤ 2) : step n u ≤ 2 := by
  unfold step
  split
  · omega
  · split <;> omega

private theorem fold_bound (src : Text) (n : Nat) (h : n ≤ 2) : src.foldl step n ≤ 2 := by
  induction src generalizing n with
  | nil => exact h
  | cons u rest ih => exact ih _ (step_bound n u h)

/-- One LF in front of the chunk stands for a blank line at the end of the old input. -/
theorem blanks_append (old chunk : Text) (few : blanks old ≠ 2) :
    blanks (old ++ chunk) = blanks (if blanks old == 1 then 10 :: chunk else chunk) := by
  have bound := fold_bound old 0 (by decide)
  unfold blanks at *
  rw [foldl_append]
  have cases : old.foldl step 0 = 0 ∨ old.foldl step 0 = 1 := by omega
  rcases cases with h | h <;> simp [h, step]

theorem write_correct (src chunk : Text) (h : isOpen src = true) :
    write (full src) chunk =
      if isOpen (src ++ chunk) then some (full (src ++ chunk)) else none := by
  simp only [isOpen, Bool.and_eq_true, Bool.not_eq_true', bne_iff_ne, ne_eq] at h
  simp only [write, full, isOpen, ended_append src chunk h.1, blanks_append src chunk h.2,
    Lookback.update]
  cases ended (Lookback.keep 10 src ++ chunk) <;>
    cases blanks (if blanks src == 1 then 10 :: chunk else chunk) == 2 <;> simp_all

/-- The bug this model was written for: the end tag of another element ends the block. -/
example : ended
    ([60, 112, 114, 101, 62, 10] ++ [60, 47, 115, 99, 114, 105, 112, 116, 62]) = true := by decide

end Incremental.RawHtml
