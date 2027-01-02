import Incremental.Marked.Took

/-!
# The steps to a cut

`run` is a list of steps, and each one reads some units of the text. If the raws of
the first tokens end at a place, then a step ends there too. So we can talk about the
steps before a cut, whatever follows it.
-/
namespace Incremental.Marked
open List

def rawOf (last : Option Token) : Text := last.elim [] Token.raw

section
variable (unicode : Unicode) (lexer : Lexer) (context : Context)

/-- These steps read the text `a`, if `Z` follows it. -/
def Reads (Z : Text) : Option Token → List Step → Text → Prop
  | _, [], a => a = []
  | last, s :: steps, a => a ≠ [] ∧ step unicode lexer context last (a ++ Z) = some s ∧
      s.size ≤ a.length ∧ Reads Z (some s.token) steps (a.drop s.size)
end

/-- The token before the next step. -/
def final : Option Token → List Step → Option Token
  | last, [] => last
  | _, s :: steps => final (some s.token) steps

/-- The tokens that are complete before this one. -/
def before : Option Token → List Step → List Token
  | _, [] => []
  | last, s :: steps => (if s.amends then [] else last.toList) ++ before (some s.token) steps

/-- All tokens of some steps and the one before them. -/
def made (last : Option Token) (steps : List Step) : List Token :=
  before last steps ++ (final last steps).toList

def defined (steps : List Step) : Links := (steps.map Step.defs).flatten

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context}

theorem step_some {last : Option Token} {src : Text} (more : src ≠ []) :
    ∃ s, step unicode lexer context last src = some s := by
  cases h : step unicode lexer context last src with
  | some s => exact ⟨s, rfl⟩
  | none =>
    exfalso
    simp only [step, HOrElse.hOrElse, OrElse.orElse, Option.orElse_eq_or, Option.or_eq_none_iff] at h
    obtain ⟨noSpace, -, -, -, -, -, -, -, -, -, -, -, noText⟩ := h
    have some := line_ne (space_nil (spaceStep_none noSpace) more)
    unfold textStep at noText
    dsimp only at noText
    split at noText
    · rename_i none; exact some (by simpa using none)
    · split at noText
      · split at noText <;> contradiction
      · contradiction

theorem run_takes {last : Option Token} {src : Text} {s : Step} (more : src ≠ [])
    (h : step unicode lexer context last src = some s) :
    run unicode lexer context last src =
      ((if s.amends then [] else last.toList) ++ (run unicode lexer context (some s.token) (src.drop s.size)).1,
        s.defs ++ (run unicode lexer context (some s.token) (src.drop s.size)).2) := by
  have pos := (step_takes more h).pos
  rw [run]
  simp only [more, ↓reduceDIte, h, show s.size - 1 + 1 = s.size by omega]
  cases s.amends <;> rfl

theorem run_step {last : Option Token} {src : Text} {s : Step} (_ : Ready last src)
    (more : src ≠ []) (h : step unicode lexer context last src = some s) :
    run unicode lexer context last src =
      ((if s.amends then [] else last.toList) ++ (run unicode lexer context (some s.token) (src.drop s.size)).1,
        s.defs ++ (run unicode lexer context (some s.token) (src.drop s.size)).2) := run_takes more h

theorem run_nil (last : Option Token) : run unicode lexer context last [] = (last.toList, []) := by
  rw [run]; rfl

/-- After a step the next one can start. -/
theorem Took.ready {last : Option Token} {src : Text} {s : Step} (took : Took last src s) :
    Ready (some s.token) (src.drop s.size) := by
  intro t h
  cases h
  exact took.ended

theorem Took.rawOf {last : Option Token} {src : Text} {s : Step} (took : Took last src s) :
    s.token.raw = (if s.amends then Marked.rawOf last else []) ++ src.take s.size := by
  cases h : s.amends with
  | false => simpa using took.raw h
  | true =>
    obtain ⟨t, rfl, raw, _⟩ := took.amended h
    simpa [Marked.rawOf] using raw

/-- The raws of all tokens are the text. -/
theorem run_raws {last : Option Token} {src : Text} (ready : Ready last src) :
    ((run unicode lexer context last src).1.map Token.raw).flatten = rawOf last ++ src := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src with
  | ind n ih =>
    by_cases more : src = []
    · subst more
      rw [run_nil]
      cases last <;> simp [rawOf]
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context)
        (last := last) more
      have took := step_took ready more h
      have pos := took.pos
      have fits := took.fits
      rw [run_step ready more h, map_append, flatten_append,
        ih _ (by rw [length_drop]; omega) took.ready rfl]
      have raw := took.rawOf
      simp only [rawOf, Option.elim] at raw ⊢
      rw [raw]
      cases s.amends with
      | false => cases last <;> simp
      | true => cases last <;> simp

