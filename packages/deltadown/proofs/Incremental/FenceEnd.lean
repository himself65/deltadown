import Incremental.Fence
import Incremental.HtmlGap

/-!
# When Marked ends an open code fence

`closes` spells out the closing line of the stock fence rule on a complete
body: up to three spaces at the start of a line, the opening run, more of the
same marker, then spaces or tabs up to an LF or the end of the input. The
guard in Fence.lean looks for the opening run only. Here we prove that every
append it accepts leaves the fence open under the rule itself.
-/
namespace Incremental.FenceEnd
open List Fence

variable (marker : UInt16) (width : Nat)

/-- What follows the opening run on a closing line. -/
def ended (rest : Text) : Bool :=
  ((rest.dropWhile (· == marker)).dropWhile HtmlGap.horizontal).head?.all (· == 10)

def closer (pad : Nat) (rest : Text) : Bool :=
  (replicate pad 32 ++ replicate width marker).isPrefixOf rest &&
    ended marker (rest.drop (pad + width))

def lineStart (before : Text) : Bool := before.getLast?.all (· == 10)

def closes (body : Text) : Bool :=
  (range (body.length + 1)).any fun i => lineStart (body.take i) &&
    (range 4).any fun pad => closer marker width pad (body.drop i)

theorem closes_iff (body : Text) : closes marker width body = true ↔
    ∃ before pad rest, pad < 4 ∧ lineStart before = true ∧ ended marker rest = true ∧
      body = (before ++ replicate pad 32) ++ (replicate width marker ++ rest) := by
  simp only [closes, closer, any_eq_true, mem_range, Bool.and_eq_true, isPrefixOf_iff_prefix]
  constructor
  · rintro ⟨i, _, start, pad, small, ⟨rest, eq⟩, stop⟩
    refine ⟨body.take i, pad, rest, small, start, ?_, ?_⟩
    · rw [← eq] at stop
      simpa [drop_append] using stop
    · rw [append_assoc, ← append_assoc (replicate pad 32), eq, take_append_drop]
  · rintro ⟨before, pad, rest, small, start, stop, rfl⟩
    refine ⟨before.length, by simp; omega, by simpa using start, pad, small, ⟨rest, by simp⟩, ?_⟩
    simpa [drop_append] using stop

private theorem dropWhile_head (p : UInt16 → Bool) (xs ys : Text) :
    (xs ++ ys).dropWhile p = if xs.dropWhile p = [] then ys.dropWhile p else xs.dropWhile p ++ ys := by
  rw [dropWhile_append]
  simp

/-- Cutting the line short after the run cannot reopen it. -/
theorem ended_prefix (xs ys : Text) (h : ended marker (xs ++ ys) = true) :
    ended marker xs = true := by
  unfold ended at *
  rw [dropWhile_head] at h
  split at h
  · rename_i none; simp [none]
  · rw [dropWhile_head] at h
    split at h
    · rename_i none; simp [none]
    · rename_i some
      cases eq : (xs.dropWhile (· == marker)).dropWhile HtmlGap.horizontal with
      | nil => exact (some eq).elim
      | cons u us => simpa [eq] using h

private theorem run_bound (before : Text) (n : Nat) :
    n ≤ trailing marker (before ++ replicate n marker) := by
  unfold trailing
  rw [reverse_append, reverse_replicate, takeWhile_append_of_pos (by simp)]
  simp

/-- The guard is conservative: an accepted append never completes a closing line. -/
theorem keeps_open (body chunk : Text) (count : Nat) (short : trailing marker body < width)
    (isOpen : closes marker width body = false)
    (accepted : scan marker width (trailing marker body) chunk = some count) :
    closes marker width (body ++ chunk) = false := by
  rw [scan_guard marker width _ _ short] at accepted
  split at accepted
  · contradiction
  rename_i clear
  apply Bool.eq_false_iff.mpr
  intro closed
  obtain ⟨before, pad, rest, small, start, stop, eq⟩ := (closes_iff marker width _).mp closed
  apply clear
  rcases append_eq_append_iff.mp eq with ⟨gap, _, right⟩ | ⟨old, left, right⟩
  · exact Or.inl ⟨gap, rest, by rw [right]; simp⟩
  · rcases append_eq_append_iff.mp right with ⟨more, whole, tail⟩ | ⟨more, whole, tail⟩
    · exfalso
      apply Bool.eq_false_iff.mp isOpen
      refine (closes_iff marker width _).mpr
        ⟨before, pad, more, small, start, ended_prefix marker more chunk (tail ▸ stop), ?_⟩
      rw [left, whole]
    · obtain ⟨_, oldRun, newRun⟩ := replicate_eq_append_iff.mp whole
      right
      have size := congrArg length whole
      simp only [length_replicate, length_append] at size
      have bound : old.length ≤ trailing marker body := by
        rw [left, oldRun, length_replicate]
        exact run_bound marker (before ++ replicate pad 32) old.length
      have shorter : replicate (width - trailing marker body) marker <+: more := by
        rw [newRun]
        exact ⟨replicate (more.length - (width - trailing marker body)) marker, by
          rw [replicate_append_replicate]; congr 1; omega⟩
      exact shorter.trans ⟨rest, tail.symm⟩

/-- A body without a complete run cannot have a closing line. -/
theorem clean_open (body : Text) (clean : ¬ replicate width marker <:+: body) :
    closes marker width body = false := by
  apply Bool.eq_false_iff.mpr
  intro closed
  obtain ⟨before, pad, rest, _, _, _, eq⟩ := (closes_iff marker width _).mp closed
  exact clean ⟨before ++ replicate pad 32, rest, by simp [eq]⟩

theorem clean_short (body : Text) (clean : ¬ replicate width marker <:+: body) :
    trailing marker body < width := by
  apply Nat.lt_of_not_le
  intro long
  apply clean
  have run : body.reverse.takeWhile (· == marker) = replicate (trailing marker body) marker := by
    apply eq_replicate_iff.mpr
    exact ⟨rfl, fun u h => by simpa using (all_eq_true.mp all_takeWhile) u h⟩
  have start := takeWhile_prefix (l := body.reverse) (· == marker)
  rw [run] at start
  have short : replicate width marker <+: replicate (trailing marker body) marker :=
    ⟨replicate (trailing marker body - width) marker, by
      rw [replicate_append_replicate, Nat.add_sub_of_le long]⟩
  simpa using reverse_infix.mpr (short.trans start).isInfix

/-- The streamed count is the count of the longer body and stays short. -/
theorem scan_count (body chunk : Text) (count : Nat) (short : trailing marker body < width)
    (accepted : scan marker width (trailing marker body) chunk = some count) :
    count = trailing marker (body ++ chunk) ∧ count < width := by
  have result := run_resumed marker width [] body [chunk] short
  simp only [run, guardedWrite, whole, accepted, flatten_cons, flatten_nil, append_nil,
    Option.map_some, Option.bind_some] at result
  constructor
  · split at result
    · contradiction
    · exact congrArg Guarded.count (Option.some.inj result)
  · clear result
    generalize trailing marker body = prior at short accepted
    induction chunk generalizing prior with
    | nil => simpa [scan, ← Option.some.inj accepted] using short
    | cons u us ih =>
      simp only [scan] at accepted
      split at accepted
      · rename_i next
        exact ih _ next accepted
      · contradiction

end Incremental.FenceEnd
