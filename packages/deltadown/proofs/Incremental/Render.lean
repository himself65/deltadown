import Incremental.Fence

/-!
# HTML reuse in `src/render.ts`

A table cache belongs to a single immutable header and render context. Rows
are opaque identities. Equal identities must render to the same string.
Snapshots can change arbitrarily, including replacement by a shorter table.
-/

namespace Incremental.Render

variable {Row : Type} (row : Row → String)

def renderRows : List Row → String
  | [] => ""
  | x :: xs => row x ++ renderRows xs

private theorem render_append (xs ys : List Row) :
    renderRows row (xs ++ ys) = renderRows row xs ++ renderRows row ys := by
  induction xs with
  | nil => simp [renderRows]
  | cons x xs ih => simp [renderRows, ih, String.append_assoc]

structure Cache (Row : Type) where
  rows : List Row
  body : String

/-- A fresh cache excludes the last row, even when that row is complete. -/
def full (rows : List Row) : Cache Row :=
  ⟨rows, renderRows row rows.dropLast⟩

variable [DecidableEq Row]

def write (last : Cache Row) (rows : List Row) : Cache Row :=
  let count := last.rows.length - 1
  if last.rows.length ≤ rows.length ∧ rows.take count = last.rows.dropLast then
    ⟨rows, last.body ++ renderRows row (rows.dropLast.drop count)⟩
  else full row rows

theorem write_correct (old rows : List Row) :
    write row (full row old) rows = full row rows := by
  simp only [write]
  split
  · rename_i h
    simp only [full] at h ⊢
    have keep : rows.dropLast.take (old.length - 1) = old.dropLast := by
      rw [List.dropLast_eq_take, List.take_take, Nat.min_eq_left (Nat.sub_le_sub_right h.1 1), h.2]
    rw [← render_append, ← keep, List.take_append_drop]
  · rfl

/-- The last row is rendered for this snapshot alone and never cached. -/
def html (head : String) (s : Cache Row) : String :=
  let body := s.body ++ (s.rows.getLast?.map row).getD ""
  "<table>\n<thead>\n" ++ head ++ "</thead>\n" ++
    (if body = "" then "" else "<tbody>" ++ body ++ "</tbody>") ++ "</table>\n"

def reference (head : String) (rows : List Row) : String :=
  "<table>\n<thead>\n" ++ head ++ "</thead>\n" ++
    (if rows = [] then "" else "<tbody>" ++ renderRows row rows ++ "</tbody>") ++ "</table>\n"

omit [DecidableEq Row] in
private theorem html_full (nonempty : ∀ x, row x ≠ "") (head : String) (rows : List Row) :
    html row head (full row rows) = reference row head rows := by
  by_cases h : rows = []
  · subst rows
    rfl
  have body : renderRows row rows.dropLast ++ (rows.getLast?.map row).getD "" =
      renderRows row rows := by
    have join := render_append row rows.dropLast [rows.getLast h]
    rw [List.dropLast_concat_getLast h] at join
    simpa [List.getLast?_eq_some_getLast h, renderRows] using join.symm
  have present : renderRows row rows ≠ "" := by
    cases rows with
    | nil => contradiction
    | cons x xs => simp [renderRows, String.append_eq_empty_iff, nonempty x]
  simp only [html, full, reference, body, ite_eq_right present, ite_eq_right h]

private theorem stream_correct (initial : List Row) (snapshots : List (List Row)) :
    snapshots.foldl (write row) (full row initial) =
      full row (snapshots.getLast?.getD initial) := by
  induction snapshots generalizing initial with
  | nil => rfl
  | cons rows rest ih => simp [write_correct, ih, List.getLast?_cons]

/-- Stock rows always emit at least the tr wrapper. At every prefix the
HTML agrees with rendering all current rows, omitting tbody iff none exist. -/
theorem every_prefix (nonempty : ∀ x, row x ≠ "") (head : String)
    (initial : List Row) (snapshots : List (List Row)) (n : Nat) :
    html row head ((snapshots.take n).foldl (write row) (full row initial)) =
      reference row head ((snapshots.take n).getLast?.getD initial) := by
  rw [stream_correct, html_full row nonempty]

