import Std

/-!
# Safe checkpoints after inline HTML and consecutive definitions

Jobs are represented by the normalized raw units of their enclosing
blocks. Only a literal opening anchor can leave an initially neutral
inLink state active across jobs. The caller is responsible for this
property of the tokenizer, the reset of per-job raw HTML state and
all other block and link-context checks. The title model begins just
after the observed LF of a candidate definition.
-/
namespace Incremental.Checkpoint
open List

abbrev Text := List UInt16

/-- Reject both ASCII cases before attempting to distinguish real tags. -/
def safe (raw : Text) : Bool :=
  decide (¬ ([60, 97] <:+: raw ∨ [60, 65] <:+: raw))

def opener (raw : Text) : Prop :=
  [60, 97, 32] <:+: raw ∨ [60, 65, 32] <:+: raw

theorem no_anchor (raw : Text) (accepted : safe raw = true) : ¬ opener raw := by
  have h := of_decide_eq_true accepted
  rintro (⟨before, after, rfl⟩ | ⟨before, after, rfl⟩)
  · exact h (.inl ⟨before, 32 :: after, by simp⟩)
  · exact h (.inr ⟨before, 32 :: after, by simp⟩)

/-- Any number of independently checked jobs can precede a fresh lexer.
An opener spanning two raw values is explicitly excluded by the hypothesis. -/
theorem neutral_jobs (step : Bool → Text → Bool)
    (requires : ∀ raw, step false raw = true → opener raw)
    (jobs : List Text) (accepted : ∀ raw ∈ jobs, safe raw = true) :
    jobs.foldl step false = false := by
  induction jobs with
  | nil => rfl
  | cons job jobs ih =>
    have h : step false job = false := Bool.eq_false_iff.mpr
      (fun active => no_anchor job (accepted _ (by simp)) (requires job active))
    rw [List.foldl_cons, h, ih]
    exact fun raw mem => accepted raw (by simp [mem])

/-- Necessary first delimiter for a title after horizontal whitespace. -/
def title : Text → Bool
  | 32 :: xs | 9 :: xs => title xs
  | 34 :: _ | 39 :: _ | 40 :: _ => true
  | _ => false

def indented : Text → Bool
  | 32 :: 91 :: _
  | 32 :: 32 :: 91 :: _
  | 32 :: 32 :: 32 :: 91 :: _ => true
  | _ => false

/-- Future writes cannot turn a verified following label into the
definition's title, even if the next write starts with a quote. -/
theorem indented_label (rest more : Text) (accepted : indented rest = true) :
    title (rest ++ more) = false := by
  unfold indented at accepted
  split at accepted <;> first | rfl | contradiction

end Incremental.Checkpoint
