import Incremental.Marked.Nested
import Incremental.Marked.Parse

/-!
# Enough levels

The lexer for what is inside of a container is one level below. A text inside of another one
has fewer visible units, so more levels than visible units change nothing. And a text without
`]:` or without `[` has no definitions, on any level.
-/
namespace Incremental.Marked
open List
open Cut (Quiet raws)

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token} {src : Text}

/-- A space token holds white space, and it only goes into another one. -/
theorem step_pale {s : Step} (more : src ≠ []) (h : step unicode lexer context last src = some s)
    (isSpace : s.token.info = .space) :
    (∀ u ∈ src.take s.size, blankUnit u = true) ∧
      (s.amends = true → ∃ t, last = some t ∧ t.info = .space) := by
  have kind : s.token.kind = .other := by simp [Token.kind, isSpace, Info.kind]
  have no {P : Prop} {k : Cut.Kind} (eq : s.token.kind = k) (other : k ≠ .other) : P :=
    (other (eq.symm.trans kind)).elim
  have takes := step_takes more h
  rcases step_rule h with h | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, ⟨_, k⟩, _⟩ |
    ⟨h, _, _⟩ | h | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩
  · have pre := prefix_iff_eq_take.mp (space_prefix src)
    unfold spaceStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h
        · rename_i one
          cases h
          refine ⟨fun u member => space_units src u ?_, fun _ => ⟨_, rfl, isSpace⟩⟩
          have one : (space src).length = 1 := by simpa using one
          rw [pre, one]; exact member
        · cases h
          exact ⟨fun u member => space_units src u (by rw [pre]; exact member), fun h => by simp [single] at h⟩
      · cases h
        exact ⟨fun u member => space_units src u (by rw [pre]; exact member), fun h => by simp [single] at h⟩
  · exact no k (by simp)
  · exact no k (by simp)
  · exact no k (by simp)
  · exact no k (by simp)
  · exact no k (by simp)
  · exact no k (by simp)
  · simp only [htmlStep, Option.bind_eq_some_iff] at h
    obtain ⟨_, _, h⟩ := h
    split at h
    · contradiction
    · cases h; simp [single, Token.info] at isSpace
  · obtain ⟨d, _, _, ⟨_, defines, _⟩ | ⟨amends, t, here, prose⟩⟩ := definitionStep_some h
    · simp [Token.isDefinition, isSpace] at defines
    · obtain ⟨t', _, same, _, _, k, _⟩ := takes.amended amends
      obtain rfl : t = t' := Option.some.inj (here.symm.trans same)
      rcases prose with prose | prose
      · exact no (k.trans (paragraph_kind prose)) (by simp)
      · exact no (k.trans (text_kind prose)) (by simp)
  · exact no k (by simp)
  · exact no k (by simp)
  · exact no k (by simp)
  · exact no k (by simp)

