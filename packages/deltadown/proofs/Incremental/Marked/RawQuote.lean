import Incremental.Marked.Raw

/-!
# What a block quote reads

The rule takes all its lines at once, and the loop over them stops at the first block
that cannot go on. The raw is the source of the lines that the loop used.
-/
namespace Incremental.Marked
open List

/-! ## The source -/

theorem quoteLine_prefix (first : Bool) (s : Text) : quoteLine first s <+: s := by
  unfold quoteLine
  dsimp only
  generalize (if (s.drop (indent s + 1)).head? == some 32 then indent s + 1 + 1 else indent s + 1) = n
  have whole : s.take n ++ (if blank (line (s.drop n)) || (first && (spaces 4).isPrefixOf (s.drop n))
      then line (s.drop n) else paragraph true false (s.drop n)) <+: s := by
    refine take_prefix_join n ?_
    split
    · exact line_prefix _
    · exact paragraph_prefix ..
  exact prefix_join whole (take_prefix _ _)

theorem quoteLine_atLF (first : Bool) (s : Text) :
    quoteLine first s = s ∨ (quoteLine first s).getLast? = some 10 := by
  unfold quoteLine
  dsimp only
  generalize (if (s.drop (indent s + 1)).head? == some 32 then indent s + 1 + 1 else indent s + 1) = n
  have whole : AtLF (s.drop (s.take n ++ (if blank (line (s.drop n)) ||
      (first && (spaces 4).isPrefixOf (s.drop n)) then line (s.drop n)
      else paragraph true false (s.drop n))).length) := by
    by_cases long : n ≤ s.length
    · rw [length_append, length_take_of_le long, ← drop_drop]
      split
      · rw [drop_line_eq]; exact atLF_rest _
      · exact paragraph_atLF ..
    · refine .inl (drop_eq_nil_of_le ?_)
      rw [length_append, length_take]; omega
  have pre : s.take n ++ (if blank (line (s.drop n)) || (first && (spaces 4).isPrefixOf (s.drop n))
      then line (s.drop n) else paragraph true false (s.drop n)) <+: s := by
    refine take_prefix_join n ?_
    split
    · exact line_prefix _
    · exact paragraph_prefix ..
  generalize s.take n ++ _ = w at whole pre ⊢
  rcases whole with none | lf
  · left
    rw [none]
    have := drop_prefix pre
    rw [none] at this
    simpa using this
  · right
    cases h : s.drop w.length with
    | nil => rw [h] at lf; simp at lf
    | cons u t => rw [h] at lf; obtain rfl : u = 10 := by simpa using lf
                  simp

theorem quoteSource_eq (first : Bool) (s : Text) : quoteSource first s =
    if quoteStart 3 s = true ∧ quoteLine first s ≠ [] ∧ s ≠ []
    then quoteLine first s ++ quoteSource false (s.drop (quoteLine first s).length) else [] := by
  rw [quoteSource]; rfl

theorem quoteSource_prefix (first : Bool) (s : Text) : quoteSource first s <+: s := by
  fun_induction quoteSource first s with
  | case1 first s _ ih => exact prefix_join (quoteLine_prefix ..) ih
  | case2 => exact nil_prefix

theorem quoteSource_atLF (first : Bool) (s : Text) : quoteSource first s = [] ∨
    quoteSource first s = s ∨ (quoteSource first s).getLast? = some 10 := by
  fun_induction quoteSource first s with
  | case1 first s ok ih =>
    right
    rcases quoteLine_atLF first s with all | last
    · have : s.drop (quoteLine first s).length = [] := by rw [all]; simp
      rw [this] at ih ⊢
      left
      rw [quoteSource_eq]
      simp [all]
    · rcases ih with none | all | lf
      · rw [none]; right; simpa using last
      · left; rw [all]; exact drop_prefix (quoteLine_prefix ..)
      · right
        rw [last_append _ fun none => by rw [none] at lf; simp at lf]
        exact lf
  | case2 => exact .inl rfl

/-! ## The loop -/

/-- The units of some lines with their LFs. -/
def width (rows : List Text) : Nat := (rows.map (·.length + 1)).sum

theorem width_append (a b : List Text) : width (a ++ b) = width a + width b := by
  simp [width]

theorem stripAll_rest (q : QuoteInput) (isFirst : Bool) (source rows : List Text) (offset : Nat)
    (s : Quote) : (q.stripAll isFirst source rows offset s).2.1 = offset + width source ∧
      ∃ inside columns, (q.stripAll isFirst source rows offset s).2.2 = { s with inside, columns } := by
  induction source generalizing isFirst rows offset s with
  | nil => exact ⟨rfl, _, _, rfl⟩
  | cons l source ih =>
    obtain ⟨count, inside, columns, eq⟩ := ih false (rows.drop 1) (offset + l.length + 1)
      { s with
        inside := s.inside + (q.strip s isFirst offset (rows.headD [])).1.length + 1
        columns := match (q.strip s isFirst offset (rows.headD [])).2 with
          | some column => (s.inside, column) :: s.columns
          | none => s.columns }
    exact ⟨count.trans (by simp [width]; omega), inside, columns, eq⟩

