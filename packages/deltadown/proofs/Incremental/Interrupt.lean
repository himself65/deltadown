import Incremental.BlockCuts

/-!
# A completed interrupter at an observed top-level boundary

Inputs are normalized UTF-16 units. The caller has matched the preceding
tokens' raw fields against the source, including a final LF. It supplies
the last non-space block kind and whether Marked actually recognized a
table immediately after the cut. An indented list inside another item
does not supply a top-level boundary.

Each guard looks for a finite prefix ending at the last required unit,
independently of the rest of the line or document. The two parser
premises of resume_correct are explicit. In particular, pending labels,
titles and inline HTML state must be handled separately.
-/
namespace Incremental.Interrupt

open BlockCuts (Text space digit stop bullet)

/-- `text` is the prose of a list item, in which Marked makes no paragraphs. -/
inductive Above where
  | paragraph | text | list | table | heading | hr | code | other
  deriving DecidableEq, Repr

def blank (u : UInt16) := u == 32

def indented (test : Text → Bool) (s : Text) : Bool :=
  (s.takeWhile blank).length ≤ 3 && test (s.dropWhile blank)

def atx (s : Text) : Bool :=
  let n := (s.takeWhile (· == 35)).length
  1 ≤ n && n ≤ 6 && match s.drop n with
    | [u] => [32, 9, 10].contains u
    | _ => false

-- After prose the line has to be complete. A line separator or a
-- paragraph separator turns the heading back into prose, which joins it.
def headingLine (s : Text) : Bool :=
  let n := (s.takeWhile (· == 35)).length
  1 ≤ n && n ≤ 6 && match (s.drop n).splitOn 10 with
    | [title, []] => title.head?.all ([32, 9] : Text).contains &&
      title.all fun u => u != 13 && u != 0x2028 && u != 0x2029
    | _ => false

def fence (s : Text) : Bool :=
  match s.splitOn 10 with
  | [line, []] =>
    [126, 126, 126].isPrefixOf line ||
      ([96, 96, 96].isPrefixOf line && !(line.dropWhile (· == 96)).contains 96)
  | _ => false

-- After at least one space and up to three emphasis characters, a
-- visible unit must disqualify table, rule and Setext delimiters.
def delimiterUnit (u : UInt16) : Bool :=
  space u || [124, 58, 42, 95, 61, 45].contains u

def body (s : Text) : Bool :=
  let marks := (s.dropWhile blank).dropLast
  s.head? == some 32 && marks.length ≤ 3 && marks.all (fun u => u == 42 || u == 95)

def item : Text → Bool
  | 49 :: p :: rest => stop p && body rest
  | u :: rest => bullet u && body rest
  | [] => false

def itemWitness (s : Text) : Bool :=
  indented item s && s.getLast?.any (fun u => !delimiterUnit u)

def blockWitness (above : Above) (s : Text) : Bool :=
  indented (fun t => (if above == .paragraph || above == .text then headingLine t else atx t) || fence t) s ||
    itemWitness s

-- Numbers other than exactly "1" can end the preceding list but can
-- still be absorbed by a paragraph or a table.
def numberWitness (s : Text) : Bool :=
  indented (fun t =>
    let n := (t.takeWhile digit).length
    1 ≤ n && n ≤ 9 && match t.drop n with
      | p :: 32 :: rest => stop p && match rest.dropWhile blank with
        | [u] => !space u
        | _ => false
      | _ => false) s

-- The delimiter is made of colons, hyphens, spaces and pipes with at
-- least one pipe. This is the Setext interruption test. A positive
-- table token from Marked independently checks columns and alignment.
-- Some headers only continue the paragraph because they cannot interrupt it.
-- Parsed alone they start a definition, HTML, code or a list.
def opensOther (header : Text) : Bool :=
  [32, 32, 32, 32].isPrefixOf header || indented (fun t =>
    let n := (t.takeWhile digit).length
    let ends := fun (rest : Text) => rest.head?.any ([32, 9] : Text).contains
    t.head?.any ([9, 91, 60] : Text).contains ||
      match t with
      | u :: rest => (bullet u && ends rest) ||
        (1 ≤ n && n ≤ 9 && match t.drop n with
          | p :: more => stop p && ends more
          | [] => false)
      | [] => false) header

def tableWitness (s : Text) : Bool :=
  match s.splitOn 10 with
  | [header, row, []] =>
    !header.isEmpty && row.contains 124 && row.all (fun u => [58, 45, 32, 124].contains u) &&
        !opensOther header
  | _ => false

