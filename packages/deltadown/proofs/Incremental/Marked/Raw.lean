import Incremental.Marked.Through

/-!
# What a step reads

The raw of a token is what its rule matches at the start of the text. A token that
goes into the one before it makes that raw longer. So the raws of all tokens in a
row are the text.
-/
namespace Incremental.Marked
open List

theorem line_rest (s : Text) : line s ++ rest s = s := takeWhile_append_dropWhile

theorem line_prefix (s : Text) : line s <+: s := ⟨rest s, line_rest s⟩

theorem rest_cases (s : Text) : rest s = [] ∨ ∃ t, rest s = 10 :: t := by
  unfold rest
  cases h : s.dropWhile (· != 10) with
  | nil => exact .inl rfl
  | cons u t =>
    have := head?_dropWhile_not (· != 10) s
    rw [h] at this
    simp at this
    exact .inr ⟨t, by rw [this]⟩

theorem drop_prefix {r s : Text} (h : r <+: s) : r ++ s.drop r.length = s := by
  obtain ⟨t, rfl⟩ := h
  simp

theorem prefix_join {r s t : Text} (h : r <+: s) (more : t <+: s.drop r.length) : r ++ t <+: s := by
  conv => rhs; rw [← drop_prefix h]
  exact (prefix_append_right_inj r).mpr more

/-- The text ends here or at the end of a line. -/
def AtLF (s : Text) : Prop := s = [] ∨ s.head? = some 10

theorem atLF_rest (s : Text) : AtLF (rest s) := by
  rcases rest_cases s with h | ⟨t, h⟩
  · exact .inl h
  · exact .inr (by rw [h]; rfl)

/-! ## Blank lines and indented code -/

theorem space_prefix (s : Text) : space s <+: s := by
  unfold space
  dsimp only
  split
  · exact takeWhile_prefix _
  · exact (trimEnd_prefix _ _).trans (takeWhile_prefix _)

theorem gapAfter_prefix (s : Text) : gapAfter s <+: s := by
  cases s with
  | nil => exact prefix_rfl
  | cons u s => exact cons_prefix_cons.mpr ⟨rfl, space_prefix s⟩

theorem drop_line_eq (s : Text) : s.drop (line s).length = rest s := by
  have := congrArg (List.drop (line s).length) (line_rest s)
  rwa [drop_left, eq_comm] at this

theorem code_prefix (s : Text) : code s <+: s := by
  fun_induction code s with
  | case1 s _ first ih =>
    have : first <+: s := prefix_join (line_prefix s) (by
      rw [drop_line_eq]; exact gapAfter_prefix _)
    exact prefix_join this ih
  | case2 => exact nil_prefix

theorem trimBlankLines_prefix (s : Text) : trimBlankLines s <+: s := by
  unfold trimBlankLines
  dsimp only
  split
  · exact prefix_rfl
  · split
    · exact nil_prefix
    · exact prefix_join (trimEnd_prefix _ _) (line_prefix _)

theorem dropLast_prefix (s : Text) : s.dropLast <+: s := List.dropLast_prefix s

theorem codeRaw_prefix (s : Text) : codeRaw s <+: s := by
  have raw := (trimBlankLines_prefix (code s)).trans (code_prefix s)
  unfold codeRaw
  dsimp only
  split
  · exact (dropLast_prefix _).trans ((trimEnd_prefix _ _).trans raw)
  · exact raw

/-- A visible unit in the text. -/
def visible (s : Text) : Bool := s.any fun u => !blankUnit u

theorem trimEnd_keeps {p : UInt16 → Bool} {a b : Text} {u : UInt16} (h : p u = false) :
    a ++ [u] <+: trimEnd p (a ++ u :: b) := by
  have : a ++ u :: b = (a ++ [u]) ++ b := by simp
  rw [this]
  unfold trimEnd
  rw [reverse_append, dropWhile_append]
  split
  · simp [h]
  · rw [reverse_append, reverse_reverse]; exact prefix_append _ _

theorem visible_split {s : Text} (h : visible s = true) :
    ∃ a u b, s = a ++ u :: b ∧ blankUnit u = false := by
  obtain ⟨u, member, hit⟩ := any_eq_true.mp h
  obtain ⟨a, b, rfl⟩ := append_of_mem member
  exact ⟨a, u, b, rfl, by simpa using hit⟩

theorem trimBlankLines_keeps {a b : Text} {u : UInt16} (h : blankUnit u = false) :
    a ++ [u] <+: trimBlankLines (a ++ u :: b) := by
  have body := trimEnd_keeps (p := blankUnit) (a := a) (b := b) h
  unfold trimBlankLines
  dsimp only
  split
  · exact ⟨b, by simp⟩
  · split
    · rename_i none
      rw [isEmpty_iff.mp none] at body
      simp at body
    · exact body.trans (prefix_append _ _)

theorem trimBlankLines_ne {s : Text} (h : visible s = true) : trimBlankLines s ≠ [] := by
  obtain ⟨a, u, b, rfl, hit⟩ := visible_split h
  have := (trimBlankLines_keeps (a := a) (b := b) hit).length_le
  intro none
  rw [none] at this
  simp at this

/-! ## Fences -/

theorem next_eq {s : Text} (more : rest s ≠ []) : rest s = 10 :: next s := by
  obtain ⟨t, h⟩ := (rest_cases s).resolve_left more
  simp [next, h]

theorem fenceBody_prefix (run s : Text) : (fenceBody run s).1 ++ (fenceBody run s).2 <+: s := by
  fun_induction fenceBody run s with
  | case1 s => simpa using line_prefix s
  | case2 s => simpa using line_prefix s
  | case3 s _ more body last eq ih =>
    rw [eq] at ih
    conv => rhs; rw [← line_rest s, next_eq more]
    simpa using ih

