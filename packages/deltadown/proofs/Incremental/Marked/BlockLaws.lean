import Incremental.Blocks
import Incremental.Marked.ListLaws

/-!
# Simple blocks with blank lines between them

The stream reads titles, quotes of one line and paragraphs without Marked. Here each of them is
the token that the model reads, and a blank line separates it from any text below.
-/
namespace Incremental.Marked
open List

/-! ## Trimming -/

theorem spaceTab_space {u : UInt16} (h : spaceTab u = true) : BlockCuts.space u = true := by
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at h
  rcases h with rfl | rfl <;> decide

theorem trim_comm (p : UInt16 → Bool) (s : Text) : trimStart p (trimEnd p s) = trimEnd p (trimStart p s) := by
  have parts := takeWhile_append_dropWhile (p := p) (l := s)
  have head := head?_dropWhile_not p s
  have all : ∀ u ∈ s.takeWhile p, p u = true := all_eq_true.mp all_takeWhile
  unfold trimStart
  generalize s.takeWhile p = a at parts all
  generalize s.dropWhile p = b at parts head
  subst parts
  cases b with
  | nil =>
    rw [append_nil]
    have : trimEnd p a = [] := by
      have := trimEnd_all (p := p) (s := []) all
      rwa [nil_append] at this
    rw [this]; rfl
  | cons u b =>
    have first : p u = false := by simpa using head
    rw [trimEnd_behind ⟨u, mem_cons_self, first⟩, dropWhile_append_of_pos all]
    obtain ⟨b', eq⟩ := trimEnd_keeps (p := p) (a := []) (b := b) first
    rw [nil_append, nil_append] at eq
    rw [← eq]
    simp [first]

/-- Without an LF only spaces and tabs are blank. -/
theorem trimEnd_line {s : Text} (single : 10 ∉ s) : trimEnd blankUnit s = trimEnd spaceTab s := by
  have same : ∀ u ∈ s.reverse, blankUnit u = spaceTab u := by
    intro u member
    have : u ≠ 10 := by rintro rfl; exact single (mem_reverse.mp member)
    simp [blankUnit, HtmlGap.horizontal, this]
  unfold trimEnd
  generalize s.reverse = r at same
  congr 1
  induction r with
  | nil => rfl
  | cons u r ih =>
    rw [dropWhile_cons, dropWhile_cons, same u mem_cons_self, ih fun v member => same v (mem_cons_of_mem _ member)]

/-! ## Titles -/

/-- The heading with this raw and text. -/
def titleToken (raw text : Text) (tokens : List Token) : Token :=
  .node raw (.heading (raw.takeWhile (· == 35)).length text) tokens

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer} {line z : Text}

theorem stops_line (single : 10 ∉ line) (stops : Stops z) : Marked.line (line ++ z) = line := by
  rcases stops with rfl | rfl | ⟨r, rfl⟩
  · rw [append_nil]; exact (line_whole single).1
  · exact line_line single
  · exact line_line single

