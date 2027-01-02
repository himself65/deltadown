import Incremental.Cut
import Incremental.Marked.RawQuote

/-!
# One step of the block lexer

Every step reads at least one unit, and its token gets just what it reads. If it goes
into the token before it, that token keeps its kind. Then the raws of all tokens are
the text, whatever it is.
-/
namespace Incremental.Marked
open List

/-- The kinds of blocks for the rules about a cut. -/
def Info.kind : Info → Cut.Kind
  | .list start _ => .list start.isSome
  | .heading .. => .heading
  | .hr => .hr
  | .code _ none => .code
  | .code _ (some _) => .fence
  | .table _ => .table
  | .paragraph .. => .paragraph
  | .textBlock .. => .text
  | .quote .. => .quote
  | _ => .other

def Token.kind (t : Token) : Cut.Kind := t.info.kind

/-- What a step does with the text. -/
structure Took (last : Option Token) (src : Text) (s : Step) : Prop where
  pos : 0 < s.size
  fits : s.size ≤ src.length
  raw : s.amends = false → s.token.raw = src.take s.size
  amended : s.amends = true → ∃ t, last = some t ∧ s.token.raw = t.raw ++ src.take s.size ∧
    s.token.kind = t.kind ∧ s.token.isDefinition = t.isDefinition
  ended : Ended s.token.raw (src.drop s.size)

/-- A new line starts here, or what is left of this one is blank. -/
def Ready (last : Option Token) (src : Text) : Prop :=
  ∀ t, last = some t → Ended t.raw src

/-- The line has text, so the token before it ends with LF. -/
theorem Ready.lf {last : Option Token} {src : Text} (ready : Ready last src)
    (text : blank (line src) = false) {t : Token} (h : last = some t) : t.raw.getLast? = some 10 :=
  (ready t h).resolve_left (by simp [text])

/-- The same without `Ready`: Marked adds an LF between the token and a new line. -/
structure Takes (last : Option Token) (src : Text) (s : Step) : Prop where
  pos : 0 < s.size
  fits : s.size ≤ src.length
  raw : s.amends = false → s.token.raw = src.take s.size
  amended : s.amends = true → ∃ t gap, last = some t ∧ s.token.raw = t.raw ++ gap ++ src.take s.size ∧
    (gap = [] ∧ (t.raw.getLast? = some 10 ∨ src.head?.any blankUnit = true) ∨
      gap = [10] ∧ t.raw.getLast? ≠ some 10 ∧ blank (line src) = false) ∧
    s.token.kind = t.kind ∧ s.token.isDefinition = t.isDefinition
  ended : Ended s.token.raw (src.drop s.size)

theorem Takes.took {last : Option Token} {src : Text} {s : Step} (takes : Takes last src s)
    (ready : Ready last src) : Took last src s where
  pos := takes.pos
  fits := takes.fits
  raw := takes.raw
  ended := takes.ended
  amended h := by
    obtain ⟨t, gap, here, raw, ⟨rfl, _⟩ | ⟨_, no, text⟩, same⟩ := takes.amended h
    · exact ⟨t, here, by simpa using raw, same⟩
    · exact (no (ready.lf text here)).elim

theorem single_took {last : Option Token} {src raw : Text} {info : Info} {children : List Token}
    (pre : raw <+: src) (some : raw ≠ []) (ended : Ended raw (src.drop raw.length)) :
    Takes last src (single raw info children) where
  pos := length_pos_iff.mpr some
  fits := pre.length_le
  raw _ := prefix_iff_eq_take.mp pre
  amended h := by simp [single] at h
  ended := ended

theorem space_nil {s : Text} (none : space s = []) (more : s ≠ []) : blank (line s) = false := by
  refine Bool.eq_false_iff.mpr fun all => ?_
  have pad : ∀ u ∈ line s, blankUnit u = true := fun u m => by
    have := all_eq_true.mp all u m
    simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
    rcases this with rfl | rfl <;> decide
  unfold space at none
  dsimp only at none
  rcases rest_cases s with last | ⟨t, lf⟩
  · have whole := line_rest s
    rw [last, append_nil] at whole
    rw [whole] at pad
    rw [takeWhile_all pad] at none
    simp [more] at none
  · have run : s.takeWhile blankUnit = line s ++ 10 :: t.takeWhile blankUnit := by
      conv => lhs; rw [← line_rest s, lf, takeWhile_append_all pad]
      rfl
    have keeps := trimEnd_keeps (p := spaceTab) (a := line s) (b := t.takeWhile blankUnit) (u := 10)
      (by decide)
    rw [← run] at keeps
    split at none
    · rw [run] at none; simp at none
    · rw [none] at keeps; simp at keeps

