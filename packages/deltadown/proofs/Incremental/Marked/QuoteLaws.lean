import Incremental.Marked.ProseLaws
import Incremental.QuoteLines

/-!
# A quote with a marker on every line

`QuoteLines.scan` is what the stream reads of a quote. Here these lines are one quote of Marked,
and its blocks are those of the text after the markers.
-/
namespace Incremental.Marked
open List
open QuoteLines (allowed)

/-! ## The lines -/

/-- All lines behind the first one, with their markers and without them. -/
def marksOf (more : List Text) : Text := under (more.map (62 :: ·)) []
def textsOf (more : List Text) : Text := under (more.map QuoteLines.strip) []

theorem marksOf_cons (l : Text) (more : List Text) : marksOf (l :: more) = 10 :: 62 :: l ++ marksOf more := by
  simp [marksOf, under]

theorem textsOf_cons (l : Text) (more : List Text) :
    textsOf (l :: more) = 10 :: QuoteLines.strip l ++ textsOf more := by
  simp [textsOf, under]

/-- What the scanner has read, from some place in the first line on. -/
structure QuoteRows (before s text : Text) (after : Text → Text) (l : Text) (more : List Text) (e : Text) : Prop where
  source : s = before ++ (l ++ marksOf more ++ e)
  inside : text = after l ++ textsOf more
  final : e = [] ∨ e = [10]
  clear : ∀ r ∈ l :: more, QuoteLines.Clear r

theorem allowed_lf {u : UInt16} (h : allowed u = true) : u ≠ 10 ∧ u ≠ 9 := by
  constructor <;> (rintro rfl; revert h; decide)

theorem strip_other {u : UInt16} (h : u ≠ 32) (l : Text) : QuoteLines.strip (u :: l) = u :: l := by
  simp [QuoteLines.strip, h]

