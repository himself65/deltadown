import Incremental.Marked.TableCut

/-!
# A fresh start behind a cut

Some rules look at the block above them: text goes on with prose, and a list item or HTML
may not interrupt it. So the steps behind a cut are the steps of a text of its own only if
the block above is no prose, or if the new text starts with a block that wins anyway.
-/
namespace Incremental.Marked
open List
open Cut (raws)

/-! ## The end of prose -/

/-- Lines without an empty one, and no LF at the end. -/
def Dense (raw : Text) : Prop := ¬ [10, 10] <:+: raw ++ [10]

theorem dense_line {l t : Text} (one : 10 ∉ l) (some : l ≠ []) (h : ¬ [10, 10] <:+: t) :
    ¬ [10, 10] <:+: l ++ t := by
  induction l with
  | nil => exact (some rfl).elim
  | cons u l ih =>
    have first : u ≠ 10 := fun eq => one (by simp [eq])
    rw [cons_append, infix_cons_iff, not_or]
    refine ⟨fun pre => first ?_, ?_⟩
    · obtain ⟨r, eq⟩ := pre
      exact (cons.inj eq).1.symm
    · by_cases more : l = []
      · subst more; exact h
      · exact ih (fun m => one (mem_cons_of_mem _ m)) more

theorem dense_more {l t : Text} (one : 10 ∉ l) (some : l ≠ []) (h : Dense t) : Dense (10 :: l ++ t) := by
  unfold Dense at h ⊢
  rw [cons_append, cons_append, infix_cons_iff, not_or]
  refine ⟨fun pre => ?_, by rw [append_assoc]; exact dense_line one some h⟩
  cases l with
  | nil => exact some rfl
  | cons u l =>
    obtain ⟨r, eq⟩ := pre
    simp only [cons_append, nil_append, cons.injEq, true_and] at eq
    exact one (by rw [← eq.1]; simp)

theorem dense_nil : Dense [] := by
  unfold Dense
  intro h
  have := h.length_le
  simp at this

theorem line_single (s : Text) : 10 ∉ line s := fun m => by
  have := all_eq_true.mp (all_takeWhile (p := (· != 10)) (l := s)) 10 m
  exact absurd this (by decide)

theorem moreLines_dense {ends : Text → Bool} (empty : ∀ s, line s = [] → ends s = true) {s : Text}
    (start : AtLF s) : Dense (moreLines ends s) := by
  fun_induction moreLines ends s with
  | case1 => exact dense_nil
  | case2 => exact dense_nil
  | case3 u after on ih =>
    obtain rfl : u = 10 := by simpa [AtLF] using start
    exact dense_more (line_single _) (fun none => on (empty _ none)) (ih (atLF_rest _))

theorem indentedLines_dense {s : Text} (start : AtLF s) : Dense (indentedLines s) := by
  fun_induction indentedLines s with
  | case1 => exact dense_nil
  | case2 u after on ih =>
    obtain rfl : u = 10 := by simpa [AtLF] using start
    refine dense_more (line_single _) (fun none => ?_) (ih (atLF_rest _))
    rw [none] at on
    simp [blank] at on
  | case3 => exact dense_nil

theorem Dense.first {s t : Text} (some : line s ≠ []) (h : Dense t) : Dense (line s ++ t) := by
  unfold Dense at h ⊢
  rw [append_assoc]
  exact dense_line (line_single s) some h

theorem Dense.last {raw : Text} (h : Dense raw) : raw.getLast? ≠ some 10 := by
  intro lf
  obtain ⟨r, rfl⟩ := getLast?_eq_some_iff.mp lf
  exact h ⟨r, [], by simp⟩

theorem Dense.take {raw : Text} {n : Nat} (h : Dense raw) (lf : raw[n]? = some 10) :
    (raw.take n).getLast? ≠ some 10 := by
  intro last
  obtain ⟨r, eq⟩ := getLast?_eq_some_iff.mp last
  refine h ⟨r, raw.drop (n + 1) ++ [10], ?_⟩
  have split := take_append_drop (n + 1) raw
  rw [take_add_one, lf, eq] at split
  conv => rhs; rw [← split]
  simp

