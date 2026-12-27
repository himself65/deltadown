import Incremental.Pipes
import Incremental.Cells

/-!
# Pipes inside known inline tag ranges

Range discovery and GFM table admission are external. The source uses
one slot per UTF-16 unit. A marked pipe is a hole with a known position.
The logical stream adds a separate layer for column separators, since
an outer escaped pipe loses one backslash before cell text is restored.
-/
namespace Incremental.TagPipes
open List

abbrev Row := List (Option UInt16)
abbrev Classified := List (Option (Option UInt16))

def mark (inside : Bool) (u : UInt16) : Option UInt16 :=
  if inside && u == 124 then none else some u

def fill (marker : UInt16) (row : Row) : Pipes.Text :=
  row.map (·.getD marker)

theorem source_exact (marker : UInt16) (src : List (Bool × UInt16)) :
    let row := src.map (fun (inside, u) => mark inside u)
    (fill marker row).length = src.length ∧ fill 124 row = src.map Prod.snd := by
  simp [fill, Function.comp_def]
  constructor
  · intro u _; rfl
  · intro u _; by_cases eq : u = 124 <;> simp [mark, eq]

private def liftOuter (xs : Pipes.LogicalRow) : Classified := xs.map (·.map some)

-- Outside ranges, reuse the exact backslash-count rule of Pipes. A
-- protected pipe is ordinary payload even after an odd backslash run.
def classify : Nat → Row → Classified
  | n, [] => replicate n (some (some 92))
  | n, u :: rest =>
    if u = some 92 then classify (n + 1) rest
    else if u = some 124 then liftOuter (Pipes.run n) ++ classify 0 rest
    else replicate n (some (some 92)) ++ some u :: classify 0 rest

def logical (marker : UInt16) (xs : Classified) : Pipes.LogicalRow :=
  xs.map (·.map (·.getD marker))

theorem inside_pipe (n : Nat) (rest : Row) (marker : UInt16) :
    logical marker (classify n (mark true 124 :: rest)) =
      replicate n (some 92) ++ some marker :: logical marker (classify 0 rest) := by
  simp [logical, mark, classify]

private theorem outer (marker : UInt16) (xs : Pipes.LogicalRow) :
    logical marker (liftOuter xs) = xs := by
  induction xs with
  | nil => rfl
  | cons u xs ih =>
    cases u <;> simp [logical, liftOuter] at ih ⊢ <;> exact ih

theorem outside_pipe (n : Nat) (rest : Row) (marker : UInt16) :
    logical marker (classify n (mark false 124 :: rest)) =
      Pipes.run n ++ logical marker (classify 0 rest) := by
  rw [show mark false 124 = some 124 from rfl, classify, logical, ite_eq_right (by decide),
    ite_eq_left rfl, map_append]
  exact congrArg (· ++ logical marker (classify 0 rest)) (outer marker _)

/-- The actual masked scan and the range-aware specification agree for
all layouts and backslash runs. No freshness assumption on marker. -/
theorem scan_mask (marker : UInt16) (slash : marker ≠ 92) (pipe : marker ≠ 124)
    (row : Row) (n : Nat) :
    Pipes.counted n (fill marker row) = logical marker (classify n row) := by
  induction row generalizing n with
  | nil => simp [fill, logical, Pipes.counted, classify]
  | cons u rest ih =>
    cases u with
    | none =>
      change Pipes.counted n (marker :: fill marker rest) =
        logical marker (classify n (mark true 124 :: rest))
      rw [inside_pipe, Pipes.counted, ite_eq_right slash, ite_eq_right pipe, ih]
    | some u =>
      change Pipes.counted n (u :: fill marker rest) = _
      by_cases bs : u = 92
      · subst u
        rw [Pipes.counted, ite_eq_left rfl, classify, ite_eq_left rfl, ih]
      by_cases sep : u = 124
      · subst u
        rw [Pipes.counted, ite_eq_right bs, ite_eq_left rfl, ih]
        exact (outside_pipe n rest marker).symm
      rw [Pipes.counted, ite_eq_right bs, ite_eq_right sep, ih]
      simp [classify, logical, bs, sep]

def positions (xs : Classified) : List Bool :=
  xs.map (· == some none)

def restore (bits : List Bool) (xs : Pipes.LogicalRow) : Pipes.LogicalRow :=
  zipWith (fun hidden u => if hidden then some 124 else u) bits xs

theorem restore_exact (xs : Classified) (marker : UInt16) :
    restore (positions xs) (logical marker xs) = logical 124 xs := by
  simp only [restore, positions, logical, zipWith_map, zipWith_self]
  apply map_congr_left
  rintro (_ | (_ | v)) _ <;> rfl

/-- Decode the masked line, recover only the marked positions, then apply
the existing bounded GFM cell scanner. Every cell value matches the full
range-aware split, including leading blanks, padding and truncation. -/
theorem cells_correct (marker : UInt16) (slash : marker ≠ 92) (pipe : marker ≠ 124)
    (row : Row) (width : Nat) :
    Cells.scan width (restore (positions (classify 0 row)) (Pipes.decode (fill marker row))) =
      Cells.split width (logical 124 (classify 0 row)) := by
  have hit := scan_mask marker slash pipe row 0
  rw [Pipes.counted_correct] at hit
  simp only [replicate_zero, nil_append] at hit
  rw [hit, restore_exact, Cells.partition]

end Incremental.TagPipes
