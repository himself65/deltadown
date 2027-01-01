import Incremental.Marked.SameList
import Incremental.Marked.SameQuote
import Incremental.Marked.LabelScan

/-!
# One step, with other text behind the cut

A step that ends before the cut is the same step for the new text. Most rules need
nothing for that. What the others need is in the premises of `step_same`.
-/
namespace Incremental.Marked
open List

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token}
  {a X Z : Text} {s : Step}

theorem quoteStep_none {s : Text} :
    quoteStep lexer context s = none ↔ quoteStart 3 s = false := by
  have tokens : quoteStep lexer context s = none ↔ quoteSource true s = [] := by
    unfold quoteStep quoteToken
    dsimp only
    split <;> simp_all
  rw [tokens, quoteSource_eq]
  cases h : quoteStart 3 s with
  | false => simp
  | true =>
    have more : s ≠ [] := by rintro rfl; revert h; decide
    have some : quoteLine true s ≠ [] := by
      intro none
      unfold quoteLine at none
      dsimp only at none
      rw [append_eq_nil_iff, append_eq_nil_iff, take_eq_nil_iff] at none
      rcases none.1.1 with h | h
      · split at h <;> omega
      · exact more h
    simp [more, some]

theorem quoteStep_stays (rows : Rows a) (more : a ≠ [])
    (h : quoteStep lexer context (a ++ X) = none) : quoteStep lexer context (a ++ Z) = none := by
  rw [quoteStep_none] at h ⊢
  rw [← h]
  exact (one_line rows more fun l x _ => quoteStart_line 3 (x := x)).symm

theorem listStep_none {s : Text} (more : s ≠ []) : listStep lexer context last s = none ↔
    listStart 3 s = false ∨ (last.any fun t => match t.info with
      | .textBlock .. | .definition .. => true
      | _ => false) = true ∧ listInterrupts s = false ∨ itemStart (markOf s) s = false := by
  have tokens : listStep lexer context last s = none ↔ listToken lexer context last s = none := by
    unfold listStep; simp
  rw [tokens]
  unfold listToken
  dsimp only
  generalize (last.any fun t => match t.info with
      | .textBlock .. | .definition .. => true
      | _ => false) = inText
  have items : (readItems lexer context (markOf s) s).1 = [] ↔ itemStart (markOf s) s = false := by
    rw [readItems]
    split
    · rename_i h; simp [h.2]
    · rename_i h; simpa [more] using h
  rcases one : listStart 3 s with _ | _
  · simp
  rcases two : inText && !listInterrupts s with _ | _
  · have no : ¬(inText = true ∧ listInterrupts s = false) := by simpa using two
    simp only [Bool.not_true, Bool.or_self, Bool.false_eq_true, ↓reduceIte, no, false_or, Bool.true_eq_false]
    rw [← items]
    cases (readItems lexer context (markOf s) s).1 with
    | nil => simp
    | cons item items =>
      have : ∃ final, (item :: items).getLast? = some final := ⟨_, getLast?_eq_some_getLast (by simp)⟩
      obtain ⟨final, last⟩ := this
      simp [last]
  · have yes : inText = true ∧ listInterrupts s = false := by simpa using two
    simp [yes]

theorem listStep_stays (rows : Rows a) (more : a ≠ [])
    (h : listStep lexer context last (a ++ X) = none) : listStep lexer context last (a ++ Z) = none := by
  obtain ⟨l, b, eq, single, _⟩ := rows_line rows more
  have first (Y : Text) : listStart 3 (a ++ Y) = listStart 3 (l ++ [10]) ∧
      listInterrupts (a ++ Y) = listInterrupts (l ++ [10]) ∧ markOf (a ++ Y) = markOf (l ++ [10]) ∧
      ∀ mark, itemStart mark (a ++ Y) = itemStart mark (l ++ [10]) := by
    rw [eq, append_assoc, cons_append]
    exact ⟨listStart_line 3, listInterrupts_line, markOf_line .., fun mark => itemStart_line ..⟩
  rw [listStep_none (by simp [more])] at h ⊢
  rw [(first X).1, (first X).2.1, (first X).2.2.1, (first X).2.2.2] at h
  rwa [(first Z).1, (first Z).2.1, (first Z).2.2.1, (first Z).2.2.2]

theorem definitionStep_none {s : Text} (none : definition s = none) :
    definitionStep unicode last s = Option.none := by
  simp [definitionStep, definitionToken, none]

/-- What the rules ask of the text behind the cut, for a step that ends before it. -/
structure Kept (unicode : Unicode) (lexer : Lexer) (context : Context) (last : Option Token)
    (a X Z : Text) (s : Step) : Prop where
  quotes : quoteStep lexer context (a ++ X) = some s → Halts X Z a
  lists : listStep lexer context last (a ++ X) = some s → (a.drop s.size).all blankUnit = true →
    Apart (blank (lastRow a)) X Z
  defines : definitionStep unicode last (a ++ X) = some s →
    definitionStep unicode last (a ++ Z) = some s
  labels : (tableStep context (a ++ X) = some s ∨ setextStep context last (a ++ X) = some s ∨
    paragraphStep context last (a ++ X) = some s ∨ textStep context last (a ++ X) = some s) →
    definition (a ++ Z) = none
  tables : tableStep context (a ++ X) = some s → ∀ l m b, a = l ++ 10 :: (m ++ 10 :: b) → 10 ∉ l →
    10 ∉ m → tableRows (b ++ X) = tableRows (b ++ Z)
  prose : tableStep context (a ++ X) = none → setextStep context last (a ++ X) = none →
    (paragraphStep context last (a ++ X) = some s ∨
      paragraphStep context last (a ++ X) = none ∧ textStep context last (a ++ X) = some s) →
    tableStep context (a ++ Z) = none ∧ setextStep context last (a ++ Z) = none ∧
      (paragraphStep context last (a ++ Z) = some s ∨
        paragraphStep context last (a ++ Z) = none ∧ textStep context last (a ++ Z) = some s)