theorem fence_prefix {s : Text} {f : Fence} (h : fence s = some f) : f.raw <+: s := by
  unfold fence at h
  split at h
  · dsimp only at h
    split at h
    · cases h; exact line_prefix s
    · rename_i u after eq
      cases h
      conv => rhs; rw [← line_rest s, eq]
      simpa using fenceBody_prefix _ after
  · contradiction

/-! ## HTML -/

theorem toNextBlock_prefix (s : Text) : toNextBlock s <+: s := by
  conv => rhs; rw [← line_rest s]
  exact (prefix_append_right_inj _).mpr (takeWhile_prefix _)

theorem htmlBody_prefix (closer : Text → Nat) (s : Text) : htmlBody closer s <+: s := by
  induction s with
  | nil => exact prefix_rfl
  | cons u s ih =>
    rw [htmlBody_cons]
    split
    · exact cons_prefix_cons.mpr ⟨rfl, ih⟩
    · generalize closer (u :: s) = n
      conv => rhs; rw [← take_append_drop n (u :: s)]
      exact (prefix_append_right_inj _).mpr (toNextBlock_prefix _)

theorem htmlGap_prefix (s : Text) : htmlGap s <+: s := by
  induction s with
  | nil => exact prefix_rfl
  | cons u s ih =>
    rw [htmlGap_cons]
    split
    · exact (trimEnd_prefix _ _).trans (takeWhile_prefix _)
    · exact cons_prefix_cons.mpr ⟨rfl, ih⟩

theorem take_prefix_join (n : Nat) {s t : Text} (h : t <+: s.drop n) : s.take n ++ t <+: s := by
  conv => rhs; rw [← take_append_drop n s]
  exact (prefix_append_right_inj _).mpr h

theorem htmlAfter_prefix {s : Text} {r : Text × Text} (h : htmlAfter s = some r) : r.1 <+: s := by
  unfold htmlAfter at h
  dsimp only at h
  repeat' split at h
  all_goals
    cases h
    try exact take_prefix_join _ (htmlBody_prefix _ _)
    try exact take_prefix_join _ (htmlGap_prefix _)
    try exact take_prefix_join _ (toNextBlock_prefix _)

theorem html_prefix {s : Text} {r : Text × Text} (h : html s = some r) : r.1 <+: s := by
  unfold html at h
  dsimp only at h
  split at h
  · simp only [Option.map_eq_some_iff] at h
    obtain ⟨x, found, rfl⟩ := h
    exact take_prefix_join _ (htmlAfter_prefix found)
  · contradiction

/-! ## Setext headings and paragraphs -/

theorem moreLines_prefix (ends : Text → Bool) (s : Text) : moreLines ends s <+: s := by
  fun_induction moreLines ends s with
  | case1 => exact prefix_rfl
  | case2 => exact nil_prefix
  | case3 u after _ ih =>
    conv => rhs; rw [← line_rest after]
    simpa using ih

theorem moreLines_atLF (ends : Text → Bool) {s : Text} (start : AtLF s) :
    AtLF (s.drop (moreLines ends s).length) := by
  fun_induction moreLines ends s with
  | case1 => simpa using start
  | case2 => simpa using start
  | case3 u after _ ih =>
    have : (u :: after).drop (u :: line after ++ moreLines ends (rest after)).length =
        (rest after).drop (moreLines ends (rest after)).length := by
      rw [length_append, ← drop_drop, length_cons, drop_succ_cons, drop_line_eq]
    rw [this]
    exact ih (atLF_rest after)

theorem paragraph_prefix (quoted table : Bool) (s : Text) : paragraph quoted table s <+: s := by
  conv => rhs; rw [← line_rest s]
  exact (prefix_append_right_inj _).mpr (moreLines_prefix _ _)

theorem paragraph_atLF (quoted table : Bool) (s : Text) :
    AtLF (s.drop (paragraph quoted table s).length) := by
  have : s.drop (paragraph quoted table s).length =
      (rest s).drop (moreLines (paragraphEnds quoted table) (rest s)).length := by
    rw [paragraph, length_append, ← drop_drop, drop_line_eq]
  rw [this]
  exact moreLines_atLF _ (atLF_rest s)

theorem setextLines_prefix {s text last : Text} (h : setextLines s = some (text, last))
    (start : AtLF s) : text ++ 10 :: last <+: s := by
  fun_induction setextLines s generalizing text last with
  | case1 => contradiction
  | case2 u after _ =>
    cases h
    obtain rfl : u = 10 := by simpa [AtLF] using start
    exact cons_prefix_cons.mpr ⟨rfl, line_prefix after⟩
  | case3 => contradiction
  | case4 u after _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    conv => rhs; rw [← line_rest after]
    simpa using ih found (atLF_rest after)

theorem setext_prefix {afterDef : Bool} {s text last : Text}
    (h : setext afterDef s = some (text, last)) : text ++ 10 :: last <+: s := by
  unfold setext at h
  dsimp only at h
  generalize ((if afterDef then listInterrupts s else _) || _ || _ || _ || _ || _) = stop at h
  cases stop with
  | true => contradiction
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte, Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    conv => rhs; rw [← line_rest s]
    simpa using setextLines_prefix found (atLF_rest s)

theorem setextLines_atLF {s text last : Text} (h : setextLines s = some (text, last))
    (start : AtLF s) : AtLF (s.drop (text ++ 10 :: last).length) := by
  fun_induction setextLines s generalizing text last with
  | case1 => contradiction
  | case2 u after _ =>
    cases h
    simpa [drop_line_eq] using atLF_rest after
  | case3 => contradiction
  | case4 u after _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    have : (u :: after).drop (u :: line after ++ r.1 ++ 10 :: r.2).length =
        (rest after).drop (r.1 ++ 10 :: r.2).length := by
      rw [append_assoc, length_append, ← drop_drop, length_cons, drop_succ_cons, drop_line_eq]
    rw [this]
    exact ih found (atLF_rest after)

