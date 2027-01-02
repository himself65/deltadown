import Incremental.Marked.Growing
import Incremental.Marked.Shared

/-!
# Without the shared part

`Counter.shared` has a count for the complete document, so an item can depend on all items above
it. But if the count never changes, each item is read as in `Parse`. The tokens in `Parse` say
whether an item has drawn on the shared part, and here is the proof that they do not miss one.
-/
namespace Incremental.Marked
open List

/-! ## What the tokens show -/

theorem promote_drawn (loose : Bool) (t : Token) : (promote loose t).drawn = t.drawn := by
  obtain ⟨raw, info, children⟩ := t
  cases info <;> try rfl
  unfold promote
  split <;> rfl

theorem promotes_drawn (loose : Bool) (tokens : List Token) :
    drawnAny (tokens.map (promote loose)) = drawnAny tokens := by
  rw [drawnAny_eq, drawnAny_eq, any_map]
  exact any_congr rfl fun t => promote_drawn loose t

theorem itemToken_drawn (loose : Bool) (item : Item) (tokens : List Token) :
    (itemToken loose item tokens).drawn = (item.drawn || drawnAny tokens) := by
  have plain : (Token.node item.raw (.item item.text false none loose item.drawn) (tokens.map (promote loose))).drawn =
      (item.drawn || drawnAny tokens) := by
    rw [Token.drawn, promotes_drawn]; rfl
  unfold itemToken
  dsimp only
  split
  · exact plain
  · split
    · rename_i raw info tokens
      cases info <;> first
        | exact plain
        | (dsimp only
           split
           · rw [Token.drawn, promotes_drawn]
             cases loose <;> rfl
           · rw [Token.drawn, promotes_drawn]; rfl
           · rename_i none; cases none)
    · exact plain

theorem Item.restored_drawn (item : Item) (out : List Token × Links) :
    drawnAny (item.restored out).1 = drawnAny out.1 := by
  unfold Item.restored
  dsimp only
  split
  · exact restore_drawn ..
  · rfl

