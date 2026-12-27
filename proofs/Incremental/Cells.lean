import Incremental.Stream

/-!
# Bounded row scanning and cell reuse

Compare scanning up to the header width with splitting the whole row.
The decoder marks unescaped pipes as none and literal pipes as some 124.
Both paths consume the same logical row after this escape classification.
The caller has already established that the table continues. Alignment,
link dictionary and inline state stay fixed. The cache laws concern values.
Reference identity, eviction policy and the Marked grammar are tested in JS.
-/
namespace Incremental.Cells

abbrev Text := List UInt16
abbrev LogicalRow := List (Option UInt16)

-- WhiteSpace and LineTerminator units used by String.prototype.trim.
private def space (u : UInt16) : Bool :=
  (9 <= u && u <= 13) || (0x2000 <= u && u <= 0x200a) ||
    [32, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000, 0xfeff].contains u

def trim (s : Text) : Text := ((s.dropWhile space).reverse.dropWhile space).reverse

private def payload (part : LogicalRow) : Text := trim (part.filterMap id)

private def fit (width : Nat) (fields : List Text) : List Text :=
  (fields ++ List.replicate width []).take width

/-- Reference: remove at most one blank first field, then truncate or pad. -/
def split (width : Nat) (row : LogicalRow) : List Text :=
  let fields := (row.splitOn none).map payload
  fit width (if fields.head? = some [] then fields.tail else fields)

/-- Stop at the first pipe. A trailing pipe has a present, empty suffix. -/
private def next : LogicalRow → LogicalRow × Option LogicalRow
  | [] => ([], none)
  | u :: rest =>
    if u == none then ([], some rest)
    else
      let part := next rest
      (u :: part.1, part.2)

private theorem next_exact (row : LogicalRow) :
    row.splitOn none = (next row).1 :: ((next row).2.map (·.splitOn none)).getD [] := by
  induction row with
  | nil => rfl
  | cons u rest ih =>
    rw [List.splitOn_cons_eq_ite_modifyHead, next]
    split <;> simp [ih]

private def more : Nat → Option LogicalRow → List Text
  | 0, _ => []
  | n + 1, none => List.replicate (n + 1) []
  | n + 1, some row =>
    let part := next row
    payload part.1 :: more n part.2

def scan : Nat → LogicalRow → List Text
  | 0, _ => []
  | n + 1, row =>
    let part := next row
    let first := payload part.1
    if first = [] then more (n + 1) part.2 else first :: more n part.2

