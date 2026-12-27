/-!
# One literal tag body

The caller has already recognized a stable opening, its fields, and a literal
closing delimiter. A partial delimiter remains visible until it completes.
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
  rest : Option Text
  deriving Repr, DecidableEq

def Cut.raw (cut : Cut) (opening closing : Text) : Text :=
  opening ++ cut.text ++ if cut.rest.isSome then closing else []

def split (closing : Text) : Text → Cut
  | [] => ⟨[], none⟩
  | u :: xs =>
    if closing <+: u :: xs then ⟨[], some ((u :: xs).drop closing.length)⟩
    else
      let cut := split closing xs
      ⟨u :: cut.text, cut.rest⟩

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
    · simpa [Cut.raw] using congrArg (u :: ·) ih

/-- A completed first match remains the first match after every append. -/
theorem closed_stable (closing src more : Text) (done : (split closing src).rest.isSome) :
    split closing (src ++ more) =
      ⟨(split closing src).text, (split closing src).rest.map (· ++ more)⟩ := by
  induction src with
  | nil => contradiction
  | cons u xs ih =>
    by_cases hit : closing <+: u :: xs
    · have later := hit.trans (prefix_append _ more)
      rw [cons_append] at later
      rw [split, ite_eq_left hit, cons_append, split, ite_eq_left later]
      rw [← cons_append, drop_append_of_le_length hit.length_le]
      rfl
    · have done' : (split closing xs).rest.isSome := by
        rwa [split, ite_eq_right hit] at done
      have size := congrArg List.length (partition [] closing xs)
      simp [Cut.raw, done'] at size
      have no : ¬ closing <+: (u :: xs) ++ more := by
        rw [prefix_iff_eq_take, take_append_of_le_length (by simp; omega)]
        exact mt prefix_iff_eq_take.mpr hit
      rw [cons_append] at no
      rw [split, ite_eq_right hit, cons_append, split, ite_eq_right no, ih done']

private theorem has_match (closing before after : Text) (ne : closing ≠ []) :
    (split closing (before ++ closing ++ after)).rest.isSome := by
  induction before with
  | nil =>
    cases closing with
    | nil => contradiction
    | cons u xs =>
      have found := prefix_append (u :: xs) after
      rw [cons_append] at found
      rw [nil_append, cons_append, split, ite_eq_left found]
      rfl
  | cons u xs ih =>
    rw [cons_append, cons_append, split]
    split
    · rfl
    · exact ih

/-- On completion the old visible body is retained. The only possible
shortening moves a proper prefix of the closing delimiter into that delimiter. -/
theorem finish {closing src more old body after : Text} (ne : closing ≠ [])
    (pending : split closing src = ⟨old, none⟩)
    (done : split closing (src ++ more) = ⟨body, some after⟩) :
    old = src ∧ ((old <+: body) ∨ ∃ part tail, old = body ++ part ∧
      closing = part ++ tail ∧ tail ≠ [] ∧ more = tail ++ after) := by
  have prev := partition [] closing src
  have curr := partition [] closing (src ++ more)
  simp [Cut.raw, pending] at prev
  simp [Cut.raw, done] at curr
  refine ⟨prev, ?_⟩
  rw [prev]
  rcases append_eq_append_iff.mp curr.symm with ⟨extra, eq, _⟩ | ⟨part, eq, rest⟩
  · exact Or.inl ⟨extra, eq.symm⟩
  have absent : ∀ suffix, src ≠ body ++ closing ++ suffix := by
    intro suffix found
    have hit := has_match closing body suffix ne
    rw [← found, pending] at hit
    contradiction
  rcases append_eq_append_iff.mp rest with ⟨extra, full, _⟩ | ⟨tail, partEq, rest'⟩
  · exact False.elim (absent extra (by simp [eq, full]))
  · refine Or.inr ⟨part, tail, eq, partEq, ?_, rest'⟩
    intro empty
    exact absent [] (by simp [eq, partEq, empty])

end Incremental.Tag