/-- A heading with an underline has both lines. So the table rule reads two lines of it. -/
theorem setext_lines (rows : Rows a) (more : a ≠ [])
    (h : setextStep context last (a ++ X) = some s) (short : s.size ≤ a.length) :
    ∃ l m b, a = l ++ 10 :: (m ++ 10 :: b) ∧ 10 ∉ l ∧ 10 ∉ m ∧ Rows b := by
  obtain ⟨l, b, rfl, one, rows⟩ := rows_line rows more
  cases rows with
  | @cons m b two later => exact ⟨l, m, b, rfl, one, two, later⟩
  | nil =>
    exfalso
    simp only [setextStep, Option.bind_eq_some_iff] at h
    obtain ⟨⟨text, below⟩, found, h⟩ := h
    dsimp only at h
    split at h
    · contradiction
    · cases h
      obtain ⟨stop, all⟩ := setext_line_eq (last.any (·.isDefinition)) one
      rw [append_assoc, cons_append, all] at found
      split at found
      · contradiction
      · simp only [Option.map_eq_some_iff, Prod.mk.injEq] at found
        obtain ⟨r, found, rfl, rfl⟩ := found
        have := length_pos_iff.mpr (underline_ne (setextLines_last found))
        simp only [single, length_append, length_cons, length_nil] at short
        omega

theorem tableStep_two {l m x y : Text} (plain : context.column = none) (one : 10 ∉ l) (two : 10 ∉ m)
    (h : tableStep context (l ++ 10 :: (m ++ 10 :: x)) = none) :
    tableStep context (l ++ 10 :: (m ++ 10 :: y)) = none := by
  simp only [tableStep, Option.map_eq_none_iff, tableAt_eq plain] at h ⊢
  rw [← h, tableHeader_two one two]

theorem step_same (plain : context.column = none) (rows : Rows a) (more : a ≠ []) (x : Start X)
    (full : X ≠ []) (z : Start Z) (h : step unicode lexer context last (a ++ X) = some s)
    (short : s.size ≤ a.length)
    (kept : blank (line (a ++ X)) = false → Kept unicode lexer context last a X Z s) :
    step unicode lexer context last (a ++ Z) = some s := by
  rw [step_iff] at h ⊢
  rcases h with h | ⟨none, h⟩
  · exact .inl (by rw [← spaceStep_same rows x z]; exact h)
  replace kept := kept (space_nil (spaceStep_none none) (by simp [more]))
  refine .inr ⟨by rw [← spaceStep_same rows x z]; exact none, ?_⟩
  rcases h with h | ⟨none, h⟩
  · exact .inl (by rw [← codeStep_same rows more x z]; exact h)
  refine .inr ⟨by rw [← codeStep_same rows more x z]; exact none, ?_⟩
  have fence := fun h : fenceStep context (a ++ X) = some s ∨ fenceStep context (a ++ X) = Option.none =>
    fenceStep_same (Z := Z) rows more x full fun t found => by
      rcases h with h | h
      · rw [h] at found; cases found; exact short
      · rw [h] at found; contradiction
  rcases h with h | ⟨none, h⟩
  · exact .inl (by rw [← fence (.inl h)]; exact h)
  refine .inr ⟨by rw [← fence (.inr none)]; exact none, ?_⟩
  rw [headingStep_same (Z := Z) rows more, hrStep_same (Z := Z) rows more] at h
  refine h.imp_right (And.imp_right (Or.imp_right (And.imp_right fun h => ?_)))
  rcases h with h | ⟨none, h⟩
  · exact .inl ((kept.quotes h).quoteStep plain full h short)
  refine .inr ⟨quoteStep_stays rows more none, ?_⟩
  rcases h with h | ⟨none, h⟩
  · exact .inl (listStep_same plain rows more x full z h short (kept.lists h))
  refine .inr ⟨listStep_stays rows more none, ?_⟩
  have html := fun h : htmlStep last (a ++ X) = some s ∨ htmlStep last (a ++ X) = Option.none =>
    htmlStep_same (Z := Z) rows more x full z fun t found => by
      rcases h with h | h
      · rw [h] at found; cases found; exact short
      · rw [h] at found; contradiction
  rcases h with h | ⟨none, h⟩
  · exact .inl (by rw [← html (.inl h)]; exact h)
  refine .inr ⟨by rw [← html (.inr none)]; exact none, ?_⟩
  rcases h with h | ⟨none, h⟩
  · exact .inl (kept.defines h)
  refine .inr ⟨definitionStep_none (kept.labels
    (h.imp_right fun h => h.2.imp_right fun h => h.2.imp_right And.right)), ?_⟩
  rcases h with h | ⟨none, h⟩
  · exact .inl (tableStep_same plain rows more x full h short (kept.tables h))
  rcases h with h | ⟨none', h⟩
  · obtain ⟨l, m, b, rfl, one, two, _⟩ := setext_lines rows more h short
    refine .inr ⟨?_, .inl (setextStep_inside plain rows more h short)⟩
    simp only [append_assoc, cons_append] at none ⊢
    exact tableStep_two plain one two none
  obtain ⟨one, two, three⟩ := kept.prose none none' h
  exact .inr ⟨one, .inr ⟨two, three⟩⟩

end

end Incremental.Marked