/-- The last token stays the first one of what comes, maybe with more text. -/
theorem run_first {t : Token} {src : Text} (ready : Ready (some t) src) :
    ∃ t' more, (run unicode lexer context (some t) src).1 = t' :: more ∧ t.raw <+: t'.raw ∧
      t'.kind = t.kind ∧ t'.isDefinition = t.isDefinition := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing t src with
  | ind n ih =>
    by_cases more : src = []
    · subst more
      rw [run_nil]
      exact ⟨t, [], rfl, prefix_rfl, rfl, rfl⟩
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context)
        (last := some t) more
      have took := step_took ready more h
      have pos := took.pos
      have fits := took.fits
      rw [run_step ready more h]
      cases amends : s.amends with
      | false => exact ⟨t, _, rfl, prefix_rfl, rfl, rfl⟩
      | true =>
        obtain ⟨u, same, raw, kind, defines⟩ := took.amended amends
        cases same
        obtain ⟨t', rest, eq, pre, k, d⟩ := ih _ (by rw [length_drop]; omega) took.ready rfl
        refine ⟨t', rest, by simpa using eq, ?_, k.trans kind, d.trans defines⟩
        exact (raw ▸ prefix_append _ _ : t.raw <+: s.token.raw).trans pre

theorem made_cons (last : Option Token) (s : Step) (steps : List Step) :
    made last (s :: steps) = (if s.amends then [] else last.toList) ++ made (some s.token) steps := by
  simp [made, before, final]

/-- All later tokens depend only on the last one and on what follows. -/
theorem run_reads {Z : Text} {last : Option Token} {steps : List Step} {a : Text}
    (ready : Ready last (a ++ Z)) (reads : Reads unicode lexer context Z last steps a) :
    run unicode lexer context last (a ++ Z) =
      (before last steps ++ (run unicode lexer context (final last steps) Z).1,
        defined steps ++ (run unicode lexer context (final last steps) Z).2) ∧
    Ready (final last steps) Z := by
  induction steps generalizing last a with
  | nil =>
    obtain rfl : a = [] := reads
    exact ⟨by simp [before, final, defined], ready⟩
  | cons s steps ih =>
    obtain ⟨more, h, fits, reads⟩ := reads
    have took := step_took ready (by simp [more]) h
    have left : (a ++ Z).drop s.size = a.drop s.size ++ Z := drop_append_of_le_length fits
    have next := took.ready
    rw [left] at next
    obtain ⟨eq, ends⟩ := ih next reads
    refine ⟨?_, ends⟩
    rw [run_step ready (by simp [more]) h, left, eq]
    simp [before, final, defined]

theorem run_full {last : Option Token} {src : Text} (ready : Ready last src)
    (full : ∀ t, last = some t → t.raw ≠ []) :
    ∀ t ∈ (run unicode lexer context last src).1, t.raw ≠ [] := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src with
  | ind n ih =>
    have old : ∀ t ∈ last.toList, t.raw ≠ [] := fun t h => full t (by simpa using h)
    by_cases more : src = []
    · subst more; rw [run_nil]; exact old
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context)
        (last := last) more
      have took := step_took ready more h
      have pos := took.pos
      have fits := took.fits
      have here : s.token.raw ≠ [] := by
        intro none
        have := congrArg length took.rawOf
        rw [none] at this
        simp only [length_nil, length_append, length_take] at this
        omega
      rw [run_step ready more h]
      intro t member
      rcases mem_append.mp member with h | h
      · split at h
        · simp at h
        · exact old t h
      · exact ih _ (by rw [length_drop]; omega) took.ready (fun t h => by cases h; exact here) rfl t h

theorem raws_nil {tokens : List Token} (full : ∀ t ∈ tokens, t.raw ≠ [])
    (none : (tokens.map Token.raw).flatten = []) : tokens = [] := by
  cases tokens with
  | nil => rfl
  | cons t tokens =>
    simp only [map_cons, flatten_cons, append_eq_nil_iff] at none
    exact (full t (by simp) none.1).elim

