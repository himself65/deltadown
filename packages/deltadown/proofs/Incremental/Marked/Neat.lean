import Incremental.Marked.Levels

/-!
# Which tokens have text of their own

A token either has other blocks in it or a text for the inline lexer. Only a checkbox can
stand before this text.
-/
namespace Incremental.Marked
open List

def Token.isCheckbox (t : Token) : Bool := match t.info with | .checkbox _ => true | _ => false

/-- A token with text has nothing else in it, except for a checkbox. -/
inductive Neat : Token → Prop
  | mk {raw : Text} {info : Info} {children : List Token}
    (own : info.job.isSome = true → ∀ c ∈ children, c.isCheckbox = true)
    (inner : ∀ c ∈ children, Neat c) : Neat (.node raw info children)

section
variable {raw raw' : Text} {info info' : Info} {children : List Token} {t : Token}

theorem Neat.leaf : Neat (.node raw info []) := ⟨by simp, by simp⟩

theorem Neat.change (neat : Neat (.node raw info children)) (job : info'.job.isSome = true → info.job.isSome = true) :
    Neat (.node raw' info' children) := by
  obtain ⟨own, inner⟩ := neat
  exact ⟨fun h => own (job h), inner⟩

theorem Neat.code {text text' : Text} {lang lang' : Option Text} (neat : Neat (.node raw (.code text lang) children)) :
    Neat (.node raw' (.code text' lang') children) := neat.change (by simp [Info.job])

theorem Neat.holds (none : info.job = none) (inner : ∀ c ∈ children, Neat c) : Neat (.node raw info children) :=
  ⟨by simp [none], inner⟩

theorem Neat.append (neat : Neat t) (raw text : Text) : Neat (t.append raw text) := by
  cases t with
  | node old info children =>
    unfold Token.append
    dsimp only
    refine neat.change ?_
    split <;> simp [Info.job]

theorem Neat.promote (neat : Neat t) (loose : Bool) : Neat (promote loose t) := by
  unfold Marked.promote
  split
  · split
    · exact neat.change (by simp [Info.job])
    · exact neat
  · exact neat

theorem promote_neat {tokens : List Token} (all : ∀ t ∈ tokens, Neat t) (loose : Bool) :
    ∀ t ∈ tokens.map (promote loose), Neat t := by
  intro t member
  obtain ⟨u, inside, rfl⟩ := mem_map.mp member
  exact (all u inside).promote loose

theorem item_neat {loose : Bool} {item : Item} {tokens : List Token} (all : ∀ t ∈ tokens, Neat t) :
    Neat (itemToken loose item tokens) := by
  have plain {text : Text} {task : Bool} {checked : Option Bool} {tokens : List Token} (all : ∀ t ∈ tokens, Neat t) :
      Neat (.node item.raw (.item text task checked loose item.drawn) (tokens.map (Marked.promote loose))) :=
    .holds rfl (promote_neat all loose)
  unfold itemToken
  dsimp only
  split
  · exact plain all
  · split
    · rename_i raw info tokens
      have later : ∀ t ∈ tokens, Neat t := fun t h => all t (mem_cons_of_mem _ h)
      split
      · refine plain ?_
        intro t member
        split at member
        · rcases mem_cons.mp member with rfl | member
          · exact ⟨by simp [Token.isCheckbox, Token.info], by simp [Neat.leaf]⟩
          · exact later t member
        · rcases mem_cons.mp member with rfl | member
          · exact .leaf
          · rcases mem_cons.mp member with rfl | member
            · exact .leaf
            · exact later t member
      · refine plain ?_
        intro t member
        rcases mem_cons.mp member with rfl | member
        · exact .leaf
        · exact later t member
      · exact plain all
    · exact plain all

theorem tabs_neat {rows : List Text} {width : Nat} {text : Text} {start : Nat} {tokens : List Token}
    (all : ∀ t ∈ tokens, Neat t) : ∀ t ∈ restoreTabs rows width text start tokens, Neat t := by
  induction tokens generalizing text start with
  | nil => simp [restoreTabs]
  | cons t tokens ih =>
    have later : ∀ t ∈ tokens, Neat t := fun t h => all t (mem_cons_of_mem _ h)
    have first := all t mem_cons_self
    unfold restoreTabs
    dsimp only
    split
    · exact all
    · intro u member
      rcases mem_cons.mp member with rfl | member
      · split
        · repeat' split
          all_goals first | exact first.code | exact first
        · exact first
      · exact ih later u member

end

/-! ## The lexer -/

/-- All tokens of this lexer are neat, if the tokens before its text are. -/
structure Tame (L : Lexer) : Prop where
  run : ∀ context tokens text, (∀ t ∈ tokens, Neat t) → ∀ t ∈ (L.run context tokens text).1, Neat t
  list : ∀ context last text t defs, L.list context last text = some (t, defs) → Neat t
  quote : ∀ context text t defs, L.quote context text = some (t, defs) → Neat t

section
variable {L : Lexer} {context : Context} {src : Text} {t : Token} {defs : Links}

theorem list_neat {last : Option Token} (tame : Tame L) (h : listToken L context last src = some (t, defs)) :
    Neat t := by
  unfold listToken at h
  split at h
  · contradiction
  · obtain ⟨final, _, h⟩ := Option.map_eq_some_iff.mp h
    have h : (listOf _ _ _ _).1 = t := congrArg Prod.fst h
    rw [← h]
    refine .holds rfl fun c member => ?_
    obtain ⟨⟨item, tokens, defs⟩, inside, rfl⟩ := mem_map.mp member
    obtain ⟨item', _, same⟩ := mem_map.mp (of_mem_zip inside).2
    refine item_neat ?_
    have same := congrArg Prod.fst same
    dsimp only [Item.restored] at same ⊢
    rw [← same]
    split
    · exact tabs_neat (tame.run _ _ _ (by simp))
    · exact tame.run _ _ _ (by simp)

theorem again_neat {q : QuoteInput} {s : Quote} {old : Token} {source rows : List Text}
    {result : Option (Token × Links)} (all : ∀ t ∈ s.tokens, Neat t)
    (h : ∀ t defs, result = some (t, defs) → Neat t) :
    ∀ t ∈ (q.again s old source rows result).1.tokens, Neat t := by
  cases result with
  | none => exact all
  | some out =>
    obtain ⟨t, defs⟩ := out
    intro u member
    change u ∈ s.tokens ++ [t] at member
    rcases mem_append.mp member with member | member
    · exact all u member
    · exact mem_singleton.mp member ▸ h t defs rfl

theorem after_neat {q : QuoteInput} {s : Quote} {size offset : Nat} {rows : List Text} {out : List Token × Links}
    (all : ∀ t ∈ out.1, Neat t) : ∀ t ∈ (q.after s size offset rows out).1.tokens, Neat t := by
  have part (k : Nat) : ∀ t ∈ (out.1.take k).dropLast, Neat t := fun t h =>
    all t (take_subset _ _ (dropLast_subset _ h))
  unfold QuoteInput.after
  dsimp only
  repeat' split
  all_goals first
    | exact all
    | exact part _

theorem quoteStep_neat {q : QuoteInput} {s : Quote} (tame : Tame L) (all : ∀ t ∈ s.tokens, Neat t) :
    ∀ t ∈ (q.step L s).1.tokens, Neat t := by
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
  have all' : ∀ t ∈ s'.tokens, Neat t := by rw [eq]; exact all
  split
  · rename_i old _
    refine again_neat all' fun t defs h => ?_
    split at h
    · exact tame.list _ _ _ _ _ h
    · exact tame.quote _ _ _ _ h
  · exact after_neat (tame.run _ _ _ all')

theorem quote_neat (tame : Tame L) (h : quoteToken L context src = some (t, defs)) : Neat t := by
  unfold quoteToken at h
  dsimp only at h
  split at h
  · contradiction
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    rw [← h.1]
    have loop (q : QuoteInput) (n : Nat) (s : Quote) (all : ∀ t ∈ s.tokens, Neat t) :
        ∀ t ∈ (q.loop L n s).tokens, Neat t := by
      induction n generalizing s with
      | zero => exact all
      | succ n ih =>
        unfold QuoteInput.loop
        dsimp only
        split
        · exact ih _ (quoteStep_neat tame all)
        · exact quoteStep_neat tame all
    exact .holds rfl (loop _ _ {} (by simp))

end

section
variable {unicode : Unicode} {L : Lexer} {context : Context} {last : Option Token} {src : Text}

theorem step_neat {s : Step} (tame : Tame L) (all : ∀ t, last = some t → Neat t)
    (h : step unicode L context last src = some s) : Neat s.token := by
  rcases step_rule h with h | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | h | ⟨h, _⟩ |
    ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩
  · unfold spaceStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h
        · cases h; exact (all _ rfl).change id
        · cases h; exact .leaf
      · cases h; exact .leaf
  · unfold codeStep at h
    split at h
    · contradiction
    · cases h; exact .leaf
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; exact .leaf
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; exact .leaf
  · unfold hrStep at h
    split at h
    · cases h; exact .leaf
    · contradiction
  · obtain ⟨⟨t, defs⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    exact quote_neat tame found
  · obtain ⟨⟨t, defs⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    exact list_neat tame found
  · obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
    dsimp only at h
    split at h
    · contradiction
    · cases h; exact .leaf
  · obtain ⟨token, made, rfl⟩ := Option.map_eq_some_iff.mp h
    have own : Neat token := by
      obtain ⟨d, _, made⟩ := Option.bind_eq_some_iff.mp made
      dsimp only at made
      split at made
      · contradiction
      · cases made; exact .leaf
    split
    · split
      · exact (all _ rfl).append _ _
      · exact own
    · exact own
    · exact own
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    refine .holds rfl fun c member => ?_
    have row (heads : List Text) (aligns : List Align) (header : Bool) : Neat (.node [] .row
        ((heads.zip aligns).map fun (text, align) => .node [] (.cell text header align) [])) := by
      refine .holds rfl fun c member => ?_
      obtain ⟨_, _, rfl⟩ := mem_map.mp member
      exact .leaf
    rcases mem_cons.mp member with rfl | member
    · exact row ..
    · obtain ⟨_, _, rfl⟩ := mem_map.mp member
      exact row ..
  · obtain ⟨_, _, h⟩ := Option.bind_eq_some_iff.mp h
    dsimp only at h
    split at h
    · contradiction
    · cases h; exact .leaf
  · unfold paragraphStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · contradiction
      · split at h
        · split at h
          · cases h; exact (all _ rfl).append _ _
          · cases h; exact .leaf
        · cases h; exact .leaf
  · unfold textStep at h
    dsimp only at h
    split at h
    · contradiction
    · split at h
      · split at h
        · cases h; exact (all _ rfl).append _ _
        · cases h; exact .leaf
      · cases h; exact .leaf

theorem run_neat (tame : Tame L) (all : ∀ t, last = some t → Neat t) :
    ∀ t ∈ (run unicode L context last src).1, Neat t := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing last src with
  | ind n ih =>
    have old : ∀ t ∈ last.toList, Neat t := fun t h => all t (by simpa [eq_comm] using h)
    by_cases more : src = []
    · subst more; rw [run_nil]; exact old
    · obtain ⟨s, h⟩ := step_some (unicode := unicode) (lexer := L) (context := context) (last := last) more
      have takes := step_takes more h
      have pos := takes.pos
      have fits := takes.fits
      rw [run_takes more h]
      intro t member
      rcases mem_append.mp member with member | member
      · split at member
        · simp at member
        · exact old t member
      · exact ih _ (by rw [length_drop]; omega) (fun t eq => by cases eq; exact step_neat tame all h) rfl t member

end

theorem level_tame (unicode : Unicode) (n : Nat) : Tame (level unicode n) := by
  induction n with
  | zero => exact ⟨fun _ _ _ all => all, fun _ _ _ _ _ h => by simp [level] at h,
      fun _ _ _ _ h => by simp [level] at h⟩
  | succ n ih =>
    refine ⟨fun context tokens text all t member => ?_, fun context last text t defs h => list_neat ih h,
      fun context text t defs h => quote_neat ih h⟩
    simp only [level, mem_append] at member
    rcases member with member | member
    · exact all t (dropLast_subset _ member)
    · exact run_neat ih (fun l h => all l (mem_of_getLast? h)) t member

theorem blocks_neat (context : Context) (unicode : Unicode) (src : Text) : ∀ t ∈ (blocks context unicode src).1, Neat t :=
  run_neat (level_tame unicode _) (by simp)

end Incremental.Marked