theorem setext_atLF {afterDef : Bool} {s text last : Text}
    (h : setext afterDef s = some (text, last)) : AtLF (s.drop (text ++ 10 :: last).length) := by
  unfold setext at h
  dsimp only at h
  generalize ((if afterDef then listInterrupts s else _) || _ || _ || _ || _ || _) = stop at h
  cases stop with
  | true => contradiction
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte, Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    have : s.drop (line s ++ r.1 ++ 10 :: r.2).length = (rest s).drop (r.1 ++ 10 :: r.2).length := by
      rw [append_assoc, length_append, ← drop_drop, drop_line_eq]
    rw [this]
    exact setextLines_atLF found (atLF_rest s)

theorem indentedLines_prefix (s : Text) : indentedLines s <+: s := by
  fun_induction indentedLines s with
  | case1 => exact prefix_rfl
  | case2 u after _ ih =>
    conv => rhs; rw [← line_rest after]
    simpa using ih
  | case3 => exact nil_prefix

theorem indentedLines_atLF {s : Text} (start : AtLF s) :
    AtLF (s.drop (indentedLines s).length) := by
  fun_induction indentedLines s with
  | case1 => simpa using start
  | case2 u after _ ih =>
    have : (u :: after).drop (u :: line after ++ indentedLines (rest after)).length =
        (rest after).drop (indentedLines (rest after)).length := by
      rw [length_append, ← drop_drop, length_cons, drop_succ_cons, drop_line_eq]
    rw [this]
    exact ih (atLF_rest after)
  | case3 => simpa using start

/-! ## Tables -/

theorem tableRows_prefix (s : Text) : tableRows s <+: s := by
  fun_induction tableRows s with
  | case1 => exact nil_prefix
  | case2 s => exact line_prefix s
  | case3 s _ more ih =>
    conv => rhs; rw [← line_rest s, next_eq more]
    simpa using ih

/-! ## Lines of a longer text -/

theorem last_append (s : Text) {t : Text} (more : t ≠ []) : (s ++ t).getLast? = t.getLast? := by
  cases t with
  | nil => contradiction
  | cons u t => simp [getLast?_append, getLast?_cons]

/-- What is left after at least one line. -/
def Past (src after : Text) : Prop :=
  ∃ c, src = c ++ after ∧ (after = [] ∨ c.getLast? = some 10)

theorem Past.trans {a b c : Text} (one : Past a b) (two : Past b c) : Past a c := by
  obtain ⟨x, rfl, _⟩ := one
  obtain ⟨y, rfl, h⟩ := two
  exact ⟨x ++ y, by simp, h.imp_right fun h => by simp [getLast?_append, h]⟩

theorem past_next (s : Text) : Past s (next s) := by
  by_cases more : rest s = []
  · exact ⟨s, by simp [next, more], .inl (by simp [next, more])⟩
  · refine ⟨line s ++ [10], ?_, .inr (by simp)⟩
    conv => lhs; rw [← line_rest s, next_eq more]
    simp

theorem scanLines_past {σ : Type} (step : σ → Text → σ × Bool) (s : σ) (src : Text) :
    (scanLines step s src).2 = src ∨ Past src (scanLines step s src).2 := by
  fun_induction scanLines step s src with
  | case1 => exact .inl rfl
  | case2 s src _ t more eq _ ih =>
    rcases ih with same | past
    · rw [same]; exact .inr (past_next src)
    · exact .inr ((past_next src).trans past)
  | case3 s src _ t more eq last =>
    split
    · exact .inr ⟨src, by simp, .inl rfl⟩
    · exact .inl rfl

/-! ## Where a token can end -/

/-- Behind a token the line has no visible unit any more, or the token ends with LF. -/
def Ended (raw left : Text) : Prop := blank (line left) = true ∨ raw.getLast? = some 10

theorem AtLF.blank {s : Text} (h : AtLF s) : blank (line s) = true := by
  rcases h with rfl | h
  · rfl
  · cases s with
    | nil => rfl
    | cons u s => obtain rfl : u = 10 := by simpa using h
                  rfl

theorem trimEnd_split (p : UInt16 → Bool) (s : Text) :
    ∃ t, s = trimEnd p s ++ t ∧ ∀ u ∈ t, p u = true := by
  refine ⟨(s.reverse.takeWhile p).reverse, ?_, ?_⟩
  · unfold trimEnd
    rw [← reverse_append, takeWhile_append_dropWhile, reverse_reverse]
  · intro u h
    exact all_eq_true.mp all_takeWhile u (mem_reverse.mp h)

theorem trimEnd_last {p : UInt16 → Bool} {s : Text} {u : UInt16}
    (h : (trimEnd p s).getLast? = some u) : p u = false := by
  unfold trimEnd at h
  rw [getLast?_reverse] at h
  have := head?_dropWhile_not p s.reverse
  rw [h] at this
  simpa using this

theorem blankUnit_cases {u : UInt16} (h : blankUnit u = true) : spaceTab u = true ∨ u = 10 := by
  simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at h
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq]
  exact h

theorem blank_line_append {b s : Text} (h : ∀ u ∈ b, blankUnit u = true) (lf : 10 ∈ b) :
    blank (line (b ++ s)) = true := by
  induction b with
  | nil => simp at lf
  | cons u b ih =>
    by_cases first : u = 10
    · subst first; rfl
    · have pad := (blankUnit_cases (h u (by simp))).resolve_right first
      have := ih (fun v m => h v (by simp [m])) (by simpa [Ne.symm first] using lf)
      simp only [blank, line] at this
      simp [blank, line, first, pad, this]

theorem blank_line_all {b : Text} (h : ∀ u ∈ b, blankUnit u = true) : blank (line b) = true := by
  by_cases lf : 10 ∈ b
  · simpa using blank_line_append (s := []) h lf
  · refine all_eq_true.mpr fun u m => ?_
    have m := (line_prefix b).subset m
    exact (blankUnit_cases (h u m)).resolve_right fun e => lf (e ▸ m)

