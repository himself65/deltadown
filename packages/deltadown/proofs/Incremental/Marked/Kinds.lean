import Incremental.Marked.Laid
import Incremental.Marked.Steps

/-!
# Which rule makes which token

Each rule of the block lexer makes tokens of one kind. So the kind of a token says
which rule was the first to match.
-/
namespace Incremental.Marked
open List

/-! ## White space -/

/-- A line with text has only spaces and tabs before it. -/
theorem pads_line {y : Text} (text : blank (line y) = false) :
    (∀ v ∈ y.takeWhile blankUnit, spaceTab v = true) ∧ ∃ u ∈ y, blankUnit u = false := by
  obtain ⟨u, member, shown⟩ : ∃ u ∈ line y, spaceTab u = false := by
    simpa [blank, all_eq_false] using text
  have other : u ≠ 10 := by simpa using all_eq_true.mp (all_takeWhile (p := (· != 10)) (l := y)) u member
  have visible : blankUnit u = false := by
    simp only [blankUnit, spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, beq_eq_false_iff_ne] at shown ⊢
    simp [shown.1, shown.2, other]
  refine ⟨?_, u, (line_prefix y).subset member, visible⟩
  obtain ⟨p, r, eq⟩ := append_of_mem member
  intro v m
  have inner : y.takeWhile blankUnit <+: p := by
    rw [← line_rest y, eq, append_assoc, takeWhile_append]
    split
    · simp [visible]
    · exact takeWhile_prefix _
  have := (inner.trans ⟨u :: r, eq.symm⟩).subset m
  have lf : v ≠ 10 := by simpa using all_eq_true.mp (all_takeWhile (p := (· != 10)) (l := y)) v this
  have := all_eq_true.mp (all_takeWhile (p := blankUnit) (l := y)) v m
  simp only [blankUnit, spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this ⊢
  simpa [lf] using this

theorem space_trim {y : Text} (shown : ∃ u ∈ y, blankUnit u = false) :
    space y = trimEnd spaceTab (y.takeWhile blankUnit) := by
  have short : ((y.takeWhile blankUnit).length == y.length) = false := by
    rw [beq_eq_false_iff_ne]
    intro all
    obtain ⟨u, member, visible⟩ := shown
    have := (takeWhile_prefix (p := blankUnit) (l := y)).eq_of_length all
    have := all_eq_true.mp (this ▸ all_takeWhile (p := blankUnit) (l := y)) u member
    rw [visible] at this; contradiction
  unfold space
  dsimp only
  rw [short]
  rfl

theorem space_empty {y : Text} (text : blank (line y) = false) : space y = [] := by
  obtain ⟨pads, shown⟩ := pads_line text
  rw [space_trim shown]
  unfold trimEnd
  rw [dropWhile_all fun v m => pads v (mem_reverse.mp m)]
  rfl

/-- With text in the next line, one LF is all white space. -/
theorem space_one {y : Text} (text : blank (line y) = false) : space (10 :: y) = [10] := by
  obtain ⟨pads, u, member, visible⟩ := pads_line text
  rw [space_trim ⟨u, mem_cons_of_mem _ member, visible⟩, takeWhile_cons_of_pos (by decide)]
  unfold trimEnd
  rw [reverse_cons, dropWhile_append_of_pos (fun v m => pads v (mem_reverse.mp m))]
  simp [spaceTab, HtmlGap.horizontal]

/-- Below a blank line the white space has more than one unit. -/
theorem space_more {y : Text} (isBlank : blank (line y) = true) (shown : ∃ u ∈ y, blankUnit u = false) :
    2 ≤ (space (10 :: y)).length := by
  rcases rest_cases y with last | ⟨z, lf⟩
  · exfalso
    obtain ⟨u, member, shown⟩ := shown
    rw [← line_rest y, last, append_nil] at member
    have := all_eq_true.mp isBlank u member
    simp only [blankUnit, spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq,
      Bool.or_eq_false_iff, beq_eq_false_iff_ne] at this shown
    rcases this with h | h <;> simp [h] at shown
  · have run : (10 :: y).takeWhile blankUnit = (10 :: line y) ++ 10 :: z.takeWhile blankUnit := by
      conv => lhs; rw [← line_rest y, lf]
      rw [takeWhile_cons_of_pos (by decide), takeWhile_append_of_pos fun u m => by
        have := all_eq_true.mp isBlank u m
        simp only [blankUnit, spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this ⊢
        simp [this]]
      rfl
    obtain ⟨u, member, visible⟩ := shown
    rw [space_trim ⟨u, mem_cons_of_mem _ member, visible⟩, run]
    have := (trimEnd_keeps (p := spaceTab) (a := 10 :: line y) (b := z.takeWhile blankUnit) (u := 10)
      (by decide)).length_le
    simp only [length_append, length_cons, length_nil] at this
    omega

/-- The white space ends at a line with text. -/
theorem space_rest {y : Text} (shown : ∃ u ∈ y, blankUnit u = false) :
    blank (line (y.drop (space y).length)) = false := by
  have whole := takeWhile_append_dropWhile (p := blankUnit) (l := y)
  obtain ⟨t, pad, tabs⟩ := trimEnd_split spaceTab (y.takeWhile blankUnit)
  cases d : y.dropWhile blankUnit with
  | nil =>
    obtain ⟨u, member, visible⟩ := shown
    rw [d, append_nil] at whole
    have := all_eq_true.mp (whole ▸ all_takeWhile (p := blankUnit) (l := y)) u member
    rw [visible] at this; contradiction
  | cons u r =>
    have visible : blankUnit u = false := by
      have := head?_dropWhile_not blankUnit y
      rw [d] at this
      simpa using this
    have left : y.drop (space y).length = t ++ u :: r := by
      have parts : y = trimEnd spaceTab (y.takeWhile blankUnit) ++ (t ++ u :: r) := by
        rw [← append_assoc, ← pad, ← d, whole]
      rw [space_trim shown]
      generalize trimEnd spaceTab (y.takeWhile blankUnit) = k at parts ⊢
      rw [parts]
      exact drop_left
    rw [left, Bool.eq_false_iff]
    intro isBlank
    have inside : u ∈ line (t ++ u :: r) := by
      unfold line
      rw [takeWhile_append_of_pos fun v m => by
        have := tabs v m
        simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
        rcases this with rfl | rfl <;> decide]
      rw [takeWhile_cons_of_pos (by simp only [bne_iff_ne]; rintro rfl; revert visible; decide)]
      simp
    have := all_eq_true.mp isBlank u inside
    simp only [blankUnit, spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, Bool.or_eq_true] at visible this
    rcases this with h | h <;> simp [h] at visible

theorem space_units (y : Text) : ∀ u ∈ space y, blankUnit u = true := by
  intro u member
  have sub : space y <+: y.takeWhile blankUnit := by
    unfold space; dsimp only
    split
    · exact prefix_rfl
    · exact trimEnd_prefix ..
  exact all_eq_true.mp all_takeWhile u (sub.subset member)

/-! ## The kinds -/

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token} {s : Step}

theorem paragraph_plain {t : Token} (h : t.isParagraph = true) : t.isDefinition = false := by
  unfold Token.isParagraph at h
  unfold Token.isDefinition
  split at h <;> simp_all

theorem text_plain {t : Token} (h : t.isText = true) : t.isDefinition = false := by
  unfold Token.isText at h
  unfold Token.isDefinition
  split at h <;> simp_all

theorem definition_kind {t : Token} (h : t.isDefinition = true) : t.kind = .other := by
  unfold Token.isDefinition at h
  unfold Token.kind Info.kind
  split at h <;> simp_all

theorem definitionStep_some {src : Text} {s : Step} (h : definitionStep unicode last src = some s) :
    ∃ d, definition src = some d ∧ s.size = d.raw.length ∧
      (s.amends = false ∧ s.token.isDefinition = true ∧ s.token.raw = d.raw ∨
        s.amends = true ∧ ∃ t, last = some t ∧ (t.isParagraph = true ∨ t.isText = true)) := by
  simp only [definitionStep, definitionToken, Option.map_eq_some_iff, Option.bind_eq_some_iff] at h
  obtain ⟨token, ⟨d, hit, found⟩, h⟩ := h
  refine ⟨d, hit, ?_⟩
  split at found
  · contradiction
  · cases found
    simp only [Token.info, Token.raw] at h
    cases last with
    | none => cases h; exact ⟨rfl, .inl ⟨rfl, rfl, rfl⟩⟩
    | some t =>
      dsimp only at h
      split at h
      · rename_i prose
        cases h
        exact ⟨rfl, .inr ⟨rfl, t, rfl, by simpa using prose⟩⟩
      · cases h; exact ⟨rfl, .inl ⟨rfl, rfl, rfl⟩⟩

theorem codeStep_kind {src : Text} (h : codeStep last src = some s) :
    s.token.kind = .code ∧ s.token.isDefinition = false := by
  unfold codeStep at h
  split at h
  · contradiction
  · cases h; exact ⟨rfl, rfl⟩

theorem fenceStep_kind {src : Text} (h : fenceStep context src = some s) :
    s.token.kind = .fence ∧ s.token.isDefinition = false := by
  simp only [fenceStep, Option.map_eq_some_iff] at h
  obtain ⟨_, _, rfl⟩ := h
  exact ⟨rfl, rfl⟩

theorem headingStep_kind {src : Text} (h : headingStep src = some s) :
    s.token.kind = .heading ∧ s.token.isDefinition = false := by
  simp only [headingStep, Option.map_eq_some_iff] at h
  obtain ⟨_, _, rfl⟩ := h
  exact ⟨rfl, rfl⟩

theorem hrStep_kind {src : Text} (h : hrStep src = some s) :
    s.token.kind = .hr ∧ s.token.isDefinition = false := by
  unfold hrStep at h
  split at h
  · cases h; exact ⟨rfl, rfl⟩
  · contradiction

theorem htmlStep_kind {src : Text} (h : htmlStep last src = some s) :
    s.token.kind = .other ∧ s.token.isDefinition = false := by
  simp only [htmlStep, Option.bind_eq_some_iff] at h
  obtain ⟨_, _, h⟩ := h
  split at h
  · contradiction
  · cases h; exact ⟨rfl, rfl⟩

theorem quoteStep_kind {src : Text} (h : quoteStep lexer context src = some s) :
    s.token.kind = .quote ∧ s.amends = false := by
  simp only [quoteStep, Option.map_eq_some_iff] at h
  obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
  obtain ⟨_, _, info⟩ := quote_info found
  exact ⟨by simp [Token.kind, info, Info.kind], rfl⟩

theorem listStep_kind {src : Text} (h : listStep lexer context last src = some s) :
    (∃ ordered, s.token.kind = .list ordered) ∧ s.amends = false := by
  simp only [listStep, Option.map_eq_some_iff] at h
  obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
  obtain ⟨start, _, info⟩ := list_info found
  exact ⟨⟨start.isSome, by simp [Token.kind, info, Info.kind]⟩, rfl⟩

theorem tableStep_kind {src : Text} (h : tableStep context src = some s) :
    s.token.kind = .table ∧ s.token.isDefinition = false ∧ s.amends = false := by
  simp only [tableStep, Option.map_eq_some_iff] at h
  obtain ⟨_, _, rfl⟩ := h
  exact ⟨rfl, rfl, rfl⟩

theorem setextStep_kind {src : Text} (h : setextStep context last src = some s) :
    s.token.kind = .heading ∧ s.token.isDefinition = false ∧ s.amends = false := by
  simp only [setextStep, Option.bind_eq_some_iff] at h
  obtain ⟨_, _, h⟩ := h
  split at h
  · contradiction
  · cases h; exact ⟨rfl, rfl, rfl⟩

theorem append_kind (t : Token) (raw text : Text) : (t.append raw text).kind = t.kind ∧
    (t.append raw text).isDefinition = t.isDefinition := by
  cases t with
  | node old info children =>
    cases info with
    | code text lang => cases lang <;> exact ⟨rfl, rfl⟩
    | _ => exact ⟨rfl, rfl⟩

theorem paragraph_kind {t : Token} (h : t.isParagraph = true) : t.kind = .paragraph := by
  unfold Token.isParagraph at h
  unfold Token.kind Info.kind
  split at h <;> simp_all

theorem text_kind {t : Token} (h : t.isText = true) : t.kind = .text := by
  unfold Token.isText at h
  unfold Token.kind Info.kind
  split at h <;> simp_all

theorem paragraphStep_kind {src : Text} (h : paragraphStep context last src = some s) :
    s.token.kind = .paragraph ∧ s.token.isDefinition = false := by
  unfold paragraphStep at h
  split at h
  · contradiction
  · dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h
        · rename_i prose
          cases h
          exact ⟨(append_kind ..).1.trans (paragraph_kind prose),
            (append_kind ..).2.trans (paragraph_plain prose)⟩
        · cases h; exact ⟨rfl, rfl⟩
      · cases h; exact ⟨rfl, rfl⟩

theorem textStep_kind {src : Text} (h : textStep context last src = some s) :
    s.token.kind = .text ∧ s.token.isDefinition = false := by
  unfold textStep at h
  dsimp only at h
  split at h
  · contradiction
  · split at h
    · split at h
      · rename_i prose
        cases h
        exact ⟨(append_kind ..).1.trans (text_kind prose), (append_kind ..).2.trans (text_plain prose)⟩
      · cases h; exact ⟨rfl, rfl⟩
    · cases h; exact ⟨rfl, rfl⟩

/-- The first rule that matches, and the kind of its token. -/
theorem step_rule {src : Text} (h : step unicode lexer context last src = some s) :
    spaceStep last src = some s ∨
    (codeStep last src = some s ∧ s.token.kind = .code ∧ s.token.isDefinition = false) ∨
    (fenceStep context src = some s ∧ s.token.kind = .fence ∧ s.token.isDefinition = false) ∨
    (headingStep src = some s ∧ s.token.kind = .heading ∧ s.token.isDefinition = false) ∨
    (hrStep src = some s ∧ s.token.kind = .hr ∧ s.token.isDefinition = false) ∨
    (quoteStep lexer context src = some s ∧ s.token.kind = .quote ∧ s.token.isDefinition = false) ∨
    (listStep lexer context last src = some s ∧ (∃ ordered, s.token.kind = .list ordered) ∧
      s.token.isDefinition = false) ∨
    (htmlStep last src = some s ∧ s.token.kind = .other ∧ s.token.isDefinition = false) ∨
    definitionStep unicode last src = some s ∨
    (tableStep context src = some s ∧ s.token.kind = .table ∧ s.token.isDefinition = false) ∨
    (setextStep context last src = some s ∧ s.token.kind = .heading ∧ s.token.isDefinition = false) ∨
    (paragraphStep context last src = some s ∧ s.token.kind = .paragraph ∧
      s.token.isDefinition = false) ∨
    (textStep context last src = some s ∧ s.token.kind = .text ∧ s.token.isDefinition = false) := by
  rw [step_iff] at h
  rcases h with h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h |
    ⟨-, h | ⟨-, h⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩
  · exact .inl h
  · exact .inr (.inl ⟨h, codeStep_kind h⟩)
  · exact .inr (.inr (.inl ⟨h, fenceStep_kind h⟩))
  · exact .inr (.inr (.inr (.inl ⟨h, headingStep_kind h⟩)))
  · exact .inr (.inr (.inr (.inr (.inl ⟨h, hrStep_kind h⟩))))
  · refine .inr (.inr (.inr (.inr (.inr (.inl ⟨h, (quoteStep_kind h).1, ?_⟩)))))
    simp only [quoteStep, Option.map_eq_some_iff] at h
    obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
    obtain ⟨_, _, info⟩ := quote_info found
    simp only [Token.isDefinition, info]
  · refine .inr (.inr (.inr (.inr (.inr (.inr (.inl ⟨h, (listStep_kind h).1, ?_⟩))))))
    simp only [listStep, Option.map_eq_some_iff] at h
    obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
    obtain ⟨_, _, info⟩ := list_info found
    simp only [Token.isDefinition, info]
  · exact .inr (.inr (.inr (.inr (.inr (.inr (.inr (.inl ⟨h, htmlStep_kind h⟩)))))))
  · exact .inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inl h))))))))
  · exact .inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inl
      ⟨h, (tableStep_kind h).1, (tableStep_kind h).2.1⟩)))))))))
  · exact .inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inl
      ⟨h, (setextStep_kind h).1, (setextStep_kind h).2.1⟩))))))))))
  · exact .inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inl
      ⟨h, paragraphStep_kind h⟩)))))))))))
  · exact .inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr (.inr
      ⟨h, textStep_kind h⟩)))))))))))

