import Incremental.Marked.LabelScan

/-!
# Where the tokens of a text stand

Every token except white space starts at the start of a line. So a label that is open
there goes on with a new line, and the rules of `settled` see every `]:` it can end at.
-/
namespace Incremental.Marked
open List
open Cut (raws)

/-- `before` is the text above the token, and `after` is the text below it. -/
structure Placed (before : Text) (t : Token) (after : Text) : Prop where
  start : (t.info = .space ∧ ∀ u ∈ t.raw, blankUnit u = true) ∨ before = [] ∨
    before.getLast? = some 10
  close : Ended t.raw after
  opener : t.isDefinition = true → indent (t.raw ++ after) ≤ 3 ∧
    ((t.raw ++ after).drop (indent (t.raw ++ after))).head? = some 91

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token} {src : Text}
  {s : Step}

/-- What goes into the token above: one LF, or more prose. -/
def Amended (last : Option Token) (src : Text) (s : Step) : Prop :=
  ∃ t, last = some t ∧ (s.token.info = t.info ∧ s.token.raw = t.raw ++ space src ∧
    (space src).length = 1 ∧ s.size = 1 ∨ t.isParagraph = true ∨ t.isText = true)

/-- A token of its own: white space, a definition or another block. -/
def Alone (src : Text) (s : Step) : Prop :=
  s.token.info = .space ∧ s.token.raw = space src ∨
  blank (line src) = false ∧ (s.token.isDefinition = false ∨
    ∃ d, definition src = some d ∧ s.token.raw = d.raw)

theorem quote_info {lexer : Lexer} {context : Context} {src : Text} {t : Token} {defs : Links}
    (h : quoteToken lexer context src = some (t, defs)) : ∃ text drawn, t.info = .quote text drawn := by
  unfold quoteToken at h
  dsimp only at h
  split at h
  · contradiction
  · cases h; exact ⟨_, _, rfl⟩

theorem list_info {t : Token} {defs : Links}
    (h : listToken lexer context last src = some (t, defs)) : ∃ start loose, t.info = .list start loose := by
  unfold listToken at h
  split at h
  · contradiction
  · obtain ⟨final, _, eq⟩ := Option.map_eq_some_iff.mp h
    have eq : (listOf _ _ _ _).1 = t := congrArg Prod.fst eq
    exact ⟨_, _, by rw [← eq]; rfl⟩

