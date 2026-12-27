import Std

/-!
# Closing a single-line paragraph

The old block and the chunk are normalized. The prefix ends at a stable
inline token boundary. There are no inherited or new definitions, and the
following block can start in a fresh lexer. These are grammar assumptions,
not consequences of the split or the inline cache.
-/
namespace Incremental.Paragraph

abbrev Text := List UInt16
variable {α β : Type}

private def inLine (u : UInt16) : Bool := u != 10

/-- Only the first LF may start a boundary. A third LF counts as whitespace. -/
def split (isWhitespace : UInt16 → Bool) (chunk : Text) : Option (Text × Text) :=
  match chunk.dropWhile inLine with
  | 10 :: 10 :: u :: rest =>
    if isWhitespace u then none else some (chunk.takeWhile inLine, u :: rest)
  | _ => none

/-- The new spans come from the pending suffix alone. The next block
is left as source for the caller's independent block lexer. -/
def close (isWhitespace : UInt16 → Bool) (lexInline : Text → List α)
    (committed : List α) (raw pending chunk : Text) : Option (Text × List α × Text) := do
  let (delta, rest) ← split isWhitespace chunk
  if (raw ++ delta).contains 60 then none
  else some (raw ++ delta, committed ++ lexInline (pending ++ delta), rest)

/-- A stable cut prevents the suffix from changing the earlier spans or
depending on their context. The suffix retains the old pending text. -/
def Stable (lexInline : Text → List α) (fixed pending : Text) : Prop :=
  ∀ suffix : Text, pending <+: suffix → 10 ∉ suffix → 60 ∉ suffix →
    lexInline (fixed ++ suffix) = lexInline fixed ++ lexInline suffix

/-- In this grammar, a full parse scans from the beginning, lexes the
entire first line, emits the next two units as the space token, then
starts the block lexer in a fresh context. -/
def full (lexInline : Text → List α) (lexRest : Text → β) (src : Text) :
    Text × List α × Text × β :=
  let body := src.takeWhile inLine
  let after := src.dropWhile inLine
  (body, lexInline body, after.take 2, lexRest (after.drop 2))

theorem split_exact {isWhitespace : UInt16 → Bool} {chunk delta rest : Text}
    (accepted : split isWhitespace chunk = some (delta, rest)) :
    10 ∉ delta ∧ chunk = delta ++ [10, 10] ++ rest ∧
    ∃ u tail, rest = u :: tail ∧ isWhitespace u = false := by
  unfold split at accepted
  split at accepted
  · rename_i u tail after
    split at accepted
    · contradiction
    · rename_i notSpace
      obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Option.some.inj accepted)
      have line : ∀ u ∈ chunk.takeWhile inLine, inLine u = true :=
        List.all_eq_true.mp List.all_takeWhile
      refine ⟨fun h => ?_, ?_, u, tail, rfl, Bool.eq_false_iff.mpr notSpace⟩
      · have := line 10 h
        contradiction
      · have h := List.takeWhile_append_dropWhile (l := chunk) (p := inLine)
        rw [after] at h
        simpa using h.symm
  · contradiction

private theorem full_line (lexInline : Text → List α) (lexRest : Text → β)
    {body rest : Text} (single : 10 ∉ body) :
    full lexInline lexRest (body ++ ([10, 10] ++ rest)) =
      (body, lexInline body, [10, 10], lexRest rest) := by
  have clear : ∀ u ∈ body, inLine u = true := by
    simp only [inLine, bne_iff_ne]
    rintro _ hu rfl
    exact single hu
  unfold full
  rw [List.takeWhile_append_of_pos clear, List.dropWhile_append_of_pos clear]
  simp [inLine]