/-- White space makes a token of its own, or it is one LF. -/
theorem spaceStep_kind {src : Text} (h : spaceStep last src = some s) :
    s.amends = true ∨ s.token.kind = .other ∧ s.token.isDefinition = false := by
  unfold spaceStep at h
  dsimp only at h
  split at h
  · contradiction
  · split at h
    · split at h
      · cases h; exact .inl rfl
      · cases h; exact .inr ⟨rfl, rfl⟩
    · cases h; exact .inr ⟨rfl, rfl⟩

/-- Where a table starts, all rules before it do not match. -/
theorem step_table {src : Text} (h : step unicode lexer context last src = some s)
    (alone : s.amends = false) (kind : s.token.kind = .table) :
    spaceStep last src = none ∧ fenceStep context src = none ∧ headingStep src = none ∧ hrStep src = none ∧
      quoteStep lexer context src = none ∧ listStep lexer context last src = none ∧
      tableStep context src = some s := by
  have no {P : Prop} {k : Cut.Kind} (eq : s.token.kind = k) (other : k ≠ .table) : P :=
    (other (eq.symm.trans kind)).elim
  rw [step_iff] at h
  rcases h with h | ⟨space, h⟩
  · rcases spaceStep_kind h with amends | ⟨k, _⟩
    · rw [alone] at amends; contradiction
    · exact no k (by decide)
  rcases h with h | ⟨-, h⟩
  · exact no (codeStep_kind h).1 (by decide)
  rcases h with h | ⟨fence, h⟩
  · exact no (fenceStep_kind h).1 (by decide)
  rcases h with h | ⟨heading, h⟩
  · exact no (headingStep_kind h).1 (by decide)
  rcases h with h | ⟨hr, h⟩
  · exact no (hrStep_kind h).1 (by decide)
  rcases h with h | ⟨quote, h⟩
  · exact no (quoteStep_kind h).1 (by decide)
  rcases h with h | ⟨list, h⟩
  · obtain ⟨⟨_, k⟩, _⟩ := listStep_kind h; exact no k (by simp)
  refine ⟨space, fence, heading, hr, quote, list, ?_⟩
  rcases h with h | ⟨-, h⟩
  · exact no (htmlStep_kind h).1 (by decide)
  rcases h with h | ⟨-, h⟩
  · obtain ⟨_, _, _, ⟨_, defines, _⟩ | ⟨amends, _⟩⟩ := definitionStep_some h
    · exact no (definition_kind defines) (by decide)
    · rw [alone] at amends; contradiction
  rcases h with h | ⟨-, h⟩
  · exact h
  rcases h with h | ⟨-, h⟩
  · exact no (setextStep_kind h).1 (by decide)
  rcases h with h | ⟨-, h⟩
  · exact no (paragraphStep_kind h).1 (by decide)
  · exact no (textStep_kind h).1 (by decide)