/-- A raw without the blank lines at its end leaves them to the next token. -/
theorem trimmed_ended {src after : Text} (h : Past src after) :
    let raw := trimEnd blankUnit (src.take (src.length - after.length))
    raw <+: src ∧ blank (line (src.drop raw.length)) = true := by
  obtain ⟨c, rfl, ends⟩ := h
  have : (c ++ after).take ((c ++ after).length - after.length) = c := by simp
  simp only [this]
  obtain ⟨b, split, all⟩ := trimEnd_split blankUnit c
  refine ⟨(trimEnd_prefix _ _).trans (prefix_append _ _), ?_⟩
  have left : (c ++ after).drop (trimEnd blankUnit c).length = b ++ after := by
    generalize trimEnd blankUnit c = raw at split
    rw [split, append_assoc, drop_left]
  rw [left]
  rcases ends with rfl | last
  · simpa using blank_line_all all
  · refine blank_line_append all ?_
    have last : (trimEnd blankUnit c ++ b).getLast? = some 10 := by rwa [← split]
    cases b with
    | nil =>
      rw [append_nil] at last
      have := trimEnd_last last
      simp [blankUnit] at this
    | cons u b =>
      exact mem_of_getLast? (by rwa [last_append _ (by simp)] at last)

/-! ## Lists -/

theorem readItem_past (lexer : Lexer) (context : Context) (src : Text) :
    Past src (readItem lexer context src).2 := by
  have join {t : Text} (h : t = next src ∨ Past (next src) t) : Past src t := by
    rcases h with rfl | h
    · exact past_next src
    · exact (past_next src).trans h
  simp only [readItem]
  split
  · exact join (scanLines_past ..)
  · exact join (scanLines_past ..)

theorem readItems_past (lexer : Lexer) (context : Context) (mark : Option UInt16) (src : Text) :
    (readItems lexer context mark src).1 = [] ∧ (readItems lexer context mark src).2 = src ∨
      Past src (readItems lexer context mark src).2 := by
  fun_induction readItems lexer context mark src with
  | case1 src _ item items after eq ih =>
    rw [eq] at ih
    rcases ih with ⟨_, same⟩ | past
    · dsimp only at same ⊢; rw [same]; exact .inr (readItem_past ..)
    · exact .inr ((readItem_past ..).trans past)
  | case2 => exact .inl ⟨rfl, rfl⟩

theorem listToken_raw {lexer : Lexer} {context : Context} {last : Option Token} {src : Text}
    {t : Token} {defs : Links} (h : listToken lexer context last src = some (t, defs)) :
    listStart 3 src = true ∧ ∃ after, Past src after ∧
      t.raw = trimEnd blankUnit (src.take (src.length - after.length)) := by
  unfold listToken at h
  dsimp only at h
  generalize (last.any fun t => match t.info with | .textBlock .. | .definition .. => true | _ => false)
    = inText at h
  split at h
  · contradiction
  · rename_i start
    have start : listStart 3 src = true := by
      cases hs : listStart 3 src with
      | true => rfl
      | false => simp [hs] at start
    refine ⟨start, (readItems lexer context (markOf src) src).2, ?_⟩
    split at h
    · contradiction
    · rename_i final found
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      refine ⟨(readItems_past ..).resolve_left fun none => ?_, by rw [← h.1]; rfl⟩
      rw [none.1] at found
      simp at found

theorem line_consumed {src after c : Text} (eq : src = c ++ after)
    (ends : after = [] ∨ c.getLast? = some 10) : line src <+: c := by
  subst eq
  rcases ends with rfl | last
  · simpa using line_prefix c
  · have has := mem_of_getLast? last
    unfold line
    rw [takeWhile_append_not (by simpa using has)]
    exact takeWhile_prefix _

/-! ## Code and HTML -/

/-- All of the text, or something that ends with LF. -/
def Whole (r s : Text) : Prop := r = s ∨ r.getLast? = some 10

theorem space_whole (s : Text) : space s = [] ∨ Whole (space s) s := by
  unfold space
  dsimp only
  split
  · rename_i full
    exact .inr (.inl ((takeWhile_prefix _).eq_of_length (by simpa using full)))
  · cases h : (trimEnd spaceTab (s.takeWhile blankUnit)).getLast? with
    | none => exact .inl (getLast?_eq_none_iff.mp h)
    | some u =>
      have pad := trimEnd_last h
      have run := (trimEnd_prefix spaceTab (s.takeWhile blankUnit)).subset (mem_of_getLast? h)
      have := all_eq_true.mp all_takeWhile u run
      obtain rfl := (blankUnit_cases this).resolve_left (by simp [pad])
      exact .inr (.inr h)

theorem Whole.cons {r s : Text} (u : UInt16) (h : Whole r s) : Whole (u :: r) (u :: s) := by
  rcases h with rfl | h
  · exact .inl rfl
  · right
    cases r with
    | nil => simp at h
    | cons v r => rwa [getLast?_cons_cons]

theorem Whole.join {r t s : Text} (pre : r <+: s) (h : Whole t (s.drop r.length)) :
    Whole (r ++ t) s := by
  rcases h with rfl | h
  · exact .inl (drop_prefix pre)
  · right; rw [last_append _ (by rintro rfl; simp at h)]; exact h

theorem gapAfter_whole {s : Text} (start : AtLF s) : Whole (gapAfter s) s := by
  cases s with
  | nil => exact .inl rfl
  | cons u s =>
    obtain rfl : u = 10 := by simpa [AtLF] using start
    rcases space_whole s with none | whole
    · exact .inr (by simp [gapAfter, none])
    · exact whole.cons 10