theorem visible_of_line {s : Text} (h : blank (line s) = false) : ∃ u ∈ line s, blankUnit u = false := by
  obtain ⟨u, member, hit⟩ := all_eq_false.mp h
  refine ⟨u, member, ?_⟩
  have lf : u ≠ 10 := by simpa using all_eq_true.mp all_takeWhile u member
  cases b : blankUnit u with
  | false => rfl
  | true => exact absurd ((blankUnit_cases b).resolve_right lf) hit

theorem space_took {last : Option Token} {src : Text} {s : Step}
    (h : spaceStep last src = some s) : Takes last src s := by
  unfold spaceStep at h
  dsimp only at h
  split at h
  · contradiction
  rename_i more
  have more : space src ≠ [] := by simpa using more
  have whole := (space_whole src).resolve_left more
  have pre := space_prefix src
  have alone := single_took (last := last) (info := .space) (children := []) pre more whole.ended
  split at h
  · rename_i old info children
    split at h
    · rename_i one
      cases h
      have one : (space src).length = 1 := by simpa using one
      have first : src.head?.any blankUnit = true := by
        cases src with
        | nil => simp [space] at one
        | cons u src =>
          cases h : blankUnit u with
          | true => simpa using h
          | false => simp [space, h, trimEnd] at one
      refine ⟨Nat.one_pos, one ▸ pre.length_le, fun h => by simp at h, fun _ =>
        ⟨_, [], rfl, by rw [← one, ← prefix_iff_eq_take.mp pre, append_nil]; rfl, .inl ⟨rfl, .inr first⟩,
          rfl, rfl⟩, ?_⟩
      rcases whole with all | lf
      · left
        have := congrArg length all
        rw [one] at this
        have none : src.drop 1 = [] := drop_eq_nil_of_le (by omega)
        rw [none]; rfl
      · right
        simp only [Token.raw]
        rw [last_append _ more]; exact lf
    · cases h; exact alone
  · cases h; exact alone

theorem code_took {last : Option Token} {src : Text} {s : Step} (text : blank (line src) = false)
    (h : codeStep last src = some s) : Takes last src s := by
  unfold codeStep at h
  split at h
  · contradiction
  · rename_i no
    cases h
    have here : codeLine src = true := by
      cases c : codeLine src with
      | true => rfl
      | false => simp [c] at no
    have seen : visible (code src) = true := by
      obtain ⟨u, member, hit⟩ := visible_of_line text
      refine any_eq_true.mpr ⟨u, ?_, by simp [hit]⟩
      rw [code_step, ite_eq_left here, append_assoc]
      exact mem_append_left _ member
    obtain ⟨some, ended⟩ := codeRaw_ended seen
    exact single_took (codeRaw_prefix src) some ended

theorem line_ended (s : Text) : Ended (line s) (s.drop (line s).length) := by
  rw [drop_line_eq]; exact .inl (atLF_rest s).blank

theorem line_ne {s : Text} (text : blank (line s) = false) : line s ≠ [] := by
  intro none; rw [none] at text; simp [blank] at text

theorem fence_line {src : Text} {f : Fence} (h : fence src = some f) : line src <+: f.raw := by
  unfold fence at h
  split at h
  · dsimp only at h
    split at h
    · cases h; exact prefix_rfl
    · cases h; exact prefix_append _ _
  · contradiction