theorem step_made (more : src ≠ []) (h : step unicode lexer context last src = some s) :
    (s.amends = true → Amended last src s) ∧ (s.amends = false → Alone src s) := by
  rw [step_iff] at h
  rcases h with h | ⟨none, h⟩
  · unfold spaceStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h
        · rename_i one
          cases h
          exact ⟨fun _ => ⟨_, rfl, .inl ⟨rfl, rfl, by simpa using one, rfl⟩⟩, fun no => by simp at no⟩
        · cases h; exact ⟨fun no => by simp [single] at no, fun _ => .inl ⟨rfl, rfl⟩⟩
      · cases h; exact ⟨fun no => by simp [single] at no, fun _ => .inl ⟨rfl, rfl⟩⟩
  have text := space_nil (spaceStep_none none) more
  have other {raw : Text} {info : Info} {children : List Token}
      (no : (Token.node raw info children).isDefinition = false) :
      ((single raw info children).amends = true → Amended last src (single raw info children)) ∧
        ((single raw info children).amends = false → Alone src (single raw info children)) :=
    ⟨fun h => by simp [single] at h, fun _ => .inr ⟨text, .inl no⟩⟩
  rcases h with h | ⟨-, h⟩
  · unfold codeStep at h
    split at h
    · contradiction
    · cases h; exact other rfl
  rcases h with h | ⟨-, h⟩
  · simp only [fenceStep, Option.map_eq_some_iff] at h
    obtain ⟨f, _, rfl⟩ := h
    exact other rfl
  rcases h with h | ⟨-, h⟩
  · simp only [headingStep, Option.map_eq_some_iff] at h
    obtain ⟨f, _, rfl⟩ := h
    exact other rfl
  rcases h with h | ⟨-, h⟩
  · unfold hrStep at h
    split at h
    · cases h; exact other rfl
    · contradiction
  rcases h with h | ⟨-, h⟩
  · simp only [quoteStep, Option.map_eq_some_iff] at h
    obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
    obtain ⟨_, _, info⟩ := quote_info found
    refine ⟨fun h => by simp at h, fun _ => .inr ⟨text, .inl ?_⟩⟩
    simp only [Token.isDefinition, info]
  rcases h with h | ⟨-, h⟩
  · simp only [listStep, Option.map_eq_some_iff] at h
    obtain ⟨⟨t, defs⟩, found, rfl⟩ := h
    obtain ⟨_, _, info⟩ := list_info found
    refine ⟨fun h => by simp at h, fun _ => .inr ⟨text, .inl ?_⟩⟩
    simp only [Token.isDefinition, info]
  rcases h with h | ⟨-, h⟩
  · simp only [htmlStep, Option.bind_eq_some_iff] at h
    obtain ⟨r, _, h⟩ := h
    split at h
    · contradiction
    · cases h; exact other rfl
  have prose (t : Token) (h : t.isParagraph = true ∨ t.isText = true) (here : last = some t)
      (s : Step) (amends : s.amends = true) :
      (s.amends = true → Amended last src s) ∧ (s.amends = false → Alone src s) :=
    ⟨fun _ => ⟨t, here, .inr h⟩, fun no => by rw [amends] at no; contradiction⟩
  rcases h with h | ⟨-, h⟩
  · simp only [definitionStep, definitionToken, Option.map_eq_some_iff, Option.bind_eq_some_iff] at h
    obtain ⟨token, ⟨d, hit, found⟩, h⟩ := h
    split at found
    · contradiction
    · cases found
      have alone (info : Info) (defs : Links) :
          Alone src { token := .node d.raw info [], size := d.raw.length, defs } :=
        .inr ⟨text, .inr ⟨d, hit, rfl⟩⟩
      simp only [Token.info, Token.raw] at h
      cases last with
      | none => cases h; exact ⟨fun no => by simp at no, fun _ => alone _ _⟩
      | some t =>
        dsimp only at h
        split at h
        · rename_i isProse
          cases h
          exact prose t (by simpa using isProse) rfl _ rfl
        · cases h; exact ⟨fun no => by simp at no, fun _ => alone _ _⟩
  rcases h with h | ⟨-, h⟩
  · simp only [tableStep, Option.map_eq_some_iff] at h
    obtain ⟨_, _, rfl⟩ := h
    exact other rfl
  rcases h with h | ⟨-, h⟩
  · simp only [setextStep, Option.bind_eq_some_iff] at h
    obtain ⟨_, _, h⟩ := h
    split at h
    · contradiction
    · cases h; exact other rfl
  rcases h with h | ⟨-, h⟩
  · unfold paragraphStep at h
    split at h
    · contradiction
    · dsimp only at h
      split at h
      · contradiction
      · split at h
        · rename_i t
          split at h
          · rename_i isProse
            cases h; exact prose t (.inl isProse) rfl _ rfl
          · cases h; exact other rfl
        · cases h; exact other rfl
  · unfold textStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · rename_i t
        split at h
        · rename_i isProse
          cases h; exact prose t (.inr isProse) rfl _ rfl
        · cases h; exact other rfl
      · cases h; exact other rfl

theorem raws_first (t : Token) (tokens : List Token) :
    raws Token.raw (t :: tokens) = t.raw ++ raws Token.raw tokens := rfl