/-- If the raws of the first tokens end at a place, a step ends there. -/
theorem reads_cut {X : Text} {last : Option Token} {a : Text} (ready : Ready last (a ++ X))
    (full : ∀ t, last = some t → t.raw ≠ []) {ts rs : List Token}
    (eq : (run unicode lexer context last (a ++ X)).1 = ts ++ rs)
    (raws : (ts.map Token.raw).flatten = rawOf last ++ a) :
    ∃ steps, Reads unicode lexer context X last steps a ∧ made last steps = ts ∧
      (run unicode lexer context (final last steps) X).1 = (final last steps).toList ++ rs := by
  generalize size : a.length = n
  induction n using Nat.strongRecOn generalizing last a ts with
  | ind n ih =>
    have all := run_full (unicode := unicode) (lexer := lexer) (context := context) ready full
    rw [eq] at all
    by_cases more : a = []
    · subst more
      rw [append_nil] at raws
      rw [nil_append] at eq ready
      refine ⟨[], rfl, ?_⟩
      simp only [made, before, final, nil_append]
      cases last with
      | none =>
        obtain rfl := raws_nil (fun t h => all t (by simp [h])) raws
        exact ⟨rfl, eq⟩
      | some t =>
        have some := full t rfl
        simp only [rawOf, Option.elim] at raws
        by_cases last : X = []
        · subst last
          rw [run_nil] at eq ⊢
          cases ts with
          | nil => simp at raws; exact (some raws).elim
          | cons u ts =>
            simp only [Option.toList, cons_append, cons.injEq, nil_eq, append_eq_nil_iff] at eq
            obtain ⟨rfl, rfl, rfl⟩ := eq
            exact ⟨rfl, rfl⟩
        · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context)
            (last := Option.some t) last
          have took := step_took ready last h
          rw [run_step ready last h] at eq ⊢
          cases ts with
          | nil => simp at raws; exact (some raws).elim
          | cons u ts =>
            cases amends : s.amends with
            | true =>
              exfalso
              obtain ⟨t', rest, first, pre, _⟩ := run_first (unicode := unicode) (lexer := lexer)
                (context := context) took.ready
              rw [amends, first] at eq
              simp only [↓reduceIte, nil_append, cons_append, cons.injEq] at eq
              obtain ⟨rfl, -⟩ := eq
              have := congrArg length raws
              have := pre.length_le
              have := congrArg length took.rawOf
              have := took.pos
              have := took.fits
              simp only [amends, ↓reduceIte, rawOf, Option.elim, map_cons, flatten_cons, length_append,
                length_take] at *
              omega
            | false =>
              rw [amends] at eq
              simp only [Bool.false_eq_true, ↓reduceIte, Option.toList, cons_append, cons.injEq] at eq
              obtain ⟨rfl, eq⟩ := eq
              have : ts = [] := raws_nil (fun t h => all t (by simp [h])) (by simpa using raws)
              subst this
              exact ⟨rfl, by simpa using eq⟩
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context)
        (last := last) (src := a ++ X) (by simp [more])
      have took := step_took ready (by simp [more]) h
      have pos := took.pos
      obtain ⟨t', rest, first, pre, _⟩ := run_first (unicode := unicode) (lexer := lexer)
        (context := context) took.ready
      have raw := took.rawOf
      rw [run_step ready (by simp [more]) h] at eq
      -- The tokens without the one that is complete now.
      obtain ⟨ts', split, later⟩ : ∃ ts', ts = (if s.amends then [] else last.toList) ++ ts' ∧
          (run unicode lexer context (some s.token) ((a ++ X).drop s.size)).1 = ts' ++ rs := by
        cases amends : s.amends with
        | true => exact ⟨ts, rfl, by simpa [amends] using eq⟩
        | false =>
          simp only [amends, Bool.false_eq_true, ↓reduceIte] at eq ⊢
          cases last with
          | none => exact ⟨ts, rfl, by simpa using eq⟩
          | some t =>
            cases ts with
            | nil =>
              have := congrArg length raws
              have := length_pos_iff.mpr (full t rfl)
              simp [rawOf] at *; omega
            | cons u ts =>
              simp only [Option.toList, cons_append, nil_append, cons.injEq] at eq
              exact ⟨ts, by simp [eq.1], eq.2⟩
      have left : (ts'.map Token.raw).flatten = (if s.amends then rawOf last else []) ++ a := by
        rw [split] at raws
        cases amends : s.amends with
        | true => simpa [amends] using raws
        | false =>
          cases last with
          | none => simpa [amends, rawOf] using raws
          | some t => simpa [amends, rawOf] using raws
      have short : s.size ≤ a.length := by
        cases ts' with
        | nil =>
          have := congrArg length left
          have := length_pos_iff.mpr more
          simp at *; omega
        | cons u ts' =>
          rw [first] at later
          simp only [cons_append, cons.injEq] at later
          obtain ⟨rfl, -⟩ := later
          have := congrArg length left
          have := pre.length_le
          have := congrArg length raw
          have := took.fits
          simp only [map_cons, flatten_cons, length_append, length_take] at *
          omega
      have rest : (a ++ X).drop s.size = a.drop s.size ++ X := drop_append_of_le_length short
      have ready' := took.ready
      rw [rest] at later ready'
      obtain ⟨steps, reads, made', ends⟩ := ih _ (by rw [length_drop]; omega) ready'
        (fun t h => by
          cases h
          intro none
          have := congrArg length raw
          have := took.fits
          rw [none] at *
          simp only [length_nil, length_append, length_take] at *
          omega) later (by
          rw [left]
          simp only [rawOf, Option.elim]
          rw [raw, append_assoc]
          congr 1
          rw [take_append_of_le_length short, take_append_drop]) rfl
      exact ⟨s :: steps, ⟨more, h, short, reads⟩, by rw [made_cons, made', split], ends⟩

/-- Every token comes from a step that starts at its first unit. Or it is the last token
from before the text. -/
theorem run_opens {last : Option Token} {src : Text} (ready : Ready last src) {ts₀ ts₁ : List Token}
    {t : Token} (split : (run unicode lexer context last src).1 = ts₀ ++ t :: ts₁) :
    (ts₀ = [] ∧ ∃ t₀, last = some t₀ ∧ t₀.raw <+: t.raw ∧ t.kind = t₀.kind ∧
      t.isDefinition = t₀.isDefinition) ∨
    ∃ last' s, step unicode lexer context last' (t.raw ++ (ts₁.map Token.raw).flatten) = some s ∧
      s.amends = false ∧ s.token.raw <+: t.raw ∧ t.kind = s.token.kind ∧
      t.isDefinition = s.token.isDefinition := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src ts₀ with
  | ind n ih =>
    by_cases more : src = []
    · subst more
      rw [run_nil] at split
      cases last with
      | none => simp at split
      | some t₀ =>
        cases ts₀ with
        | nil =>
          obtain ⟨rfl, _⟩ : t₀ = t ∧ _ := by simpa using split
          exact .inl ⟨rfl, _, rfl, prefix_rfl, rfl, rfl⟩
        | cons => simp at split
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context)
        (last := last) more
      have took := step_took ready more h
      have pos := took.pos
      have fits := took.fits
      have less : (src.drop s.size).length < n := by rw [length_drop]; omega
      rw [run_step ready more h] at split
      cases amends : s.amends with
      | true =>
        obtain ⟨u, rfl, raw, kind, defines⟩ := took.amended amends
        rw [amends] at split
        refine (ih _ less took.ready (by simpa using split) rfl).imp_left ?_
        rintro ⟨first, t₀, same, pre, k, d⟩
        cases same
        exact ⟨first, u, rfl, (raw ▸ prefix_append _ _ : u.raw <+: s.token.raw).trans pre,
          k.trans kind, d.trans defines⟩
      | false =>
        have raw := took.raw amends
        -- The tokens from this step on.
        have later {ts₀ : List Token} (split : (run unicode lexer context (some s.token)
            (src.drop s.size)).1 = ts₀ ++ t :: ts₁) :
            ∃ last' s, step unicode lexer context last' (t.raw ++ (ts₁.map Token.raw).flatten) = some s ∧
              s.amends = false ∧ s.token.raw <+: t.raw ∧ t.kind = s.token.kind ∧
              t.isDefinition = s.token.isDefinition := by
          rcases ih _ less took.ready split rfl with ⟨rfl, t₀, same, pre, k, d⟩ | found
          · cases same
            refine ⟨last, s, ?_, amends, pre, k, d⟩
            have whole := run_raws (unicode := unicode) (lexer := lexer) (context := context) took.ready
            rw [split] at whole
            simp only [nil_append, map_cons, flatten_cons, rawOf, Option.elim] at whole
            rw [whole, raw, take_append_drop]
            exact h
          · exact found
        rw [amends] at split
        cases last with
        | none => exact .inr (later (by simpa using split))
        | some t₀ =>
          cases ts₀ with
          | nil =>
            obtain ⟨rfl, _⟩ : t₀ = t ∧ _ := by simpa using split
            exact .inl ⟨rfl, _, rfl, prefix_rfl, rfl, rfl⟩
          | cons u ts₀ =>
            obtain ⟨_, rest⟩ : t₀ = u ∧ _ := by simpa using split
            exact .inr (later rest)

end

end Incremental.Marked