theorem scan_rows {m m' : QuoteLines.Mode} {s text : Text} (h : QuoteLines.scan m s = some (m', text)) :
    match m with
    | .body => ∃ l more e, QuoteRows [] s text id l more e
    | .marker => ∃ l more e, QuoteRows [] s text QuoteLines.strip l more e
    | .pending => s = [] ∧ text = [] ∨ ∃ l more e, QuoteRows [62] s text (10 :: QuoteLines.strip ·) l more e
    | .first => s = [] ∧ text = [] ∨ ∃ l more e, QuoteRows [62] s text QuoteLines.strip l more e := by
  have clean : QuoteLines.Clear [] := fun _ member => absurd member not_mem_nil
  induction s generalizing m text with
  | nil =>
    obtain ⟨_, rfl⟩ : m = m' ∧ [] = text := by simpa [QuoteLines.scan] using h
    cases m with
    | first => exact .inl ⟨rfl, rfl⟩
    | pending => exact .inl ⟨rfl, rfl⟩
    | marker => exact ⟨[], [], [], rfl, rfl, .inl rfl, by simpa using clean⟩
    | body => exact ⟨[], [], [], rfl, rfl, .inl rfl, by simpa using clean⟩
  | cons u s ih =>
    rw [QuoteLines.scan] at h
    obtain ⟨⟨next, delta⟩, one, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨⟨_, t⟩, tail, out⟩ := Option.map_eq_some_iff.mp h
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj out
    dsimp only at tail
    have after := ih tail
    -- An LF behind the marker or behind some text.
    have ended (tail : s = [] ∧ t = [] ∨ ∃ l more e, QuoteRows [62] s t (10 :: QuoteLines.strip ·) l more e)
        (f : Text → Text) (nil : f [] = []) : ∃ l more e, QuoteRows [] (10 :: s) t f l more e := by
      rcases tail with ⟨rfl, rfl⟩ | ⟨l, more, e, rows⟩
      · exact ⟨[], [], [10], rfl, by rw [nil]; rfl, .inr rfl, by simpa using clean⟩
      · refine ⟨[], l :: more, e, ?_, ?_, rows.final, ?_⟩
        · rw [rows.source, marksOf_cons]; simp
        · rw [rows.inside, textsOf_cons, nil]; rfl
        · intro r member
          rcases mem_cons.mp member with rfl | member
          · exact clean
          · exact rows.clear r member
    cases m with
    | first =>
      simp only [QuoteLines.step, Option.ite_none_right_eq_some, beq_iff_eq, Option.some.injEq, Prod.mk.injEq] at one
      obtain ⟨rfl, rfl, rfl⟩ := one
      obtain ⟨l, more, e, rows⟩ := after
      exact .inr ⟨l, more, e, by rw [rows.source]; rfl, rows.inside, rows.final, rows.clear⟩
    | pending =>
      simp only [QuoteLines.step, Option.ite_none_right_eq_some, beq_iff_eq, Option.some.injEq, Prod.mk.injEq] at one
      obtain ⟨rfl, rfl, rfl⟩ := one
      obtain ⟨l, more, e, rows⟩ := after
      exact .inr ⟨l, more, e, by rw [rows.source]; rfl, by rw [rows.inside]; rfl, rows.final, rows.clear⟩
    | body =>
      simp only [QuoteLines.step] at one
      split at one
      · rename_i lf
        obtain rfl : u = 10 := by simpa using lf
        cases one
        exact ended after id rfl
      · obtain ⟨ok, one⟩ := Option.ite_none_right_eq_some.mp one
        cases one
        obtain ⟨l, more, e, rows⟩ := after
        refine ⟨u :: l, more, e, by rw [rows.source]; rfl, by rw [rows.inside]; rfl, rows.final, ?_⟩
        intro r member
        rcases mem_cons.mp member with rfl | member
        · intro v inside
          rcases mem_cons.mp inside with rfl | inside
          · exact ok
          · exact rows.clear l mem_cons_self v inside
        · exact rows.clear r (mem_cons_of_mem _ member)
    | marker =>
      simp only [QuoteLines.step] at one
      split at one
      · rename_i lf
        obtain rfl : u = 10 := by simpa using lf
        cases one
        exact ended after _ rfl
      · obtain ⟨ok, one⟩ := Option.ite_none_right_eq_some.mp one
        cases one
        obtain ⟨l, more, e, rows⟩ := after
        refine ⟨u :: l, more, e, by rw [rows.source]; rfl, ?_, rows.final, ?_⟩
        · rw [rows.inside]
          by_cases pad : u = 32
          · subst pad; rfl
          · rw [strip_other pad]; simp [pad]
        · intro r member
          rcases mem_cons.mp member with rfl | member
          · intro v inside
            rcases mem_cons.mp inside with rfl | inside
            · exact ok
            · exact rows.clear l mem_cons_self v inside
          · exact rows.clear r (mem_cons_of_mem _ member)

/-! ## The source of the quote -/

theorem quoteStart_marked (l : Text) : quoteStart 3 (62 :: l) = true := by simp [quoteStart, within, indent]

/-- What can follow a line of the quote: the paragraph in it does not go on. -/
def Follow (z : Text) : Prop := z = [] ∨ ∃ r, z = 10 :: r ∧ paragraphEnds true false r = true

theorem follow_marks (more : List Text) {e : Text} (final : e = [] ∨ e = [10]) : Follow (marksOf more ++ e) := by
  cases more with
  | nil => exact final.elim .inl fun h => .inr ⟨[], h, rfl⟩
  | cons l more =>
    refine .inr ⟨62 :: l ++ marksOf more ++ e, by rw [marksOf_cons]; simp, ?_⟩
    unfold paragraphEnds
    rw [show quoteStart 3 (62 :: l ++ marksOf more ++ e) = true from quoteStart_marked _]
    simp