/-- An LF below a token goes into it, except above another blank line. -/
theorem step_lf {u : Token} {y : Text} (shown : ∃ v ∈ y, blankUnit v = false)
    (h : step unicode lexer context (some u) (10 :: y) = some s) :
    (blank (line y) = true ∧ s.amends = false ∧ s.token.info = .space ∧
      s.size = (space (10 :: y)).length) ∨
    (blank (line y) = false ∧ s.amends = true ∧ s.size = 1) := by
  have white : spaceStep (some u) (10 :: y) = some s := by
    rw [step_iff] at h
    refine h.resolve_right fun ⟨no, _⟩ => ?_
    have := space_nil (spaceStep_none no) (by simp)
    simp [line, blank] at this
  unfold spaceStep at white
  dsimp only at white
  cases u with
  | node old info children =>
  cases isBlank : blank (line y) with
  | true =>
    have more := space_more isBlank shown
    have some : space (10 :: y) ≠ [] := by intro no; rw [no] at more; simp at more
    have two : ((space (10 :: y)).length == 1) = false := beq_eq_false_iff_ne.mpr (by omega)
    simp only [isEmpty_iff, some, ↓reduceIte, two, Bool.false_eq_true, Option.some.injEq] at white
    rw [← white]; exact .inl ⟨rfl, rfl, rfl, rfl⟩
  | false =>
    rw [space_one isBlank] at white
    simp only [isEmpty_cons, Bool.false_eq_true, ↓reduceIte, length_singleton, beq_self_eq_true,
      Option.some.injEq] at white
    rw [← white]; exact .inr ⟨rfl, rfl, rfl⟩

end

end Incremental.Marked
