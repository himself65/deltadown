import Incremental.Marked.Same

/-!
# Block quotes before other text

The source of a quote has lines without a marker too. They go on like a paragraph, and
so they stop where its scan stops. Then the quote is lexed from its source alone.
-/
namespace Incremental.Marked
open List

section
variable {lexer : Lexer} {context : Context} {X Z : Text}

theorem drop_head {l : Text} {n : Nat} {u : UInt16} (h : (l.drop n).head? = some u) :
    n + 1 ≤ l.length := by
  have := length_pos_iff.mpr (show l.drop n ≠ [] by rintro none; rw [none] at h; simp at h)
  rw [length_drop] at this
  omega

theorem quote_inside {l : Text} (h : quoteStart 3 (l ++ [10]) = true) : indent l + 1 ≤ l.length := by
  obtain ⟨_, u, first, rfl⟩ := within_head (p := (· = 62)) h fun t ok => ⟨62, by simpa using ok, rfl⟩
  rw [indent_line, drop_line (indent_le l)] at first
  refine drop_head (u := 62) ?_
  cases k : l.drop (indent l) with
  | nil => rw [k] at first; simp at first
  | cons v t => rw [k] at first; simpa using first

/-- A line with a marker and the lines that go on with its paragraph. -/
theorem quoteLine_line {l : Text} (first : Bool) (single : 10 ∉ l)
    (quote : quoteStart 3 (l ++ [10]) = true) : ∃ alone : Bool, ∀ y,
    quoteLine first (l ++ 10 :: y) =
      let whole := l ++ if alone then [] else moreLines (paragraphEnds true false) (10 :: y)
      whole ++ ((l ++ 10 :: y).drop whole.length).take 1 := by
  have inside := quote_inside quote
  let marker := if (l.drop (indent l + 1)).head? == some 32 then indent l + 1 + 1 else indent l + 1
  have fits : marker ≤ l.length := by
    show (if _ then _ else _) ≤ _
    split
    · rename_i h
      exact drop_head (by simpa using h)
    · exact inside
  refine ⟨blank (l.drop marker) || (first && (spaces 4).isPrefixOf (l.drop marker)), fun y => ?_⟩
  unfold quoteLine
  have one : (if ((l ++ 10 :: y).drop (indent (l ++ 10 :: y) + 1)).head? == some 32
      then indent (l ++ 10 :: y) + 1 + 1 else indent (l ++ 10 :: y) + 1) = marker := by
    rw [indent_line, drop_line inside, head_line (by decide)]
  simp only [one, drop_line fits, take_append_of_le_length fits, line_line (notMem_drop single),
    isPrefixOf_line (mark := spaces 4) (by decide), paragraph, rest_line (notMem_drop single)]
  have whole : l.take marker ++ (if (blank (l.drop marker) ||
      first && (spaces 4).isPrefixOf (l.drop marker)) = true then l.drop marker
      else l.drop marker ++ moreLines (paragraphEnds true false) (10 :: y)) =
      l ++ (if (blank (l.drop marker) || first && (spaces 4).isPrefixOf (l.drop marker)) = true then []
        else moreLines (paragraphEnds true false) (10 :: y)) := by
    split
    · simp
    · rw [← append_assoc, take_append_drop]
  rw [whole]

theorem quoteLine_ends {l m c y : Text} (eq : y = m ++ 10 :: c) :
    (l ++ m) ++ ((l ++ y).drop (l ++ m).length).take 1 = l ++ m ++ [10] := by
  subst eq
  rw [← append_assoc, drop_left]
  rfl

theorem Halts.tail {l a : Text} (halts : Halts False X Z (l ++ 10 :: a)) (single : 10 ∉ l)
    (no : Marked.wall l = false) : Halts False X Z a := by
  generalize eq : l ++ 10 :: a = s at halts
  cases halts with
  | cut => simp at eq
  | @wall m b one stop =>
    have : l = m := by rw [← line_line (x := a) single, eq, line_line one]
    subst this
    rw [stop] at no; contradiction
  | other only => exact only.elim
  | @more m b one later =>
    have : l = m := by rw [← line_line (x := a) single, eq, line_line one]
    subst this
    obtain rfl : a = b := by simpa using eq
    exact later

theorem wall_quote {l : Text} (quote : quoteStart 3 (l ++ [10]) = true) : wall l = false := by
  cases h : wall l with
  | false => rfl
  | true => rw [(wall_facts h).quote] at quote; contradiction