/-- The tokens hold the text and the token before it. No `]:` arises between two lines. -/
theorem run_keeps (unicode : Unicode) (lexer : Lexer) (context : Context) (last : Option Token) (src : Text) :
    weight (raws Token.raw (run unicode lexer context last src).1) = weight (rawOf last) + weight src ∧
    (∀ k, Inert k (rawOf last) → Inert k src → ∀ t ∈ (run unicode lexer context last src).1, Inert k t.raw) ∧
    ((∀ l, last = some l → Pale l) → ∀ t ∈ (run unicode lexer context last src).1, Pale t) := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src with
  | ind n ih =>
    by_cases more : src = []
    · subst more
      rw [run_nil]
      cases last with
      | none => simp [raws, rawOf]
      | some l => exact ⟨by simp [raws, rawOf], fun _ q _ t h => by simpa [rawOf, mem_singleton.mp h] using q,
          fun all t h => all t (by simpa [eq_comm] using h)⟩
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := lexer) (context := context) (last := last) more
      have takes := step_takes more h
      have pos := takes.pos
      have fits := takes.fits
      obtain ⟨light, inert, pale⟩ := ih _ (by rw [length_drop]; omega) (some s.token) (src.drop s.size) rfl
      have whole := congrArg weight (take_append_drop s.size src)
      rw [weight_append] at whole
      rw [run_takes more h]
      have first : weight (rawOf (some s.token)) = (if s.amends then weight (rawOf last) else 0) +
          weight (src.take s.size) ∧ (∀ k, Inert k (rawOf last) → Inert k src → Inert k s.token.raw) ∧
          ((∀ l, last = some l → Pale l) → Pale s.token) := by
        have part {k : Bool} (q : Inert k src) : Inert k (src.take s.size) := inert_sub q (take_prefix _ _).isInfix
        cases amends : s.amends with
        | false =>
          have raw := takes.raw amends
          refine ⟨by simp [rawOf, raw], fun _ _ q => raw ▸ part q, fun _ isSpace => ?_⟩
          rw [raw]; exact (step_pale more h isSpace).1
        | true =>
          obtain ⟨t, gap, rfl, raw, apart, _⟩ := takes.amended amends
          refine ⟨?_, fun _ q q' => ?_, fun all isSpace => ?_⟩
          · have none : weight gap = 0 := by
              rcases apart with ⟨rfl, _⟩ | ⟨rfl, _⟩ <;> simp
            simp only [rawOf, Option.elim, raw, weight_append, ↓reduceIte, none]; omega
          · rw [raw]
            simp only [rawOf, Option.elim] at q
            rcases apart with ⟨rfl, lf | first⟩ | ⟨rfl, _⟩
            · rw [append_nil]; exact inert_join q (part q') (.inl (by rw [lf]; simp))
            · rw [append_nil]
              refine inert_join q (part q') (.inr fun colon => ?_)
              cases src with
              | nil => contradiction
              | cons u src =>
                rw [head?_take, ite_eq_right (by omega)] at colon
                simp only [head?_cons, Option.any_some, Option.some.injEq] at first colon
                rw [colon] at first; revert first; decide
            · rw [append_assoc]; exact inert_lf q (part q')
          · obtain ⟨pads, same⟩ := step_pale more h isSpace
            obtain ⟨t', same, isSpace'⟩ := same amends
            obtain rfl : t = t' := Option.some.inj same
            intro u member
            rw [raw] at member
            simp only [mem_append] at member
            rcases member with (member | member) | member
            · exact all t rfl isSpace' u member
            · rcases apart with ⟨rfl, _⟩ | ⟨rfl, _⟩
              · simp at member
              · rw [mem_singleton.mp member]; decide
            · exact pads u member
      obtain ⟨one, two, three⟩ := first
      refine ⟨?_, fun k q q' t member => ?_, fun all t member => ?_⟩
      · rw [raws_append, weight_append, light, one]
        cases s.amends with
        | false => simp only [Bool.false_eq_true, ↓reduceIte, raws_last]; omega
        | true => simp only [↓reduceIte, raws, map_nil, flatten_nil, weight_nil]; omega
      · rcases mem_append.mp member with member | member
        · cases last with
          | none => simp at member
          | some l =>
            obtain rfl : t = l := by cases s.amends <;> simp_all
            exact q
        · exact inert k (two k q q') (inert_sub q' (drop_suffix _ _).isInfix) t member
      · rcases mem_append.mp member with member | member
        · cases last with
          | none => simp at member
          | some l =>
            obtain rfl : t = l := by cases s.amends <;> simp_all
            exact all t rfl
        · exact pale (fun l eq => by cases eq; exact three all) t member

end

/-! ## The levels -/

theorem raws_dropLast (tokens : List Token) :
    weight (raws Token.raw tokens.dropLast) + weight (rawOf tokens.getLast?) = weight (raws Token.raw tokens) := by
  cases last : tokens.getLast? with
  | none => rw [getLast?_eq_none_iff.mp last]; rfl
  | some t => exact raws_split last

theorem level_good (unicode : Unicode) (n : Nat) : Good (level unicode n) := by
  have last {P : Token → Prop} {tokens : List Token} (all : ∀ t ∈ tokens, P t) (l : Token)
      (h : tokens.getLast? = some l) : P l := all l (mem_of_getLast? h)
  cases n with
  | zero =>
    exact ⟨fun _ _ _ => Nat.le_add_right _ _, fun _ _ _ _ all _ => all, fun _ _ _ all => all,
      fun _ _ _ _ _ h => by simp [level] at h, fun _ _ _ _ h => by simp [level] at h⟩
  | succ n =>
    refine ⟨fun context tokens text => ?_, fun k context tokens text all q t member => ?_,
      fun context tokens text all t member => ?_, fun context last text t defs h => ?_,
      fun context text t defs h => ?_⟩
    · have := (run_keeps unicode (level unicode n) context tokens.getLast? text).1
      have := raws_dropLast tokens
      simp only [level, raws_append, weight_append]; omega
    · simp only [level, mem_append] at member
      rcases member with member | member
      · exact all t (dropLast_subset _ member)
      · refine (run_keeps unicode (level unicode n) context tokens.getLast? text).2.1 k ?_ q t member
        cases h : tokens.getLast? with
        | none => exact inert_nil
        | some l => exact last all l h
    · simp only [level, mem_append] at member
      rcases member with member | member
      · exact all t (dropLast_subset _ member)
      · exact (run_keeps unicode (level unicode n) context tokens.getLast? text).2.2 (last all) t member
    · simp only [level] at h
      obtain ⟨_, after, _, raw⟩ := listToken_raw h
      obtain ⟨_, _, info⟩ := list_info h
      exact ⟨by rw [raw]; exact (trimEnd_prefix _ _).trans (take_prefix _ _),
        fun isSpace => by rw [isSpace] at info; contradiction⟩
    · simp only [level] at h
      obtain ⟨_, _, info⟩ := quote_info h
      exact ⟨(quoteToken_raw h).2.1, fun isSpace => by rw [isSpace] at info; contradiction⟩

section
variable {unicode : Unicode} {L L' : Lexer} {context : Context}

theorem step_alike {src : Text} (good : Good L) (agree : Agree L L' src) (last : Option Token) :
    step unicode L context last src = step unicode L' context last src := by
  simp only [step, quoteStep, listStep, quoteToken_same good agree, listToken_same agree]

/-- The blocks are the same if the two lexers agree about what is inside of them. -/
theorem run_same {src : Text} (good : Good L) (agree : Agree L L' src) (last : Option Token) :
    run unicode L context last src = run unicode L' context last src := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src with
  | ind n ih =>
    by_cases more : src = []
    · subst more; rw [run_nil, run_nil]
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := L) (context := context) (last := last) more
      have takes := step_takes more h
      have pos := takes.pos
      have fits := takes.fits
      rw [run_takes more h, run_takes more ((step_alike good agree last).symm.trans h),
        ih _ (by rw [length_drop]; omega) (agree.part (drop_inner _ _)) (some s.token) rfl]

end

theorem level_ahead (unicode : Unicode) (n : Nat) : (level unicode n).ahead = lexAhead unicode := by
  cases n <;> rfl

theorem level_agree (unicode : Unicode) {n m : Nat} {src : Text} (one : weight src ≤ n) (two : weight src ≤ m) :
    Agree (level unicode n) (level unicode m) src := by
  refine ⟨by rw [level_ahead, level_ahead], ?_⟩
  induction n generalizing m src with
  | zero => exact fun text less => absurd less.1 (by omega)
  | succ n ih =>
    intro text less
    have less := less.1
    obtain ⟨m, rfl⟩ : ∃ m', m = m' + 1 := ⟨m - 1, by omega⟩
    have agree : Agree (level unicode n) (level unicode m) text :=
      ⟨by rw [level_ahead, level_ahead], ih (by omega) (by omega)⟩
    have good := level_good unicode n
    exact ⟨fun context tokens => by simp only [level, run_same good agree],
      fun context last => by simp only [level, listToken_same agree],
      fun context => by simp only [level, quoteToken_same good agree]⟩

/-- If there are as many levels as visible units, more of them make no difference. -/
theorem levels_enough (unicode : Unicode) {n m : Nat} {context : Context} {last : Option Token} {src : Text}
    (one : weight src ≤ n) (two : weight src ≤ m) :
    run unicode (level unicode n) context last src = run unicode (level unicode m) context last src :=
  run_same (level_good unicode n) (level_agree unicode one two) last

/-! ## No definitions -/

/-- The same lexer, which forgets the definitions. -/
def Lexer.forget (L : Lexer) : Lexer where
  run context tokens text := ((L.run context tokens text).1, [])
  list context last text := (L.list context last text).map fun (t, _) => (t, [])
  quote context text := (L.quote context text).map fun (t, _) => (t, [])
  ahead := L.ahead

/-- A text without `]:` or without `[` gives no definitions. -/
structure Mute (L : Lexer) : Prop where
  run : ∀ k context tokens text, Inert k text → (L.run context tokens text).2 = []
  list : ∀ k context last text t defs, Inert k text → L.list context last text = some (t, defs) → defs = []
  quote : ∀ k context text t defs, Inert k text → L.quote context text = some (t, defs) → defs = []

theorem Mute.agree {L : Lexer} (mute : Mute L) {k : Bool} {src : Text} (inert : Inert k src) :
    Agree L L.forget src := by
  refine ⟨rfl, fun text less => ?_⟩
  have inert := less.2 k inert
  refine ⟨fun context tokens => ?_, fun context last => ?_, fun context => ?_⟩
  · simp only [Lexer.forget, ← mute.run k context tokens text inert]
  · simp only [Lexer.forget]
    cases h : L.list context last text with
    | none => rfl
    | some out => obtain ⟨t, defs⟩ := out; rw [mute.list _ _ _ _ _ _ inert h]; rfl
  · simp only [Lexer.forget]
    cases h : L.quote context text with
    | none => rfl
    | some out => obtain ⟨t, defs⟩ := out; rw [mute.quote _ _ _ _ _ inert h]; rfl

section
variable {L : Lexer} {context : Context} {src : Text} {t : Token} {defs : Links}

theorem list_forgets {last : Option Token} (h : listToken L.forget context last src = some (t, defs)) :
    defs = [] := by
  unfold listToken at h
  split at h
  · contradiction
  · obtain ⟨final, _, h⟩ := Option.map_eq_some_iff.mp h
    have h : (listOf _ _ _ _).2 = defs := congrArg Prod.snd h
    rw [← h, listOf, flatten_eq_nil_iff]
    intro l member
    obtain ⟨out, inside, rfl⟩ := mem_map.mp member
    obtain ⟨item, _, rfl⟩ := mem_map.mp inside
    rfl

theorem again_forgets {q : QuoteInput} {s : Quote} {old : Token} {source rows : List Text}
    {result : Option (Token × Links)} (none : s.defs = []) (h : ∀ t defs, result = some (t, defs) → defs = []) :
    (q.again s old source rows result).1.defs = [] := by
  cases result with
  | none => exact none
  | some out =>
    obtain ⟨t, defs⟩ := out
    show s.defs ++ defs = []
    rw [none, h t defs rfl]; rfl

theorem after_forgets {q : QuoteInput} {s : Quote} {size offset : Nat} {rows : List Text} {tokens : List Token}
    (none : s.defs = []) : (q.after s size offset rows (tokens, [])).1.defs = [] := by
  unfold QuoteInput.after
  dsimp only
  repeat' split
  all_goals simp [none]

theorem quoteStep_forgets {q : QuoteInput} {s : Quote} (none : s.defs = []) :
    (q.step L.forget s).1.defs = [] := by
  unfold QuoteInput.step QuoteInput.chunk
  dsimp only
  generalize (if s.replay.isSome = true then (q.lines.drop s.start).length
    else chunkSize (q.lines.drop s.start)) = size
  generalize (q.lines.drop s.start).take size = source
  generalize (if (q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote) = true
      then expandQuoteTabs [] 0 source else source) = given
  obtain ⟨_, inside, columns, eq⟩ := stripAll_rest q true source given s.offset s
  generalize q.stripAll true source given s.offset s = out at eq ⊢
  obtain ⟨rows, offset, s'⟩ := out
  dsimp only at eq ⊢
  have none' : s'.defs = [] := by rw [eq]; exact none
  split
  · rename_i old _
    refine again_forgets none' fun t defs h => ?_
    split at h
    · obtain ⟨_, _, h⟩ := Option.map_eq_some_iff.mp h
      exact (Prod.mk.inj h).2.symm
    · obtain ⟨_, _, h⟩ := Option.map_eq_some_iff.mp h
      exact (Prod.mk.inj h).2.symm
  · exact after_forgets none'

theorem quote_forgets (h : quoteToken L.forget context src = some (t, defs)) : defs = [] := by
  unfold quoteToken at h
  dsimp only at h
  split at h
  · contradiction
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    rw [← h.2]
    have loop (q : QuoteInput) (n : Nat) (s : Quote) (none : s.defs = []) : (q.loop L.forget n s).defs = [] := by
      induction n generalizing s with
      | zero => exact none
      | succ n ih =>
        unfold QuoteInput.loop
        dsimp only
        split
        · exact ih _ (quoteStep_forgets none)
        · exact quoteStep_forgets none
    exact loop _ _ {} rfl

end

theorem step_mute {unicode : Unicode} {L : Lexer} {context : Context} {last : Option Token} {src : Text}
    {s : Step} {k : Bool} (good : Good L) (mute : Mute L) (inert : Inert k src)
    (h : step unicode L context last src = some s) : s.defs = [] := by
  rcases step_rule h with h | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | h | ⟨h, _⟩ |
    ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩
  · unfold spaceStep at h
    dsimp only at h
    repeat' split at h
    all_goals first | contradiction | (cases h; rfl)
  · unfold codeStep at h
    split at h
    · contradiction
    · cases h; rfl
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; rfl
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; rfl
  · unfold hrStep at h
    split at h
    · cases h; rfl
    · contradiction
  · obtain ⟨⟨t, defs⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    rw [quoteToken_same good (mute.agree inert)] at found
    exact quote_forgets found
  · obtain ⟨⟨t, defs⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    rw [listToken_same (mute.agree inert)] at found
    exact list_forgets found
  · obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
    dsimp only at h
    split at h
    · contradiction
    · cases h; rfl
  · exfalso
    obtain ⟨d, found, _⟩ := definitionStep_some h
    obtain ⟨_, _, left, _, whole, _⟩ := definition_raw found
    obtain ⟨p, r, raw⟩ := definition_own found
    cases k with
    | true => exact inert ⟨p, r ++ left, by rw [whole, raw]; simp⟩
    | false =>
      obtain ⟨_, _, _, _, _, opens, _⟩ := definition_parts found
      exact inert (by rw [opens]; simp)
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; rfl
  · obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
    dsimp only at h
    split at h
    · contradiction
    · cases h; rfl
  · unfold paragraphStep at h
    dsimp only at h
    repeat' split at h
    all_goals first | contradiction | (cases h; rfl)
  · unfold textStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h <;> (cases h; rfl)
      · cases h; rfl

theorem run_mute {unicode : Unicode} {L : Lexer} (good : Good L) (mute : Mute L) (context : Context)
    (last : Option Token) {k : Bool} {src : Text} (inert : Inert k src) : (run unicode L context last src).2 = [] := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src with
  | ind n ih =>
    by_cases more : src = []
    · subst more; rw [run_nil]
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := L) (context := context) (last := last) more
      have takes := step_takes more h
      have pos := takes.pos
      have fits := takes.fits
      have none : s.defs = [] := step_mute good mute inert h
      rw [run_takes more h, none, nil_append]
      exact ih _ (by rw [length_drop]; omega) (some s.token) (inert_sub inert (drop_suffix _ _).isInfix) rfl

theorem level_mute (unicode : Unicode) (n : Nat) : Mute (level unicode n) := by
  induction n with
  | zero => exact ⟨fun _ _ _ _ _ => rfl, fun _ _ _ _ _ _ _ h => by simp [level] at h,
      fun _ _ _ _ _ _ h => by simp [level] at h⟩
  | succ n ih =>
    have good := level_good unicode n
    refine ⟨fun k context tokens text inert => run_mute good ih context _ inert,
      fun k context last text t defs inert h => ?_, fun k context text t defs inert h => ?_⟩
    · simp only [level, listToken_same (ih.agree inert)] at h
      exact list_forgets h
    · simp only [level, quoteToken_same good (ih.agree inert)] at h
      exact quote_forgets h

/-- A definition needs a `[` and a `]:`. -/
theorem definitions_inert (context : Context) (unicode : Unicode) {k : Bool} {src : Text} (inert : Inert k src) :
    definitions context unicode src = [] :=
  run_mute (level_good ..) (level_mute ..) _ _ inert

theorem definitions_quiet (context : Context) (unicode : Unicode) (src : Text) (quiet : Quiet src) :
    definitions context unicode src = [] :=
  definitions_inert context unicode (k := true) quiet

end Incremental.Marked