/- The previous cache already contains B. Shortening by one forces a miss
even though both remaining identities match, or B would appear twice. -/
example : (write id (full id ["A", "B", "C"]) ["A", "B"]).body = "A" := by decide
example : (write id (full id ["A", "B"]) ["X", "B"]).body = "X" := by decide
example : (write id (full id ["A", "B"]) ["A", "C", "D"]).body = "AC" := by decide
example : html id "H" (write id (full id ["A", "B"]) []) =
    "<table>\n<thead>\nH</thead>\n</table>\n" := by decide

/-- Stock code formatting leaves empty text alone. On nonempty text it
removes at most one final LF and appends one LF, preserving any earlier LFs. -/
def finishCode (xs : Fence.Text) : Fence.Text :=
  if xs = [] ∨ xs.getLast? = some 10 then xs else xs ++ [10]

variable (encode : UInt16 → Fence.Text)

/-- The token text is append-only even when a prior LF is restored.
Only code units after the saved token length need escaping. -/
theorem escape_suffix (header body chunk : Fence.Text) :
    let old := (Fence.parseOpen header body).text
    let curr := (Fence.parseOpen header (body ++ chunk)).text
    old.flatMap encode ++ (curr.drop old.length).flatMap encode = curr.flatMap encode := by
  have kept : List.IsPrefix (Fence.parseOpen header body).text
      (Fence.parseOpen header (body ++ chunk)).text := by
    rw [← Fence.write_correct]
    unfold Fence.write
    split
    · exact List.prefix_rfl
    · exact ⟨_, (List.append_assoc ..).symm⟩
  obtain ⟨suffix, h⟩ := kept
  dsimp only
  rw [← h, List.drop_left, List.flatMap_append]

/-- Escaping before formatting is safe for a unit-wise encoding that
preserves LF, emits a nonempty replacement, and never adds a final LF. -/
private theorem finish_escape (lf : encode 10 = [10])
    (emits : ∀ u, encode u ≠ []) (last : ∀ u, (encode u).getLast? = some 10 ↔ u = 10)
    (xs : Fence.Text) :
    finishCode (xs.flatMap encode) = (finishCode xs).flatMap encode := by
  by_cases empty : xs = []
  · subst xs
    rfl
  rw [← List.dropLast_concat_getLast empty]
  generalize xs.dropLast = init, xs.getLast empty = u
  by_cases h : u = 10 <;> simp [finishCode, emits, last, h, lf]

/-- The cache stores the unformatted escape result. Formatting *after*
suffix reuse produces the fully escaped stock payload for the same fence. -/
theorem code_append (lf : encode 10 = [10])
    (emits : ∀ u, encode u ≠ []) (last : ∀ u, (encode u).getLast? = some 10 ↔ u = 10)
    (header body chunk : Fence.Text) :
    let old := (Fence.parseOpen header body).text
    let curr := (Fence.parseOpen header (body ++ chunk)).text
    finishCode (old.flatMap encode ++ (curr.drop old.length).flatMap encode) =
      (finishCode curr).flatMap encode := by
  dsimp only
  rw [escape_suffix, finish_escape encode lf emits last]

/- A literal '&' expands to "&amp;". The saved offset is the unescaped
length (one), and a previously hidden LF reappears before the new text.
A blank line at the end keeps both of its LFs. -/
example :
    let amp := fun u : UInt16 => if u = 38 then [38, 97, 109, 112, 59] else [u]
    let old := (Fence.parseOpen [] [38, 10]).text
    let curr := (Fence.parseOpen [] [38, 10, 65, 10, 10]).text
    finishCode (old.flatMap amp ++ (curr.drop old.length).flatMap amp) =
      [38, 97, 109, 112, 59, 10, 65, 10, 10] := by decide

end Incremental.Render