theorem title_step (h : Blocks.title line = true) (stops : Stops z) :
    step unicode lexer context none (line ++ z) =
      some (single line (.heading (line.takeWhile (· == 35)).length (Blocks.titleText line))) := by
  have parts := takeWhile_append_dropWhile (p := (· == 35)) (l := line)
  have marks : ∀ u ∈ line.takeWhile (· == 35), u = 35 := fun u member => by
    simpa using all_eq_true.mp all_takeWhile u member
  unfold Blocks.title at h
  dsimp only at h
  generalize Blocks.titleText line = text at h ⊢
  generalize hrun : line.takeWhile (· == 35) = run at h parts marks ⊢
  obtain ⟨count, h⟩ := Bool.and_eq_true_iff.mp h
  have count : 1 ≤ run.length ∧ run.length ≤ 6 := of_decide_eq_true count
  split at h
  · rename_i t eq
    rw [eq] at parts
    simp only [Bool.and_eq_true] at h
    obtain ⟨units, same⟩ := h
    have same : text = trimEnd spaceTab (trimStart spaceTab t) := beq_iff_eq.mp same
    have units : ∀ u ∈ t, u ≠ 10 ∧ u ≠ 35 := fun u member => by
      have := all_eq_true.mp units u member
      simp only [Bool.not_eq_true', contains_eq_mem, decide_eq_false_iff_not, mem_cons, not_or] at this
      exact ⟨this.1, this.2.1⟩
    have noLF : 10 ∉ 32 :: t := by
      simp only [mem_cons, not_or]
      exact ⟨by decide, fun member => (units 10 member).1 rfl⟩
    have single : 10 ∉ line := by
      rw [← parts]
      intro member
      rcases mem_append.mp member with member | member
      · exact absurd (marks 10 member) (by decide)
      · exact noLF member
    have whole := stops_line single stops
    obtain ⟨r, first⟩ : ∃ r, line = 35 :: r := by
      cases run with
      | nil => simp at count
      | cons v run => obtain rfl := marks v mem_cons_self; exact ⟨run ++ 32 :: t, by rw [← parts]; rfl⟩
    have seen : blankUnit 35 = false := by decide
    have hashes : (line ++ z).takeWhile (· == 35) = run := by
      rw [← parts, append_assoc]
      exact (takeWhile_name (fun v member => by simpa using marks v member) fun v first => by
        obtain rfl : 32 = v := by simpa using first
        decide).1
    have starts : headingStart 3 (line ++ z) = true := by
      have shown : headingStart 3 (line ++ z) = (fun s : Text =>
          let n := (s.takeWhile (· == 35)).length
          1 ≤ n && n ≤ 6 && breaks (s.drop n)) (line ++ z) := by
        unfold headingStart
        rw [first, cons_append]
        exact within_shown (n := 0) seen (by omega)
      rw [shown]
      dsimp only
      rw [hashes, ← parts, append_assoc, drop_left]
      simp [count.1, count.2, breaks, blankUnit]
    have noIndent : indent (line ++ z) = 0 := by rw [first]; simp [indent]
    have found : heading (line ++ z) = some (run.length, text) := by
      have noHash : trimEnd (· == 35) (trimEnd blankUnit (32 :: t)) = trimEnd blankUnit (32 :: t) := by
        refine trimEnd_self fun v h => ?_
        have member := (trimEnd_prefix blankUnit (32 :: t)).subset (mem_of_getLast? h)
        rcases mem_cons.mp member with rfl | member
        · decide
        · simpa using (units v member).2
      unfold heading
      rw [starts]
      simp only [↓reduceIte]
      rw [whole, noIndent, drop_zero, hrun]
      conv => lhs; rw [← parts]
      rw [drop_left, noHash]
      simp only [bne_self_eq_false, Bool.false_and, Bool.false_eq_true, ↓reduceIte]
      rw [trimEnd_line noLF, trim_comm, same]
      rfl
    rw [step_iff]
    have shape : line ++ z = spaces 0 ++ 35 :: (r ++ z) := by rw [first]; rfl
    refine .inr ⟨by rw [shape]; exact spaceStep_no seen, .inr ⟨by rw [shape]; exact codeStep_no seen (by omega),
      .inr ⟨by rw [shape]; exact fenceStep_no seen (by omega) (by decide) (by decide), .inl ?_⟩⟩⟩
    unfold headingStep
    rw [found, whole]
    rfl
  · contradiction

theorem title_more (h : Blocks.title line = true) : line ≠ [] := by
  rintro rfl; simp [Blocks.title] at h

end

/-! ## A line that starts with a pipe -/

theorem flat_pipe {s : Text} (h : Blocks.pipeLine s = true) : Flat s := by
  simp only [Blocks.pipeLine, Blocks.pipeMarker, Bool.and_eq_true, Bool.not_eq_true', Bool.or_eq_false_iff,
    decide_eq_false_iff_not] at h
  obtain ⟨⟨_, units⟩, ⟨marker, www⟩, scheme⟩ := h
  have no : ∀ u ∈ s, u ≠ 10 ∧ u ≠ 60 ∧ u ∉ ([92, 96, 42, 95, 91, 126, 64, 38] : Text) := by
    intro u member
    have one := all_eq_true.mp units u member
    have two := any_eq_false.mp marker u member
    simp only [Pipes.allowed, Bool.and_eq_true, bne_iff_ne] at one
    exact ⟨one.1, one.2.1.1.2, fun h => two (contains_iff_mem.mpr h)⟩
  have ticks : 96 ∉ s := fun h => (no 96 h).2.2 (by decide)
  refine ⟨?_, by rw [count_eq_zero.mpr ticks]; omega, www_lower www, scheme, fun sub => (no 38 (sub.subset (by decide))).2.2 (by decide)⟩
  have all {t : Text} (sub : t ⊆ s) (prev : UInt16) : flatScan prev t = true := by
    induction t generalizing prev with
    | nil => rfl
    | cons u t ih =>
      have one := no u (sub mem_cons_self)
      simp only [mem_cons, not_mem_nil, or_false, not_or] at one
      have quiet : u ∉ loud := fun h => by
        rw [show loud = [10, 60, 64, 91, 92] by decide] at h
        simp [one] at h
      rw [flatScan, ih (fun v h => sub (mem_cons_of_mem _ h)), Bool.and_true]
      simp [flatUnit, quiet, one]
  exact all (fun _ h => h) 0

theorem pipe_law {context : Context} (plain : context.column = none) {unicode : Unicode} (sound : unicode.Sound)
    (links : Links) {raw : Text} (h : Blocks.pipeLine raw = true) :
    parse context unicode links raw = [plainToken context raw] ∧ definitions context unicode raw = [] := by
  have first : raw.head? = some 124 := by
    simp only [Blocks.pipeLine, Bool.and_eq_true, beq_iff_eq] at h
    exact h.1.1
  obtain ⟨t, eq⟩ := head?_eq_some_iff.mp first
  exact plain_alone plain sound (flat_pipe h) ⟨124, t, eq, .inr rfl⟩

/-! ## A quote of one line -/

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer} {u : UInt16} {t z : Text}