/-- `alone`: no other prose stands above the last block since the cut before. A
paragraph can end at a line that its Setext rule passes over, like `2. b|c` above
`-|-|-`. An underline further down then takes all lines between them, also a number
and a second table. No quote stands there either, because Marked looks for the end of a
quote in the lines below it, and these two witnesses do not stop that search. -/
def witness (above : Above) (alone table : Bool) (s : Text) : Bool :=
  (above != .other && blockWitness above s) ||
  (alone && above == .list && numberWitness s) ||
  (alone && above == .paragraph && table && tableWitness s)

def accept (above : Above) (alone table : Bool) (before src : Text) : Bool :=
  before.getLast? == some 10 &&
    (List.range (src.length + 1)).any (fun n => witness above alone table (src.take n))

/-- Appending a delimiter can never turn the item witness into a
string made entirely of rule, Setext or table delimiter units. -/
theorem item_visible (s more : Text) (seen : itemWitness s = true) :
    (s ++ more).all delimiterUnit = false := by
  cases last : s.getLast? with
  | none => simp [itemWitness, last] at seen
  | some u =>
    simp [itemWitness, last] at seen
    obtain ⟨front, rfl⟩ := List.getLast?_eq_some_iff.mp last
    simp [seen.2]

/-- In particular neither a colon alone nor a provisional delimiter
without its LF can be the certified second line. -/
theorem table_lines (s more : Text) (seen : tableWitness s = true) :
    ∃ header row : Text, header ≠ [] ∧ 124 ∈ row ∧
      s ++ more = header ++ [10] ++ row ++ [10] ++ more := by
  unfold tableWitness at seen
  split at seen
  · rename_i header row parts
    have join := List.intercalate_splitOn (xs := s) (10 : UInt16)
    rw [parts] at join
    simp [List.intercalate_cons_cons] at join
    simp at seen
    exact ⟨header, row, seen.1.1.1, seen.1.1.2, by simp [← join]⟩
  · contradiction

theorem accept_iff (above : Above) (alone table : Bool) (before src : Text) :
    accept above alone table before src = true ↔
    before.getLast? = some 10 ∧ ∃ w, w <+: src ∧ witness above alone table w = true := by
  simp only [accept, Bool.and_eq_true, beq_iff_eq, List.any_eq_true]
  constructor
  · rintro ⟨lf, n, _, hit⟩
    exact ⟨lf, src.take n, List.take_prefix n src, hit⟩
  · rintro ⟨lf, w, pre, hit⟩
    exact ⟨lf, w.length, List.mem_range.mpr (Nat.lt_succ_of_le pre.length_le),
      by rwa [← List.prefix_iff_eq_take.mp pre]⟩

/-- Keep the original parse facts. No reclassification of the right
block is needed to keep its witnessed interruption. -/
theorem accept_append (above : Above) (alone table : Bool) (before src more : Text)
    (ok : accept above alone table before src = true) :
    accept above alone table before (src ++ more) = true := by
  obtain ⟨lf, w, pre, hit⟩ := (accept_iff ..).mp ok
  exact (accept_iff ..).mpr ⟨lf, w, pre.trans (List.prefix_append ..), hit⟩

/-- Marked supplies two facts. A witnessed interruption at the observed
boundary preserves the preceding blocks. At a preserved cut the suffix
lexer has the same context as a fresh call. This model does not prove
those grammar facts for arbitrary tokenizers or reference dictionaries. -/
theorem resume_correct {α : Type} (lex : Text → List α) (old : List α)
    (above : Above) (alone table : Bool) (before src more : Text)
    (ok : accept above alone table before src = true)
    (interrupts : ∀ w rest, w <+: src → src <+: w ++ rest → witness above alone table w = true →
      before.getLast? = some 10 → old <+: lex (before ++ (w ++ rest)))
    (fresh : ∀ tail, src <+: tail → old <+: lex (before ++ tail) →
      (lex (before ++ tail)).drop old.length = lex tail) :
    lex (before ++ src ++ more) = old ++ lex (src ++ more) := by
  obtain ⟨lf, w, pre, hit⟩ := (accept_iff ..).mp ok
  obtain ⟨tail, eq⟩ := pre
  have stable := interrupts w (tail ++ more) ⟨tail, eq⟩
    (by rw [← List.append_assoc w, eq]; exact List.prefix_append ..) hit lf
  rw [← List.append_assoc w, eq] at stable
  rw [List.append_assoc, ← List.take_append_drop old.length (lex (before ++ (src ++ more))),
    ← List.prefix_iff_eq_take.mp stable, fresh _ (List.prefix_append ..) stable]

end Incremental.Interrupt
