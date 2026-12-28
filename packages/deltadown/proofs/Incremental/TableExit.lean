import Incremental.Stream
import Incremental.Paragraph
import Incremental.Pipes
import Incremental.BlockCuts
import Incremental.MarkerPrefix

/-!
# A final pipe-led row followed by a blank gap and a new block

Input is normalized. The header, links and row parser are fixed. The
caller supplies an independent top-level context with no pending labels,
anchors, inherited links, recovery or literal markup. The grammar premise
is that a clean pipe-led line continues a table and exactly two LFs
before a non-whitespace unit start an independent suffix. A closed
link can occur in an earlier settled block when neither the active table
nor this write contains an opening bracket.
-/
namespace Incremental.TableExit
open BlockCuts (Text space)
open Incremental.Stream (lines)

variable {Row Blocks : Type}

def split (independent : Bool) (s : Table.State UInt16 Row) (chunk : Text) :
    Option (Text × Text) :=
  if independent && s.pending.head? == some 124 && !(s.raw.contains (some 60)) &&
      (s.pending ++ chunk).all Pipes.allowed then Paragraph.split space chunk
  else none

/-- The guard checks the whole reassembled row, including its first
unit. The exact separator belongs to neither the row nor the suffix. -/
theorem split_exact (independent : Bool) (s : Table.State UInt16 Row)
    (chunk delta rest : Text) (prior : 10 ∉ s.pending)
    (ok : split independent s chunk = some (delta, rest)) :
    independent = true ∧ (s.pending ++ delta).head? = some 124 ∧
      Pipes.clean (s.pending ++ delta) ∧ 10 ∉ delta ∧
      chunk = delta ++ [10, 10] ++ rest ∧ ∃ u tail, rest = u :: tail ∧ space u = false := by
  unfold split at ok
  split at ok
  · rename_i guard
    simp only [Bool.and_eq_true, beq_iff_eq] at guard
    obtain ⟨⟨⟨yes, pipe⟩, _⟩, safe⟩ := guard
    obtain ⟨single, eq, next⟩ := Paragraph.split_exact ok
    refine ⟨yes, ?_, ?_, single, eq, next⟩
    · cases h : s.pending <;> simp_all
    · rw [eq, ← List.append_assoc, ← List.append_assoc, List.all_append,
        List.all_append] at safe
      have clean := List.all_eq_true.mp (Bool.and_eq_true_iff.mp
        (Bool.and_eq_true_iff.mp safe).1).1
      intro u mem
      exact ⟨fun e => (show 10 ∉ s.pending ++ delta by simp [prior, single]) (e ▸ mem),
        clean u mem⟩
  · contradiction

structure Result (Row Blocks : Type) where
  table : Table.State UInt16 Row
  gap : Text
  blocks : Blocks

variable (cellRow : Text → Row) (lex : Text → Blocks)

def close (s : Table.State UInt16 Row) (delta rest : Text) : Result Row Blocks :=
  ⟨Table.write cellRow s (lines delta), [10, 10], lex rest⟩

theorem close_correct (header body delta rest : Text) :
    close cellRow lex (Table.full cellRow (lines header) (lines body)) delta rest =
      ⟨Table.full cellRow (lines header) (lines (body ++ delta)), [10, 10], lex rest⟩ := by
  simp [close, Table.write_full, lines]

theorem source_exact (header body delta rest chunk : Text)
    (partition : chunk = delta ++ [10, 10] ++ rest) :
    let out := close cellRow lex (Table.full cellRow (lines header) (lines body)) delta rest
    out.table.raw ++ lines out.gap ++ lines rest = lines (header ++ body ++ chunk) := by
  dsimp only
  rw [close_correct]
  simp [Table.State.raw, Table.full, Table.scan_exact, partition, List.append_assoc]
  simp [lines]

/-- No new LF reaches the row parser. Only the tentative row is replaced,
even for an empty delta. No blank row is appended for the separator. -/
theorem rows_exact (s : Table.State UInt16 Row) (delta rest : Text)
    (pipe : s.pending.head? = some 124) (single : 10 ∉ delta) :
    (close cellRow lex s delta rest).table.rows =
      s.rows.take s.count ++ [cellRow (s.pending ++ delta)] := by
  have plain : lines delta = delta.map some := by
    apply List.map_congr_left
    intro u mem
    have ne : u ≠ 10 := fun eq => single (eq ▸ mem)
    simp [Normalize.lf, ne]
  have nonempty : s.pending ≠ [] := by intro empty; simp [empty] at pipe
  simp only [close, Table.write, plain, Table.scan_prefix, List.nil_append]
  have last := Table.scan_prefix s.pending delta []
  rw [List.append_nil] at last
  simp [last, Table.scan, Table.renderRows, nonempty]

/-- The closed prefix excludes labels at every position, including in
the independent block after the gap. Prefixing the incremental exit
and prefixing the whole-table result give identical token sequences. -/
theorem prefixed_correct {Token : Type} (prior : List Token) (tokenRaw : Token → Text)
    (emit : Result Row Blocks → List Token) (header body delta rest chunk : Text)
    (partition : chunk = delta ++ [10, 10] ++ rest)
    (closed : MarkerPrefix.closed (prior.map tokenRaw) = true)
    (clean : 91 ∉ header ++ body ++ chunk) :
    (∀ i pending, ¬ Fence.OpenLabel ((prior.map tokenRaw).flatten ++
      (header ++ body ++ chunk).take i) pending) ∧
    prior ++ emit (close cellRow lex (Table.full cellRow (lines header) (lines body)) delta rest) =
      prior ++ emit ⟨Table.full cellRow (lines header) (lines (body ++ delta)), [10, 10], lex rest⟩ ∧
    lines (prior.map tokenRaw).flatten ++
      (close cellRow lex (Table.full cellRow (lines header) (lines body)) delta rest).table.raw ++
      lines [10, 10] ++ lines rest = lines ((prior.map tokenRaw).flatten ++ header ++ body ++ chunk) := by
  refine ⟨?_, by rw [close_correct], ?_⟩
  · intro i pending
    exact MarkerPrefix.closed_safe _ _ closed (fun h => clean (List.mem_of_mem_take h)) pending
  · have raw := source_exact cellRow lex header body delta rest chunk partition
    simpa [close, lines, List.append_assoc] using
      congrArg (lines (prior.map tokenRaw).flatten ++ ·) raw

end Incremental.TableExit