/-- The place in the source fits the number of lines that are read. -/
def QuoteInput.Counts (q : QuoteInput) (s : Quote) : Prop :=
  s.start ≤ q.lines.length ∧ s.offset = width (q.lines.take s.start)

theorem counts_more {q : QuoteInput} {s : Quote} (h : q.Counts s) {used : List Text}
    (sub : used <+: q.lines.drop s.start) :
    s.start + used.length ≤ q.lines.length ∧
      s.offset + width used = width (q.lines.take (s.start + used.length)) := by
  obtain ⟨short, offset⟩ := h
  have := sub.length_le
  rw [length_drop] at this
  refine ⟨by omega, ?_⟩
  rw [take_add, width_append, ← prefix_iff_eq_take.mp sub, offset]

theorem chunkSize_le (rows : List Text) : chunkSize rows ≤ rows.length := by
  unfold chunkSize
  dsimp only
  have most {p : Text → Bool} (l : List Text) : (l.takeWhile p).length ≤ l.length :=
    (takeWhile_sublist _).length_le
  cases rows with
  | nil => simp
  | cons l more =>
    dsimp only
    split
    · simpa using most (p := quoteStart 3) (l :: more)
    · have := most (p := fun l => !quoteStart 3 l && !delimiterRow l) more
      have := most (p := quoteStart 3) ((l :: more).drop
        (l :: more.takeWhile fun l => !quoteStart 3 l && !delimiterRow l).length)
      simp only [length_drop, length_cons] at *
      omega

theorem chunkSize_pos {l : Text} (rows : List Text) (h : quoteStart 3 l = true) :
    1 ≤ chunkSize (l :: rows) := by
  simp [chunkSize, h]

theorem quoteStep_counts (q : QuoteInput) (lexer : Lexer) {s : Quote} (h : q.Counts s) :
    q.Counts (q.step lexer s).1 ∧ s.start ≤ (q.step lexer s).1.start ∧
      (s.replay = none →
        (q.step lexer s).1.start = s.start + chunkSize (q.lines.drop s.start)) := by
  unfold QuoteInput.step QuoteInput.chunk
  dsimp only
  generalize hsize : (if s.replay.isSome = true then (q.lines.drop s.start).length
    else chunkSize (q.lines.drop s.start)) = size
  have most : size ≤ (q.lines.drop s.start).length := by
    rw [← hsize]; split
    · exact Nat.le_refl _
    · exact chunkSize_le _
  generalize (if (q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote) = true
    then expandQuoteTabs [] 0 ((q.lines.drop s.start).take size)
    else (q.lines.drop s.start).take size) = given
  obtain ⟨count, inside, columns, eq⟩ :=
    stripAll_rest q true ((q.lines.drop s.start).take size) given s.offset s
  generalize q.stripAll true ((q.lines.drop s.start).take size) given s.offset s = out at count eq ⊢
  obtain ⟨rows, offset, s'⟩ := out
  dsimp only at count eq ⊢
  subst count eq
  dsimp only
  have whole := counts_more h (used := (q.lines.drop s.start).take size) (take_prefix _ _)
  rw [length_take_of_le most] at whole
  cases hr : s.replay with
  | some old =>
    dsimp only
    unfold QuoteInput.again
    dsimp only
    split
    · exact ⟨h, Nat.le_refl _, by simp⟩
    · rename_i t defs _
      have part (n : Nat) := counts_more h (used := ((q.lines.drop s.start).take size).take n)
        ((take_prefix _ _).trans (take_prefix _ _))
      exact ⟨part _, Nat.le_add_right _ _, by simp⟩
  | none =>
    rw [hr] at hsize
    simp only [Option.isSome_none, Bool.false_eq_true, ↓reduceIte] at hsize
    dsimp only
    unfold QuoteInput.after
    dsimp only
    repeat' split
    all_goals exact ⟨whole, Nat.le_add_right _ _, fun _ => by rw [hsize]⟩

theorem quoteLoop_counts (q : QuoteInput) (lexer : Lexer) (n : Nat) {s : Quote}
    (h : q.Counts s) : q.Counts (q.loop lexer n s) ∧ s.start ≤ (q.loop lexer n s).start := by
  induction n generalizing s with
  | zero => exact ⟨h, Nat.le_refl _⟩
  | succ n ih =>
    obtain ⟨counts, more, _⟩ := quoteStep_counts q lexer h
    rw [QuoteInput.loop]
    dsimp only
    split
    · obtain ⟨a, b⟩ := ih counts
      exact ⟨a, Nat.le_trans more b⟩
    · exact ⟨counts, more⟩