/-- Where the tokens of a text stand. `above` is the text before the first one. -/
theorem run_laid {above : Text} (ready : Ready last src)
    (fresh : last = none → above = [] ∨ above.getLast? = some 10)
    (own : ∀ t, last = some t → ((t.info = .space ∧ ∀ u ∈ t.raw, blankUnit u = true) ∨ above = [] ∨
      above.getLast? = some 10) ∧ (t.isDefinition = true → indent (t.raw ++ src) ≤ 3 ∧
        ((t.raw ++ src).drop (indent (t.raw ++ src))).head? = some 91))
    {ts₀ ts₁ : List Token} {t : Token}
    (split : (run unicode lexer context last src).1 = ts₀ ++ t :: ts₁) :
    Placed (above ++ raws Token.raw ts₀) t (raws Token.raw ts₁) := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src above ts₀ with
  | ind n ih =>
    by_cases more : src = []
    · subst more
      rw [run_nil] at split
      cases last with
      | none => simp at split
      | some t₀ =>
        obtain ⟨rfl, rfl, rfl⟩ : ts₀ = [] ∧ t₀ = t ∧ ts₁ = [] := by
          cases ts₀ with
          | nil => simpa using split
          | cons => simp at split
        obtain ⟨start, opener⟩ := own t₀ rfl
        exact ⟨by simpa [raws] using start, by simpa [raws] using ready t₀ rfl,
          by simpa [raws] using opener⟩
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context)
        (last := last) more
      have took := step_took ready more h
      have pos := took.pos
      have fits := took.fits
      have made := step_made more h
      have less : (src.drop s.size).length < n := by rw [length_drop]; omega
      have left := take_append_drop s.size src
      rw [run_step ready more h] at split
      cases amends : s.amends with
      | true =>
        rw [amends] at split
        obtain ⟨t₀, rfl, raw, kind, defines⟩ := took.amended amends
        obtain ⟨start, opener⟩ := own t₀ rfl
        have same : s.token.raw ++ src.drop s.size = t₀.raw ++ src := by
          rw [raw, append_assoc, left]
        refine ih _ less took.ready (by simp) (fun t' eq => ?_) (by simpa using split) rfl
        cases eq
        refine ⟨?_, fun d => by rw [same]; exact opener (by rw [← defines]; exact d)⟩
        obtain ⟨t', eq, ⟨info, raw', _, _⟩ | prose⟩ := made.1 amends
        · cases eq
          refine start.imp_left fun ⟨a, b⟩ => ⟨info.trans a, fun u member => ?_⟩
          rw [raw', mem_append] at member
          rcases member with m | m
          · exact b u m
          · have sub : space src <+: src.takeWhile blankUnit := by
              unfold space; dsimp only
              split
              · exact prefix_rfl
              · exact trimEnd_prefix ..
            exact all_eq_true.mp all_takeWhile u (sub.subset m)
        · cases eq
          refine .inr (start.resolve_left fun ⟨a, _⟩ => ?_)
          rcases prose with p | p <;> simp [Token.isParagraph, Token.isText, a] at p
      | false =>
        have raw := took.raw amends
        have same : s.token.raw ++ src.drop s.size = src := by rw [raw, left]
        -- The token that is complete now, and then the rest.
        have later {above : Text} (fresh : above = [] ∨ above.getLast? = some 10 ∨ blank (line src) = true)
            {ts₀ : List Token} (split : (run unicode lexer context (some s.token) (src.drop s.size)).1 =
              ts₀ ++ t :: ts₁) : Placed (above ++ raws Token.raw ts₀) t (raws Token.raw ts₁) := by
          refine ih _ less took.ready (by simp) (fun t' eq => ?_) split rfl
          cases eq
          rw [same]
          rcases made.2 amends with ⟨info, raw'⟩ | ⟨text, kind⟩
          · refine ⟨.inl ⟨info, fun u member => ?_⟩, fun d => by simp [Token.isDefinition, info] at d⟩
            have sub : space src <+: src.takeWhile blankUnit := by
              unfold space; dsimp only
              split
              · exact prefix_rfl
              · exact trimEnd_prefix ..
            rw [raw'] at member
            exact all_eq_true.mp all_takeWhile u (sub.subset member)
          · refine ⟨.inr (fresh.imp_right fun h => h.resolve_right (by simp [text])), fun d => ?_⟩
            rcases kind with no | ⟨d, hit, _⟩
            · rw [no] at d; contradiction
            · have := definition_raw hit
              exact ⟨this.1, this.2.1⟩
        rw [amends] at split
        cases last with
        | none => exact later ((fresh rfl).imp_right .inl) (by simpa using split)
        | some t₀ =>
          have ended := ready t₀ rfl
          cases ts₀ with
          | nil =>
            obtain ⟨rfl, rfl⟩ : t₀ = t ∧ (run unicode lexer context (some s.token)
                (src.drop s.size)).1 = ts₁ := by simpa using split
            have rest : raws Token.raw (run unicode lexer context (some s.token) (src.drop s.size)).1 =
                src := (run_raws took.ready).trans same
            obtain ⟨start, opener⟩ := own t₀ rfl
            rw [rest]
            exact ⟨by simpa [raws] using start, ended, opener⟩
          | cons t' ts₀ =>
            obtain ⟨rfl, rest⟩ : t₀ = t' ∧ (run unicode lexer context (some s.token)
                (src.drop s.size)).1 = ts₀ ++ t :: ts₁ := by simpa using split
            rw [raws_first, ← append_assoc]
            refine later ?_ rest
            rcases ended with isBlank | lf
            · exact .inr (.inr isBlank)
            · refine .inr (.inl ?_)
              rw [last_append above (by rintro none; simp [none] at lf)]; exact lf

/-- The tokens of a whole text. -/
theorem laid {src : Text} {ts₀ ts₁ : List Token} {t : Token}
    (split : (run unicode lexer context none src).1 = ts₀ ++ t :: ts₁) :
    Placed (raws Token.raw ts₀) t (raws Token.raw ts₁) := by
  have := run_laid (above := []) (fun _ h => by simp at h) (fun _ => .inl rfl) (fun _ h => by simp at h) split
  simpa using this

/-! ## The rules of `settled` -/

open Cut (Quiet marks untitled settled)
open LabelEnd (Body)

/-- What `settled` asks of one token. -/
def Clause (left : Text) (t : Token) (next : Text) : Prop :=
  Quiet t.raw ∨
  (CodeLabels.check ⟨false, false⟩ t.raw = true ∧
    (t.kind = .fence ∨ t.kind = .code ∨ ∃ ordered, t.kind = .list ordered)) ∨
  (t.isDefinition = true ∧ ([10, 10] <+: next ∨ untitled t.raw next = true)) ∨
  (t.isDefinition = false ∧ ∀ i, i < t.raw.length → marks (left ++ t.raw ++ next) (left.length + i) = false)

theorem settled_first {fenced : Token → Nat} {left tail : Text} {t : Token} {tokens : List Token}
    (h : settled Token.kind Token.raw Token.isDefinition fenced left (t :: tokens) tail = true) :
    Clause left t (raws Token.raw tokens ++ tail) ∧
      settled Token.kind Token.raw Token.isDefinition fenced (left ++ t.raw) tokens tail = true := by
  simp only [settled, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h
  refine ⟨?_, h.2⟩
  rcases h.1 with (quiet | ⟨isLocal, kind⟩) | rest
  · exact .inl quiet
  · refine .inr (.inl ⟨isLocal, ?_⟩)
    rcases kind with h | h
    · rcases h with h | h <;> simp_all
    · split at h
      · rename_i ordered eq; exact .inr (.inr ⟨ordered, eq⟩)
      · contradiction
  · cases d : t.isDefinition with
    | true =>
      rw [d] at rest
      simp only [↓reduceIte, Bool.and_eq_true, Bool.or_eq_true, isPrefixOf_iff_prefix] at rest
      exact .inr (.inr (.inl ⟨d, rest.2⟩))
    | false =>
      rw [d] at rest
      simp only [Bool.false_eq_true, ↓reduceIte, all_eq_true, mem_range, Bool.not_eq_true'] at rest
      exact .inr (.inr (.inr ⟨d, rest⟩))

/-- The token at a place of the text. -/
theorem settled_at {fenced : Token → Nat} {tokens : List Token} {left tail : Text} {i : Nat}
    (h : settled Token.kind Token.raw Token.isDefinition fenced left tokens tail = true)
    (inside : i < (raws Token.raw tokens).length) :
    ∃ ts₀ t ts₁, tokens = ts₀ ++ t :: ts₁ ∧ (raws Token.raw ts₀).length ≤ i ∧
      i < (raws Token.raw ts₀).length + t.raw.length ∧
      Clause (left ++ raws Token.raw ts₀) t (raws Token.raw ts₁ ++ tail) := by
  induction tokens generalizing left i with
  | nil => simp [raws] at inside
  | cons t tokens ih =>
    obtain ⟨clause, later⟩ := settled_first h
    by_cases here : i < t.raw.length
    · exact ⟨[], t, tokens, rfl, by simp [raws], by simpa [raws] using here, by simpa [raws] using clause⟩
    · rw [raws_first, length_append] at inside
      obtain ⟨ts₀, t', ts₁, split, low, high, clause⟩ := ih (i := i - t.raw.length) later (by omega)
      refine ⟨t :: ts₀, t', ts₁, by rw [split]; rfl, ?_, ?_, ?_⟩
      · rw [raws_first, length_append]; omega
      · rw [raws_first, length_append]; omega
      · rw [raws_first, ← append_assoc]; exact clause

/-- A `]:` belongs to one token, because a token ends with its line. -/
theorem marker_inside {left raw next front rest : Text} (ended : Ended raw next)
    (whole : left ++ raw ++ next = front ++ 93 :: 58 :: rest) (low : left.length ≤ front.length)
    (high : front.length < left.length + raw.length) :
    ∃ u v, raw = u ++ 93 :: 58 :: v ∧ front = left ++ u ∧ rest = v ++ next := by
  obtain ⟨u, rfl⟩ : left <+: front :=
    prefix_of_prefix_length_le ⟨raw ++ next, by rw [← append_assoc, whole]⟩ (prefix_append _ _) low
  have inner : raw ++ next = u ++ 93 :: 58 :: rest := by simpa using whole
  rw [length_append] at high
  rcases append_eq_append_iff.mp inner with ⟨q, eq, _⟩ | ⟨q, own, tail⟩
  · have := congrArg length eq
    rw [length_append] at this; omega
  · match q with
    | [] => rw [own] at high; simp at high
    | [v] =>
      obtain ⟨rfl, rfl⟩ : 93 = v ∧ 58 :: rest = next := by simpa using tail
      exfalso
      rcases ended with isBlank | lf
      · simp [line, blank, spaceTab, HtmlGap.horizontal] at isBlank
      · rw [own] at lf; simp at lf
    | v :: w :: q =>
      obtain ⟨rfl, rfl, rfl⟩ : 93 = v ∧ 58 = w ∧ rest = q ++ next := by simpa using tail
      exact ⟨u, q, own, rfl, rfl⟩

theorem not_quiet (u v : Text) : ¬ Quiet (u ++ 93 :: 58 :: v) := fun h => h ⟨u, v, by simp⟩

/-- The scan of `CodeLabels` rejects text in which a label ends that was open before it. -/
theorem body_unsafe {u v : Text} (body : Body u) (h : CodeLabels.safe (some false) (u ++ 93 :: 58 :: v)) :
    False := by
  induction body with
  | empty => exact h.1 rfl rfl
  | @plain w rest no₁ no₂ no₃ _ ih =>
    refine ih ?_
    have := h.2
    simpa [CodeLabels.consume, no₁, no₂, beq_eq_false_iff_ne.mpr no₃] using this
  | @escaped w rest _ ih =>
    exact ih h.2.2

/-- A definition starts with a bracket, and that ends every label before it. -/
theorem body_opener {u v next : Text} (body : Body u)
    (near : ((u ++ 93 :: v ++ next).drop (indent (u ++ 93 :: v ++ next))).head? = some 91) : False := by
  induction body with
  | empty => simp [indent] at near
  | @plain w rest no₁ no₂ no₃ _ ih =>
    by_cases pad : w = 32
    · subst pad
      refine ih ?_
      have step (s : Text) : indent ((32 : UInt16) :: s) = indent s + 1 := by simp [indent]
      rw [cons_append, cons_append, step, drop_succ_cons] at near
      exact near
    · have none : indent (w :: rest ++ 93 :: v ++ next) = 0 := by simp [indent, pad]
      rw [none] at near
      exact no₁ (by simpa using near)
  | @escaped w rest _ ih =>
    have none : indent (92 :: w :: rest ++ 93 :: v ++ next) = 0 := by simp [indent]
    rw [none] at near
    simp at near

/-- A token below the start of a label holds the rest of the label from the start of a line. -/
theorem body_rest {front label left u : Text} (body : Body label)
    (split : front ++ 91 :: label = left ++ u) (below : front.length < left.length)
    (start : left = [] ∨ left.getLast? = some 10) : Body u := by
  rcases append_eq_append_iff.mp split with ⟨q, eq, tail⟩ | ⟨q, eq, _⟩
  · match q with
    | [] => rw [eq] at below; simp at below
    | w :: q =>
      obtain ⟨rfl, rfl⟩ : 91 = w ∧ label = q ++ u := by simpa using tail
      cases q with
      | nil => exact body
      | cons w q =>
        refine (body_split body ?_).2
        rcases start with none | lf
        · rw [none] at eq; simp at eq
        · rw [eq] at lf; simpa [getLast?_append] using lf
  · rw [eq, length_append] at below; omega

/-- What `marks` says at the end of a label. -/
theorem marks_end {p r : Text} (h : marks (p ++ 93 :: 58 :: r) p.length = false)
    (opened : 91 ∈ p) (possible : LabelEnd.endsLabel p = true) : Cut.dead r = true := by
  unfold Cut.marks at h
  rw [getElem?_append_right (Nat.le_refl _), getElem?_append_right (Nat.le_succ _), take_left,
    show (p ++ 93 :: 58 :: r).drop (p.length + 2) = r by rw [← drop_drop, drop_left]; rfl] at h
  simpa [opened, possible] using h

/-- A label that starts at `b` defines nothing, if the token there is no definition. `t` holds
the start of the label, and `above` is the text before `b`. -/
theorem undefined_of_settled {fenced : Token → Nat} {left above b X : Text} {t : Token} {ts : List Token}
    (whole : left ++ t.raw ++ raws Token.raw ts = above ++ b)
    (start : above = [] ∨ above.getLast? = some 10) (inside : left.length ≤ above.length)
    (covers : ∀ n c, b = spaces n ++ 91 :: c → above.length + n < left.length + t.raw.length)
    (kind : t.kind ≠ .fence ∧ t.kind ≠ .code ∧ ∀ ordered, t.kind ≠ .list ordered)
    (plain : t.isDefinition = false)
    (places : ∀ ts₀ t' ts₁, t :: ts = ts₀ ++ t' :: ts₁ →
      Placed (left ++ raws Token.raw ts₀) t' (raws Token.raw ts₁ ++ X))
    (h : settled Token.kind Token.raw Token.isDefinition fenced left (t :: ts) X = true) :
    Undefined X b where
  dead n label r near split body := by
    have covers := covers n _ split
    -- All rules lead to `marks`, and a label does end here.
    have final {left' raw' next' : Text} {u v : Text} (front : above ++ spaces n ++ 91 :: label = left' ++ u)
        (raw : raw' = u ++ 93 :: 58 :: v) (rest : r ++ X = v ++ next')
        (marks : ∀ i, i < raw'.length → marks (left' ++ raw' ++ next') (left'.length + i) = false) :
        Cut.dead (r ++ X) = true := by
      have src : left' ++ raw' ++ next' = (above ++ spaces n ++ 91 :: label) ++ 93 :: 58 :: (r ++ X) := by
        rw [front, raw, rest]; simp
      have here := marks u.length (by rw [raw, length_append, length_cons]; omega)
      have place : left'.length + u.length = (above ++ spaces n ++ 91 :: label).length := by
        rw [front, length_append]
      have possible : LabelEnd.endsLabel (above ++ spaces n ++ 91 :: label) = true := by
        refine LabelEnd.ends_complete _ (.inr ⟨above, spaces n, label, start, fun u m => ?_, body, by simp⟩)
        rw [eq_of_mem_replicate m]; decide
      rw [src, place] at here
      exact marks_end here (by simp) possible
    have all : left ++ raws Token.raw (t :: ts) ++ X =
        (above ++ spaces n ++ 91 :: label) ++ 93 :: 58 :: (r ++ X) := by
      rw [raws_first, ← append_assoc, whole, split]; simp
    have low : left.length ≤ (above ++ spaces n ++ 91 :: label).length := by
      simp only [length_append]; omega
    have high : (above ++ spaces n ++ 91 :: label).length - left.length < (raws Token.raw (t :: ts)).length := by
      have one := congrArg length whole
      have two := congrArg length split
      rw [raws_first]
      simp only [length_append, length_cons] at one two ⊢
      omega
    obtain ⟨ts₀, t', ts₁, tokens, from', to', clause⟩ := settled_at h high
    generalize size : (above ++ spaces n ++ 91 :: label).length = m at low high from' to'
    have place := places ts₀ t' ts₁ tokens
    have parts := marker_inside (left := left ++ raws Token.raw ts₀) (raw := t'.raw)
      (next := raws Token.raw ts₁ ++ X) (front := above ++ spaces n ++ 91 :: label) (rest := r ++ X)
      place.close (by rw [← all, tokens]; simp [raws]) (by rw [length_append, size]; omega)
      (by rw [size, length_append]; omega)
    obtain ⟨u, v, raw, front, rest⟩ := parts
    -- Any other rule is about a token below the one in which the label starts.
    have later (other : t' ≠ t ∧ t'.info ≠ .space) : Body u := by
      refine body_rest body front ?_ (place.start.resolve_left fun h => other.2 h.1)
      cases ts₀ with
      | nil => exact (other.1 (cons.inj tokens).1.symm).elim
      | cons t₀ ts₀ =>
        obtain ⟨rfl, _⟩ := cons.inj tokens
        rw [raws_first]
        simp only [length_append, length_replicate, spaces] at covers ⊢
        omega
    rcases clause with quiet | ⟨isLocal, code⟩ | ⟨defines, _⟩ | ⟨_, marks⟩
    · rw [raw] at quiet; exact (not_quiet u v quiet).elim
    · refine (body_unsafe (later ⟨?_, fun space => ?_⟩) (by
        rw [← raw]; exact CodeLabels.local_markers _ isLocal)).elim
      · rintro rfl
        rcases code with h | h | ⟨ordered, h⟩
        · exact kind.1 h
        · exact kind.2.1 h
        · exact kind.2.2 ordered h
      · rcases code with h | h | ⟨ordered, h⟩ <;> simp [Token.kind, space, Info.kind] at h
    · refine (body_opener (v := 58 :: v) (next := raws Token.raw ts₁ ++ X) (later ⟨?_, fun space => ?_⟩)
        ?_).elim
      · rintro rfl
        rw [plain] at defines; contradiction
      · simp [Token.isDefinition, space] at defines
      · have := (place.opener defines).2
        rwa [raw] at this
    · exact final front raw rest marks

end

end Incremental.Marked