theorem paragraph_dense {quoted table : Bool} {s : Text} (some : line s ≠ []) :
    Dense (paragraph quoted table s) := by
  refine .first some (moreLines_dense (fun s none => ?_) (atLF_rest s))
  simp [paragraphEnds, none]

theorem title_last {s text left : Text} (h : title s = some (text, left)) :
    ∃ p u l, s = p ++ u :: l ++ left ∧ u ≠ 10 ∧ 10 ∉ l := by
  unfold title at h
  dsimp only at h
  obtain ⟨p, skip⟩ := skipLine_suffix s
  generalize skipLine s = after at h skip
  split at h
  · contradiction
  · cases after with
    | nil => contradiction
    | cons u inner =>
      simp only [Option.bind_eq_some_iff] at h
      obtain ⟨close, which, r, found, last⟩ := h
      split at last
      · cases last
        have tail := titleEnd_suffix found
        refine ⟨p ++ u :: r.1, close, line r.2, ?_, ?_, line_single _⟩
        · rw [← skip, tail]
          conv => lhs; rw [← line_rest r.2]
          simp
        · rintro rfl
          split at which
          · rename_i mark
            cases which
            simp at mark
          · split at which
            · exact absurd (Option.some.inj which) (by decide)
            · contradiction
      · contradiction

/-- A definition ends before its LF. -/
theorem definition_last {s : Text} {d : Definition} (h : definition s = some d) :
    d.raw.getLast? ≠ some 10 := by
  cases t : d.title with
  | none => exact definition_end h t
  | some _ =>
    obtain ⟨n, after, after', left, _, whole, _, _, hit, _, _, raw, rest⟩ := definition_parts h
    obtain ⟨text, _, found⟩ : ∃ text, d.title = some text ∧ title after' = some (text, left) := by
      rcases rest with ⟨none, _⟩ | found
      · rw [t] at none; contradiction
      · exact found
    obtain ⟨p, skip⟩ := skipLine_suffix after
    obtain ⟨p', u, l, parts, other, one⟩ := title_last found
    have all : s = (spaces n ++ 91 :: (d.label ++ 93 :: 58 :: p) ++ d.destination ++ p' ++ u :: l) ++ left := by
      rw [whole, ← skip, destination_suffix hit, parts]
      simp
    have own : d.raw = spaces n ++ 91 :: (d.label ++ 93 :: 58 :: p) ++ d.destination ++ p' ++ u :: l := by
      rw [raw]
      conv => lhs; rw [all]
      rw [length_append, Nat.add_sub_cancel, take_left]
    rw [own, last_append _ (by simp)]
    intro lf
    have member := mem_of_getLast? lf
    rcases mem_cons.mp member with eq | inside
    · exact other eq.symm
    · exact one inside

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token} {src X Z : Text}
  {s : Step}

