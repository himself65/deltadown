import Std

/-!
# Explicit blockquote lines

The caller has isolated one quote and normalized line endings. Each physical
line starts with '>' in column zero. We exclude tabs and Unicode line
separators. A further '>' belongs to the child, which reads a nested quote
the same way. An unmarked continuation or a blank outside the quote must be
reconsidered by the outer block lexer, and so must a link definition.

The quote owns a single terminal LF in raw. Only the next marker makes
that LF visible to the child. An empty quoted line still counts as a line.
-/
namespace Incremental.QuoteLines

abbrev Text := List UInt16

inductive Mode where
  | first    -- waiting for the first marker
  | pending  -- waiting for the next marker after a physical LF
  | marker   -- optional space still possible
  | body
  deriving DecidableEq, Repr

def allowed (u : UInt16) : Bool :=
  u != 10 && ![9, 13, 0x2028, 0x2029].contains u

def step (m : Mode) (u : UInt16) : Option (Mode × Text) :=
  match m with
  | .first => if u == 62 then some (.marker, []) else none
  | .pending => if u == 62 then some (.marker, [10]) else none
  | .marker | .body =>
    if u == 10 then some (.pending, [])
    else if allowed u then some (.body, if m == .marker && u == 32 then [] else [u])
    else none

private def prepend (t : Text) (next : Option (Mode × Text)) : Option (Mode × Text) :=
  next.map fun p => (p.1, t ++ p.2)

def scan (m : Mode) : Text → Option (Mode × Text)
  | [] => some (m, [])
  | u :: rest => (step m u).bind fun p => prepend p.2 (scan p.1 rest)

/-- A chunk may start or end on either side of an LF, marker or space.
Rejection also agrees with scanning the concatenation. -/
theorem scan_append (m : Mode) (xs ys : Text) :
    scan m (xs ++ ys) = (scan m xs).bind (fun p => prepend p.2 (scan p.1 ys)) := by
  induction xs generalizing m with
  | nil => simp [scan, prepend]
  | cons u xs ih =>
    simp only [List.cons_append, scan]
    cases step m u with
    | none => rfl
    | some p =>
      simp only [Option.bind_some]
      rw [ih]
      cases scan p.1 xs with
      | none => rfl
      | some q => simp [prepend, Function.comp_def, List.append_assoc]

def strip (line : Text) : Text :=
  if line.head? == some 32 then line.drop 1 else line

def Clear (line : Text) : Prop := ∀ u ∈ line, allowed u = true

private theorem body_exact (line : Text) (clear : Clear line) :
    scan .body line = some (.body, line) := by
  induction line with
  | nil => rfl
  | cons u rest ih =>
    obtain ⟨a, b⟩ := List.forall_mem_cons.mp clear
    have noLf : u ≠ 10 := by intro h; simp [allowed, h] at a
    simp [scan, step, noLf, a, prepend, ih b]

private theorem marker_exact (line : Text) (clear : Clear line) :
    ∃ m, (m = .marker ∨ m = .body) ∧ scan .marker line = some (m, strip line) := by
  cases line with
  | nil => exact ⟨.marker, .inl rfl, rfl⟩
  | cons u rest =>
    obtain ⟨a, b⟩ := List.forall_mem_cons.mp clear
    have noLf : u ≠ 10 := by intro h; simp [allowed, h] at a
    refine ⟨.body, .inr rfl, ?_⟩
    simp [scan, step, noLf, a, prepend, body_exact rest b, strip]
    split <;> rfl

private theorem lines_exact (line : Text) (rest : List Text)
    (clear : ∀ s ∈ line :: rest, Clear s) :
    ∃ m, (m = .marker ∨ m = .body) ∧
      scan .marker (List.intercalate [10, 62] (line :: rest)) =
        some (m, List.intercalate [10] ((line :: rest).map strip)) := by
  induction rest generalizing line with
  | nil => simpa using marker_exact line (clear _ (by simp))
  | cons next more ih =>
    obtain ⟨a, b⟩ := List.forall_mem_cons.mp clear
    obtain ⟨m, ends, one⟩ := marker_exact line a
    obtain ⟨last, endLast, tail⟩ := ih next b
    refine ⟨last, endLast, ?_⟩
    rw [List.intercalate_cons_cons, List.append_assoc, scan_append, one]
    rcases ends with rfl | rfl <;>
      simp [List.intercalate_cons_cons, scan, step, prepend, tail]

/-- Independent line specification. Strip exactly one marker and at most
one space per line. The optional terminal LF changes only the outer raw
and the scanner mode, even when the final marker is itself empty. -/
theorem projection (line : Text) (rest : List Text)
    (clear : ∀ s ∈ line :: rest, Clear s) :
    let raw := 62 :: List.intercalate [10, 62] (line :: rest)
    let inner := List.intercalate [10] ((line :: rest).map strip)
    ∃ m, scan .first raw = some (m, inner) ∧
      scan .first (raw ++ [10]) = some (.pending, inner) := by
  obtain ⟨m, ends, exactLines⟩ := lines_exact line rest clear
  have first : scan .first (62 :: List.intercalate [10, 62] (line :: rest)) =
      some (m, List.intercalate [10] ((line :: rest).map strip)) := by
    rw [scan]
    simpa [step, prepend] using exactLines
  refine ⟨m, first, ?_⟩
  rw [scan_append, first]
  rcases ends with rfl | rfl <;> simp [scan, step, prepend]

structure Quote (α : Type) where
  raw : Text
  text : Text
  mode : Mode
  tokens : List α
  deriving DecidableEq

variable {α : Type} (lex : Text → List α) (advance : Text → List α → Text → List α)

def full (raw : Text) : Option (Quote α) :=
  (scan .first raw).map fun p => ⟨raw, p.2, p.1, lex p.2⟩

def write (old : Quote α) (chunk : Text) : Option (Quote α) :=
  (scan old.mode chunk).map fun p =>
    ⟨old.raw ++ chunk, old.text ++ p.2, p.1, advance old.text old.tokens p.2⟩

/-- The child may reclassify any old token. Only its own append law is
required, including for an empty delta after an isolated LF or space. -/
theorem write_correct
    (child : ∀ t delta, advance t (lex t) delta = lex (t ++ delta))
    {raw : Text} {old : Quote α} (prior : full lex raw = some old) (chunk : Text) :
    write advance old chunk = full lex (raw ++ chunk) := by
  obtain ⟨⟨m, t⟩, ok, rfl⟩ := Option.map_eq_some_iff.mp prior
  simp only [write, full, scan_append, ok, Option.bind_some]
  cases scan m chunk <;> simp [prepend, child]

end Incremental.QuoteLines
