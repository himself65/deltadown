import Incremental.Normalize

/-!
# Retrying after a lexer exception

A throw occurs after consuming the string and updating the CR carry. The
remaining cache may be arbitrary. The next write must retry even when
its normalized delta is empty. We model the cache by its value on success.
What `end()` gives between a throw and the next call is in `Seen`.
-/
namespace Incremental.Retry

abbrev Text := List UInt16
variable {α : Type}

structure State (α : Type) where
  source : Text
  previousCR : Bool
  failed : Bool
  cache : α

variable (parse : Text → α) (extend : α → Text → α)

def reset : State α := ⟨[], false, false, parse []⟩

/-- Retry clears the cursor, including the CR flag, before processing
the entire source. A healthy write normalizes the delta alone. -/
def input (s : State α) (chunk : Text) :=
  if s.failed then Normalize.write Normalize.initial (s.source ++ chunk)
  else Normalize.write ⟨[], s.previousCR⟩ chunk

theorem replay (s : State α) (failed : s.failed) (chunk : Text) :
    input s chunk = Normalize.reference (s.source ++ chunk) := by
  unfold input
  rw [ite_eq_left failed]
  exact Normalize.write_correct [] (s.source ++ chunk)

/-- Some stale value denotes an exception if this call reaches the lexer.
An empty write on a healthy stream never calls it. -/
def write (s : State α) (chunk : Text) (failure : Option α) : State α :=
  let source := s.source ++ chunk
  let out := input s chunk
  if out.text.isEmpty && !s.failed then { s with source, previousCR := out.previousCR }
  else match failure with
    | some stale => ⟨source, out.previousCR, true, stale⟩
    | none => ⟨source, out.previousCR, false,
        if s.failed then parse out.text else extend s.cache out.text⟩

def update (s : State α) (src : Text) (failure : Option α) : State α :=
  if s.source <+: src then write parse extend s (src.drop s.source.length) failure
  else write parse extend (reset parse) src failure

/-- Compare the raw UTF-16 slice before normalizing. The end of the slice
can fall between two surrogates or between CR and LF. -/
def slicedPrefix (src prior : Text) : Bool :=
  decide (prior.length ≤ src.length) && src.take prior.length == prior

theorem slicedPrefix_iff (src prior : Text) :
    slicedPrefix src prior = true ↔ prior <+: src := by
  simp only [slicedPrefix, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq]
  exact ⟨fun h => List.prefix_iff_eq_take.mpr h.2.symm,
    fun h => ⟨h.length_le, (List.prefix_iff_eq_take.mp h).symm⟩⟩

/-- Switching the guard preserves the complete transition, including the
choice between retrying the old source and discarding it after a rewrite. -/
theorem sliced_update (s : State α) (src : Text) (failure : Option α) :
    (if slicedPrefix src s.source then write parse extend s (src.drop s.source.length) failure
     else write parse extend (reset parse) src failure) = update parse extend s src failure := by
  simp only [update, slicedPrefix_iff]

/-- Keep the caller's raw string on a verified append, even if parsing
throws. Only a healthy stream may skip an identical snapshot. -/
def directUpdate (s : State α) (src : Text) (failure : Option α) : State α :=
  if !s.failed && src == s.source then s
  else if slicedPrefix src s.source then
    let out := if s.failed then Normalize.write Normalize.initial src
      else Normalize.write ⟨[], s.previousCR⟩ (src.drop s.source.length)
    if out.text.isEmpty && !s.failed then { s with source := src, previousCR := out.previousCR }
    else match failure with
      | some stale => ⟨src, out.previousCR, true, stale⟩
      | none => ⟨src, out.previousCR, false,
          if s.failed then parse out.text else extend s.cache out.text⟩
  else write parse extend (reset parse) src failure

theorem healthy_repeat (s : State α) (healthy : s.failed = false) (failure : Option α) :
    directUpdate parse extend s s.source failure = s := by
  simp [directUpdate, healthy]