theorem code_whole (s : Text) : code s = [] ∨ Whole (code s) s := by
  fun_induction code s with
  | case1 s _ first ih =>
    right
    have one : Whole first s := (Whole.join (line_prefix s) (by
      rw [drop_line_eq]; exact gapAfter_whole (atLF_rest s)))
    have pre : first <+: s := prefix_join (line_prefix s) (by
      rw [drop_line_eq]; exact gapAfter_prefix _)
    rcases ih with none | more
    · rw [none, append_nil]; exact one
    · exact Whole.join pre more
  | case2 => exact .inl rfl

/-- Blank lines at the end go, but not the LF before them. -/
theorem trimBlankLines_cases {s : Text} (h : visible s = true) :
    trimBlankLines s = s ∨ ∃ t, s = trimBlankLines s ++ 10 :: t := by
  have some := trimBlankLines_ne h
  unfold trimBlankLines at some ⊢
  dsimp only at some ⊢
  split
  · exact .inl rfl
  · rename_i many
    right
    split
    · rename_i none; rw [ite_eq_right many, ite_eq_left none] at some; contradiction
    · have tail := drop_prefix (trimEnd_prefix blankUnit s)
      have more : rest (s.drop (trimEnd blankUnit s).length) ≠ [] := by
        intro none
        have all := line_rest (s.drop (trimEnd blankUnit s).length)
        rw [none, append_nil] at all
        refine many ?_
        have : (s.drop (trimEnd blankUnit s).length).count 10 = 0 := by
          rw [← all, line, count_eq_zero]
          intro lf
          have := all_eq_true.mp all_takeWhile 10 lf
          simp at this
        omega
      refine ⟨next (s.drop (trimEnd blankUnit s).length), ?_⟩
      conv => lhs; rw [← tail, ← line_rest (s.drop (trimEnd blankUnit s).length), next_eq more]
      simp

theorem ended_of_split {r s t : Text} (pre : r <+: s) (h : s = r ++ 10 :: t) :
    Ended r (s.drop r.length) := by
  subst h
  exact .inl (by simp [blank, line])

theorem Whole.ended {r s : Text} (h : Whole r s) : Ended r (s.drop r.length) := by
  rcases h with rfl | h
  · exact .inl (by simp [blank, line])
  · exact .inr h

theorem html_ended {text s : Text} (pre : text <+: s) (whole : Whole text s)
    (h : visible text = true) :
    Ended (trimBlankLines text) (s.drop (trimBlankLines text).length) := by
  rcases trimBlankLines_cases h with same | ⟨t, split⟩
  · rw [same]; exact whole.ended
  · obtain ⟨after, rfl⟩ := pre
    refine ended_of_split (t := t ++ after) ((trimBlankLines_prefix _).trans (prefix_append _ _)) ?_
    conv => lhs; rw [split]
    simp

theorem codeRaw_ended {s : Text} (h : visible (code s) = true) :
    codeRaw s ≠ [] ∧ Ended (codeRaw s) (s.drop (codeRaw s).length) := by
  have pre := (trimBlankLines_prefix (code s)).trans (code_prefix s)
  have ends := html_ended (code_prefix s) ((code_whole s).resolve_left (by
    rintro none; rw [none] at h; simp [visible] at h)) h
  obtain ⟨a, u, b, eq, hit⟩ := visible_split h
  have keeps := trimBlankLines_keeps (a := a) (b := b) hit
  rw [← eq] at keeps
  have pad : spaceTab u = false := by
    cases p : spaceTab u with
    | false => rfl
    | true =>
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at p
      rcases p with rfl | rfl <;> simp [blankUnit] at hit
  obtain ⟨c, more⟩ := keeps
  have body : a ++ [u] <+: trimEnd spaceTab (trimBlankLines (code s)) := by
    rw [← more, append_assoc]
    exact trimEnd_keeps pad
  unfold codeRaw
  dsimp only
  split
  · rename_i cut
    simp only [Bool.and_eq_true, bne_iff_ne, ne_eq, beq_iff_eq] at cut
    obtain ⟨_, lf⟩ := cut
    obtain ⟨front, split⟩ := getLast?_eq_some_iff.mp lf
    rw [split, dropLast_concat]
    have lf : u ≠ 10 := by rintro rfl; simp [blankUnit] at hit
    constructor
    · rintro rfl
      rw [split, nil_append] at body
      have := body.length_le
      have : a = [] := by
        simp only [length_append, length_cons, length_nil] at this
        exact length_eq_zero_iff.mp (by omega)
      subst this
      simp at body
      exact lf body
    · obtain ⟨t, all⟩ := (trimEnd_prefix spaceTab (trimBlankLines (code s))).trans pre
      rw [split] at all
      exact ended_of_split (t := t) ⟨10 :: t, by simpa using all⟩ (by simpa using all.symm)
  · refine ⟨?_, ends⟩
    rintro none
    rw [none] at more
    simp at more

theorem toNextBlock_whole (s : Text) : Whole (toNextBlock s) s := by
  refine Whole.join (line_prefix s) ?_
  rw [drop_line_eq]
  rcases rest_cases s with none | ⟨t, more⟩
  · rw [none]; exact .inl rfl
  · rw [more]
    right
    cases h : ((10 :: t).takeWhile (· == 10)).getLast? with
    | none => simp at h
    | some u =>
      have := all_eq_true.mp all_takeWhile u (mem_of_getLast? h)
      rw [show u = 10 by simpa using this]

theorem Whole.take {n : Nat} {t s : Text} (h : Whole t (s.drop n)) : Whole (s.take n ++ t) s := by
  rcases h with rfl | h
  · exact .inl (take_append_drop n s)
  · right; rw [last_append _ (by rintro rfl; simp at h)]; exact h

theorem htmlBody_whole (closer : Text → Nat) (s : Text) : Whole (htmlBody closer s) s := by
  induction s with
  | nil => exact .inl rfl
  | cons u s ih =>
    rw [htmlBody_cons]
    split
    · exact ih.cons u
    · exact (toNextBlock_whole _).take