private theorem fit_cons (n : Nat) (x : Text) (xs : List Text) :
    fit (n + 1) (x :: xs) = x :: fit n xs := by
  simp only [fit, List.cons_append, List.take_succ_cons]
  rw [List.replicate_succ', ← List.append_assoc, List.take_append_of_le_length]
  simp

private theorem more_exact (n : Nat) (rest : Option LogicalRow) :
    more n rest = fit n (((rest.map (·.splitOn none)).getD []).map payload) := by
  induction n generalizing rest with
  | zero => simp [more, fit]
  | succ n ih =>
    cases rest with
    | none => simp [more, fit]
    | some row =>
      simp only [more, Option.map_some, Option.getD_some, next_exact row, List.map_cons,
        fit_cons, ih]

/-- A full split agrees with the bounded scan even on an empty line,
a leading run of pipes, missing or extra columns and a trailing delimiter. -/
theorem partition (width : Nat) (row : LogicalRow) : scan width row = split width row := by
  cases width with
  | zero => simp [scan, split, fit]
  | succ n =>
    simp only [scan, split, next_exact row, List.map_cons, List.head?_cons, Option.some.injEq,
      List.tail_cons, more_exact]
    split <;> simp [fit_cons]

theorem width_exact (width : Nat) (row : LogicalRow) : (scan width row).length = width := by
  rw [partition]
  simp [split, fit]

inductive Align where
  | left | center | right | unset
  deriving DecidableEq

structure Cell (α : Type) where
  align : Align
  text : Text
  tokens : α

variable {α : Type} (tokenize : Text → α)

def fresh (a : Align) (text : Text) : Cell α := ⟨a, text, tokenize text⟩

abbrev Lookup (α : Type) := Align → Text → Option (Cell α)

def Valid (cache : Lookup α) : Prop :=
  ∀ a text cell, cache a text = some cell → cell = fresh tokenize a text

def resolve (cache : Lookup α) (a : Align) (text : Text) : Cell α :=
  (cache a text).getD (fresh tokenize a text)

/-- The cache may miss for any key, e.g. after eviction. A hit must match
both the alignment and the trimmed text under this inline context. -/
theorem cache_correct {cache : Lookup α} (valid : Valid tokenize cache) (a : Align) (text : Text) :
    resolve tokenize cache a text = fresh tokenize a text := by
  unfold resolve
  cases h : cache a text with
  | none => rfl
  | some cell => exact valid a text cell h

def reuse (cache : Lookup α) (a : Align) (text : Text) (old : Option (Cell α)) : Cell α :=
  match old with
  | some cell => if cell.text = text then cell else resolve tokenize cache a text
  | none => resolve tokenize cache a text

/-- An old cell in the same column already has the correct alignment.
Its text can change arbitrarily, including transitions to and from padding. -/
theorem reuse_correct {cache : Lookup α} (valid : Valid tokenize cache)
    (a : Align) (text : Text) (before : Option Text) :
    reuse tokenize cache a text (before.map (fresh tokenize a)) = fresh tokenize a text := by
  cases before with
  | none => exact cache_correct tokenize valid a text
  | some old =>
    simp only [Option.map_some, reuse, fresh, cache_correct tokenize valid]
    split
    · subst old; rfl
    · rfl

def render (align : List Align) (fields : List Text) : List (Cell α) :=
  List.zipWith (fresh tokenize) align fields

def update (cache : Lookup α) : List Align → List Text → List (Cell α) → List (Cell α)
  | a :: as, x :: xs, old =>
    reuse tokenize cache a x old.head? :: update cache as xs old.tail
  | _, _, _ => []

private theorem update_correct {cache : Lookup α} (valid : Valid tokenize cache)
    (align : List Align) (fields old : List Text) :
    update tokenize cache align fields (render tokenize align old) = render tokenize align fields := by
  induction align generalizing fields old with
  | nil => rfl
  | cons a as ih =>
    cases fields with
    | nil => rfl
    | cons x xs =>
      have head := reuse_correct tokenize valid a x old.head?
      have tail := ih xs old.tail
      cases old <;> rw [update] <;> simpa [render] using congr (congrArg List.cons head) tail

variable (decode : Text → LogicalRow) (align : List Align)

/-- The old row can be absent (old = []) or a full previous projection.
Appending a pipe may change how the last backslash run is decoded. -/
theorem row_correct {cache : Lookup α} (valid : Valid tokenize cache) (row : Text)
    (old : List Text) :
    update tokenize cache align (scan align.length (decode row)) (render tokenize align old) =
      render tokenize align (split align.length (decode row)) := by
  rw [update_correct tokenize valid]
  rw [partition]

/-- Cache contents may vary on every write and line. The row, if supplied,
must have been produced under the same alignment and inline context. -/
structure Hints where
  cache : Lookup α
  old : List (Cell α)
  valid : Valid tokenize cache
  previous : ∃ texts, old = render tokenize align texts

abbrev State (α : Type) := Stream.Cache (List (Cell α))

def write (hints : State α → Text → Hints tokenize align) (s : State α) (chunk : Text) : State α :=
  Stream.write (fun row =>
    let h := hints s row
    update tokenize h.cache align (scan align.length (decode row)) h.old) s chunk

/-- At every prefix, rescanning the live line with any sound reuse choices
and normalizing chunked CRLFs gives the same state as full row splitting. -/
theorem every_prefix (hints : State α → Text → Hints tokenize align)
    (header : Text) (chunks : List Text) (n : Nat) :
    let reference := fun row => render tokenize align (split align.length (decode row))
    (chunks.take n).foldl (write tokenize decode align hints) (Stream.wholeTable reference header []) =
      Stream.wholeTable reference header (chunks.take n).flatten := by
  let reference := fun row => render tokenize align (split align.length (decode row))
  have same : write tokenize decode align hints = Stream.write reference := by
    funext s chunk
    unfold write
    suffices (fun row =>
      let h := hints s row
      update tokenize h.cache align (scan align.length (decode row)) h.old) = reference by rw [this]
    funext row
    obtain ⟨old, prior⟩ := (hints s row).previous
    dsimp only
    rw [prior]
    exact row_correct tokenize decode align (hints s row).valid row old
  rw [same]
  exact Stream.every_prefix reference header chunks n

end Incremental.Cells