/-- What a step of prose reads. -/
theorem prose_last (text : blank (line src) = false) (took : Took last src s)
    (h : definitionStep unicode last src = some s ∨ paragraphStep context last src = some s ∨
      textStep context last src = some s) : (src.take s.size).getLast? ≠ some 10 := by
  rcases h with h | h | h
  · obtain ⟨d, hit, size, _⟩ := definitionStep_some h
    obtain ⟨_, _, left, _, whole, _⟩ := definition_raw hit
    have : src.take s.size = d.raw := by
      rw [size]; conv => lhs; rw [whole]
      exact take_left
    rw [this]; exact definition_last hit
  · have : src.take s.size = paragraph false (tableHeader src).isNone src := by
      rw [paragraphStep_size h]
      exact (prefix_iff_eq_take.mp (paragraph_prefix ..)).symm
    rw [this]; exact (paragraph_dense (line_ne text)).last
  · have some := line_ne text
    have dense : Dense (line src ++ indentedLines (rest src)) :=
      .first some (indentedLines_dense (atLF_rest src))
    have parts := textRaw some
    dsimp only at parts
    have chosen : ∀ raw : Text, (raw = if (!(indentedLines (rest src)).isEmpty &&
        (tableAt context (src.drop (((line src ++ indentedLines (rest src)).reverse.dropWhile
          (· != 10)).length - 1 + 1))).isSome) = true
        then (line src ++ indentedLines (rest src)).take
          (((line src ++ indentedLines (rest src)).reverse.dropWhile (· != 10)).length - 1)
        else line src ++ indentedLines (rest src)) → s.size = raw.length →
        (src.take s.size).getLast? ≠ Option.some 10 := by
      intro raw eq size
      rw [size]
      split at eq
      · rename_i cut
        simp only [Bool.and_eq_true, Bool.not_eq_true', isEmpty_eq_false_iff] at cut
        rw [eq, ← prefix_iff_eq_take.mp (parts.2 cut.1).1]
        obtain ⟨t, first⟩ := indentedLines_first cut.1 (atLF_rest src)
        have lf := (last_line (a := line src) (b := t)).2
        rw [← first] at lf
        exact dense.take lf
      · rw [eq, ← prefix_iff_eq_take.mp parts.1.1]
        exact dense.last
    unfold textStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h <;> · cases h; exact chosen _ rfl rfl
      · cases h; exact chosen _ rfl rfl

/-- Prose or a definition: the next line depends on it. -/
def Token.takes (t : Token) : Bool := t.isParagraph || t.isText || t.isDefinition

theorem space_plain (raw : Text) : (single raw .space).token.takes = false := rfl

theorem takes_kind {t : Token} (h : t.takes = true) :
    t.kind = .paragraph ∨ t.kind = .text ∨ t.isDefinition = true := by
  simp only [Token.takes, Bool.or_eq_true] at h
  rcases h with (h | h) | h
  · exact .inl (paragraph_kind h)
  · exact .inr (.inl (text_kind h))
  · exact .inr (.inr h)

/-- At most one LF is read after prose, and only above text. -/
def Tidy (last : Option Token) (src : Text) : Prop :=
  ∀ t, last = some t → t.takes = true → ∃ v u, u ≠ 10 ∧
    (t.raw = v ++ [u] ∨ t.raw = v ++ [u, 10] ∧ (src = [] ∨ blank (line src) = false))

theorem tidy_step (ready : Ready last src) (more : src ≠ []) (tidy : Tidy last src)
    (h : step unicode lexer context last src = some s) : Tidy (some s.token) (src.drop s.size) := by
  intro t same takes
  cases same
  have took := step_took ready more h
  have raw := took.rawOf
  -- The last unit of the step is the last one of the token.
  have close (lf : (src.take s.size).getLast? ≠ some 10) : ∃ v u, u ≠ 10 ∧
      (s.token.raw = v ++ [u] ∨ s.token.raw = v ++ [u, 10] ∧
        (src.drop s.size = [] ∨ blank (line (src.drop s.size)) = false)) := by
    have some : src.take s.size ≠ [] := by
      intro none
      have := congrArg length none
      have := took.pos
      have := took.fits
      simp only [length_take, length_nil] at *
      omega
    have split := dropLast_concat_getLast some
    rw [getLast?_eq_some_getLast some] at lf
    refine ⟨(if s.amends then rawOf last else []) ++ (src.take s.size).dropLast,
      (src.take s.size).getLast some, fun eq => lf (by rw [eq]), .inl ?_⟩
    rw [raw, append_assoc]
    conv => lhs; rw [← split]
  have no {P : Prop} {k : Cut.Kind} (eq : s.token.kind = k ∧ s.token.isDefinition = false)
      (other : k ≠ .paragraph ∧ k ≠ .text) : P := by
    rcases takes_kind takes with h | h | h
    · exact (other.1 (eq.1.symm.trans h)).elim
    · exact (other.2 (eq.1.symm.trans h)).elim
    · rw [eq.2] at h; contradiction
  by_cases white : space src = []
  · have text := space_nil white more
    rcases step_rule h with h | ⟨_, k⟩ | ⟨_, k⟩ | ⟨_, k⟩ | ⟨_, k⟩ | ⟨_, k⟩ | ⟨_, ⟨_, k⟩, d⟩ | ⟨_, k⟩ | h |
      ⟨_, k⟩ | ⟨_, k⟩ | ⟨h, _⟩ | ⟨h, _⟩
    · simp [spaceStep, white] at h
    · exact no k (by decide)
    · exact no k (by decide)
    · exact no k (by decide)
    · exact no k (by decide)
    · exact no k (by decide)
    · exact no ⟨k, d⟩ (by simp)
    · exact no k (by decide)
    · exact close (prose_last (context := context) text took (.inl h))
    · exact no k (by decide)
    · exact no k (by decide)
    · exact close (prose_last (unicode := unicode) text took (.inr (.inl h)))
    · exact close (prose_last (unicode := unicode) text took (.inr (.inr h)))
  · have h : spaceStep last src = some s := by
      rw [step_iff] at h
      exact h.resolve_right fun ⟨nothing, _⟩ => white (spaceStep_none nothing)
    clear took raw close no
    unfold spaceStep at h
    dsimp only at h
    split at h
    · contradiction
    split at h
    · rename_i old info children
      split at h
      · rename_i one
        have one : (space src).length = 1 := by simpa using one
        obtain ⟨u, unit⟩ := length_eq_one_iff.mp one
        cases h
        obtain ⟨v, w, other, eq | ⟨_, none | text⟩⟩ := tidy _ rfl takes
        · simp only [Token.raw] at eq ⊢
          obtain ⟨y, rfl⟩ : ∃ y, src = u :: y := by
            have pre := space_prefix src
            rw [unit] at pre
            obtain ⟨y, eq⟩ := pre
            exact ⟨y, eq.symm⟩
          by_cases lf : u = 10
          · subst lf
            refine ⟨v, w, other, .inr ⟨by rw [eq, unit]; simp, ?_⟩⟩
            simp only [drop_succ_cons, drop_zero]
            by_cases none : y = []
            · exact .inl none
            right
            rw [Bool.eq_false_iff]
            intro isBlank
            by_cases shown : ∃ u ∈ y, blankUnit u = false
            · have := space_more isBlank shown; omega
            · have all : ∀ v ∈ 10 :: y, blankUnit v = true := by
                intro v member
                rcases mem_cons.mp member with rfl | member
                · rfl
                · cases b : blankUnit v with
                  | true => rfl
                  | false => exact (shown ⟨v, member, b⟩).elim
              have whole : space (10 :: y) = 10 :: y := by
                unfold space
                rw [takeWhile_all all]
                simp
              rw [whole] at one
              simp only [length_cons, Nat.add_eq_right, length_eq_zero_iff] at one
              exact none one
          · exact ⟨v ++ [w], u, lf, .inl (by rw [eq, unit])⟩
        · exact (more none).elim
        · exact (white (space_empty text)).elim
      · cases h; rw [space_plain] at takes; contradiction
    · cases h; rw [space_plain] at takes; contradiction

theorem tidy_reads {steps : List Step} {a : Text} (ready : Ready last (a ++ X))
    (tidy : Tidy last (a ++ X)) (reads : Reads unicode lexer context X last steps a) :
    Tidy (final last steps) X := by
  induction steps generalizing last a with
  | nil =>
    obtain rfl : a = [] := reads
    exact tidy
  | cons s steps ih =>
    obtain ⟨more, h, short, reads⟩ := reads
    have some : a ++ X ≠ [] := by simp [more]
    have next := tidy_step ready some tidy h
    have ready := (step_took ready some h).ready
    rw [drop_append_of_le_length short] at next ready
    exact ih ready next reads

/-- There is no blank line right below prose. -/
theorem Tidy.no_gap {t : Token} {A : Text} (tidy : Tidy (some t) X) (takes : t.takes = true)
    (pre : t.raw <:+ A) (gap : [10, 10] <:+ A) : False := by
  obtain ⟨v, u, other, eq | ⟨eq, _⟩⟩ := tidy t rfl takes
  · have := suffix_of_suffix_length_le (l₁ := [u]) (l₂ := [10, 10]) ((eq ▸ suffix_append v [u]).trans pre) gap
      (by simp)
    obtain ⟨r, eq⟩ := this
    have := congrArg getLast? eq
    simp at this
    exact other this
  · have := suffix_of_suffix_length_le (l₁ := [u, 10]) (l₂ := [10, 10])
      ((eq ▸ suffix_append v [u, 10]).trans pre) gap (by simp)
    have := this.eq_of_length (by simp)
    simp at this
    exact other this

/-! ## The first step -/

/-- Behind a block that is no prose, all rules do what they do at the start of a text. -/
theorem step_plain {t : Token} (plain : t.takes = false) (white : space Z = []) :
    step unicode lexer context (some t) Z = step unicode lexer context none Z := by
  simp only [Token.takes, Bool.or_eq_false_iff] at plain
  obtain ⟨⟨noParagraph, noText⟩, noDefinition⟩ := plain
  have space : spaceStep (some t) Z = spaceStep none Z := by simp [spaceStep, white]
  have code : codeStep (some t) Z = codeStep none Z := by
    simp [codeStep, noParagraph, noText, noDefinition]
  have list : listStep lexer context (some t) Z = listStep lexer context none Z := by
    unfold listStep
    congr 1
    obtain ⟨raw, info, children⟩ := t
    cases info with
    | textBlock => simp [Token.isText, Token.info] at noText
    | definition => simp [Token.isDefinition, Token.info] at noDefinition
    | _ => rfl
  have html : htmlStep (some t) Z = htmlStep none Z := by
    simp [htmlStep, noParagraph, noText, noDefinition]
  have setext : setextStep context (some t) Z = setextStep context none Z := by
    simp [setextStep, noDefinition]
  have paragraph : paragraphStep context (some t) Z = paragraphStep context none Z := by
    simp [paragraphStep, noParagraph]
  have text : textStep context (some t) Z = textStep context none Z := by
    simp [textStep, noText]
  have definition : definitionStep unicode (some t) Z = definitionStep unicode none Z := by
    unfold definitionStep
    congr 1
    funext token
    obtain ⟨raw, info, children⟩ := token
    cases info <;> simp [Token.info, noParagraph, noText]
  unfold step
  rw [space, code, list, html, definition, setext, paragraph, text]

/-- The rules in front of the lists look only at the text. -/
theorem step_head (white : space Z = []) (noCode : codeStart Z = false) (last : Option Token) :
    step unicode lexer context last Z = (fenceStep context Z <|> headingStep Z <|> hrStep Z <|>
      quoteStep lexer context Z <|> listStep lexer context last Z <|> htmlStep last Z <|>
      definitionStep unicode last Z <|> tableStep context Z <|> setextStep context last Z <|>
      paragraphStep context last Z <|> textStep context last Z) := by
  simp [step, spaceStep, white, codeStep, codeLine, noCode]

theorem Lead.head {i : Nat} {u : UInt16} (lead : Lead i u Z) : space Z = [] ∧ codeStart Z = false :=
  ⟨space_empty (lead.start.visible lead.full), lead.start.code⟩

/-- A heading or a fence. -/
theorem step_block {i : Nat} (block : Block i Z) (last last' : Option Token) :
    step unicode lexer context last Z = step unicode lexer context last' Z := by
  obtain ⟨u, lead, _⟩ := block.lead
  obtain ⟨white, noCode⟩ := lead.head
  have some : (∃ s, fenceStep context Z = Option.some s) ∨ ∃ s, headingStep Z = Option.some s := by
    simp only [← Option.isSome_iff_exists]
    have := block.starts 3 lead.near
    rw [Bool.or_eq_true] at this
    rcases this with h | h
    · right
      simp only [headingStep, Option.isSome_map, heading, h]
      rfl
    · left
      simp only [fenceStep, Option.isSome_map, fence, h, ↓reduceIte]
      split <;> rfl
  rw [step_head white noCode, step_head white noCode]
  rcases some with ⟨s, h⟩ | ⟨s, h⟩
  · simp [h]
  · cases fenceStep context Z <;> simp [h]

/-- A list item that can interrupt a paragraph. -/
theorem step_entry {i : Nat} {u : UInt16} (lead : Lead i u Z) (one : listInterrupts Z = true)
    (last last' : Option Token) :
    step unicode lexer context last Z = step unicode lexer context last' Z := by
  obtain ⟨white, noCode⟩ := lead.head
  have same : listStep lexer context last Z = listStep lexer context last' Z := by
    unfold listStep listToken noList
    simp only [one, Bool.not_true, Bool.and_false, Bool.or_false]
  rw [step_head white noCode, step_head white noCode, same]
  cases found : listStep lexer context last' Z with
  | some s => simp
  | none =>
    have start := listInterrupts_start one
    have rule : hr 3 Z = true := by
      rcases (listStep_none lead.full).mp found with no | ⟨_, no⟩ | no
      · rw [start] at no; contradiction
      · rw [one] at no; contradiction
      · simpa [itemStart, start] using no
    simp [hrStep, rule]

/-- Two lines that start a table below a paragraph. -/
theorem step_rows {h r x z : Text} {t : Token} (plain : context.column = none) (table : TableAt X h r x)
    (head : Head h) (eq : Z = h ++ 10 :: (r ++ 10 :: z)) (isParagraph : t.isParagraph = true) :
    step unicode lexer context (some t) Z = step unicode lexer context none Z := by
  have columns : ∃ s, tableStep context Z = some s := by
    obtain ⟨header, found, columns⟩ := table.head
    rw [← Option.isSome_iff_exists]
    simp only [tableStep, Option.isSome_map, tableAt_eq plain]
    rw [eq, table.header (.inr ⟨z, rfl⟩), found]
    exact columns
  obtain ⟨s, found⟩ := columns
  obtain ⟨n, u, t', near, line, visible, other, bracket⟩ := head
  have lead : Lead n u Z := ⟨near, ⟨t' ++ 10 :: (r ++ 10 :: z), by rw [eq, line]; simp⟩, visible⟩
  obtain ⟨white, noCode⟩ := lead.head
  obtain ⟨pad, t'', rest⟩ := lead.pad
  have noText : t.isText = false ∧ t.isDefinition = false := by
    unfold Token.isParagraph at isParagraph
    unfold Token.isText Token.isDefinition
    split at isParagraph <;> simp_all
  have list : listStep lexer context (some t) Z = listStep lexer context none Z := by
    unfold listStep
    congr 1
    obtain ⟨raw, info, children⟩ := t
    cases info with
    | textBlock => simp [Token.isText, Token.info] at noText
    | definition => simp [Token.isDefinition, Token.info] at noText
    | _ => rfl
  have html (last : Option Token) : htmlStep last Z = none := by
    have : html Z = none := by
      unfold Marked.html
      dsimp only
      rw [pad, rest]
      simp [other]
    simp [htmlStep, this]
  have definition (last : Option Token) : definitionStep unicode last Z = none := by
    refine definitionStep_none ?_
    unfold Marked.definition
    dsimp only
    rw [pad, rest]
    split
    · rename_i eq; exact (bracket (cons.inj eq).1).elim
    · rfl
  rw [step_head white noCode, step_head white noCode, list, html, html, definition, definition, found]
  simp

/-- Another definition. -/
theorem step_label {n : Nat} {r : Text} {t : Token} (near : n ≤ 3) (eq : Z = replicate n 32 ++ 91 :: r)
    (defines : t.isDefinition = true) :
    step unicode lexer context (some t) Z = step unicode lexer context none Z := by
  have lead : Lead n 91 Z := ⟨near, ⟨r, eq⟩, by decide⟩
  obtain ⟨white, noCode⟩ := lead.head
  obtain ⟨pad, t'', rest⟩ := lead.pad
  have noProse : t.isText = false ∧ t.isParagraph = false := by
    unfold Token.isDefinition at defines
    unfold Token.isText Token.isParagraph
    split at defines <;> simp_all
  have noBullet : bullet (91 :: t'') = 0 := by
    unfold bullet
    simp [BlockCuts.bullet, digit, HtmlOpener.digit]
  have list (last : Option Token) : listStep lexer context last Z = none := by
    refine (listStep_none lead.full).mpr (.inl ?_)
    unfold listStart
    rw [lead.within near, rest, noBullet]
    rfl
  have html (last : Option Token) : htmlStep last Z = none := by
    have : html Z = none := by
      unfold Marked.html
      dsimp only
      rw [pad, rest]
      simp
    simp [htmlStep, this]
  have definition : definitionStep unicode (some t) Z = definitionStep unicode none Z := by
    unfold definitionStep
    congr 1
    funext token
    obtain ⟨raw, info, children⟩ := token
    cases info <;> simp [Token.info, noProse.1, noProse.2]
  have setext : setextStep context (some t) Z = setextStep context none Z := by
    have same : setext true Z = setext false Z := by
      have item : listInterrupts Z = false := by
        unfold listInterrupts
        rw [lead.within near, rest, noBullet]
        rfl
      unfold setext
      simp only [item, noCode, lead.within near, rest, noBullet]
      rfl
    unfold setextStep
    rw [Option.any_some, defines, same]
    rfl
  have paragraph : paragraphStep context (some t) Z = paragraphStep context none Z := by
    simp [paragraphStep, noProse.2]
  have text : textStep context (some t) Z = textStep context none Z := by
    simp [textStep, noProse.1]
  rw [step_head white noCode, step_head white noCode, list, list, html, html, definition, setext,
    paragraph, text]

/-! ## All rules for a cut -/

section
variable {tokens rest : List Token} {fenced : Token → Nat}

/-- If the last token is prose, then it is the last block. -/
theorem Foot.last_prose {ts gaps : List Token} {P t : Token} (here : Foot tokens ts P gaps)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (last : tokens.getLast? = some t) (takes : t.takes = true) : t = P := by
  obtain ⟨ts', eq⟩ := getLast?_eq_some_iff.mp last
  have split := here.split
  rw [eq] at split
  rcases split_cases (below := []) split with ⟨_, rfl, _⟩ | ⟨_, no⟩ | ⟨inside, _⟩
  · rfl
  · simp at no
  · exfalso
    obtain ⟨isBlank, kind⟩ := here.gap t inside
    rcases takes_kind takes with h | h | h
    · rw [h] at kind; contradiction
    · rw [h] at kind; contradiction
    · have member := definition_shown (ts₀ := ts') (ts₁ := rest) (t := t) (by rw [shown, eq]; simp) h
      exact absurd (all_eq_true.mp isBlank 93 member) (by decide)

/-- The first step behind a cut is the first step of a text of its own. -/
theorem fresh_step {leaks : Token → Bool} {t : Token} (plain : context.column = none)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (h : Cut.splits Token.kind Token.raw leaks Token.isDefinition fenced tokens
      (rest.head?.map Token.kind) X = true)
    (next : Next (raws Token.raw tokens) X Z) (start : Start Z) (more : Z ≠ [])
    (last : tokens.getLast? = some t) (tidy : Tidy (some t) X) :
    step unicode lexer context (some t) Z = step unicode lexer context none Z := by
  cases takes : t.takes with
  | false => exact step_plain takes (space_empty (start.visible more))
  | true =>
  have noGap : ¬ [10, 10] <:+ raws Token.raw tokens := by
    obtain ⟨ts, eq⟩ := getLast?_eq_some_iff.mp last
    exact tidy.no_gap takes (by rw [eq, raws_append]; simp [raws])
  have shares : Shares X Z := by
    rcases next with none | follows
    · exact (more none).elim
    · exact (follows_cases follows).resolve_right fun ⟨gap, _⟩ => noGap gap
  have noList {ts gaps : List Token} {P : Token} {ordered : Bool} (here : Foot tokens ts P gaps)
      (kind : P.kind = .list ordered) : False := by
    obtain rfl := here.last_prose shown last takes
    rcases takes_kind takes with h | h | h
    · rw [h] at kind; contradiction
    · rw [h] at kind; contradiction
    · rw [definition_kind h] at kind; contradiction
  simp only [Cut.splits, Bool.and_eq_true, Bool.or_eq_true] at h
  obtain ⟨-, (h | h) | h⟩ := h
  · -- A blank or a finished line: no prose can be the last block.
    exfalso
    simp only [Cut.ends, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h
    have solid := h.1.2.resolve_right noGap
    rw [last] at solid
    simp only [Option.any_some, Cut.solid, Bool.and_eq_true] at solid
    have kind := solid.2
    rcases takes_kind takes with h | h | h
    · rw [h] at kind; contradiction
    · rw [h] at kind; contradiction
    · rw [definition_kind h] at kind; contradiction
  · simp only [Cut.stops, Bool.and_eq_true, Bool.or_eq_true] at h
    rcases h.2 with h | h
    · simp only [Interrupt.accept, Bool.and_eq_true] at h
      obtain ⟨n, _, h⟩ := any_eq_true.mp h.2
      have pre := take_prefix n X
      simp only [Interrupt.witness, Bool.or_eq_true, Bool.and_eq_true, bne_iff_ne, beq_iff_eq] at h
      rcases h with (⟨_, h⟩ | ⟨⟨alone, is⟩, h⟩) | ⟨⟨⟨alone, is⟩, table⟩, h⟩
      · cases Twin.of_witness h pre shares with
        | block i _ block => exact step_block block _ _
        | entry i label one _ entry =>
          obtain ⟨_, lead, _⟩ := entry.lead
          exact step_entry lead (entry.interrupts one) _ _
      · obtain ⟨ts, P, gaps, here, _, list, _⟩ := foot is (by simp) alone
        obtain ⟨ordered, kind⟩ := list rfl
        exact (noList here kind).elim
      · obtain ⟨l, m, x, table, head, _, eq⟩ := tableAt_of plain shown table pre h
        obtain ⟨ts, P, gaps, here, _, _, paragraph⟩ := foot is (by simp) alone
        obtain rfl := here.last_prose shown last takes
        have isParagraph : t.isParagraph = true := by
          have kind := paragraph rfl
          simp only [Token.takes, Bool.or_eq_true] at takes
          rcases takes with (h | h) | h
          · exact h
          · rw [text_kind h] at kind; contradiction
          · rw [definition_kind h] at kind; contradiction
        have parts : X.take n = (l ++ 10 :: m) ++ [10] := by rw [eq]; simp
        obtain ⟨z, more⟩ := shares.lines pre (by rw [parts]; exact getLast?_concat) (by
          rw [eq]
          simp [count_append, count_eq_zero.mpr table.one, count_eq_zero.mpr table.two])
        exact step_rows plain table head (z := z) (by rw [← more, eq]; simp) isParagraph
    · obtain ⟨P, gaps, ordered, here, kind, _⟩ := other_foot h
      exact (noList here kind).elim
  · obtain ⟨all, n, r, near, rfl⟩ := run_labels h
    obtain ⟨r', eq⟩ := shares.label
    exact step_label near eq (all t (mem_of_getLast? last))

end

end

end Incremental.Marked