theorem fence_whole {src : Text} {f : Fence} (h : fence src = some f) :
    f.raw = line src ∨ AtLF (src.drop f.raw.length) := by
  unfold fence at h
  split at h
  · dsimp only at h
    split at h
    · cases h; exact .inl rfl
    · rename_i u after eq
      cases h
      right
      have size : src.drop (line src ++ u :: ((fenceBody ((src |> line |>.drop (indent src)).takeWhile
          fun u => some u == ((line src).drop (indent src)).head?) after).1 ++
          (fenceBody ((src |> line |>.drop (indent src)).takeWhile
          fun u => some u == ((line src).drop (indent src)).head?) after).2)).length =
          after.drop ((fenceBody ((src |> line |>.drop (indent src)).takeWhile
          fun u => some u == ((line src).drop (indent src)).head?) after).1 ++
          (fenceBody ((src |> line |>.drop (indent src)).takeWhile
          fun u => some u == ((line src).drop (indent src)).head?) after).2).length := by
        rw [length_append, ← drop_drop, drop_line_eq, eq]; rfl
      rw [size]
      exact body_atLF _ _
  · contradiction
where
  body_atLF (run s : Text) : AtLF (s.drop ((fenceBody run s).1 ++ (fenceBody run s).2).length) := by
    fun_induction fenceBody run s with
    | case1 s => simpa [drop_line_eq] using atLF_rest s
    | case2 s => simpa [drop_line_eq] using atLF_rest s
    | case3 s _ more body last eq ih =>
      rw [eq] at ih
      have : s.drop (line s ++ 10 :: body ++ last).length = (next s).drop (body ++ last).length := by
        rw [append_assoc, length_append, ← drop_drop, drop_line_eq, next_eq more]; rfl
      rw [this]
      exact ih

/-- A token that goes into the one before it starts a new line there. -/
theorem append_took {last : Option Token} {src : Text} {t : Token} {raw text : Text}
    (here : last = some t) (line : blank (line src) = false) (prose : t.isParagraph || t.isText)
    (pre : raw <+: src) (some : raw ≠ []) (ended : AtLF (src.drop raw.length)) (defs : Links) :
    Takes last src { token := t.append raw text, size := raw.length, amends := true, defs } where
  pos := length_pos_iff.mpr some
  fits := pre.length_le
  raw h := by simp at h
  amended _ := by
    obtain ⟨old, info, children⟩ := t
    refine ⟨_, if old.getLast? == Option.some 10 then [] else [10], here, ?_, ?_, ?_, ?_⟩
    · simp [Token.append, Token.raw, ← prefix_iff_eq_take.mp pre]
    · by_cases lf : old.getLast? = Option.some 10
      · exact .inl ⟨by simp [lf], .inl lf⟩
      · exact .inr ⟨by simp [lf], lf, line⟩
    · cases info <;> first | rfl | simp [Token.isParagraph, Token.isText, Token.info] at prose
    · cases info <;> first | rfl | simp [Token.isParagraph, Token.isText, Token.info] at prose
  ended := .inl ended.blank

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token} {src : Text}
  {s : Step}

theorem definition_took (text : blank (line src) = false)
    (h : definitionStep unicode last src = some s) : Takes last src s := by
  unfold definitionStep at h
  simp only [Option.map_eq_some_iff] at h
  obtain ⟨token, found, h⟩ := h
  unfold definitionToken at found
  simp only [Option.bind_eq_some_iff] at found
  obtain ⟨d, hit, found⟩ := found
  obtain ⟨_, _, left, lf, whole, some⟩ := definition_raw hit
  have pre : d.raw <+: src := ⟨left, whole.symm⟩
  have ends : AtLF (src.drop d.raw.length) := by rw [whole, drop_left]; exact lf
  split at found
  · contradiction
  · cases found
    have alone := single_took (last := last) (children := [])
      (info := .definition (normalizeLabel unicode d.label) (unescape (dropBrackets d.destination))
        (d.title.map unescape)) pre some (.inl ends.blank)
    simp only [Token.info, Token.raw] at h
    cases last with
    | none => cases h; exact ⟨alone.pos, alone.fits, alone.raw, alone.amended, alone.ended⟩
    | some t =>
      dsimp only at h
      split at h
      · rename_i prose
        cases h
        exact append_took rfl text prose pre some ends []
      · cases h; exact ⟨alone.pos, alone.fits, alone.raw, alone.amended, alone.ended⟩