theorem htmlGap_whole (s : Text) : Whole (htmlGap s) s := by
  induction s with
  | nil => exact .inl rfl
  | cons u s ih =>
    rw [htmlGap_cons]
    split
    · rename_i gap
      right
      cases h : (trimEnd spaceTab ((u :: s).takeWhile blankUnit)).getLast? with
      | none => rw [getLast?_eq_none_iff.mp h] at gap; simp at gap
      | some v =>
        have run := (trimEnd_prefix spaceTab ((u :: s).takeWhile blankUnit)).subset (mem_of_getLast? h)
        have := all_eq_true.mp all_takeWhile v run
        rw [(blankUnit_cases this).resolve_left (by simp [trimEnd_last h])]
    · exact ih.cons u

theorem htmlAfter_whole {s : Text} {r : Text × Text} (h : htmlAfter s = some r) : Whole r.1 s := by
  unfold htmlAfter at h
  dsimp only at h
  repeat' split at h
  all_goals
    cases h
    try exact (htmlBody_whole _ _).take
    try exact (htmlGap_whole _).take
    try exact (toNextBlock_whole _).take

theorem html_whole {s : Text} {r : Text × Text} (h : html s = some r) :
    Whole r.1 s ∧ visible r.1 = true := by
  unfold html at h
  dsimp only at h
  split at h
  · rename_i open'
    simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at open'
    simp only [Option.map_eq_some_iff] at h
    obtain ⟨x, found, rfl⟩ := h
    refine ⟨(htmlAfter_whole found).take, ?_⟩
    have : s[indent s]? = some 60 := by simpa using open'.2
    have member : (60 : UInt16) ∈ s.take (indent s + 1) := by
      rw [take_add_one, this]; simp
    exact any_eq_true.mpr ⟨60, mem_append_left _ member, by decide⟩
  · contradiction

/-! ## Definitions -/

theorem labelEnd_suffix {s label after : Text} (h : labelEnd s = some (label, after)) :
    s = label ++ 93 :: after := by
  fun_induction labelEnd s generalizing label after with
  | case1 => contradiction
  | case2 u hit => cases h; simpa using hit
  | case3 => contradiction
  | case4 u v s hit => cases h; simpa using hit
  | case5 => contradiction
  | case6 u v s _ _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    simpa using ih found
  | case7 => contradiction
  | case8 u v s _ _ _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    simpa using ih found

theorem angleEnd_suffix {s inner after : Text} (h : angleEnd s = some (inner, after)) :
    s = inner ++ 62 :: after := by
  fun_induction angleEnd s generalizing inner after with
  | case1 => contradiction
  | case2 u hit => cases h; simpa using hit
  | case3 => contradiction
  | case4 u v s hit => cases h; simpa using hit
  | case5 => contradiction
  | case6 => contradiction
  | case7 u v s _ _ _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    simpa using ih found
  | case8 u v s _ _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    simpa using ih found

theorem destination_suffix {s target after : Text} (h : destination s = some (target, after)) :
    s = target ++ after := by
  unfold destination at h
  split at h
  · rename_i inner
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    simpa using angleEnd_suffix found
  · dsimp only at h
    split at h
    · contradiction
    · cases h
      exact (drop_prefix (takeWhile_prefix _)).symm

theorem titleEnd_suffix {close : UInt16} {s text after : Text}
    (h : titleEnd close s = some (text, after)) : s = text ++ close :: after := by
  fun_induction titleEnd close s generalizing text after with
  | case1 => contradiction
  | case2 u hit => cases h; simpa using hit
  | case3 => contradiction
  | case4 u v s hit => cases h; simpa using hit
  | case5 => contradiction
  | case6 u v s _ _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    simpa using ih found
  | case7 => contradiction
  | case8 u v s _ _ _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    simpa using ih found

theorem skipLine_suffix (s : Text) : skipLine s <:+ s := by
  unfold skipLine
  split
  · rename_i after eq
    have := dropWhile_suffix (l := s) spaceTab
    rw [eq] at this
    exact (dropWhile_suffix _).trans ((suffix_cons _ _).trans this)
  · exact dropWhile_suffix _

theorem rest_suffix (s : Text) : rest s <:+ s := dropWhile_suffix _

theorem title_suffix {s text left : Text} (h : title s = some (text, left)) :
    left <:+ s ∧ AtLF left := by
  unfold title at h
  dsimp only at h
  have skip := skipLine_suffix s
  generalize skipLine s = after at h skip
  split at h
  · contradiction
  · cases after with
    | cons u inner =>
      simp only [Option.bind_eq_some_iff] at h
      obtain ⟨close, _, r, found, last⟩ := h
      split at last
      · cases last
        have := titleEnd_suffix found
        refine ⟨(rest_suffix _).trans (IsSuffix.trans ?_ ((suffix_cons u inner).trans skip)), atLF_rest _⟩
        exact ⟨r.1 ++ [close], by rw [this]; simp⟩
      · contradiction
    | nil => contradiction