theorem Halts.quoteSource {a : Text} (halts : Halts False X Z a) (first : Bool) :
    quoteSource first (a ++ X) = quoteSource first (a ++ Z) := by
  generalize size : a.length = n
  induction n using Nat.strongRecOn generalizing a first with
  | ind n ih =>
    have step (s : Text) : Marked.quoteSource first s =
        if quoteStart 3 s = true ∧ quoteLine first s ≠ [] ∧ s ≠ [] then
          quoteLine first s ++ Marked.quoteSource false (s.drop (quoteLine first s).length) else [] := by
      rw [Marked.quoteSource]; simp only [dite_eq_ite]
    by_cases more : a = []
    · subst more
      have quotes : quoteStart 3 X = false ∧ quoteStart 3 Z = false := by
        generalize eq : ([] : Text) = s at halts
        cases halts with
        | cut x z => exact ⟨x.quote, z.quote⟩
        | wall | other | more => simp at eq
      rw [step, step]
      simp [quotes]
    · obtain ⟨l, b, rfl, single, rows⟩ := rows_line halts.rows more
      rw [step, step]
      simp only [append_assoc, cons_append]
      rw [quoteStart_line 3 (x := b ++ X), quoteStart_line 3 (x := b ++ Z)]
      cases quote : quoteStart 3 (l ++ [10]) with
      | false => simp
      | true =>
        have later := halts.tail single (wall_quote quote)
        obtain ⟨m, c, split, rest, x, z⟩ : ∃ m c, 10 :: b = m ++ 10 :: c ∧ Halts False X Z c ∧
            quoteLine first (l ++ 10 :: (b ++ X)) = l ++ m ++ [10] ∧
            quoteLine first (l ++ 10 :: (b ++ Z)) = l ++ m ++ [10] := by
          obtain ⟨alone, all⟩ := quoteLine_line first single quote
          cases alone with
          | true =>
            refine ⟨[], b, rfl, later, ?_, ?_⟩ <;>
            · rw [all]; exact quoteLine_ends (m := []) rfl
          | false =>
            obtain ⟨m, c, split, rest, x, z⟩ := later.moreLines true false
            have whole (Y : Text) : 10 :: (b ++ Y) = m ++ 10 :: (c ++ Y) := by
              rw [← cons_append, split]; simp
            refine ⟨m, c, split, rest, ?_, ?_⟩
            · rw [all]
              simp only [Bool.false_eq_true, ↓reduceIte, x]
              exact quoteLine_ends (whole X)
            · rw [all]
              simp only [Bool.false_eq_true, ↓reduceIte, z]
              exact quoteLine_ends (whole Z)
        have left (Y : Text) : (l ++ 10 :: (b ++ Y)).drop (l ++ m ++ [10]).length = c ++ Y := by
          rw [← cons_append, split, show l ++ (m ++ 10 :: c ++ Y) = (l ++ m ++ [10]) ++ (c ++ Y) by simp,
            drop_left]
        have less : c.length < n := by
          have := congrArg length split
          simp only [length_append, length_cons] at this size
          omega
        rw [x, z, left, left, ih _ less rest false rfl]
        simp

/-! ## The quote itself -/

section
variable {q : QuoteInput}

theorem strip_size (plain : q.context.column = none) (n : Nat) (s : Quote) (isFirst : Bool)
    (offset : Nat) (l : Text) :
    { q with size := n }.strip s isFirst offset l = q.strip s isFirst offset l := by
  unfold QuoteInput.strip
  simp only [Context.columnAt, plain]

theorem stripAll_size (plain : q.context.column = none) (n : Nat) (isFirst : Bool)
    (source rows : List Text) (offset : Nat) (s : Quote) :
    { q with size := n }.stripAll isFirst source rows offset s =
      q.stripAll isFirst source rows offset s := by
  induction source generalizing isFirst rows offset s with
  | nil => rfl
  | cons l source ih =>
    unfold QuoteInput.stripAll
    simp only [strip_size plain, ih]

theorem quoteStep_size (plain : q.context.column = none) (n : Nat) (s : Quote) :
    { q with size := n }.step lexer s = q.step lexer s := by
  have same : { q with size := n }.chunk s = q.chunk s := by
    unfold QuoteInput.chunk
    simp only [stripAll_size plain]
  unfold QuoteInput.step
  rw [same]
  rfl

theorem quoteLoop_size (plain : q.context.column = none) (n most : Nat) (s : Quote) :
    { q with size := n }.loop lexer most s = q.loop lexer most s := by
  induction most generalizing s with
  | zero => rfl
  | succ most ih =>
    unfold QuoteInput.loop
    simp only [quoteStep_size plain, ih]
end

theorem Halts.quoteStep {a : Text} (plain : context.column = none) (full : X ≠ []) (halts : Halts False X Z a)
    {s : Step} (h : quoteStep lexer context (a ++ X) = some s) (short : s.size ≤ a.length) :
    quoteStep lexer context (a ++ Z) = some s := by
  have size (rows : List Text) (tabs : Bool) (n most : Nat) :
      ({ context, size := n, lines := rows, tabs } : QuoteInput).loop lexer most {} =
        ({ context, size := 0, lines := rows, tabs } : QuoteInput).loop lexer most {} :=
    quoteLoop_size (q := { context, size := 0, lines := rows, tabs }) plain n most {}
  unfold Marked.quoteStep quoteToken at h ⊢
  simp only [size] at h ⊢
  rw [← halts.quoteSource true]
  split at h
  · contradiction
  · rename_i some
    rw [ite_eq_right some]
    simp only [Option.map_some, Option.some.injEq] at h ⊢
    generalize (QuoteInput.loop _ lexer _ _) = q at h ⊢
    rw [← h] at short ⊢
    have short : ((a ++ X).take (q.offset - 1)).length ≤ a.length := short
    have fits : q.offset - 1 ≤ a.length := by
      have := length_pos_iff.mpr full
      rw [length_take, length_append] at short
      omega
    rw [take_append_of_le_length fits, take_append_of_le_length fits]

end

end Incremental.Marked