theorem follow_stops (stops : Stops z) : Follow z := by
  rcases stops with rfl | rfl | ⟨r, rfl⟩
  · exact .inl rfl
  · exact .inr ⟨[], rfl, rfl⟩
  · exact .inr ⟨10 :: r, rfl, rfl⟩

/-- The line alone is the quote. -/
theorem quoteSource_line {l : Text} (single : 10 ∉ l) (stops : Stops z) :
    quoteSource true (62 :: l ++ z) = 62 :: l ++ z.take 1 := by
  have line := quoteLine_marked (first := true) single (follow_stops stops)
  have start : quoteStart 3 (62 :: l ++ z) = true := quoteStart_marked _
  have behind : (62 :: l ++ z).drop (62 :: l ++ z.take 1).length = z.drop 1 := by
    conv => lhs; rw [show 62 :: l ++ z = (62 :: l ++ z.take 1) ++ z.drop 1 by rw [append_assoc, take_append_drop]]
    exact drop_left
  have stop : quoteSource false (z.drop 1) = [] := by
    have : quoteStart 3 (z.drop 1) = false := by rcases stops with rfl | rfl | ⟨r, rfl⟩ <;> rfl
    rw [quoteSource_eq, ite_eq_right (by rw [this]; simp)]
  rw [quoteSource_eq, line, ite_eq_left ⟨start, by simp, by simp⟩, behind, stop, append_nil]