/-- A prefix followed by its raw suffix reconstructs the supplied source.
This holds before normalization and does not assume a valid cache. -/
theorem direct_update (s : State α) (src : Text) (failure : Option α) :
    directUpdate parse extend s src failure = update parse extend s src failure := by
  unfold directUpdate
  split
  · rename_i same
    simp at same
    rw [same.2]
    simp [update, write, input, same.1, Normalize.write]
    rw [← same.1]
  · rw [← sliced_update]
    split
    · rename_i yes
      have rebuild := List.prefix_iff_eq_append.mp ((slicedPrefix_iff ..).mp yes)
      simp only [write, input, rebuild]
    · rfl

theorem failed_write (s : State α) (chunk : Text) (stale : α)
    (attempt : (input s chunk).text ≠ [] ∨ s.failed) :
    write parse extend s chunk (some stale) =
      ⟨s.source ++ chunk, (input s chunk).previousCR, true, stale⟩ := by
  rcases attempt with nonempty | retry <;> simp [write, *]

/-- Neither extension nor the old cache is consulted, even for an empty
chunk or a lone LF after CR. Consecutive exceptions keep consuming input. -/
theorem retry_correct (s : State α) (failed : s.failed) (chunk : Text) :
    write parse extend s chunk none =
      ⟨s.source ++ chunk, Normalize.endsCR (s.source ++ chunk), false,
        parse (Normalize.whole (s.source ++ chunk))⟩ := by
  simp [write, replay s failed, Normalize.reference, failed]

theorem direct_retry (s : State α) (failed : s.failed) (src : Text)
    (appends : slicedPrefix src s.source) :
    directUpdate parse extend s src none =
      ⟨src, Normalize.endsCR src, false, parse (Normalize.whole src)⟩ := by
  have kept := (slicedPrefix_iff ..).mp appends
  rw [direct_update, update, ite_eq_left kept, retry_correct parse extend s failed,
    List.prefix_iff_eq_append.mp kept]

theorem repeated_update (s : State α) (failed : s.failed) :
    update parse extend s s.source none =
      ⟨s.source, Normalize.endsCR s.source, false, parse (Normalize.whole s.source)⟩ := by
  simp [update, retry_correct parse extend s failed]

theorem replacement (s : State α) (input : Text) (replace : ¬ s.source <+: input)
    (failure : Option α) :
    update parse extend s input failure = write parse extend (reset parse) input failure := by
  simp [update, replace]

inductive Call (α : Type) where
  | append (chunk : Text) (failure : Option α)
  | snapshot (input : Text) (failure : Option α)
  | clear

def step (s : State α) : Call α → State α
  | .append chunk failure => write parse extend s chunk failure
  | .snapshot input failure => update parse extend s input failure
  | .clear => reset parse

/-- The raw reference source depends only on the calls, never on success. -/
def consume (src : Text) : Call α → Text
  | .append chunk _ => src ++ chunk
  | .snapshot input _ => input
  | .clear => []

/-- An exception gets to the caller, if the call gets to the lexer. -/
def Call.throws : Call α → Bool
  | .append _ failure | .snapshot _ failure => failure.isSome
  | .clear => false

/-- The text that the stream has got, and the one that it shows. -/
structure Seen where
  source : Text := []
  shown : Text := []

/-- A call that throws leaves the last snapshot as it is. But if it replaces the text, nothing is left. -/
def Seen.next (s : Seen) (call : Call α) : Seen :=
  let source := consume s.source call
  ⟨source, if !call.throws then source else if s.source <+: source then s.shown else []⟩

def seen (calls : List (Call α)) : Seen := calls.foldl Seen.next {}

theorem seen_source (calls : List (Call α)) : (seen calls).source = calls.foldl consume [] := by
  have (s : Seen) : (calls.foldl Seen.next s).source = calls.foldl consume s.source := by
    induction calls generalizing s with
    | nil => rfl
    | cons call rest ih => exact ih (s.next call)
  exact this {}

