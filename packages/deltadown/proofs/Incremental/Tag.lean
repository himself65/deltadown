/-!
# One literal tag body

The caller has already recognized a stable opening, its fields, and a literal
closing delimiter. A possible closing suffix stays in raw but is omitted from text.
This model does not recognize openings, parse attributes, recurse into the
body or decide where Markdown admits tags.
-/
namespace Incremental.Tag

open List

abbrev Text := List UInt16
abbrev Fields := List (String × String)

def project (allow : List String) (fields : Fields) : Fields :=
  fields.filter fun f => allow.contains f.1

theorem project_iff (allow : List String) (fields : Fields) (field : String × String) :
    field ∈ project allow fields ↔ field ∈ fields ∧ field.1 ∈ allow := by
  simp [project]

structure Cut where
  text : Text
  held : Text
  rest : Option Text
  deriving Repr, DecidableEq

def Cut.raw (cut : Cut) (opening closing : Text) : Text :=
  opening ++ cut.text ++ if cut.rest.isSome then closing else cut.held

def split (closing : Text) : Text → Cut
  | [] => ⟨[], [], none⟩
  | u :: xs =>
    if closing <+: u :: xs then ⟨[], [], some ((u :: xs).drop closing.length)⟩
    else if u :: xs <+: closing then ⟨[], u :: xs, none⟩
    else
      let cut := split closing xs
      ⟨u :: cut.text, cut.held, cut.rest⟩

/-- Including the opening, the raw token and its remainder own the entire input. -/
theorem partition (opening closing src : Text) :
    let cut := split closing src
    cut.raw opening closing ++ cut.rest.getD [] = opening ++ src := by
  suffices h : ∀ xs, let c := split closing xs
                    c.raw [] closing ++ c.rest.getD [] = xs by
    simpa [Cut.raw] using congrArg (opening ++ ·) (h src)
  intro xs
  induction xs with
  | nil => simp [split, Cut.raw]
  | cons u xs ih =>
    rw [split]
    split
    · rename_i found
      simpa [Cut.raw, ← prefix_iff_eq_take.mp found] using take_append_drop closing.length (u :: xs)
    split
    · simp [Cut.raw]
    · simpa [Cut.raw] using congrArg (u :: ·) ih

/-- Only a proper initial fragment of a nonempty delimiter is ever held. -/
theorem held_prefix (closing src : Text) (ne : closing ≠ []) :
    let cut := split closing src
    cut.held <+: closing ∧ cut.held ≠ closing ∧ (cut.rest.isSome → cut.held = []) := by
  induction src with
  | nil => simp [split, Ne.symm ne]
  | cons u xs ih =>
    rw [split]
    split
    · simp [Ne.symm ne]
    · rename_i miss
      split
      · rename_i wait
        exact ⟨wait, fun eq => miss (eq ▸ prefix_refl closing), by simp⟩
      · exact ih

/-- If any suffix could still complete the delimiter, the visible body
ends no later than its start. Together with held_prefix and partition
this characterizes the longest such suffix while the tag is open. -/
theorem longest (closing before part : Text) (candidate : part <+: closing) :
    (split closing (before ++ part)).text <+: before := by
  induction before with
  | nil =>
    cases part with
    | nil => exact prefix_refl []
    | cons u xs =>
      rw [nil_append, split, ite_eq_left candidate]
      split <;> exact prefix_refl []
  | cons u xs ih =>
    rw [cons_append, split]
    split
    · simp
    · split
      · simp
      · exact cons_prefix_cons.mpr ⟨rfl, ih⟩

/-- On an open tag only the held units and new input need scanning.
On a completed tag only the source beyond the closing delimiter grows. -/
def push (closing : Text) (cut : Cut) (more : Text) : Cut :=
  match cut.rest with
  | some rest => { cut with rest := some (rest ++ more) }
  | none =>
    let next := split closing (cut.held ++ more)
    ⟨cut.text ++ next.text, next.held, next.rest⟩

theorem push_exact (closing src more : Text) :
    push closing (split closing src) more = split closing (src ++ more) := by
  induction src with
  | nil => simp [split, push]
  | cons u xs ih =>
    have pre : u :: xs <+: u :: (xs ++ more) := prefix_append (u :: xs) more
    by_cases hit : closing <+: u :: xs
    · rw [split, ite_eq_left hit, cons_append, split, ite_eq_left (hit.trans pre)]
      rw [← cons_append, drop_append_of_le_length hit.length_le]
      rfl
    rw [split, ite_eq_right hit]
    by_cases wait : u :: xs <+: closing
    · rw [ite_eq_left wait]
      rfl
    have no : ¬ closing <+: u :: (xs ++ more) := by
      intro found
      exact wait ((prefix_or_prefix_of_prefix pre found).resolve_right hit)
    have past : ¬ u :: (xs ++ more) <+: closing := fun longer => wait (pre.trans longer)
    rw [ite_eq_right wait, cons_append, split, ite_eq_right no, ite_eq_right past, ← ih]
    generalize split closing xs = cut
    cases eq : cut.rest <;> simp [push, eq]

/-- A completed first match remains the first match after every append. -/
theorem closed_stable (closing src more : Text) (done : (split closing src).rest.isSome) :
    split closing (src ++ more) =
      ⟨(split closing src).text, (split closing src).held, (split closing src).rest.map (· ++ more)⟩ := by
  rw [← push_exact]
  cases eq : (split closing src).rest <;> simp [push, eq] at done ⊢

/-- On completion the visible body is a prefix of the final body. The
held units reenter the scan, including a false alarm such as '</wrong>'. -/
theorem finish {closing src more old held body after : Text}
    (pending : split closing src = ⟨old, held, none⟩)
    (done : split closing (src ++ more) = ⟨body, [], some after⟩) :
    old <+: body ∧ old ++ held = src ∧ body ++ closing ++ after = src ++ more := by
  have prev := partition [] closing src
  have curr := partition [] closing (src ++ more)
  simp [Cut.raw, pending] at prev
  simp [Cut.raw, done] at curr
  refine ⟨?_, prev, by simpa [append_assoc] using curr⟩
  rw [← push_exact, pending] at done
  exact ⟨(split closing (held ++ more)).text, congrArg Cut.text done⟩

end Incremental.Tag