/-- If the chunk starts with the separator, even the provisional spans
can be retained. This branch needs no stable inline cut. -/
theorem empty_delta {isWhitespace : UInt16 → Bool} (lexInline : Text → List α)
    (lexRest : Text → β) {raw chunk rest : Text} (single : 10 ∉ raw)
    (accepted : split isWhitespace chunk = some ([], rest)) :
    full lexInline lexRest (raw ++ chunk) = (raw, lexInline raw, [10, 10], lexRest rest) := by
  rw [(split_exact accepted).2.1, List.nil_append]
  exact full_line lexInline lexRest single

/-- The input state takes its committed spans from the previous *full*
parse, discarding any provisional tail tokens. Every accepted close
matches a fresh parse, with the old spans as a prefix. -/
theorem close_correct {isWhitespace : UInt16 → Bool} {lexInline : Text → List α}
    (lexRest : Text → β) {fixed pending chunk body rest : Text} {spans : List α}
    (single : 10 ∉ fixed ++ pending) (stable : Stable lexInline fixed pending)
    (accepted : close isWhitespace lexInline
      ((lexInline (fixed ++ pending)).take (lexInline fixed).length)
      (fixed ++ pending) pending chunk = some (body, spans, rest)) :
    full lexInline lexRest (fixed ++ pending ++ chunk) =
      (body, spans, [10, 10], lexRest rest) ∧
    lexInline fixed <+: spans := by
  unfold close at accepted
  cases h : split isWhitespace chunk with
  | none => simp [h] at accepted
  | some pair =>
    obtain ⟨delta, next⟩ := pair
    obtain ⟨line, rfl, ⟨u, tail, rfl, _⟩⟩ := split_exact h
    rw [h] at accepted
    simp at accepted
    obtain ⟨clean, rfl, rfl, rfl⟩ := accepted
    have openTail : 10 ∉ pending := fun h => single (List.mem_append.mpr (.inr h))
    have before := stable pending (List.prefix_refl _) openTail clean.2.1
    have after := stable (pending ++ delta) ⟨delta, rfl⟩
      (by simp [openTail, line]) (by simp [clean])
    have clear : 10 ∉ fixed ++ pending ++ delta :=
      fun hu => (List.mem_append.mp hu).elim single line
    rw [before, List.take_left]
    refine ⟨?_, ⟨_, rfl⟩⟩
    rw [List.append_assoc delta, ← List.append_assoc (fixed ++ pending),
      full_line lexInline lexRest clear]
    simp [after]

/-- A plain paragraph has no committed spans. The entire body is pending. -/
theorem plain_correct {isWhitespace : UInt16 → Bool} {lexInline : Text → List α}
    (lexRest : Text → β) {raw chunk body rest : Text} {spans : List α}
    (single : 10 ∉ raw) (empty : lexInline [] = [])
    (accepted : close isWhitespace lexInline [] raw raw chunk = some (body, spans, rest)) :
    full lexInline lexRest (raw ++ chunk) = (body, spans, [10, 10], lexRest rest) := by
  have stable : Stable lexInline [] raw := by
    intro suffix _ _ _
    simp [empty]
  exact (close_correct lexRest (chunk := chunk) (body := body) (spans := spans)
    (rest := rest) (by simpa) stable (by simpa [empty])).1

private def whitespace (u : UInt16) : Bool := u == 10 || u == 32

-- "A *B* c" followed by "d\n\nE". The unsettled text " c" is replaced.
example : close whitespace (fun t => [t]) [[65, 32], [42, 66, 42]]
    [65, 32, 42, 66, 42, 32, 99] [32, 99] [100, 10, 10, 69] =
    some ([65, 32, 42, 66, 42, 32, 99, 100],
      [[65, 32], [42, 66, 42], [32, 99, 100]], [69]) := by decide

example : split whitespace [10, 10, 65] = some ([], [65]) := by decide
example : split whitespace [10, 65, 10, 10, 66] = none := by decide
example : split whitespace [10, 10, 32, 65] = none := by decide
example : split whitespace [10, 10] = none := by decide
example : close whitespace id [] [65] [65] [60, 10, 10, 66] = none := by decide

end Incremental.Paragraph