/-- After a call that returns, the complete text is shown, whatever came before this call. -/
theorem seen_shown (calls : List (Call α)) (call : Call α) (returns : call.throws = false) :
    (seen (calls ++ [call])).shown = (calls ++ [call]).foldl consume [] := by
  rw [← seen_source]
  simp [seen, Seen.next, returns]

def Valid (src : Text) (s : State α) : Prop :=
  s.source = src ∧ s.previousCR = Normalize.endsCR src ∧
  (s.failed = false → s.cache = parse (Normalize.whole src))

/-- The ordinary incremental branch is assumed correct on a valid cache.
The retry branch does not require this law. -/
def Law : Prop := ∀ prior chunk : Text,
  extend (parse prior) chunk = parse (prior ++ chunk)

private theorem reset_valid : Valid parse [] (reset parse) := by
  simp [Valid, reset, Normalize.whole, Normalize.endsCR]

theorem delta_correct (s : State α) (chunk : Text)
    (healthy : s.failed = false) (carry : s.previousCR = Normalize.endsCR s.source) :
    (input s chunk).previousCR = Normalize.endsCR (s.source ++ chunk) ∧
    Normalize.whole s.source ++ (input s chunk).text = Normalize.whole (s.source ++ chunk) := by
  have h := Normalize.write_correct s.source chunk
  cases chunk <;> simp [input, healthy, Normalize.write, Normalize.reference, carry] at h ⊢
  exact h.symm

private theorem write_valid (law : Law parse extend) {src : Text} {s : State α}
    (valid : Valid parse src s) (chunk : Text) (failure : Option α) :
    Valid parse (src ++ chunk) (write parse extend s chunk failure) := by
  obtain ⟨rfl, carry, good⟩ := valid
  by_cases retry : s.failed
  · cases failure <;> simp [write, replay s retry, Normalize.reference, retry, Valid]
  have healthy := Bool.eq_false_iff.mpr retry
  obtain ⟨cr, norm⟩ := delta_correct s chunk healthy carry
  unfold write
  dsimp only
  split
  · rename_i empty
    simp at empty
    simp [Valid, cr, ← norm, empty.1, good empty.2]
  · cases failure with
    | some stale => simp [Valid, cr]
    | none => simp [Valid, cr, good healthy, law _ _, norm]

private theorem step_valid (law : Law parse extend) {src : Text} {s : State α}
    (valid : Valid parse src s) (call : Call α) :
    Valid parse (consume src call) (step parse extend s call) := by
  cases call with
  | clear => exact reset_valid parse
  | append chunk failure => exact write_valid parse extend law valid chunk failure
  | snapshot input failure =>
    simp only [step, update, consume]
    split
    · rename_i appends
      have exactSource : src ++ input.drop s.source.length = input := by
        rw [← valid.1]
        exact List.prefix_iff_eq_append.mp appends
      simpa only [exactSource] using write_valid parse extend law valid
        (input.drop s.source.length) failure
    · simpa using write_valid parse extend law (reset_valid parse) input failure

/-- At every prefix the raw source and CR bit are current. Whenever the
latest operation succeeded the cache also agrees with a full parse. -/
theorem every_prefix (law : Law parse extend) (calls : List (Call α)) (n : Nat) :
    Valid parse ((calls.take n).foldl consume [])
      ((calls.take n).foldl (step parse extend) (reset parse)) := by
  generalize calls.take n = steps
  have run (src : Text) (s : State α) (valid : Valid parse src s) :
      Valid parse (steps.foldl consume src) (steps.foldl (step parse extend) s) := by
    induction steps generalizing src s with
    | nil => exact valid
    | cons call rest ih => exact ih _ _ (step_valid parse extend law valid call)
  exact run [] _ (reset_valid parse)

end Incremental.Retry
