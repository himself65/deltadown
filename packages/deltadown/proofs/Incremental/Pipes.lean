import Std

/-!
# Open-table line guard and escaped pipes

The guard applies to the reassembled pending line and new chunk after
newline normalization. The caller excludes HTML and starts within a GFM
table. The Marked rule for a single pipe-led row is a hypothesis.
-/
namespace Incremental.Pipes

abbrev Text := List UInt16
abbrev LogicalRow := List (Option UInt16)

def allowed (u : UInt16) : Bool :=
  u != 13 && u != 60 && u != 0x2028 && u != 0x2029

private def edges : Text → Bool
  | [] => true
  | u :: rest =>
    allowed u && (u != 10 || rest.isEmpty || rest.head? == some 124) && edges rest

/-- A leading pipe and no LF followed by anything except a pipe or EOF. -/
def skipProbe (tail : Text) : Bool := tail.head? == some 124 && edges tail

private theorem edges_line {line : Text} (single : 10 ∉ line) (rest : Text) :
    edges (line ++ rest) = (line.all allowed && edges rest) := by
  induction line with
  | nil => rfl
  | cons u line ih =>
    simp only [List.mem_cons, not_or] at single
    have other : (u != 10) = true := by simpa using Ne.symm single.1
    simp [edges, other, ih single.2, Bool.and_assoc]

/-- The last line starts with a pipe. -/
theorem skipProbe_last {line : Text} (single : 10 ∉ line) :
    skipProbe line = (line.head? == some 124 && line.all allowed) := by
  have := edges_line single []
  rw [List.append_nil] at this
  rw [skipProbe, this, show edges [] = true from rfl, Bool.and_true]

/-- A complete line starts with a pipe, and so does the next one. -/
theorem skipProbe_line {line : Text} (single : 10 ∉ line) (rest : Text) :
    skipProbe (line ++ 10 :: rest) =
      (line.head? == some 124 && line.all allowed && (rest.isEmpty || skipProbe rest)) := by
  have inner : edges (10 :: rest) = (rest.isEmpty || skipProbe rest) := by
    cases rest with
    | nil => rfl
    | cons u rest => simp [edges, skipProbe, allowed]
  have first : (line ++ 10 :: rest).head? = some 124 ↔ line.head? = some 124 := by
    cases line <;> simp
  rw [skipProbe, edges_line single, inner, Bool.and_assoc]
  congr 1
  rw [Bool.eq_iff_iff]
  simpa using first

def clean (line : Text) : Prop := ∀ u ∈ line, u ≠ 10 ∧ allowed u

variable (interrupts : Text → Prop)
  (rule : ∀ row : Text, row.head? = some 124 → clean row → ¬interrupts row)

include rule in
private theorem scan (rest : Text) (ok : edges rest) (prior : Text) (safe : clean prior)
    (start : prior ++ rest ≠ [] → (prior ++ rest).head? = some 124) :
    ∀ row ∈ (prior ++ rest).splitOn 10, row ≠ [] → ¬interrupts row := by
  induction rest generalizing prior with
  | nil =>
    simp only [List.append_nil] at *
    rw [List.splitOn_eq_singleton (fun h => (safe 10 h).1 rfl)]
    intro row mem nonempty
    rw [List.mem_singleton] at mem
    subst row
    exact rule prior (start nonempty) safe
  | cons u rest ih =>
    simp only [edges, Bool.and_eq_true] at ok
    obtain ⟨⟨allowedU, edge⟩, tail⟩ := ok
    by_cases lf : u = 10
    · subst u
      rw [List.splitOn_append_cons_self_of_not_mem (fun h => (safe 10 h).1 rfl)]
      intro row mem nonempty
      rcases List.mem_cons.mp mem with eq | later
      · subst row
        apply rule prior _ safe
        cases prior with
        | nil => contradiction
        | cons => exact start (by simp)
      · apply ih tail [] (by simp [clean]) _ row (by simpa using later) nonempty
        simp at edge
        simpa using (fun (h : rest ≠ []) => edge.resolve_left h)
    · have safe' : clean (prior ++ [u]) := by
        intro v mem
        rcases List.mem_append.mp mem with earlier | last
        · exact safe v earlier
        · rw [List.mem_singleton] at last
          exact last.symm ▸ And.intro lf allowedU
      simpa using ih tail (prior ++ [u]) safe' (by simpa using start)