theorem listOf_drawn (src raw : Text) (all : List Item) (read : Item → List Token × Links) :
    (listOf src raw all (all.map read)).1.drawn = all.any fun item => item.drawn || drawnAny (read item).1 := by
  unfold listOf
  dsimp only
  rw [Token.drawn, drawnAny_eq]
  simp only [Info.drawn, Info.job, Option.isNone_none, Bool.false_or, Bool.true_and]
  generalize (_ || _ : Bool) = loose
  rw [any_map, zip_map_right, any_map, show all.zip all = all.map fun item => (item, item) by
    simpa using zip_map' (f := id) (g := id) (l := all), any_map]
  exact any_congr rfl fun item => itemToken_drawn _ item _

/-! ## The two lexers -/

variable {unicode : Unicode}

/-- Both lexers of one level give the same as long as no item draws on the shared part. -/
structure Unshared (unicode : Unicode) (L : Lexer) (C : Counted Allowance) : Prop where
  ahead : L.ahead = lexAhead unicode
  run : ∀ context tokens src, drawnAny (L.run context tokens src).1 = false →
    C.run context tokens src {} = some (L.run context tokens src, {})
  list : ∀ context last src, (L.list context last src).any (·.1.drawn) = false →
    C.list context last src {} = some (L.list context last src, {})
  quote : ∀ context src, (L.quote context src).any (·.1.drawn) = false →
    C.quote context src {} = some (L.quote context src, {})

section
variable {L : Lexer} {C : Counted Allowance} {context : Context}

theorem item_unshared (ahead : L.ahead = lexAhead unicode) {src : Text} (own : (readItem L context src).1.drawn = false) :
    (Counter.shared unicode).item context src {} = (readItem L context src, {}) := by
  unfold readItem at own ⊢
  unfold Counter.item
  rw [show (Counter.shared unicode).opens context.inQuote = Allowance.opens (L.ahead context.inQuote) by rw [ahead]; rfl]
  dsimp only at own ⊢
  generalize openItem context (context.columnAt src.length) (line src) ({} : Allowance) = opened at own ⊢
  obtain ⟨shape, start⟩ := opened
  dsimp only at own ⊢
  generalize (if (start.blank && blank (line (next src))) = true then (start, skipBlank (next src))
    else scanLines (Loop.next shape (Allowance.opens (L.ahead context.inQuote))) start (next src)) = out at own ⊢
  obtain ⟨s, after⟩ := out
  dsimp only at own ⊢
  have full : s.count.spare = ({} : Allowance).spare := by simpa using own
  rw [own]
  refine Prod.ext rfl ?_
  show (⟨0, s.count.spare⟩ : Allowance) = ⟨0, 20000⟩
  rw [full]

theorem items_unshared (ahead : L.ahead = lexAhead unicode) (mark : Option UInt16) (src : Text)
    (own : (readItems L context mark src).1.any Item.drawn = false) :
    (Counter.shared unicode).items context mark src {} = (readItems L context mark src, {}) := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing src with
  | ind n ih =>
    rw [readItems_cons] at own ⊢
    rw [Counter.items]
    by_cases start : src ≠ [] ∧ itemStart mark src = true
    · rw [ite_eq_left start] at own ⊢
      dsimp only at own ⊢
      rw [any_cons, Bool.or_eq_false_iff] at own
      rw [dite_eq_left start, item_unshared ahead own.1]
      dsimp only
      rw [ih _ (by rw [← size]; exact readItem_length L context start.1) _ own.2 rfl]
    · rw [ite_eq_right start, dite_eq_right start]

/-- If the first part has a result, the second one goes on with it. -/
theorem counts_bind {α β γ : Type} {first : Counts β α} {more : α → Counts β γ} {count next : β} {a : α}
    (h : first count = some (a, next)) : (first >>= more) count = more a next := by
  change StateT.bind first more count = _
  unfold StateT.bind
  rw [h]; rfl

theorem counts_mapM {α β γ : Type} {f : α → Counts β γ} {g : α → γ} {all : List α} {count : β}
    (h : ∀ x ∈ all, f x count = some (g x, count)) : all.mapM f count = some (all.map g, count) := by
  induction all with
  | nil => rfl
  | cons x all ih =>
    rw [mapM_cons, counts_bind (h x (by simp)), counts_bind (ih fun y member => h y (by simp [member]))]
    rfl

/-- What an item has at its end is seen in the token of the list. -/
theorem list_unshared (same : Unshared unicode L C) (last : Option Token) (src : Text)
    (own : (listToken L context last src).any (·.1.drawn) = false) :
    (Counter.shared unicode).list C context last src {} = some (listToken L context last src, {}) := by
  unfold listToken at own ⊢
  unfold Counter.list
  by_cases none : noList last src = true
  · rw [ite_eq_left none, ite_eq_left none]; rfl
  rw [ite_eq_right none] at own ⊢
  rw [ite_eq_right none]
  generalize read : readItems L context (markOf src) src = out at own ⊢
  obtain ⟨items, after⟩ := out
  dsimp only at own ⊢
  rcases eq_nil_or_concat items with rfl | ⟨before, final, rfl⟩
  · have items := items_unshared (context := context) same.ahead (markOf src) src (by rw [read]; rfl)
    rw [counts_bind (congrArg some items), read]
    rfl
  rw [concat_eq_append] at read own ⊢
  rw [getLast?_concat, dropLast_concat] at own ⊢
  simp only [Option.map_some, Option.any_some] at own
  rw [listOf_drawn, any_eq_false] at own
  have each (item : Item) (member : item ∈ before ++ [final.trimmed]) :
      item.drawn = false ∧ drawnAny (L.run (item.inside context) [] item.text).1 = false := by
    have := own item member
    rw [Item.restored_drawn] at this
    simpa using this
  have items := items_unshared (context := context) same.ahead (markOf src) src (by
    rw [read, any_append, Bool.or_eq_false_iff, any_eq_false]
    refine ⟨fun item member => by simp [(each item (by simp [member])).1], ?_⟩
    have := (each final.trimmed (by simp)).1
    simpa [Item.trimmed] using this)
  rw [counts_bind (congrArg some items), read]
  dsimp only
  rw [getLast?_concat, dropLast_concat]
  dsimp only
  rw [ite_eq_left (show (!(Counter.shared unicode).ahead) = true from rfl), counts_bind (counts_mapM fun item member => by
    rw [counts_bind (same.run _ _ _ (each item member).2)]; rfl)]
  rfl

/-! ### Quotes -/

theorem again_drawn {q : QuoteInput} {s : Quote} {old : Token} {source rows : List Text}
    {result : Option (Token × Links)} (own : (q.again s old source rows result).1.drawn = false) :
    s.drawn = false ∧ result.any (·.1.drawn) = false := by
  cases result with
  | none => exact ⟨own, rfl⟩
  | some out => exact Bool.or_eq_false_iff.mp own

theorem after_drawn {q : QuoteInput} {s : Quote} {size offset : Nat} {rows : List Text} {out : List Token × Links}
    (own : (q.after s size offset rows out).1.drawn = false) : s.drawn = false ∧ drawnAny out.1 = false := by
  have all : (q.after s size offset rows out).1.drawn = (s.drawn || drawnAny out.1) := by
    unfold QuoteInput.after
    dsimp only
    split
    · rfl
    · split
      · rfl
      · split <;> first | rfl | (split <;> rfl)
  exact Bool.or_eq_false_iff.mp (all.symm.trans own)

theorem chunk_drawn (q : QuoteInput) (s : Quote) : (q.chunk s).2.2.2.2.drawn = s.drawn := by
  unfold QuoteInput.chunk
  dsimp only
  obtain ⟨inside, columns, eq⟩ := (stripAll_rest q true _ _ s.offset s).2
  rw [eq]

/-- One chunk of a quote keeps what its items have drawn. -/
theorem quoteStep_drawn {q : QuoteInput} {s : Quote} (own : (q.step L s).1.drawn = false) : s.drawn = false := by
  rw [← chunk_drawn q s]
  unfold QuoteInput.step at own
  generalize q.chunk s = out at own ⊢
  obtain ⟨size, source, rows, offset, s'⟩ := out
  dsimp only at own ⊢
  split at own
  · exact (again_drawn own).1
  · exact (after_drawn own).1

theorem loop_drawn {q : QuoteInput} {n : Nat} {s : Quote} (own : (q.loop L n s).drawn = false) : s.drawn = false := by
  induction n generalizing s with
  | zero => exact own
  | succ n ih =>
    rw [QuoteInput.loop] at own
    dsimp only at own
    split at own
    · exact quoteStep_drawn (ih own)
    · exact quoteStep_drawn own

theorem chunk_unshared (same : Unshared unicode L C) {q : QuoteInput} {s : Quote}
    (own : (q.step L s).1.drawn = false) : Counter.chunk C q s {} = some (q.step L s, {}) := by
  unfold QuoteInput.step at own ⊢
  unfold Counter.chunk
  generalize q.chunk s = out at own ⊢
  obtain ⟨size, source, rows, offset, s'⟩ := out
  dsimp only at own ⊢
  split at own
  · rename_i old eq
    have known := (again_drawn own).2
    rw [eq]
    dsimp only
    split at known
    · rename_i isList
      rw [ite_eq_left isList, ite_eq_left isList, counts_bind (same.list _ _ _ known)]
      rfl
    · rename_i isQuote
      rw [ite_eq_right isQuote, ite_eq_right isQuote, counts_bind (same.quote _ _ known)]
      rfl
  · rename_i eq
    rw [eq]
    dsimp only
    rw [counts_bind (same.run _ _ _ (after_drawn own).2)]
    rfl

theorem loop_unshared (same : Unshared unicode L C) {q : QuoteInput} {n : Nat} {s : Quote}
    (own : (q.loop L n s).drawn = false) : Counter.loop C q n s {} = some (q.loop L n s, {}) := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    rw [QuoteInput.loop] at own ⊢
    rw [Counter.loop]
    dsimp only at own ⊢
    split at own
    · rename_i more
      rw [counts_bind (chunk_unshared same (loop_drawn own)), ite_eq_left more, ite_eq_left more]
      exact ih own
    · rename_i more
      rw [counts_bind (chunk_unshared same own), ite_eq_right more, ite_eq_right more]
      rfl

theorem quote_unshared (same : Unshared unicode L C) (src : Text)
    (own : (quoteToken L context src).any (·.1.drawn) = false) :
    (Counter.shared unicode).quote C context src {} = some (quoteToken L context src, {}) := by
  unfold quoteToken at own ⊢
  unfold Counter.quote
  dsimp only at own ⊢
  split at own
  · rename_i none
    rw [ite_eq_left none, ite_eq_left none]; rfl
  · rename_i some
    rw [ite_eq_right some, ite_eq_right some]
    simp only [Option.any_some, Token.drawn, Info.drawn, Info.job, Option.isNone_none, Bool.true_and,
      Bool.or_eq_false_iff] at own
    rw [counts_bind (a := ()) (next := {}) rfl, counts_bind (loop_unshared same own.1), own.1]
    rfl

/-! ### Blocks -/

/-- A token that takes the place of another one has drawn as much. -/
theorem append_drawn (t : Token) (raw text : Text) : (t.append raw text).drawn = t.drawn := by
  obtain ⟨old, info, children⟩ := t
  cases info <;> rfl

theorem step_drawn {t : Token} {src : Text} {s : Step} (h : step unicode L context (some t) src = some s)
    (amends : s.amends = true) : s.token.drawn = t.drawn := by
  rw [step_iff] at h
  rcases h with h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h | ⟨-, h⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩
  · obtain ⟨old, info, children⟩ := t
    unfold spaceStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h <;> cases h
      · rfl
      · contradiction
  · unfold codeStep at h
    split at h
    · contradiction
    · cases h; contradiction
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; contradiction
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; contradiction
  · obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h; contradiction
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; contradiction
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; contradiction
  · obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h; contradiction
  · obtain ⟨token, _, h⟩ := Option.map_eq_some_iff.mp h
    split at h
    · rename_i eq _
      cases eq
      split at h <;> cases h
      · exact append_drawn ..
      · contradiction
    · rename_i none _; cases none
    · cases h; contradiction
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; contradiction
  · obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h; contradiction
  · unfold paragraphStep at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    dsimp only at h
    split at h <;> cases h
    · exact append_drawn ..
    · contradiction
  · unfold textStep at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    dsimp only at h
    split at h <;> cases h
    · exact append_drawn ..
    · contradiction

/-- The token before a text stays, or the one in its place has drawn as much. -/
theorem run_drawn {t : Token} {src : Text} (own : drawnAny (run unicode L context (some t) src).1 = false) :
    t.drawn = false := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing src t with
  | ind n ih =>
    rw [run] at own
    split at own
    · simpa [drawnAny] using own
    · rename_i more
      split at own
      · simpa [drawnAny] using own
      · rename_i s found
        dsimp only at own
        split at own
        · rename_i amends
          rw [← step_drawn found amends]
          exact ih _ (by have := length_pos_iff.mpr more; rw [← size, length_drop]; omega) own rfl
        · rw [drawnAny_eq, any_append, Bool.or_eq_false_iff] at own
          simpa using own.1

theorem step_unshared (same : Unshared unicode L C) (last : Option Token) (src : Text)
    (own : (step unicode L context last src).any (·.token.drawn) = false) :
    (Counter.shared unicode).step unicode C context last src {} = some (step unicode L context last src, {}) := by
  have parts : step unicode L context last src =
      ((spaceStep last src <|> codeStep last src <|> fenceStep context src <|> headingStep src <|> hrStep src) <|>
        quoteStep L context src <|> listStep L context last src <|>
        htmlStep last src <|> definitionStep unicode last src <|> tableStep context src <|>
        setextStep context last src <|> paragraphStep context last src <|> textStep context last src) := by
    simp only [step, HOrElse.hOrElse, OrElse.orElse, Option.orElse_eq_or, Option.or_assoc]
  rw [parts] at own ⊢
  unfold Counter.step
  cases first : (spaceStep last src <|> codeStep last src <|> fenceStep context src <|> headingStep src <|> hrStep src) with
  | some s => rfl
  | none =>
    rw [first] at own
    dsimp only
    simp only [HOrElse.hOrElse, OrElse.orElse, Option.orElse_eq_or, Option.none_or] at own ⊢
    unfold quoteStep listStep at own ⊢
    cases quote : quoteToken L context src with
    | some out =>
      rw [quote] at own
      rw [counts_bind (quote_unshared same src (by rw [quote]; exact own)), quote]
      rfl
    | none =>
      rw [quote] at own
      rw [counts_bind (quote_unshared same src (by rw [quote]; rfl)), quote]
      dsimp only
      cases list : listToken L context last src with
      | some out =>
        rw [list] at own
        rw [counts_bind (list_unshared same last src (by rw [list]; exact own)), list]
        rfl
      | none =>
        rw [counts_bind (list_unshared same last src (by rw [list]; rfl)), list]
        rfl

theorem run_unshared (same : Unshared unicode L C) (last : Option Token) (src : Text)
    (own : drawnAny (run unicode L context last src).1 = false) :
    (Counter.shared unicode).run unicode C context last src {} = some (run unicode L context last src, {}) := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing src last with
  | ind n ih =>
    rw [run] at own ⊢
    rw [Counter.run]
    by_cases none : src = []
    · rw [dite_eq_left none, dite_eq_left none]; rfl
    rw [dite_eq_right none] at own ⊢
    rw [dite_eq_right none]
    cases found : step unicode L context last src with
    | none =>
      rw [counts_bind (step_unshared same last src (by rw [found]; rfl)), found]
      rfl
    | some s =>
      rw [found] at own
      dsimp only at own ⊢
      have rest : drawnAny (run unicode L context (some s.token) (src.drop (s.size - 1 + 1))).1 = false := by
        split at own
        · exact own
        · rw [drawnAny_eq, any_append, Bool.or_eq_false_iff] at own
          rw [drawnAny_eq]; exact own.2
      rw [counts_bind (step_unshared same last src (by rw [found]; simpa using run_drawn rest)), found]
      dsimp only
      rw [counts_bind (ih _ (by have := length_pos_iff.mpr none; rw [← size, length_drop]; omega) _ _ rest rfl)]
      rfl

end

theorem level_unshared (unicode : Unicode) (n : Nat) :
    Unshared unicode (level unicode n) ((Counter.shared unicode).level unicode n) := by
  induction n with
  | zero => exact ⟨rfl, fun _ _ _ _ => rfl, fun _ _ _ _ => rfl, fun _ _ _ => rfl⟩
  | succ n ih =>
    refine ⟨rfl, fun context tokens src own => ?_, fun _ last src => list_unshared ih last src,
      fun _ src => quote_unshared ih src⟩
    have more : drawnAny (run unicode (level unicode n) context tokens.getLast? src).1 = false := by
      have own : drawnAny (tokens.dropLast ++ (run unicode (level unicode n) context tokens.getLast? src).1) = false := own
      rw [drawnAny_eq, any_append, Bool.or_eq_false_iff] at own
      rw [drawnAny_eq]; exact own.2
    change (((Counter.shared unicode).run unicode ((Counter.shared unicode).level unicode n) context tokens.getLast? src) >>=
      fun out => pure (tokens.dropLast ++ out.1, out.2)) {} = _
    rw [counts_bind (run_unshared ih _ _ more)]
    rfl

/-- The lexer of Marked is the one in `Parse` if no item draws on the part that all items share. -/
theorem shared_blocks {src : Text} (own : drawnAny (blocks {} unicode src).1 = false) :
    sharedBlocks unicode src = blocks {} unicode src := by
  unfold sharedBlocks
  rw [show ({ spare := 20000 } : Allowance) = {} from rfl, (level_unshared unicode (src.length + 1)).run {} [] src own]
  rfl

/-- The same with the inline tokens. Then the tokens of this lexer do not depend on the count. -/
theorem shared_lex {src : Text} (own : drawnAny (lex unicode src) = false) :
    lexShared unicode src = (lex unicode src, definitions {} unicode src) := by
  unfold lexShared lex parse definitions at *
  rw [← fillAll_eq, fillAll_drawn] at own
  rw [shared_blocks own]
/-! ## It reads every document

Only the lexer that lexes ahead can stop, because only there `spend` can fail. -/

/-- This gives a result for every count. -/
private structure Total {α : Type} (m : Counts Allowance α) : Prop where
  all : ∀ count, ∃ out, m count = some out

private theorem total_pure {α : Type} (a : α) : Total (pure a) := ⟨fun count => ⟨(a, count), rfl⟩⟩

private theorem total_bind {α γ : Type} {m : Counts Allowance α} {f : α → Counts Allowance γ} (first : Total m)
    (more : ∀ a, Total (f a)) : Total (m >>= f) := ⟨fun count => by
  obtain ⟨⟨a, next⟩, eq⟩ := first.all count
  obtain ⟨out, last⟩ := (more a).all next
  exact ⟨out, (counts_bind eq).trans last⟩⟩

private theorem total_mapM {α γ : Type} {f : α → Counts Allowance γ} (one : ∀ a, Total (f a)) (all : List α) :
    Total (all.mapM f) := by
  induction all with
  | nil => exact total_pure _
  | cons a all ih =>
    rw [mapM_cons]
    exact total_bind (one a) fun b => total_bind ih fun _ => total_pure _

private structure Finishes (C : Counted Allowance) : Prop where
  run : ∀ context tokens src, Total (C.run context tokens src)
  list : ∀ context last src, Total (C.list context last src)
  quote : ∀ context src, Total (C.quote context src)

private theorem list_finishes (unicode : Unicode) {C : Counted Allowance} (inner : Finishes C) (context : Context)
    (last : Option Token) (src : Text) : Total ((Counter.shared unicode).list C context last src) := by
  unfold Counter.list
  split
  · exact total_pure _
  · refine total_bind ⟨fun _ => ⟨_, rfl⟩⟩ fun (items, after) => ?_
    dsimp only
    split
    · exact total_pure _
    · rw [ite_eq_left (show (!(Counter.shared unicode).ahead) = true from rfl)]
      exact total_bind (total_mapM (fun _ => total_bind (inner.run ..) fun _ => total_pure _) _) fun _ => total_pure _

private theorem chunk_finishes {C : Counted Allowance} (inner : Finishes C) (q : QuoteInput) (s : Quote) :
    Total (Counter.chunk C q s) := by
  unfold Counter.chunk
  dsimp only
  split
  · split
    · exact total_bind (inner.list ..) fun _ => total_pure _
    · exact total_bind (inner.quote ..) fun _ => total_pure _
  · exact total_bind (inner.run ..) fun _ => total_pure _

private theorem loop_finishes {C : Counted Allowance} (inner : Finishes C) (q : QuoteInput) (n : Nat) :
    ∀ s, Total (Counter.loop C q n s) := by
  induction n with
  | zero => exact fun _ => total_pure _
  | succ n ih =>
    intro s
    unfold Counter.loop
    refine total_bind (chunk_finishes inner q s) fun (s, more) => ?_
    dsimp only
    split
    · exact ih s
    · exact total_pure _

private theorem quote_finishes (unicode : Unicode) {C : Counted Allowance} (inner : Finishes C) (context : Context)
    (src : Text) : Total ((Counter.shared unicode).quote C context src) := by
  unfold Counter.quote
  dsimp only
  split
  · exact total_pure _
  · exact total_bind ⟨fun _ => ⟨_, rfl⟩⟩ fun _ => total_bind (loop_finishes inner ..) fun _ => total_pure _

private theorem step_finishes (unicode : Unicode) {C : Counted Allowance} (inner : Finishes C) (context : Context)
    (last : Option Token) (src : Text) : Total ((Counter.shared unicode).step unicode C context last src) := by
  unfold Counter.step
  split
  · exact total_pure _
  · refine total_bind (quote_finishes unicode inner ..) fun quote => ?_
    split
    · exact total_pure _
    · refine total_bind (list_finishes unicode inner ..) fun list => ?_
      split <;> exact total_pure _

private theorem run_finishes (unicode : Unicode) {C : Counted Allowance} (inner : Finishes C) (context : Context) (n : Nat) :
    ∀ last src, src.length ≤ n → Total ((Counter.shared unicode).run unicode C context last src) := by
  induction n with
  | zero =>
    intro last src short
    unfold Counter.run
    rw [dite_eq_left (length_eq_zero_iff.mp (by omega))]
    exact total_pure _
  | succ n ih =>
    intro last src short
    unfold Counter.run
    split
    · exact total_pure _
    · rename_i some
      have := length_pos_iff.mpr some
      refine total_bind (step_finishes unicode inner ..) fun step => ?_
      split
      · exact total_pure _
      · exact total_bind (ih _ _ (by simp only [length_drop]; omega)) fun _ => total_pure _

private theorem level_finishes (unicode : Unicode) (n : Nat) : Finishes ((Counter.shared unicode).level unicode n) := by
  induction n with
  | zero => exact ⟨fun _ _ _ => total_pure _, fun _ _ _ => total_pure _, fun _ _ => total_pure _⟩
  | succ n ih =>
    exact ⟨fun _ _ _ => total_bind (run_finishes unicode ih _ _ _ _ (Nat.le_refl _)) fun _ => total_pure _,
      list_finishes unicode ih, quote_finishes unicode ih⟩

/-- The lexer of a document always gets to the end. -/
theorem shared_total (unicode : Unicode) (src : Text) (spare : Nat) :
    ∃ count, ((Counter.shared unicode).level unicode (src.length + 1)).run {} [] src { spare } =
      some (sharedBlocks unicode src spare, count) := by
  obtain ⟨out, eq⟩ := ((level_finishes unicode (src.length + 1)).run {} [] src).all { spare }
  exact ⟨out.2, by unfold sharedBlocks; rw [eq]; rfl⟩

end Incremental.Marked