theorem quoteLine_marked {first : Bool} {l z : Text} (single : 10 ∉ l) (follow : Follow z) :
    quoteLine first (62 :: l ++ z) = 62 :: l ++ z.take 1 := by
  have pad : indent (62 :: l ++ z) = 0 := by simp [indent]
  -- The paragraph ends with the line.
  have body (l : Text) (single : 10 ∉ l) (c : Bool) :
      (if c = true then line (l ++ z) else paragraph true false (l ++ z)) = l := by
    have parts : line (l ++ z) = l ∧ rest (l ++ z) = z := by
      rcases follow with rfl | ⟨r, rfl, _⟩
      · rw [append_nil]; exact line_whole single
      · exact ⟨line_line single, rest_line single⟩
    have ends : moreLines (paragraphEnds true false) z = [] := by
      rcases follow with rfl | ⟨r, rfl, ends⟩
      · rw [moreLines]
      · rw [moreLines_cons, ite_eq_left ends]
    unfold paragraph
    rw [parts.1, parts.2, ends, append_nil, ite_self]
  have out (k : Nat) (l' : Text) (cut : (62 :: l ++ z).take k ++ l' = 62 :: l) (inside : (62 :: l ++ z).drop k = l' ++ z)
      (single : 10 ∉ l') (c : Text → Bool) : (62 :: l ++ z).take k ++
        (if c ((62 :: l ++ z).drop k) = true then line ((62 :: l ++ z).drop k)
          else paragraph true false ((62 :: l ++ z).drop k)) = 62 :: l := by
    rw [inside, body l' single, cut]
  unfold quoteLine
  dsimp only
  rw [pad]
  have whole : (62 :: l ++ z).take (if ((62 :: l ++ z).drop (0 + 1)).head? == some 32 then 0 + 1 + 1 else 0 + 1) ++
      (if (blank (line ((62 :: l ++ z).drop
          (if ((62 :: l ++ z).drop (0 + 1)).head? == some 32 then 0 + 1 + 1 else 0 + 1))) ||
        (first && (spaces 4).isPrefixOf ((62 :: l ++ z).drop
          (if ((62 :: l ++ z).drop (0 + 1)).head? == some 32 then 0 + 1 + 1 else 0 + 1)))) = true
      then line ((62 :: l ++ z).drop (if ((62 :: l ++ z).drop (0 + 1)).head? == some 32 then 0 + 1 + 1 else 0 + 1))
      else paragraph true false ((62 :: l ++ z).drop
        (if ((62 :: l ++ z).drop (0 + 1)).head? == some 32 then 0 + 1 + 1 else 0 + 1))) = 62 :: l := by
    split
    · rename_i pad
      have pad : (l ++ z).head? = some 32 := by simpa using pad
      obtain ⟨l', rfl⟩ : ∃ l', l = 32 :: l' := by
        cases l with
        | nil => rcases follow with rfl | ⟨r, rfl, _⟩ <;> simp at pad
        | cons v l' => exact ⟨l', by simpa using pad⟩
      exact out 2 l' rfl rfl (fun member => single (mem_cons_of_mem _ member))
        (fun s => blank (line s) || (first && (spaces 4).isPrefixOf s))
    · exact out 1 l rfl rfl single (fun s => blank (line s) || (first && (spaces 4).isPrefixOf s))
  rw [whole, drop_left]

theorem quoteSource_marked {first : Bool} {l : Text} {more : List Text} {e : Text}
    (clear : ∀ r ∈ l :: more, 10 ∉ r) (final : e = [] ∨ e = [10]) :
    quoteSource first (62 :: l ++ (marksOf more ++ e)) = 62 :: l ++ (marksOf more ++ e) := by
  induction more generalizing first l with
  | nil =>
    have line := quoteLine_marked (first := first) (clear l mem_cons_self) (follow_marks [] final)
    have start : quoteStart 3 (62 :: l ++ (marksOf [] ++ e)) = true := by simp [quoteStart, within, indent]
    have all : quoteLine first (62 :: l ++ (marksOf [] ++ e)) = 62 :: l ++ (marksOf [] ++ e) := by
      rw [line]; rcases final with rfl | rfl <;> rfl
    rw [quoteSource_eq, all, ite_eq_left ⟨start, by simp, by simp⟩, drop_length, quoteSource_eq]
    simp
  | cons m more ih =>
    have line := quoteLine_marked (first := first) (clear l mem_cons_self) (follow_marks (m :: more) final)
    have start : quoteStart 3 (62 :: l ++ (marksOf (m :: more) ++ e)) = true := by simp [quoteStart, within, indent]
    have cut : 62 :: l ++ (marksOf (m :: more) ++ e) = (62 :: l ++ [10]) ++ (62 :: m ++ (marksOf more ++ e)) := by
      rw [marksOf_cons]; simp
    have one : (marksOf (m :: more) ++ e).take 1 = [10] := by rw [marksOf_cons]; rfl
    rw [one] at line
    rw [quoteSource_eq, line, ite_eq_left ⟨start, by simp, by simp⟩]
    conv => lhs; rw [cut, drop_left]
    rw [ih fun r member => clear r (mem_cons_of_mem _ member), cut]

/-! ## The loop over the lines -/

theorem mem_unlines {rows : List Text} {u : UInt16} (member : u ∈ unlines rows) : u = 10 ∨ ∃ r ∈ rows, u ∈ r := by
  induction rows with
  | nil => simp [unlines] at member
  | cons l rows ih =>
    by_cases more : rows = []
    · subst more; exact .inr ⟨l, mem_cons_self, by simpa [unlines] using member⟩
    · rw [unlines_cons l more] at member
      rcases mem_append.mp member with here | after
      · exact .inr ⟨l, mem_cons_self, here⟩
      · rcases mem_cons.mp after with lf | after
        · exact .inl lf
        · exact (ih after).imp_right fun ⟨r, inside, here⟩ => ⟨r, mem_cons_of_mem _ inside, here⟩

section
variable {l : Text} {more : List Text}

theorem unlines_marks (l : Text) (more : List Text) :
    unlines ((l :: more).map (62 :: ·)) = 62 :: l ++ marksOf more := unlines_under _ _

theorem unlines_texts (l : Text) (more : List Text) :
    unlines ((l :: more).map QuoteLines.strip) = QuoteLines.strip l ++ textsOf more := unlines_under _ _

theorem marks_last (clear : ∀ r ∈ l :: more, 10 ∉ r) :
    ∀ u, (62 :: l ++ marksOf more).getLast? = some u → (u == 10) = false := by
  induction more generalizing l with
  | nil =>
    intro u last
    have : marksOf [] = [] := rfl
    rw [this, append_nil] at last
    rcases mem_cons.mp (mem_of_getLast? last) with rfl | member
    · decide
    · simpa using fun h : u = 10 => clear l mem_cons_self (h ▸ member)
  | cons m more ih =>
    intro u last
    have cut : 62 :: l ++ marksOf (m :: more) = (62 :: l ++ [10]) ++ (62 :: m ++ marksOf more) := by
      rw [marksOf_cons]; simp
    rw [cut, last_append _ (by simp)] at last
    exact ih (fun r member => clear r (mem_cons_of_mem _ member)) u last

theorem lines_marks (clear : ∀ r ∈ l :: more, 10 ∉ r) :
    lines (62 :: l ++ marksOf more) = (l :: more).map (62 :: ·) := by
  rw [← unlines_marks]
  refine splitOn_intercalate 10 (fun r member => ?_) (by simp)
  obtain ⟨r, inside, rfl⟩ := mem_map.mp member
  simpa using clear r inside

theorem strip_marked {q : QuoteInput} (tabs : q.tabs = false) (s : Quote) (isFirst : Bool) (offset : Nat) {l : Text}
    (tab : 9 ∉ l) : (q.strip s isFirst offset (62 :: l)).1 = QuoteLines.strip l := by
  have place : (62 :: l).idxOf 62 = 0 := by simp
  unfold QuoteInput.strip
  simp only [quoteStart_marked, ↓reduceIte, tabs, Bool.false_and, Bool.false_eq_true, place]
  cases l with
  | nil => rfl
  | cons v l =>
    have other : v ≠ 9 := by rintro rfl; exact tab mem_cons_self
    by_cases pad : v = 32
    · subst pad; rfl
    · rw [strip_other pad]
      simp [HtmlGap.horizontal, pad, other]

theorem stripAll_marked {q : QuoteInput} (tabs : q.tabs = false) (isFirst : Bool) {rows : List Text}
    (tab : ∀ r ∈ rows, 9 ∉ r) (offset : Nat) (s : Quote) :
    (q.stripAll isFirst (rows.map (62 :: ·)) (rows.map (62 :: ·)) offset s).1 = rows.map QuoteLines.strip := by
  induction rows generalizing isFirst offset s with
  | nil => rfl
  | cons l rows ih =>
    have here := strip_marked tabs s isFirst offset (tab l mem_cons_self)
    have after := ih (isFirst := false) (fun r member => tab r (mem_cons_of_mem _ member))
    simp only [map_cons, QuoteInput.stripAll, headD_cons, drop_succ_cons, drop_zero, here, after]

theorem chunkSize_marked (l : Text) (more : List Text) :
    chunkSize ((l :: more).map (62 :: ·)) = ((l :: more).map (62 :: ·)).length := by
  have all (rows : List Text) : (rows.map (62 :: ·)).takeWhile (quoteStart 3) = rows.map (62 :: ·) := by
    induction rows with
    | nil => rfl
    | cons r rows ih => rw [map_cons, takeWhile_cons_of_pos (quoteStart_marked r), ih]
  have := all (l :: more)
  unfold chunkSize
  simp only [map_cons, quoteStart_marked, ↓reduceIte, length_nil, drop_zero, Nat.zero_add] at this ⊢
  rw [this]

/-- One chunk has all the lines. -/
theorem quoteLoop_marked {q : QuoteInput} {lexer : Lexer} (tabs : q.tabs = false)
    (rows : q.lines = (l :: more).map (62 :: ·)) (tab : ∀ r ∈ l :: more, 9 ∉ r) (n : Nat) :
    let out := lexer.run { q.context with top := true, inQuote := true, column := none } []
      (unlines ((l :: more).map QuoteLines.strip))
    (q.loop lexer (n + 1) {}).tokens = out.1 ∧ (q.loop lexer (n + 1) {}).defs = out.2 ∧
      unlines (q.loop lexer (n + 1) {}).text = unlines ((l :: more).map QuoteLines.strip) ∧
      (q.loop lexer (n + 1) {}).offset = width q.lines ∧ (q.loop lexer (n + 1) {}).drawn = drawnAny out.1 := by
  have step : ∃ s, q.step lexer {} = (s, false) ∧
      s.tokens = (lexer.run { q.context with top := true, inQuote := true, column := none } []
        (unlines ((l :: more).map QuoteLines.strip))).1 ∧
      s.defs = (lexer.run { q.context with top := true, inQuote := true, column := none } []
        (unlines ((l :: more).map QuoteLines.strip))).2 ∧
      s.text = [unlines ((l :: more).map QuoteLines.strip)] ∧ s.offset = width q.lines ∧
      s.drawn = drawnAny (lexer.run { q.context with top := true, inQuote := true, column := none } []
        (unlines ((l :: more).map QuoteLines.strip))).1 := by
    unfold QuoteInput.step QuoteInput.chunk
    dsimp only
    have all : chunkSize (q.lines.drop 0) = q.lines.length := by rw [drop_zero, rows]; exact chunkSize_marked ..
    rw [Option.isSome_none, ite_eq_right (by simp), all, drop_zero, take_length, tabs]
    simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte]
    have inside := stripAll_marked tabs true tab 0 {}
    obtain ⟨count, units, columns, same⟩ := stripAll_rest q true q.lines q.lines 0 {}
    rw [← rows] at inside
    generalize q.stripAll true q.lines q.lines 0 {} = out at inside count same
    obtain ⟨texts, offset, s⟩ := out
    dsimp only at inside count same ⊢
    subst inside count same
    have column (s : Quote) : q.column s = none := by unfold QuoteInput.column; rw [tabs]; rfl
    dsimp only
    unfold QuoteInput.inside QuoteInput.after
    rw [column]
    dsimp only
    rw [ite_eq_left (by omega)]
    exact ⟨_, rfl, rfl, by simp, by simp, by simp, by simp⟩
  obtain ⟨s, eq, tokens, defs, text, offset, drawn⟩ := step
  have loop : q.loop lexer (n + 1) {} = s := by
    unfold QuoteInput.loop
    rw [eq]; rfl
  dsimp only
  rw [loop]
  exact ⟨tokens, defs, by rw [text]; simp [unlines], offset, drawn⟩

end

/-! ## The token -/

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer} {l e : Text} {more : List Text}

theorem quoteToken_marked (clear : ∀ r ∈ l :: more, QuoteLines.Clear r) (final : e = [] ∨ e = [10]) :
    let out := lexer.run { context with top := true, inQuote := true, column := none } []
      (QuoteLines.strip l ++ textsOf more)
    quoteToken lexer context (62 :: l ++ (marksOf more ++ e)) =
      some (.node (62 :: l ++ marksOf more) (.quote (QuoteLines.strip l ++ textsOf more) (drawnAny out.1)) out.1,
        out.2) := by
  have single : ∀ r ∈ l :: more, 10 ∉ r := fun r member lf => (allowed_lf (clear r member 10 lf)).1 rfl
  have tab : ∀ r ∈ l :: more, 9 ∉ r := fun r member tab => (allowed_lf (clear r member 9 tab)).2 rfl
  have source := quoteSource_marked (first := true) single final
  have trimmed : trimEnd (· == 10) (62 :: l ++ (marksOf more ++ e)) = 62 :: l ++ marksOf more := by
    rw [← append_assoc, trimEnd_all (by rcases final with rfl | rfl <;> simp)]
    exact trimEnd_self (marks_last single)
  have tabs : (62 :: l ++ (marksOf more ++ e)).contains 9 = false := by
    have rows : 9 ∉ 62 :: l ++ marksOf more := by
      rw [← unlines_marks]
      intro member
      rcases mem_unlines member with lf | ⟨r, inside, here⟩
      · exact absurd lf (by decide)
      · obtain ⟨r, known, rfl⟩ := mem_map.mp inside
        rcases mem_cons.mp here with mark | here
        · exact absurd mark (by decide)
        · exact tab r known here
    have after : 9 ∉ e := by rcases final with rfl | rfl <;> simp
    rw [← append_assoc]
    simpa [and_assoc] using not_or.mpr ⟨rows, after⟩
  have size : width ((l :: more).map (62 :: ·)) - 1 = (62 :: l ++ marksOf more).length := by
    have le := width_take_le ((l :: more).map (62 :: ·)) ((l :: more).map (62 :: ·)).length (by simp)
    have ge := unlines_drop ((l :: more).map (62 :: ·)) ((l :: more).map (62 :: ·)).length (by simp) (Nat.le_refl _)
    rw [ite_eq_left rfl, drop_eq_nil_iff] at ge
    rw [take_length] at le ge
    rw [← unlines_marks]
    omega
  dsimp only
  unfold quoteToken
  rw [source]
  dsimp only
  rw [trimmed, lines_marks single, tabs, ite_eq_right (by simp)]
  obtain ⟨n, count⟩ : ∃ n, 2 * ((l :: more).map (62 :: ·)).length = n + 1 := ⟨2 * ((l :: more).map (62 :: ·)).length - 1, by
    simp only [length_map, length_cons]; omega⟩
  obtain ⟨tokens, defs, text, offset, drawn⟩ := quoteLoop_marked (q := { context, size := (62 :: l ++ (marksOf more ++ e)).length
                                                                         lines := (l :: more).map (62 :: ·), tabs := false })
    (lexer := lexer) rfl rfl tab n
  rw [count, tokens, defs, text, offset, drawn, size, unlines_texts, ← append_assoc, take_left]

theorem strip_length (l : Text) : (QuoteLines.strip l).length ≤ l.length := by
  unfold QuoteLines.strip
  split
  · rw [length_drop]; omega
  · exact Nat.le_refl _

/-- The lines are one quote, with the blocks of the text after the markers. -/
theorem quote_blocks (clear : ∀ r ∈ l :: more, QuoteLines.Clear r) (final : e = [] ∨ e = [10])
    (plain : context.column = none) :
    blocks context unicode (62 :: l ++ (marksOf more ++ e)) =
      ([.node (62 :: l ++ (marksOf more ++ e)) (.quote (QuoteLines.strip l ++ textsOf more)
          (drawnAny (blocks { context with top := true, inQuote := true } unicode (QuoteLines.strip l ++ textsOf more)).1))
        (blocks { context with top := true, inQuote := true } unicode (QuoteLines.strip l ++ textsOf more)).1],
        (blocks { context with top := true, inQuote := true } unicode (QuoteLines.strip l ++ textsOf more)).2) := by
  obtain ⟨top, inQuote, column⟩ := context
  obtain rfl : column = Option.none := plain
  generalize hsrc : 62 :: l ++ (marksOf more ++ e) = src
  generalize htext : QuoteLines.strip l ++ textsOf more = text
  have short : text.length + 1 ≤ src.length := by
    have rows (more : List Text) : (textsOf more).length ≤ (marksOf more).length := by
      induction more with
      | nil => exact Nat.le_refl _
      | cons m more ih =>
        have := strip_length m
        rw [marksOf_cons, textsOf_cons]
        simp only [length_append, length_cons]
        omega
    have := strip_length l
    have := rows more
    rw [← hsrc, ← htext]
    simp only [length_append, length_cons]
    omega
  obtain ⟨n, size⟩ : ∃ n, src.length = n + 1 := ⟨src.length - 1, by omega⟩
  have inside : (level unicode (n + 1)).run ⟨true, true, Option.none⟩ [] text =
      blocks ⟨true, true, Option.none⟩ unicode text := by
    rw [blocks_level unicode (n := n) (by omega)]
    simp [level]
  have token := quoteToken_marked (context := ⟨top, inQuote, Option.none⟩) (lexer := level unicode (n + 1)) clear final
  dsimp only at token
  rw [hsrc, htext, inside] at token
  generalize hdrawn : drawnAny (blocks ⟨true, true, Option.none⟩ unicode text).1 = drawn at token
  have made : step unicode (level unicode (n + 1)) ⟨top, inQuote, Option.none⟩ Option.none src =
      some { token := .node (62 :: l ++ marksOf more) (.quote text drawn) (blocks ⟨true, true, Option.none⟩ unicode text).1
             size := (62 :: l ++ marksOf more).length
             defs := (blocks ⟨true, true, Option.none⟩ unicode text).2 } := by
    have first : src = spaces 0 ++ 62 :: (l ++ (marksOf more ++ e)) := by rw [← hsrc]; rfl
    have quote : quoteStep (level unicode (n + 1)) ⟨top, inQuote, Option.none⟩ src = some
        { token := .node (62 :: l ++ marksOf more) (.quote text drawn) (blocks ⟨true, true, Option.none⟩ unicode text).1
          size := (62 :: l ++ marksOf more).length
          defs := (blocks ⟨true, true, Option.none⟩ unicode text).2 } := by
      unfold quoteStep
      rw [token]; rfl
    rw [step_iff]
    rw [first] at quote ⊢
    refine .inr ⟨spaceStep_no (by decide), .inr ⟨codeStep_no (by decide) (by omega),
      .inr ⟨fenceStep_no (by decide) (by omega) (by decide) (by decide),
      .inr ⟨headingStep_no (by decide) (by omega) (by decide),
      .inr ⟨hrStep_no (by decide) (by omega) (by decide) (by decide) (by decide), .inl quote⟩⟩⟩⟩⟩
  have full : src ≠ [] := by rw [← hsrc]; simp
  have behind : src.drop (62 :: l ++ marksOf more).length = e := by rw [← hsrc, ← append_assoc, drop_left]
  unfold blocks
  rw [size, run_takes full made]
  dsimp only
  rw [behind]
  rcases final with rfl | rfl
  · rw [run_nil, ← hsrc, append_nil]
    simp [blocks]
  · rw [run_lf, ← hsrc]
    simp [blocks, Token.raw, Token.info, Token.children]

end

/-- What the scanner has read is one quote, and its text is the one of the scanner. -/
theorem scan_blocks {context : Context} (plain : context.column = none) {unicode : Unicode} {raw text : Text}
    {mode : QuoteLines.Mode} (more : raw ≠ []) (h : QuoteLines.scan .first raw = some (mode, text)) :
    blocks context unicode raw = ([.node raw
      (.quote text (drawnAny (blocks { context with top := true, inQuote := true } unicode text).1))
      (blocks { context with top := true, inQuote := true } unicode text).1],
      (blocks { context with top := true, inQuote := true } unicode text).2) := by
  rcases scan_rows h with ⟨none, _⟩ | ⟨l, rows, e, read⟩
  · exact absurd none more
  · have whole : raw = 62 :: l ++ (marksOf rows ++ e) := by rw [read.source]; simp
    rw [whole, read.inside]
    exact quote_blocks read.clear read.final plain

end Incremental.Marked