theorem definition_raw {s : Text} {d : Definition} (h : definition s = some d) :
    indent s ≤ 3 ∧ (s.drop (indent s)).head? = some 91 ∧
      ∃ left, AtLF left ∧ s = d.raw ++ left ∧ d.raw ≠ [] := by
  unfold definition at h
  dsimp only at h
  split at h
  · rename_i inner opening
    split at h
    · contradiction
    · rename_i near
      refine ⟨by omega, by rw [opening]; rfl, ?_⟩
      have part : 91 :: inner <:+ s := by rw [← opening]; exact drop_suffix _ _
      simp only [Option.bind_eq_some_iff] at h
      obtain ⟨⟨label, after⟩, found, h⟩ := h
      have one := labelEnd_suffix found
      split at h
      · contradiction
      · split at h
        · rename_i after eq
          dsimp only at eq
          subst eq
          simp only [Option.bind_eq_some_iff] at h
          obtain ⟨⟨target, more⟩, hit, h⟩ := h
          have two := destination_suffix hit
          have skip := skipLine_suffix after
          rw [two] at skip
          have tail : more <:+ inner := by
            refine ((suffix_append _ _).trans skip).trans ⟨label ++ [93, 58], ?_⟩
            rw [one]; simp
          have close {left : Text} (sub : left <:+ inner) : s.take (s.length - left.length) ++ left = s ∧
              s.take (s.length - left.length) ≠ [] := by
            have all := (sub.trans (suffix_cons 91 inner)).trans part
            have size := (suffix_cons 91 inner).length_le
            have more := part.length_le
            have less := sub.length_le
            obtain ⟨c, rfl⟩ := all
            refine ⟨by simp, ?_⟩
            intro none
            have := congrArg length none
            simp at this more less
            subst this
            simp at more
            omega
          dsimp only at h
          split at h
          · rename_i text left eq
            cases h
            obtain ⟨sub, lf⟩ := title_suffix eq
            obtain ⟨whole, some⟩ := close (sub.trans tail)
            exact ⟨left, lf, whole.symm, some⟩
          · split at h
            · cases h
              obtain ⟨whole, some⟩ := close ((rest_suffix more).trans tail)
              exact ⟨rest more, atLF_rest _, whole.symm, some⟩
            · contradiction
        · contradiction
  · contradiction

/-! ## Tables and text -/

theorem tableRows_whole (s : Text) : tableRows s = [] ∨ Whole (tableRows s) s := by
  fun_induction tableRows s with
  | case1 => exact .inl rfl
  | case2 s _ last =>
    refine .inr (.inl ?_)
    have := line_rest s
    rwa [last, append_nil] at this
  | case3 s _ more ih =>
    right
    rcases ih with none | all | lf
    · rw [none]; exact .inr (by simp)
    · left
      conv => rhs; rw [← line_rest s, next_eq more]
      rw [all]
    · right
      rw [show line s ++ 10 :: tableRows (next s) = (line s ++ [10]) ++ tableRows (next s) by simp,
        last_append _ (by rintro none; rw [none] at lf; simp at lf)]
      exact lf