theorem unlines_cons (l : Text) {rows : List Text} (more : rows ≠ []) :
    unlines (l :: rows) = l ++ 10 :: unlines rows := by
  rw [unlines, intercalate_cons_of_ne_nil more]; simp [unlines]

theorem unlines_lines (s : Text) : unlines (lines s) = s := intercalate_splitOn 10

theorem lines_first (s : Text) : ∃ rows, lines s = line s :: rows := by
  by_cases has : 10 ∈ s
  · obtain ⟨l, b, rfl, single⟩ := first_line has
    exact ⟨_, by rw [lines, splitOn_append_cons_self_of_not_mem single, line_line single]⟩
  · refine ⟨[], ?_⟩
    rw [lines, splitOn_eq_singleton has, line, takeWhile_all]
    intro u h
    simp only [bne_iff_ne, ne_eq]
    rintro rfl
    exact has h

/-- Where the first `k` lines end. -/
theorem unlines_drop (rows : List Text) (k : Nat) (pos : 1 ≤ k) (le : k ≤ rows.length) :
    (unlines rows).drop (width (rows.take k) - 1) =
      if k = rows.length then [] else 10 :: unlines (rows.drop k) := by
  induction rows generalizing k with
  | nil => simp at le; omega
  | cons l rows ih =>
    obtain ⟨k, rfl⟩ := Nat.exists_eq_succ_of_ne_zero (Nat.pos_iff_ne_zero.mp pos)
    cases rows with
    | nil =>
      obtain rfl : k = 0 := by simpa using le
      simp [width, unlines]
    | cons m rows =>
      rw [unlines_cons l (by simp)]
      cases k with
      | zero => simp [width]
      | succ k =>
        have := ih (k + 1) (by omega) (by simpa using le)
        have size : width ((l :: m :: rows).take (k + 1 + 1)) - 1 =
            (l ++ [10]).length + (width ((m :: rows).take (k + 1)) - 1) := by
          simp only [take_succ_cons, width, map_cons, sum_cons, length_append, length_cons, length_nil]
          omega
        rw [size, show l ++ 10 :: unlines (m :: rows) = (l ++ [10]) ++ unlines (m :: rows) by simp,
          ← drop_drop, drop_left, this]
        simp

theorem width_take_le (rows : List Text) (k : Nat) (more : rows ≠ []) :
    width (rows.take k) - 1 ≤ (unlines rows).length := by
  induction rows generalizing k with
  | nil => contradiction
  | cons l rows ih =>
    cases k with
    | zero => simp [width]
    | succ k =>
      cases rows with
      | nil => simp [width, unlines]
      | cons m rows =>
        have := ih k (by simp)
        rw [unlines_cons l (by simp)]
        simp only [take_succ_cons, width, map_cons, sum_cons, length_append, length_cons] at this ⊢
        omega

theorem width_pos {rows : List Text} {k : Nat} (pos : 1 ≤ k) {l : Text}
    (first : rows.head? = some l) (long : l ≠ []) : 2 ≤ width (rows.take k) := by
  obtain ⟨k, rfl⟩ := Nat.exists_eq_succ_of_ne_zero (Nat.pos_iff_ne_zero.mp pos)
  cases rows with
  | nil => simp at first
  | cons m rows =>
    obtain rfl : m = l := by simpa using first
    have := length_pos_iff.mpr long
    simp only [take_succ_cons, width, map_cons, sum_cons]
    omega

theorem quoteStart_line_self (s : Text) : quoteStart 3 (line s) = quoteStart 3 s := by
  by_cases has : 10 ∈ s
  · obtain ⟨l, b, rfl, single⟩ := first_line has
    rw [line_line single]
    simp only [quoteStart, within, indent_line, drop_line (indent_le l),
      head_line (u := 62) (by decide)]
  · rw [line, takeWhile_all]
    intro u h
    simp only [bne_iff_ne, ne_eq]
    rintro rfl
    exact has h

