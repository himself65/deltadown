import Incremental.Normalize
import Incremental.Table

/-! Compose the two incremental operations. The cache needs a single CR bit,
not the old raw stream, to receive arbitrary unnormalized chunks. -/
namespace Incremental.Stream

open Normalize
variable {Row : Type}

def lines (xs : Text) : Table.Text UInt16 :=
  xs.map fun u => if u == lf then none else some u

structure Cache (Row : Type) where
  previousCR : Bool
  table : Table.State UInt16 Row

variable (cellRow : Text → Row)

/-- The header is already normalized, ending at LF. Input here starts in the table body. -/
def wholeTable (header source : Text) : Cache Row :=
  ⟨endsCR source, Table.full cellRow (lines header) (lines (whole source))⟩

def write (s : Cache Row) (chunk : Text) : Cache Row :=
  let out := Normalize.write ⟨[], s.previousCR⟩ chunk
  ⟨out.previousCR, Table.write cellRow s.table (lines out.text)⟩

private theorem carry (prior chunk : Text) :
    (Normalize.write ⟨[], endsCR prior⟩ chunk).previousCR = endsCR (prior ++ chunk) := by
  have h := congrArg State.previousCR (Normalize.write_correct prior chunk)
  simp only [Normalize.write, reference] at h ⊢
  cases chunk <;> exact h

theorem write_correct (header prior chunk : Text) :
    write cellRow (wholeTable cellRow header prior) chunk =
      wholeTable cellRow header (prior ++ chunk) := by
  have emits : (Normalize.write ⟨[], endsCR prior⟩ chunk).text =
      whole (strip (endsCR prior) chunk) := by
    cases chunk <;> simp [Normalize.write, strip, whole]
  simp only [write, wholeTable, carry, emits, Table.write_full, whole_append, lines, List.map_append]

theorem stream_correct (header prior : Text) (chunks : List Text) :
    chunks.foldl (write cellRow) (wholeTable cellRow header prior) =
      wholeTable cellRow header (prior ++ chunks.flatten) := by
  induction chunks generalizing prior with
  | nil => simp
  | cons chunk rest ih => simp [write_correct, ih]

/-- Fixed-context open tables are insensitive to where CRLF or rows were split. -/
theorem every_prefix (header : Text) (chunks : List Text) (n : Nat) :
    (chunks.take n).foldl (write cellRow) (wholeTable cellRow header []) =
      wholeTable cellRow header (chunks.take n).flatten :=
  stream_correct cellRow header [] (chunks.take n)

end Incremental.Stream
