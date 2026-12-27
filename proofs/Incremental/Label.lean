import Incremental.Paragraph

/-!
# Strong labels at the beginning of a paragraph

The caller supplies an unquoted, normalized line in neutral inline state
without inherited definitions. Word classification is over complete UTF-16
slices so it can account for surrogate pairs. The model does not decide
Unicode properties, Marked's flanking rules or block recognition.
-/
namespace Incremental.Label

abbrev Text := List UInt16
variable {α β : Type} (word : Text → Bool)

/-- One or more nonempty words with single spaces and one optional colon. -/
def valid (body : Text) : Bool :=
  let s := if body.getLast? == some 58 || body.getLast? == some 0xff1a then
    body.dropLast else body
  (s.splitOn 32).all (fun w => !w.isEmpty && word w)

def raw (body : Text) : Text := [42, 42] ++ body ++ [42, 42]

structure Cut where
  body : Text
  pending : Text

/-- Look for the first closing asterisk, check both complete runs and
leave the mandatory ASCII space at the beginning of the pending text. -/
def parse (src : Text) : Option Cut :=
  let b := (src.drop 2).takeWhile (· != 42)
  let rest := src.drop (raw b).length
  if raw b <+: src ∧ rest.head? = some 32 ∧ valid word b ∧ 10 ∉ src ∧ 60 ∉ src then
    some ⟨b, rest⟩
  else none

theorem partition {src : Text} {c : Cut} (accepted : parse word src = some c) :
    src = raw c.body ++ c.pending ∧ c.pending.head? = some 32 ∧
    valid word c.body ∧ 10 ∉ src ∧ 60 ∉ src := by
  unfold parse at accepted
  dsimp only at accepted
  split at accepted
  · rename_i ok
    rw [← Option.some.inj accepted]
    exact ⟨(List.prefix_iff_eq_append.mp ok.1).symm, ok.2⟩
  · contradiction

variable (lex : Text → List α) (strong : Text → α)

/-- The two local Marked facts required of a valid leading label, by
itself and with a space before an arbitrary single-line continuation. -/
structure Flanking : Prop where
  isolated : ∀ b, valid word b → lex (raw b) = [strong b]
  followed : ∀ b rest, valid word b → rest.head? = some 32 → 10 ∉ rest →
    lex (raw b ++ rest) = strong b :: lex rest

/-- A rejected candidate uses the original source and reference parser. -/
def direct (paragraph : Text → List α → β) (block : Text → β) (src : Text) : β :=
  match parse word src with
  | none => block src
  | some c => paragraph src (strong c.body :: lex c.pending)

theorem direct_correct (law : Flanking word lex strong)
    (paragraph : Text → List α → β) (block : Text → β)
    (localBlock : ∀ b rest, valid word b → rest.head? = some 32 →
      10 ∉ raw b ++ rest → 60 ∉ raw b ++ rest →
      block (raw b ++ rest) = paragraph (raw b ++ rest) (lex (raw b ++ rest))) (src : Text) :
    direct word lex strong paragraph block src = block src := by
  unfold direct
  split
  · rfl
  · rename_i c accepted
    obtain ⟨rfl, space, ok, single, clean⟩ := partition word accepted
    rw [localBlock _ _ ok space single clean, law.followed _ _ ok space
      (fun h => single (List.mem_append.mpr (.inr h)))]

private theorem head_append {pending : Text} (space : pending.head? = some 32) (delta : Text) :
    (pending ++ delta).head? = some 32 := by
  cases pending with
  | nil => contradiction
  | cons => exact space

/-- The initial token stays fixed. Further advances within the suffix
are permitted provided they give the same result as lexing that suffix. -/
theorem append_correct (law : Flanking word lex strong) {src : Text} {c : Cut}
    (accepted : parse word src = some c) (delta : Text) (single : 10 ∉ delta) :
    (lex src).take 1 = [strong c.body] ∧
    (lex src).take 1 ++ lex (c.pending ++ delta) = lex (src ++ delta) := by
  obtain ⟨rfl, space, ok, line, _⟩ := partition word accepted
  have before : 10 ∉ c.pending := fun h => line (List.mem_append.mpr (.inr h))
  rw [law.followed _ _ ok space before, List.append_assoc,
    law.followed _ _ ok (head_append space delta) (by simp [before, single])]
  simp

theorem stable (law : Flanking word lex strong) {src : Text} {c : Cut}
    (accepted : parse word src = some c) : Paragraph.Stable lex (raw c.body) c.pending := by
  obtain ⟨_, space, ok, _⟩ := partition word accepted
  rintro _ ⟨delta, rfl⟩ line _
  rw [law.followed _ _ ok (head_append space delta) line, law.isolated _ ok]
  rfl

/-- Closing at a verified blank line preserves the same label, and both
line feeds form the gap before a separately lexed block. -/
theorem close_correct (law : Flanking word lex strong) (lexRest : Text → β)
    {src chunk line rest : Text} {c : Cut} {spans : List α} {space : UInt16 → Bool}
    (accepted : parse word src = some c)
    (closed : Paragraph.close space lex [strong c.body] src c.pending chunk =
      some (line, spans, rest)) :
    Paragraph.full lex lexRest (src ++ chunk) = (line, spans, [10, 10], lexRest rest) ∧
    [strong c.body] <+: spans := by
  have cut := stable word lex strong law accepted
  have retained := (append_correct word lex strong law accepted [] (by simp)).1
  obtain ⟨rfl, _, ok, single, _⟩ := partition word accepted
  have isolated := law.isolated _ ok
  rw [← retained] at closed
  have result := Paragraph.close_correct lexRest (chunk := chunk) (body := line)
    (spans := spans) (rest := rest) single cut (by simpa [isolated] using closed)
  rwa [isolated] at result

end Incremental.Label