theorem tableHeader_lines {s : Text} {header : Text × Text} (h : tableHeader s = some header) :
    rest s ≠ [] ∧ ∃ u ∈ line s, u ≠ 32 := by
  unfold tableHeader at h
  dsimp only at h
  split at h
  · rename_i ok
    simp only [Bool.and_eq_true, Bool.not_eq_true', isEmpty_eq_false_iff] at ok
    refine ⟨ok.1.2, ?_⟩
    obtain ⟨u, t, eq⟩ := exists_cons_of_ne_nil ok.1.1
    refine ⟨u, (dropWhile_suffix (· == 32)).subset (by rw [eq]; simp), ?_⟩
    have := head?_dropWhile_not (· == (32 : UInt16)) (line s)
    rw [eq] at this
    simpa using this
  · contradiction

/-- The raw of a table: two lines and the rows, without the LFs at the end. -/
theorem table_raw {s : Text} {header : Text × Text} (h : tableHeader s = some header) :
    let second := next s
    let raw := trimEnd (· == 10)
      (line s ++ 10 :: line second ++ (rest second).take 1 ++ tableRows (next second))
    raw <+: s ∧ raw ≠ [] ∧ AtLF (s.drop raw.length) := by
  obtain ⟨more, u, member, _⟩ := tableHeader_lines h
  dsimp only
  have whole : line s ++ 10 :: line (next s) ++ (rest (next s)).take 1 ++ tableRows (next (next s)) <+: s ∧
      Whole (line s ++ 10 :: line (next s) ++ (rest (next s)).take 1 ++ tableRows (next (next s))) s := by
    have split : s = (line s ++ [10]) ++ next s := by
      conv => lhs; rw [← line_rest s, next_eq more]
      simp
    have inner : line (next s) ++ ((rest (next s)).take 1 ++ tableRows (next (next s))) <+: next s ∧
        Whole (line (next s) ++ ((rest (next s)).take 1 ++ tableRows (next (next s)))) (next s) := by
      by_cases last : rest (next s) = []
      · have all := line_rest (next s)
        rw [last, append_nil] at all
        have none : next (next s) = [] := by rw [next, last]; rfl
        have : tableRows [] = [] := by rw [tableRows]; rfl
        rw [last, none, this]
        simp only [take_nil, append_nil, all]
        exact ⟨prefix_rfl, .inl rfl⟩
      · have eq := next_eq last
        constructor
        · conv => rhs; rw [← line_rest (next s), eq]
          rw [eq]
          simpa using tableRows_prefix _
        · rw [eq]
          simp only [take_succ_cons, take_zero, singleton_append]
          rcases tableRows_whole (next (next s)) with none | all | lf
          · rw [none]; exact .inr (by simp)
          · left
            conv => rhs; rw [← line_rest (next s), eq]
            rw [all]
          · right
            rw [show line (next s) ++ 10 :: tableRows (next (next s)) =
                (line (next s) ++ [10]) ++ tableRows (next (next s)) by simp,
              last_append _ (by rintro none; rw [none] at lf; simp at lf)]
            exact lf
    have join : line s ++ 10 :: line (next s) ++ (rest (next s)).take 1 ++ tableRows (next (next s)) =
        (line s ++ [10]) ++ (line (next s) ++ ((rest (next s)).take 1 ++ tableRows (next (next s)))) := by
      simp
    rw [join]
    obtain ⟨pre, ends⟩ := inner
    generalize line (next s) ++ ((rest (next s)).take 1 ++ tableRows (next (next s))) = t at pre ends ⊢
    constructor
    · conv => rhs; rw [split]
      exact (prefix_append_right_inj _).mpr pre
    · rcases ends with rfl | lf
      · exact .inl split.symm
      · right; rw [last_append _ (by rintro rfl; simp at lf)]; exact lf
  obtain ⟨pre, ends⟩ := whole
  have first : u ∈ line s ++ 10 :: line (next s) ++ (rest (next s)).take 1 ++ tableRows (next (next s)) := by
    simp [member]
  generalize line s ++ 10 :: line (next s) ++ (rest (next s)).take 1 ++ tableRows (next (next s)) = t
    at pre ends first ⊢
  obtain ⟨b, split, all⟩ := trimEnd_split (· == 10) t
  have lf : u ≠ 10 := by
    have := all_eq_true.mp all_takeWhile u member
    simpa using this
  refine ⟨(trimEnd_prefix _ _).trans pre, ?_, ?_⟩
  · intro none
    rw [none, nil_append] at split
    exact lf (by simpa using all u (split ▸ first))
  · obtain ⟨after, rfl⟩ := pre
    have left : (t ++ after).drop (trimEnd (· == 10) t).length = b ++ after := by
      generalize trimEnd (· == 10) t = raw at split
      rw [split, append_assoc, drop_left]
    rw [left]
    cases b with
    | cons v b => exact .inr (by simpa using all v (by simp))
    | nil =>
      rw [append_nil] at split
      rcases ends with same | last
      · have : after = [] := by simpa using same
        exact .inl (by simp [this])
      · rw [split] at last
        have := trimEnd_last last
        simp at this

theorem indentedLines_first {s : Text} (more : indentedLines s ≠ []) (start : AtLF s) :
    ∃ t, indentedLines s = 10 :: t := by
  cases s with
  | nil => exact (more (by rw [indentedLines])).elim
  | cons u s =>
    obtain rfl : u = 10 := by simpa [AtLF] using start
    rw [indentedLines_cons] at more ⊢
    split
    · exact ⟨_, rfl⟩
    · rename_i no; rw [ite_eq_right no] at more; contradiction

/-- Where the last line of a text starts, without the LF before it. -/
theorem last_line {a b : Text} :
    let raw := a ++ 10 :: b
    let start := (raw.reverse.dropWhile (· != 10)).length - 1
    a.length ≤ start ∧ raw[start]? = some 10 := by
  dsimp only
  have has : (10 : UInt16) ∈ (a ++ 10 :: b).reverse := by simp
  have whole := takeWhile_append_dropWhile (p := fun u : UInt16 => u != 10) (l := (a ++ 10 :: b).reverse)
  obtain ⟨t, eq⟩ : ∃ t, (a ++ 10 :: b).reverse.dropWhile (· != 10) = 10 :: t := by
    cases h : (a ++ 10 :: b).reverse.dropWhile (· != 10) with
    | nil =>
      rw [h, append_nil] at whole
      rw [← whole] at has
      have := all_eq_true.mp all_takeWhile 10 has
      simp at this
    | cons u t =>
      have := head?_dropWhile_not (fun u : UInt16 => u != 10) (a ++ 10 :: b).reverse
      rw [h] at this
      exact ⟨t, by rw [show u = 10 by simpa using this]⟩
  have short : ((a ++ 10 :: b).reverse.takeWhile (· != 10)).length ≤ b.length := by
    have : (a ++ 10 :: b).reverse = b.reverse ++ 10 :: a.reverse := by simp
    rw [this, takeWhile_append]
    split
    · simp
    · simpa using (takeWhile_sublist (l := b.reverse) (fun u : UInt16 => u != 10)).length_le
  generalize hw : (a ++ 10 :: b).reverse.takeWhile (· != 10) = w at whole short
  have size := congrArg length whole
  rw [eq] at whole size ⊢
  simp only [length_append, length_cons, length_reverse] at size
  simp only [length_cons, Nat.add_sub_cancel]
  refine ⟨by omega, ?_⟩
  have back := congrArg reverse whole
  rw [reverse_reverse] at back
  rw [← back]
  simp

theorem textRaw {s : Text} (some : line s ≠ []) :
    let more := indentedLines (rest s)
    let raw := line s ++ more
    let start := (raw.reverse.dropWhile (· != 10)).length - 1
    (raw <+: s ∧ raw ≠ [] ∧ AtLF (s.drop raw.length)) ∧
    (more ≠ [] → raw.take start <+: s ∧ raw.take start ≠ [] ∧ AtLF (s.drop (raw.take start).length)) := by
  dsimp only
  have pre : line s ++ indentedLines (rest s) <+: s := by
    conv => rhs; rw [← line_rest s]
    exact (prefix_append_right_inj _).mpr (indentedLines_prefix _)
  refine ⟨⟨pre, by simp [some], ?_⟩, fun more => ?_⟩
  · have : s.drop (line s ++ indentedLines (rest s)).length =
        (rest s).drop (indentedLines (rest s)).length := by
      rw [length_append, ← drop_drop, drop_line_eq]
    rw [this]
    exact indentedLines_atLF (atLF_rest s)
  · obtain ⟨t, eq⟩ := indentedLines_first more (atLF_rest s)
    rw [eq] at pre ⊢
    obtain ⟨long, lf⟩ := last_line (a := line s) (b := t)
    generalize ((line s ++ 10 :: t).reverse.dropWhile (· != 10)).length - 1 = start at long lf ⊢
    have inside : start < (line s ++ 10 :: t).length := by
      have := congrArg Option.isSome lf
      simpa using this
    have size : ((line s ++ 10 :: t).take start).length = start := by
      rw [length_take]; omega
    have pos := length_pos_iff.mpr some
    refine ⟨(take_prefix _ _).trans pre, ?_, ?_⟩
    · intro none
      rw [none] at size
      simp at size; omega
    · right
      rw [size, head?_drop]
      obtain ⟨after, eq⟩ := pre
      rw [← eq, getElem?_append_left inside, lf]

end Incremental.Marked