theorem table_took (h : tableStep context src = some s) : Takes last src s := by
  unfold tableStep at h
  simp only [Option.map_eq_some_iff] at h
  obtain ⟨_, found, h⟩ := h
  unfold tableAt at found
  simp only [Option.bind_eq_some_iff] at found
  obtain ⟨header, hit, _⟩ := found
  obtain ⟨pre, some, ends⟩ := table_raw hit
  rw [← h]
  exact single_took pre some (.inl ends.blank)

theorem setext_took (h : setextStep context last src = some s) : Takes last src s := by
  unfold setextStep at h
  simp only [Option.bind_eq_some_iff] at h
  obtain ⟨⟨text, below⟩, found, h⟩ := h
  dsimp only at h
  split at h
  · contradiction
  · cases h
    refine single_took (setext_prefix found) (by simp) (.inl (AtLF.blank ?_))
    exact setext_atLF found

theorem paragraph_took (text : blank (line src) = false)
    (h : paragraphStep context last src = some s) : Takes last src s := by
  unfold paragraphStep at h
  split at h
  · contradiction
  · dsimp only at h
    split at h
    · contradiction
    · rename_i some
      have some : paragraph false (tableHeader src).isNone src ≠ [] := by simpa using some
      have pre := paragraph_prefix false (tableHeader src).isNone src
      have ends := paragraph_atLF false (tableHeader src).isNone src
      split at h
      · rename_i t
        split at h
        · rename_i prose
          cases h
          exact append_took rfl text (by simp [prose]) pre some ends []
        · cases h; exact single_took pre some (.inl ends.blank)
      · cases h; exact single_took pre some (.inl ends.blank)

theorem text_took (text : blank (line src) = false)
    (h : textStep context last src = some s) : Takes last src s := by
  unfold textStep at h
  dsimp only at h
  split at h
  · contradiction
  · have parts := textRaw (line_ne text)
    dsimp only at parts
    obtain ⟨whole, part⟩ := parts
    have chosen : ∀ raw : Text, (raw = if (!(indentedLines (rest src)).isEmpty &&
        (tableAt context (src.drop (((line src ++ indentedLines (rest src)).reverse.dropWhile
          (· != 10)).length - 1 + 1))).isSome) = true
        then (line src ++ indentedLines (rest src)).take
          (((line src ++ indentedLines (rest src)).reverse.dropWhile (· != 10)).length - 1)
        else line src ++ indentedLines (rest src)) →
        raw <+: src ∧ raw ≠ [] ∧ AtLF (src.drop raw.length) := by
      intro raw eq
      rw [eq]
      split
      · rename_i cut
        simp only [Bool.and_eq_true, Bool.not_eq_true', isEmpty_eq_false_iff] at cut
        exact part cut.1
      · exact whole
    obtain ⟨pre, some, ends⟩ := chosen _ rfl
    split at h
    · rename_i t
      split at h
      · rename_i prose
        cases h
        exact append_took rfl text (by simp [prose]) pre some ends []
      · cases h; exact single_took pre some (.inl ends.blank)
    · cases h; exact single_took pre some (.inl ends.blank)

end

/-! ## Any step -/

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token} {src : Text}

/-- The first tokenizer that matches, as a chain of cases. -/
theorem step_iff {s : Step} : step unicode lexer context last src = some s ↔
    spaceStep last src = some s ∨ spaceStep last src = none ∧
    (codeStep last src = some s ∨ codeStep last src = none ∧
    (fenceStep context src = some s ∨ fenceStep context src = none ∧
    (headingStep src = some s ∨ headingStep src = none ∧
    (hrStep src = some s ∨ hrStep src = none ∧
    (quoteStep lexer context src = some s ∨ quoteStep lexer context src = none ∧
    (listStep lexer context last src = some s ∨ listStep lexer context last src = none ∧
    (htmlStep last src = some s ∨ htmlStep last src = none ∧
    (definitionStep unicode last src = some s ∨ definitionStep unicode last src = none ∧
    (tableStep context src = some s ∨ tableStep context src = none ∧
    (setextStep context last src = some s ∨ setextStep context last src = none ∧
    (paragraphStep context last src = some s ∨ paragraphStep context last src = none ∧
    textStep context last src = some s))))))))))) := by
  simp only [step, HOrElse.hOrElse, OrElse.orElse, Option.orElse_eq_or, Option.or_eq_some_iff]

