import Std

/-!
# Open tables

Model of the continuing-table branch of `src/table.ts`. The header (including
the delimiter line and its LF), alignments and link environment are fixed.
One call to `cellRow` parses one data line in that context. `none` denotes LF,
`some u` a non-LF input unit after newline normalization. A chunk may cut any
line, even between two UTF-16 code units.

The claim applies while the body stays in this grammar: one row per line,
including a nonempty final fragment. Whether Marked stays in this grammar
(e.g. an interruption or a blank line), and Marked's own cell parsing are
outside this model. Equality is observable value equality, not JS identity.
-/

namespace Incremental.Table

variable {α Row : Type}

abbrev Text (α : Type) := List (Option α)

/-- A split after the last LF. The final LF never creates a trailing row. -/
structure Lines (α : Type) where
  complete : List (List α)
  pending : List α

def scan (pending : List α) : Text α → Lines α
  | [] => ⟨[], pending⟩
  | some u :: rest => scan (pending ++ [u]) rest
  | none :: rest =>
    let tail := scan [] rest
    ⟨pending :: tail.complete, tail.pending⟩

def pack (lines : List (List α)) : Text α :=
  lines.flatMap (fun line => line.map some ++ [none])

theorem scan_prefix (p line : List α) (rest : Text α) :
    scan p (line.map some ++ rest) = scan (p ++ line) rest := by
  induction line generalizing p with
  | nil => simp
  | cons u more ih => simp [scan, ih]

theorem scan_append (p : List α) (x y : Text α) :
    scan p (x ++ y) =
      let a := scan p x
      let b := scan a.pending y
      ⟨a.complete ++ b.complete, b.pending⟩ := by
  induction x generalizing p with
  | nil => rfl
  | cons head tail ih =>
    cases head <;> simp [scan, ih]

theorem scan_exact (p : List α) (x : Text α) :
    pack (scan p x).complete ++ (scan p x).pending.map some = p.map some ++ x := by
  induction x generalizing p with
  | nil => simp [scan, pack]
  | cons head tail ih =>
    cases head with
    | some u => simp [scan, ih]
    | none =>
      have h : pack (scan [] tail).complete ++ (scan [] tail).pending.map some = tail :=
        ih []
      simp only [scan, pack, List.flatMap_cons, List.append_assoc]
      unfold pack at h
      rw [h]
      rfl

structure State (α Row : Type) where
  sealed : Text α
  pending : List α
  rows : List Row

def State.raw (s : State α Row) : Text α := s.sealed ++ s.pending.map some

/-- The subtraction used to exclude a tentative last row in `classifyTable`. -/
def State.count (s : State α Row) : Nat :=
  s.rows.length - if s.pending.isEmpty then 0 else 1

variable (cellRow : List α → Row)

def renderRows (lines : Lines α) : List Row :=
  lines.complete.map cellRow ++ (if lines.pending.isEmpty then [] else [cellRow lines.pending])

/-- Reference semantics: scan every line from the beginning of the body. -/
def full (header body : Text α) : State α Row :=
  let lines := scan [] body
  ⟨header ++ pack lines.complete, lines.pending, renderRows cellRow lines⟩

/-- Only the unfinished line and the new chunk go to the line parser. -/
def write (s : State α Row) (chunk : Text α) : State α Row :=
  let lines := scan [] (s.pending.map some ++ chunk)
  ⟨s.sealed ++ pack lines.complete, lines.pending,
    s.rows.take s.count ++ renderRows cellRow lines⟩

theorem count_full (header body : Text α) :
    (full cellRow header body).count = (scan [] body).complete.length := by
  simp only [State.count, full, renderRows, List.length_append, List.length_map]
  by_cases h : (scan [] body).pending = [] <;> simp [h]

theorem retained_rows (header body : Text α) :
    let s := full cellRow header body
    s.rows.take s.count = (scan [] body).complete.map cellRow := by
  dsimp only
  rw [count_full]
  simp only [full, renderRows]
  exact List.take_left' (by simp)

theorem write_full (header body chunk : Text α) :
    write cellRow (full cellRow header body) chunk = full cellRow header (body ++ chunk) := by
  have keep := retained_rows cellRow header body
  dsimp only at keep
  unfold write
  rw [keep]
  simp only [full, scan_prefix, List.nil_append]
  simp [scan_append, pack, renderRows]

/-- Starting from any complete parse, the whole cache (including tentative
    row and raw text components) agrees with rescanning the concatenation. -/
theorem stream_full (header body : Text α) (chunks : List (Text α)) :
    chunks.foldl (write cellRow) (full cellRow header body) =
      full cellRow header (body ++ chunks.flatten) := by
  induction chunks generalizing body with
  | nil => simp
  | cons chunk rest ih => simp [write_full, ih]

/-- Every prefix has the exact raw text and visible rows, including a possible
    partial row. The header used to parse the suffix is never duplicated. -/
theorem every_prefix (header body : Text α) (chunks : List (Text α)) (n : Nat) :
    let s := (chunks.take n).foldl (write cellRow) (full cellRow header body)
    let input := body ++ (chunks.take n).flatten
    s.raw = header ++ input ∧ s.rows = renderRows cellRow (scan [] input) := by
  dsimp only
  rw [stream_full]
  simp [State.raw, full, scan_exact]

/-- Every initially completed row remains a completed row at the same
    position. A tentative row deliberately gets no such guarantee. -/
theorem completed_prefix (header body : Text α) (chunks : List (Text α)) :
    let initial := full cellRow header body
    let final := chunks.foldl (write cellRow) initial
    List.IsPrefix (initial.rows.take initial.count) (final.rows.take final.count) := by
  have before := retained_rows cellRow header body
  have after := retained_rows cellRow header (body ++ chunks.flatten)
  dsimp only at before after ⊢
  rw [stream_full, before, after, scan_append, List.map_append]
  exact ⟨_, rfl⟩

end Incremental.Table