include rule in
/-- The only possible empty field omitted here is a trailing LF's suffix.
Each nonempty row tested separately is covered by the single-row rule. -/
theorem no_interruption {tail : Text} (ok : skipProbe tail) :
    ∀ row ∈ tail.splitOn 10, row ≠ [] → ¬interrupts row := by
  simp only [skipProbe, Bool.and_eq_true, beq_iff_eq] at ok
  simpa using scan interrupts rule tail ok.2 [] (by simp [clean]) (by simp [ok.1])

/-- An independent pair-at-a-time decoder. An unescaped separator is none.
A slash before a non-special unit is preserved. -/
def decode : Text → LogicalRow
  | 92 :: 92 :: rest => some 92 :: some 92 :: decode rest
  | 92 :: 124 :: rest => some 124 :: decode rest
  | 124 :: rest => none :: decode rest
  | u :: rest => some u :: decode rest
  | [] => []

theorem even_run (n : Nat) (rest : Text) :
    decode (List.replicate (2 * n) 92 ++ 124 :: rest) =
      List.replicate (2 * n) (some 92) ++ none :: decode rest := by
  induction n with
  | zero => rfl
  | succ n ih => simp [Nat.mul_succ, List.replicate_succ, decode, ih]

theorem odd_run (n : Nat) (rest : Text) :
    decode (List.replicate (2 * n + 1) 92 ++ 124 :: rest) =
      List.replicate (2 * n) (some 92) ++ some 124 :: decode rest := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [List.replicate_succ, List.cons_append] at ih
    simp [Nat.mul_succ, List.replicate_succ, decode, ih]

/-- The direct scan counts the contiguous backslashes just before a pipe.
Modulo two selects the delimiter and exactly how many escapes to remove. -/
def run (count : Nat) : LogicalRow :=
  List.replicate (count - count % 2) (some 92) ++ [if count % 2 = 0 then none else some 124]

theorem run_correct (count : Nat) (rest : Text) :
    run count ++ decode rest = decode (List.replicate count 92 ++ 124 :: rest) := by
  rcases Nat.mod_two_eq_zero_or_one count with even | odd
  · have eq : count = 2 * (count / 2) := by omega
    simpa [run, even, ← eq] using (even_run (count / 2) rest).symm
  · have eq : count = 2 * (count / 2) + 1 := by omega
    rw [eq, odd_run]
    simp [run]

/-- Count each consecutive run before deciding how to handle the next unit. -/
def counted : Nat → Text → LogicalRow
  | count, [] => List.replicate count (some 92)
  | count, u :: rest =>
    if u = 92 then counted (count + 1) rest
    else if u = 124 then run count ++ counted 0 rest
    else List.replicate count (some 92) ++ some u :: counted 0 rest

private theorem preserve (count : Nat) (row : Text) (noSlash : row.head? ≠ some 92)
    (noPipe : row.head? ≠ some 124) :
    decode (List.replicate count 92 ++ row) = List.replicate count (some 92) ++ decode row := by
  induction count using Nat.strongRecOn with
  | ind count ih =>
    match count with
    | 0 => rfl
    | 1 =>
      cases row with
      | nil => rfl
      | cons u rest =>
        simp at noSlash noPipe
        simp [decode, noSlash, noPipe]
    | n + 2 =>
      have prior := ih n (by omega)
      simp [List.replicate_succ, decode, prior]

/-- The count-based scan agrees with the pairwise reference on the entire
row, including adjacent pipe runs and unmatched trailing backslashes. -/
theorem counted_correct (row : Text) (count : Nat) :
    counted count row = decode (List.replicate count 92 ++ row) := by
  induction row generalizing count with
  | nil =>
    rw [preserve count [] (by simp) (by simp)]
    simp [counted, decode]
  | cons u rest ih =>
    rw [counted]
    split
    · subst u
      rw [ih, List.replicate_succ', List.append_assoc]
      rfl
    · rename_i ns
      split
      · subst u
        simpa [ih] using run_correct count rest
      · rename_i np
        rw [preserve count (u :: rest) (by simp [ns]) (by simp [np])]
        simp [ih, decode, ns]

end Incremental.Pipes