theorem spaceStep_none (none : spaceStep last src = none) : space src = [] := by
  unfold spaceStep at none
  dsimp only at none
  split at none
  · rename_i h; simpa using h
  · split at none
    · split at none <;> contradiction
    · contradiction

theorem step_takes {s : Step} (more : src ≠ [])
    (h : step unicode lexer context last src = some s) : Takes last src s := by
  rw [step_iff] at h
  rcases h with h | ⟨none, h⟩
  · exact space_took h
  have text := space_nil (spaceStep_none none) more
  rcases h with h | ⟨-, h⟩
  · exact code_took text h
  rcases h with h | ⟨-, h⟩
  · unfold fenceStep at h
    simp only [Option.map_eq_some_iff] at h
    obtain ⟨f, found, rfl⟩ := h
    have pre := fence_prefix found
    have some : f.raw ≠ [] := by
      intro none
      have := fence_line found
      rw [none] at this
      exact line_ne text (prefix_nil.mp this)
    refine single_took pre some ?_
    rcases fence_whole found with eq | lf
    · rw [eq]; exact line_ended src
    · exact .inl lf.blank
  rcases h with h | ⟨-, h⟩
  · unfold headingStep at h
    simp only [Option.map_eq_some_iff] at h
    obtain ⟨_, _, rfl⟩ := h
    exact single_took (line_prefix src) (line_ne text) (line_ended src)
  rcases h with h | ⟨-, h⟩
  · unfold hrStep at h
    split at h
    · cases h
      exact single_took (line_prefix src) (line_ne text) (line_ended src)
    · contradiction
  rcases h with h | ⟨-, h⟩
  · unfold quoteStep at h
    simp only [Option.map_eq_some_iff] at h
    obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
    obtain ⟨_, pre, some, ends⟩ := quoteToken_raw found
    exact ⟨length_pos_iff.mpr some, pre.length_le, fun _ => prefix_iff_eq_take.mp pre,
      fun h => by simp at h, .inl ends.blank⟩
  rcases h with h | ⟨-, h⟩
  · unfold listStep at h
    simp only [Option.map_eq_some_iff] at h
    obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
    obtain ⟨_, after, past, raw⟩ := listToken_raw found
    obtain ⟨pre, ends⟩ := trimmed_ended past
    rw [← raw] at pre ends
    have some : t.raw ≠ [] := by
      intro none
      obtain ⟨c, eq, tail⟩ := past
      have := (line_consumed eq tail).subset
      obtain ⟨u, member, hit⟩ := visible_of_line text
      rw [none, eq] at raw
      have size : (c ++ after).take ((c ++ after).length - after.length) = c := by simp
      rw [size] at raw
      obtain ⟨b, split, all⟩ := trimEnd_split blankUnit c
      rw [← raw, nil_append] at split
      have := all u (split ▸ this member)
      rw [hit] at this; contradiction
    exact ⟨length_pos_iff.mpr some, pre.length_le, fun _ => prefix_iff_eq_take.mp pre,
      fun h => by simp at h, .inl ends⟩
  rcases h with h | ⟨-, h⟩
  · unfold htmlStep at h
    simp only [Option.bind_eq_some_iff] at h
    obtain ⟨⟨raw, name⟩, found, h⟩ := h
    dsimp only at h
    split at h
    · contradiction
    · cases h
      obtain ⟨whole, seen⟩ := html_whole found
      have pre := html_prefix found
      exact single_took ((trimBlankLines_prefix _).trans pre) (trimBlankLines_ne seen)
        (html_ended pre whole seen)
  rcases h with h | ⟨-, h⟩
  · exact definition_took text h
  rcases h with h | ⟨-, h⟩
  · exact table_took h
  rcases h with h | ⟨-, h⟩
  · exact setext_took h
  rcases h with h | ⟨-, h⟩
  · exact paragraph_took text h
  · exact text_took text h

theorem step_took {s : Step} (ready : Ready last src) (more : src ≠ [])
    (h : step unicode lexer context last src = some s) : Took last src s := (step_takes more h).took ready

end

end Incremental.Marked