theorem quotePrefix_stop {fence l marked : Text} {depth' n i column content depth start : Nat} (here : l[i]? = some u)
    (leads : Leads u) (near : column < content + 4) :
    quotePrefix fence depth' l (n + 1) i column content depth start marked =
      (i, column, content, depth, start, marked) := by
  have tab := blank_tab leads.seen
  have other : (u == 62) = false := by simpa using leads.not (v := 62) (by decide)
  rw [quotePrefix, ite_eq_right (by omega), here]
  dsimp only
  rw [tab, other]
  rfl

/-- Tabs in the text stay. -/
theorem expandQuoteTabs_line (leads : Leads u) (t : Text) :
    expandQuoteTabs [] 0 [62 :: 32 :: u :: t] = [62 :: 32 :: u :: t] := by
  have place : quotePrefix [] 0 (62 :: 32 :: u :: t) (62 :: 32 :: u :: t).length 0 0 0 0 0 [] = (2, 2, 2, 1, 1, [62]) := by
    have two : quotePrefix [] 0 (62 :: 32 :: u :: t) (t.length + 1) 2 2 2 1 1 [62] = (2, 2, 2, 1, 1, [62]) :=
      quotePrefix_stop rfl leads (by omega)
    have one : quotePrefix [] 0 (62 :: 32 :: u :: t) (t.length + 2) 1 1 2 1 1 [62] = (2, 2, 2, 1, 1, [62]) := by
      rw [quotePrefix]; exact two
    rw [show (62 :: 32 :: u :: t).length = t.length + 3 from rfl, quotePrefix]
    exact one
  unfold expandQuoteTabs
  rw [place]
  dsimp only
  rw [show ((1 : Nat) == 0) = false from rfl, show ((1 : Nat) != 0) = true from rfl]
  simp only [↓reduceIte, Bool.false_eq_true, isEmpty_nil, Bool.not_true, drop_succ_cons, drop_zero]
  change (if listStart 3 (u :: t) = true then [62 :: 32 :: u :: t] else
    (62 :: 32 :: u :: t) :: expandQuoteTabs ((fenceOpen (u :: t)).getD []) 1 []) = _
  rw [leads.noList]
  rfl

/-- The quote of one line, and its blocks are those of the text. The text can have tabs. -/
theorem quoteToken_line (leads : Leads u) (single : 10 ∉ u :: t) (plain : context.column = none)
    (stops : Stops z) :
    let out := lexer.run { context with top := true, inQuote := true, column := none } [] (u :: t)
    quoteToken lexer context (62 :: 32 :: u :: t ++ z) =
      some (.node (62 :: 32 :: u :: t) (.quote (u :: t)) out.1, out.2) := by
  have single' : 10 ∉ 62 :: 32 :: u :: t := by
    simp only [mem_cons, not_or] at single ⊢
    exact ⟨by decide, by decide, single⟩
  have source := quoteSource_line (l := 32 :: u :: t) (fun member => single' (mem_cons_of_mem _ member)) stops
  have trimmed : trimEnd (· == 10) (62 :: 32 :: u :: t ++ z.take 1) = 62 :: 32 :: u :: t := by
    rw [trimEnd_all (by rcases stops with rfl | rfl | ⟨r, rfl⟩ <;> simp)]
    exact trimEnd_self fun v last => by
      simpa using fun h : v = 10 => single' (h ▸ mem_of_getLast? last)
  dsimp only
  unfold quoteToken
  rw [source]
  dsimp only
  rw [trimmed, lines, splitOn_eq_singleton single', ite_eq_right (by simp)]
  generalize (62 :: 32 :: u :: t ++ z.take 1).contains 9 = tabs
  generalize hq : (⟨context, (62 :: 32 :: u :: t ++ z).length, [62 :: 32 :: u :: t], tabs⟩ : QuoteInput) = q
  have rows : q.lines = [62 :: 32 :: u :: t] := by rw [← hq]
  have flat : q.context.column.isSome = false := by rw [← hq, plain]; rfl
  have known : q.context = context := by rw [← hq]
  have strip (s : Quote) (none : s.replay = Option.none) (offset : Nat) :
      (q.strip s true offset (62 :: 32 :: u :: t)).1 = u :: t := by
    have place : (62 :: 32 :: u :: t).idxOf 62 = 0 := by simp
    unfold QuoteInput.strip
    rw [quoteStart_marked, place]
    cases q.tabs <;> simp [HtmlGap.horizontal]
  have given : (if q.tabs && (Option.none : Option Token).isNone && q.context.top && !q.context.inQuote
      then expandQuoteTabs [] 0 [62 :: 32 :: u :: t] else [62 :: 32 :: u :: t]) = [62 :: 32 :: u :: t] := by
    split
    · exact expandQuoteTabs_line leads t
    · rfl
  have one : unlines [u :: t] = u :: t := by simp [unlines]
  have step : ∃ s, q.step lexer {} = (s, false) ∧
      s.tokens = (lexer.run { context with top := true, inQuote := true, column := none } [] (u :: t)).1 ∧
      s.defs = (lexer.run { context with top := true, inQuote := true, column := none } [] (u :: t)).2 ∧
      s.text = [u :: t] ∧ s.offset = (62 :: 32 :: u :: t).length + 1 := by
    rw [quoteStep_eq]
    dsimp only
    have all : chunkSize (q.lines.drop 0) = 1 := by
      rw [rows]
      simp [chunkSize, quoteStart_marked]
    rw [Option.isSome_none, ite_eq_right (by simp), all, rows, drop_zero,
      show [62 :: 32 :: u :: t].take 1 = [62 :: 32 :: u :: t] from rfl, given]
    have inside := strip {} rfl 0
    have column (s : Quote) : q.column s = none := by unfold QuoteInput.column; rw [flat, Bool.and_false]; rfl
    unfold QuoteInput.stripAll QuoteInput.stripAll
    rw [show [62 :: 32 :: u :: t].headD [] = 62 :: 32 :: u :: t from rfl]
    generalize q.strip {} true 0 (62 :: 32 :: u :: t) = out at inside
    obtain ⟨text, place⟩ := out
    dsimp only at inside
    subst inside
    dsimp only
    rw [column]
    unfold QuoteInput.after
    dsimp only
    rw [ite_eq_left (by rw [rows]; simp), known, one]
    exact ⟨_, rfl, rfl, rfl, rfl, by simp⟩
  obtain ⟨s, eq, tokens, defs, text, offset⟩ := step
  have loop : q.loop lexer (2 * [62 :: 32 :: u :: t].length) {} = s := by
    change q.loop lexer (1 + 1) {} = s
    unfold QuoteInput.loop
    rw [eq]; rfl
  rw [loop, tokens, defs, text, offset, show (62 :: 32 :: u :: t).length + 1 - 1 = (62 :: 32 :: u :: t).length from rfl, take_left,
    one]

end

/-! ## The first block of a text -/

section
variable {context : Context} {unicode : Unicode} {raw z rest : Text}

theorem titleLine_first (h : Blocks.title raw = true) (stops : Stops z) :
    First context unicode raw z (.heading (raw.takeWhile (· == 35)).length (Blocks.titleText raw)) [] :=
  .of_step (title_more h) (title_step h stops)

theorem quotedLine_first {u : UInt16} {t : Text} (leads : Leads u) (single : 10 ∉ u :: t) (plain : context.column = none)
    (stops : Stops z) : First context unicode (62 :: 32 :: u :: t) z (.quote (u :: t))
      [.node (u :: t) (.paragraph (u :: t) (u :: t)) []] := by
  refine .of_step (by simp) ?_
  obtain ⟨n, size⟩ : ∃ n, (62 :: 32 :: u :: t ++ z).length = n + 1 := ⟨(32 :: u :: t ++ z).length, rfl⟩
  have inside : (level unicode (n + 1)).run { context with top := true, inQuote := true, column := none } [] (u :: t) =
      ([.node (u :: t) (.paragraph (u :: t) (u :: t)) []], []) := by
    have := line_blocks (context := { context with top := true, inQuote := true, column := none }) (unicode := unicode)
      rfl (.inl leads) single
    rw [blocks_level unicode (n := n) (by simp only [length_append, length_cons] at size ⊢; omega)] at this
    simp only [level, getLast?_nil, dropLast_nil, nil_append]
    exact this
  have quote : quoteStep (level unicode (n + 1)) context (62 :: 32 :: u :: t ++ z) =
      some (Marked.single (62 :: 32 :: u :: t) (.quote (u :: t)) [.node (u :: t) (.paragraph (u :: t) (u :: t)) []]) := by
    have token := quoteToken_line (lexer := level unicode (n + 1)) leads single plain stops
    dsimp only at token
    unfold quoteStep
    rw [token, inside]; rfl
  have seen : blankUnit 62 = false := by decide
  have shape : 62 :: 32 :: u :: t ++ z = spaces 0 ++ 62 :: (32 :: u :: t ++ z) := rfl
  rw [size, step_iff]
  rw [shape] at quote ⊢
  exact .inr ⟨spaceStep_no seen, .inr ⟨codeStep_no seen (by omega),
    .inr ⟨fenceStep_no seen (by omega) (by decide) (by decide),
    .inr ⟨headingStep_no seen (by omega) (by decide),
    .inr ⟨hrStep_no seen (by omega) (by decide) (by decide) (by decide), .inl quote⟩⟩⟩⟩⟩

end

/-! ## The laws for titles, quotes and paragraphs -/

/-- The quote of one line with this raw and text. -/
def quotedToken (raw text : Text) (tokens : List Token) : Token :=
  .node raw (.quote text) [.node text (.paragraph text text) tokens]

section
variable {context : Context} {unicode : Unicode} {raw rest : Text}

theorem quoted_parts (sound : unicode.Sound) (h : Blocks.quoted unicode.toUnicode raw = true) :
    ∃ u t, raw = 62 :: 32 :: u :: t ∧ Leads u ∧ 10 ∉ u :: t := by
  unfold Blocks.quoted at h
  split at h
  · rename_i text
    obtain ⟨start, units⟩ := Bool.and_eq_true_iff.mp h
    obtain ⟨u, t, rfl, leads⟩ := letter_first sound start
    refine ⟨u, t, rfl, leads, fun member => ?_⟩
    have := all_eq_true.mp units 10 member
    simp at this
  · contradiction

theorem heading_law (links : Links) {line ending : Text} (h : Blocks.title line = true)
    (ends : ending = [] ∨ ending = [10]) : parse context unicode links (line ++ ending) =
      [titleToken (line ++ ending) (Blocks.titleText line) (inline unicode links (Blocks.titleText line))] ∧
    definitions context unicode (line ++ ending) = [] := by
  have made := (titleLine_first (context := context) (unicode := unicode) h (ends.imp_right .inl)).alone ends links
  have marks : (line ++ ending).takeWhile (· == 35) = line.takeWhile (· == 35) := by
    rw [takeWhile_append, ite_eq_right ?_]
    intro all
    have parts := congrArg length (takeWhile_append_dropWhile (p := (· == 35)) (l := line))
    have none : line.dropWhile (· == 35) = [] := by
      rw [length_append] at parts
      exact length_eq_zero_iff.mp (by omega)
    unfold Blocks.title at h
    rw [none] at h
    simp at h
  rwa [titleToken, marks]

theorem quote_law (sound : unicode.Sound) (plain : context.column = none) (links : Links) {text ending : Text}
    (h : Blocks.quoted unicode.toUnicode (62 :: 32 :: text) = true) (ends : ending = [] ∨ ending = [10]) :
    parse context unicode links (62 :: 32 :: text ++ ending) =
      [quotedToken (62 :: 32 :: text ++ ending) text (inline unicode links text)] ∧
    definitions context unicode (62 :: 32 :: text ++ ending) = [] := by
  obtain ⟨u, t, eq, leads, single⟩ := quoted_parts sound h
  obtain rfl : text = u :: t := by simpa using eq
  exact (quotedLine_first leads single plain (ends.imp_right .inl)).alone ends links

/-- What the law for a blank line says about a block. -/
theorem first_law {info : Info} {children : List Token} {links : Links} {token : Token}
    (alone : First context unicode raw [] info children)
    (gap : First context unicode raw ([10, 10] ++ rest) info children)
    (read : parse context unicode links raw = [token]) (anew : Anew rest) (none : definitions context unicode rest = []) :
    parse context unicode links (raw ++ ([10, 10] ++ rest)) = token :: spaceToken [10, 10] :: parse context unicode links rest ∧
    definitions context unicode (raw ++ ([10, 10] ++ rest)) = [] := by
  have one := (alone.alone (.inl rfl) links).1
  rw [append_nil, read, cons.injEq] at one
  rw [one.1]
  exact gap.gap anew none links

/-- A title, a quote of one line or a paragraph, a blank line, and other text. -/
theorem block_gap_law (plain : context.column = none) (sound : unicode.Sound) (links : Links) {token : Token}
    (h : Blocks.title raw = true ∨ Blocks.quoted unicode.toUnicode raw = true ∨
      Blocks.paragraph unicode.toUnicode raw = true ∧ context.admits (raw ++ ([10, 10] ++ rest)) = true)
    (read : parse context unicode links raw = [token])
    (free : Blocks.paragraph unicode.toUnicode raw = true → Quick.unlabelled (raw ++ ([10, 10] ++ rest)) = true)
    (anew : Anew rest) (none : definitions context unicode rest = []) :
    parse context unicode links (raw ++ ([10, 10] ++ rest)) = token :: spaceToken [10, 10] :: parse context unicode links rest ∧
    definitions context unicode (raw ++ ([10, 10] ++ rest)) = [] := by
  have stops : Stops ([10, 10] ++ rest) := .inr (.inr ⟨rest, rfl⟩)
  rcases h with h | h | h
  · exact first_law (titleLine_first h (.inl rfl)) (titleLine_first h stops) read anew none
  · obtain ⟨u, t, rfl, leads, single⟩ := quoted_parts sound h
    exact first_law (quotedLine_first leads single plain (.inl rfl)) (quotedLine_first leads single plain stops)
      read anew none
  · obtain ⟨h, admits⟩ := h
    have free := free h
    simp only [Blocks.paragraph, Bool.and_eq_true, bne_iff_ne] at h
    obtain ⟨⟨⟨prose, ended⟩, last⟩, _⟩ := h
    obtain ⟨_, _, _, _, _, _, _, here, _⟩ := prose_parts sound (view_open last) prose
    have below := prose_first plain sound (view_lf raw) ended (after := [10, 10] ++ rest) ⟨_, rfl⟩ stops free admits
    rw [text_lf last] at below
    exact first_law (prose_first plain sound (view_open last) prose (after := []) rfl (.inl rfl)
      (by rwa [append_nil]) (by rw [append_nil]; exact Context.admits_less admits)) below read anew none

/-- One more LF starts no definition. -/
theorem unlabelled_lf (h : Quick.unlabelled (raw ++ [10]) = true) : Quick.unlabelled (raw ++ [10, 10]) = true := by
  have first : ((raw ++ [10, 10]).dropWhile Quick.blank).head? = ((raw ++ [10]).dropWhile Quick.blank).head? := by
    rw [dropWhile_append, dropWhile_append]
    split
    · rfl
    · rename_i some
      obtain ⟨u, t, eq⟩ := exists_cons_of_ne_nil (by simpa using some)
      rw [eq]; rfl
  unfold Quick.unlabelled at h ⊢
  rw [first]
  simp only [Bool.or_eq_true, decide_eq_true_eq] at h ⊢
  refine h.imp_right fun quiet => ?_
  have := inert_gap (k := true) (pad := [10]) (by simp [blankUnit]) quiet
  rwa [append_assoc] at this

/-- The blank line alone below such a block. -/
theorem block_end_law (plain : context.column = none) (sound : unicode.Sound) (links : Links) {token : Token}
    (h : Blocks.title raw = true ∨ Blocks.quoted unicode.toUnicode raw = true ∨
      Blocks.paragraph unicode.toUnicode raw = true ∧ context.admits (raw ++ [10, 10]) = true)
    (read : parse context unicode links raw = [token]) :
    parse context unicode links (raw ++ [10, 10]) = [token, spaceToken [10, 10]] ∧
    definitions context unicode (raw ++ [10, 10]) = [] := by
  have made := block_gap_law (rest := []) plain sound links (by rwa [append_nil]) read ?_ (by simp [Anew])
    (by rw [definitions, blocks_nil])
  · rw [append_nil, show parse context unicode links [] = [] by rw [parse, blocks_nil]; rfl] at made
    exact made
  · intro h
    simp only [Blocks.paragraph, Bool.and_eq_true] at h
    obtain ⟨⟨⟨_, ended⟩, _⟩, _⟩ := h
    obtain ⟨_, _, _, _, _, _, _, free, _⟩ := prose_parts sound (view_lf raw) ended
    rw [append_nil]
    exact unlabelled_lf free

end

end Incremental.Marked