/-- The lines of a quote start with the first line of the text, and behind them there is an LF or
nothing. -/
theorem quoteSource_body {src : Text} (some : quoteSource true src ≠ []) :
    quoteStart 3 src = true ∧ line src = line (trimEnd (· == 10) (quoteSource true src)) ∧
      ∃ left, src = trimEnd (· == 10) (quoteSource true src) ++ left ∧ AtLF left := by
  have start : quoteStart 3 src = true := by
    rw [quoteSource_eq] at some
    by_cases ok : quoteStart 3 src = true ∧ quoteLine true src ≠ [] ∧ src ≠ []
    · exact ok.1
    · simp [ok] at some
  obtain ⟨ends, split, lf⟩ := trimEnd_split (· == 10) (quoteSource true src)
  obtain ⟨after, whole⟩ := quoteSource_prefix true src
  have last : ∀ u, (trimEnd (· == 10) (quoteSource true src)).getLast? = Option.some u → u ≠ 10 :=
    fun u h => by simpa using trimEnd_last h
  generalize hbody : trimEnd (· == 10) (quoteSource true src) = body at split last
  have behind : AtLF (ends ++ after) := by
    cases ends with
    | cons u ends => exact .inr (by simpa using lf u (by simp))
    | nil =>
      rw [append_nil] at split
      rcases quoteSource_atLF true src with none | all | lf
      · contradiction
      · rw [all] at whole
        exact .inl (by simpa using whole)
      · rw [split] at lf
        exact (last 10 lf rfl).elim
  have text : src = body ++ (ends ++ after) := by rw [← whole, split, append_assoc]
  refine ⟨start, ?_, _, text, behind⟩
  by_cases has : 10 ∈ body
  · obtain ⟨l, b, rfl, single⟩ := first_line has
    rw [text, append_assoc, cons_append, line_line single, line_line single]
  · have alone : line body = body := by
      rw [line, takeWhile_all]
      intro u h
      simp only [bne_iff_ne, ne_eq]
      rintro rfl
      exact has h
    rw [alone]
    rcases behind with none | lf
    · rw [text, none, append_nil, alone]
    · cases h : ends ++ after with
      | nil => rw [h] at lf; simp at lf
      | cons u t =>
        obtain rfl : u = 10 := by simpa [h] using lf
        rw [text, h, line_line has]

/-- The raw of a quote is some of its lines. -/
theorem quoteToken_raw {lexer : Lexer} {context : Context} {src : Text} {t : Token} {defs : Links}
    (h : quoteToken lexer context src = some (t, defs)) :
    quoteStart 3 src = true ∧ t.raw <+: src ∧ t.raw ≠ [] ∧ AtLF (src.drop t.raw.length) := by
  unfold quoteToken at h
  dsimp only at h
  split at h
  · contradiction
  rename_i some
  have some : quoteSource true src ≠ [] := by simpa using some
  simp only [Option.some.injEq, Prod.mk.injEq] at h
  obtain ⟨rfl, -⟩ := h
  simp only [Token.raw]
  obtain ⟨start, opening, left, text, behind⟩ := quoteSource_body some
  refine ⟨start, ?_⟩
  generalize trimEnd (· == 10) (quoteSource true src) = body at opening text
  obtain ⟨more, first⟩ := lines_first body
  have marker : quoteStart 3 (line body) = true := by rw [← opening, quoteStart_line_self, start]
  have long : line body ≠ [] := by rintro none; rw [none] at marker; simp [quoteStart, within, indent] at marker
  generalize hq : (QuoteInput.mk context src.length (lines body) ((quoteSource true src).contains 9)) = q
  have rows : q.lines = lines body := by rw [← hq]
  obtain ⟨fuel, hfuel⟩ : ∃ n, 2 * (lines body).length = n + 1 := ⟨2 * more.length + 1, by rw [first]; simp; omega⟩
  rw [hfuel]
  obtain ⟨counts, pos⟩ : q.Counts (q.loop lexer (fuel + 1) {}) ∧ 1 ≤ (q.loop lexer (fuel + 1) {}).start := by
    have zero : q.Counts {} := ⟨Nat.zero_le _, rfl⟩
    have one := (quoteStep_counts q lexer zero).2.2 rfl
    have size : 1 ≤ chunkSize (q.lines.drop 0) := by rw [drop_zero, rows, first]; exact chunkSize_pos _ marker
    have next := (quoteStep_counts q lexer zero).1
    refine ⟨(quoteLoop_counts q lexer _ zero).1, ?_⟩
    rw [QuoteInput.loop]
    dsimp only at one ⊢
    split
    · have := (quoteLoop_counts q lexer fuel next).2
      omega
    · omega
  obtain ⟨short, offset⟩ := counts
  generalize q.loop lexer (fuel + 1) {} = s at short offset pos
  rw [rows] at short offset
  have two := width_pos (rows := lines body) pos (l := line body) (by rw [first]; rfl) long
  have fits := width_take_le (lines body) s.start (by rw [first]; simp)
  have below := unlines_drop (lines body) s.start pos short
  rw [unlines_lines, ← offset] at fits below
  rw [← offset] at two
  have size : (src.take (s.offset - 1)).length = s.offset - 1 := by
    rw [length_take, text, length_append]; omega
  refine ⟨take_prefix _ _, ?_, ?_⟩
  · intro none
    rw [none] at size
    simp at size; omega
  · rw [size, text, drop_append_of_le_length fits, below]
    split
    · simpa using behind
    · exact .inr rfl

end Incremental.Marked
