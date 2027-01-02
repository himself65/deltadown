import Incremental.Marked.Follow
import Incremental.Marked.Point
import Incremental.Marked.QuoteEnds

/-!
# The rules for a cut

`Cut.splits` has several rules. Each of them says why the blocks above the cut are
complete: a blank line, a finished line, a block that starts right behind the cut, or
only definitions above it. Here each rule gives what `Kept` asks for.
-/
namespace Incremental.Marked
open List
open Cut (raws)

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {X Y Z : Text} {last : Option Token}
  {b : Text} {s : Step}

/-- The second line of a table starts no other block. -/
theorem row_no_wall {m : Text} (one : 10 ∉ m) (row : within 3 delimiter m = true)
    (mark : m.any (fun u => u == 58 || u == 124) = true) : wall m = false := by
  obtain ⟨v, member, hit⟩ := any_eq_true.mp mark
  simp only [Bool.or_eq_true, beq_iff_eq] at hit
  have first : ∃ u, (m.drop (indent m)).head? = some u ∧ (u = 45 ∨ u = 58 ∨ u = 124) := by
    simp only [within, Bool.and_eq_true] at row
    have row := row.2
    unfold delimiter at row
    cases h : m.drop (indent m) with
    | nil => rw [h] at row; simp [delimiterCell] at row
    | cons u t =>
      refine ⟨u, rfl, ?_⟩
      rw [h] at row
      by_cases pipe : u = 124
      · exact .inr (.inr pipe)
      · by_cases colon : u = 58
        · exact .inr (.inl colon)
        · left
          by_cases dash : u = 45
          · exact dash
          · simp [delimiterCell, pipe, colon, dash] at row
  obtain ⟨u, first, kind⟩ := first
  have inner : (((m ++ [10]).drop (indent (m ++ [10])))).head? = some u := by
    rw [indent_line, drop_line (indent_le m), head?_append, first]; rfl
  unfold wall
  simp only [Bool.or_eq_false_iff]
  refine ⟨⟨⟨?_, ?_⟩, ?_⟩, ?_⟩ <;> rw [Bool.eq_false_iff] <;> intro h
  · have := all_eq_true.mp h v member
    rcases hit with rfl | rfl <;> revert this <;> decide
  · simp only [hr, within, Bool.and_eq_true, indent_line, drop_line (indent_le m)] at h
    obtain ⟨_, h⟩ := h
    cases first' : m.drop (indent m) with
    | nil => rw [first'] at first; simp at first
    | cons w t =>
      have shown : v ∈ m.drop (indent m) := by
        rw [← take_append_drop (indent m) m, mem_append] at member
        refine member.resolve_left fun pad => ?_
        have : m.take (indent m) = m.takeWhile (· == 32) :=
          (prefix_iff_eq_take.mp (takeWhile_prefix _)).symm
        rw [this] at pad
        have := all_eq_true.mp all_takeWhile v pad
        rcases hit with rfl | rfl <;> revert this <;> decide
      have rest : 10 ∉ w :: t := by rw [← first']; exact notMem_drop one
      rw [first'] at h shown
      rw [show (w :: t) ++ [10] = (w :: t) ++ 10 :: [] from rfl, line_line rest] at h
      simp only [cons_append, head?_cons, Option.any_some, Bool.and_eq_true] at h
      have every := all_eq_true.mp h.1.2 v shown
      have mark := h.1.1
      simp only [Bool.or_eq_true, beq_iff_eq] at every mark
      rcases every with rfl | pad
      · rcases hit with rfl | rfl <;> revert mark <;> decide
      · rcases hit with rfl | rfl <;> revert pad <;> decide
  · obtain ⟨_, w, eq, rfl⟩ := heading_head h
    rw [inner] at eq
    cases eq
    rcases kind with h | h | h <;> revert h <;> decide
  · obtain ⟨_, w, eq, other⟩ := fence_head h
    rw [inner] at eq
    cases eq
    rcases kind with rfl | rfl | rfl <;> revert other <;> decide

/-- Below its first line no scan of this text gets behind the cut. If only `prose` counts, this
says it about the scans of prose. -/
def Held (prose : Prop) (X Z b : Text) : Prop := ∃ l c, b = l ++ 10 :: c ∧ 10 ∉ l ∧ Halts prose X Z c

theorem Held.halts {prose : Prop} (held : Held prose X Z b) : Halts prose X Z b := by
  obtain ⟨l, c, rfl, one, h⟩ := held; exact .more one h

theorem Held.tables (plain : context.column = none) (held : Held False X Z b)
    (h : tableStep context (b ++ X) = some s) (l m b' : Text) (eq : b = l ++ 10 :: (m ++ 10 :: b'))
    (one : 10 ∉ l) (two : 10 ∉ m) : tableRows (b' ++ X) = tableRows (b' ++ Z) := by
  obtain ⟨l', c, eq', one', halts⟩ := held
  obtain rfl : l = l' := by rw [← line_line (x := m ++ 10 :: b') one, ← eq, eq', line_line one']
  obtain rfl : c = m ++ 10 :: b' := by rw [eq'] at eq; simpa using eq
  refine (halts.tail two (row_no_wall two ?_ ?_)).tableRows
  all_goals
    subst eq
    simp only [tableStep, Option.map_eq_some_iff, tableAt_eq plain, Option.bind_eq_some_iff] at h
    obtain ⟨_, ⟨header, found, columns⟩, _⟩ := h
    simp only [tableHeader, append_assoc, cons_append, next_line one, line_line two] at found
    split at found
    · rename_i row
      cases found
      first
        | simp only [Bool.and_eq_true] at row; exact row.2
        | unfold tableColumns at columns
          dsimp only at columns
          split at columns
          · rename_i mark
            simp only [Bool.and_eq_true] at mark
            obtain ⟨v, member, hit⟩ := any_eq_true.mp mark.1
            exact any_eq_true.mpr ⟨v, mem_of_mem_drop member, hit⟩
          · contradiction
    · contradiction

theorem Held.prose {prose : Prop} (plain : context.column = none) (held : Held prose X Z b)
    (table : tableStep context (b ++ X) = none) (setext : setextStep context last (b ++ X) = none)
    (h : paragraphStep context last (b ++ X) = some s ∨
      paragraphStep context last (b ++ X) = none ∧ textStep context last (b ++ X) = some s) :
    tableStep context (b ++ Z) = none ∧ setextStep context last (b ++ Z) = none ∧
      (paragraphStep context last (b ++ Z) = some s ∨
        paragraphStep context last (b ++ Z) = none ∧ textStep context last (b ++ Z) = some s) := by
  obtain ⟨l, c, rfl, one, halts⟩ := held
  simp only [append_assoc, cons_append] at table setext h ⊢
  refine ⟨?_, ?_, ?_⟩
  · simp only [tableStep, Option.map_eq_none_iff, tableAt_eq plain] at table ⊢
    rw [← halts.header one]; exact table
  · rw [← halts.setextStep plain one]; exact setext
  · rw [← halts.paragraph one, ← halts.textStep plain one]; exact h

/-- The kinds of blocks that scan the lines below their first one. -/
def Scans (k : Cut.Kind) : Prop := k = .quote ∨ k = .table ∨ k = .paragraph ∨ k = .text

/-- What `Kept` asks of the rules that scan the lines below their first one. -/
structure Scanned (lexer : Lexer) (context : Context) (last : Option Token) (b X Z : Text) (s : Step) :
    Prop where
  quotes : quoteStep lexer context (b ++ X) = some s → quoteStep lexer context (b ++ Z) = some s
  lists : listStep lexer context last (b ++ X) = some s → (b.drop s.size).all blankUnit = true →
    Apart (blank (lastRow b)) X Z
  tables : tableStep context (b ++ X) = some s → ∀ l m b', b = l ++ 10 :: (m ++ 10 :: b') → 10 ∉ l →
    10 ∉ m → tableRows (b' ++ X) = tableRows (b' ++ Z)
  prose : tableStep context (b ++ X) = none → setextStep context last (b ++ X) = none →
    (paragraphStep context last (b ++ X) = some s ∨
      paragraphStep context last (b ++ X) = none ∧ textStep context last (b ++ X) = some s) →
    tableStep context (b ++ Z) = none ∧ setextStep context last (b ++ Z) = none ∧
      (paragraphStep context last (b ++ Z) = some s ∨
        paragraphStep context last (b ++ Z) = none ∧ textStep context last (b ++ Z) = some s)

/-- If no scan gets behind the cut, these rules give the same step. -/
theorem scanned_of_held (plain : context.column = none) (full : X ≠ []) (short : s.size ≤ b.length)
    (held : Scans s.token.kind → Held False X Z b)
    (lists : listStep lexer context last (b ++ X) = some s → (b.drop s.size).all blankUnit = true →
      Apart (blank (lastRow b)) X Z) : Scanned lexer context last b X Z s where
  quotes h := (held (.inl (quoteStep_kind h).1)).halts.quoteStep plain full h short
  lists := lists
  tables h := (held (.inr (.inl (tableStep_kind h).1))).tables plain h
  prose table setext h := by
    refine (held ?_).prose plain table setext h
    rcases h with h | ⟨_, h⟩
    · exact .inr (.inr (.inl (paragraphStep_kind h).1))
    · exact .inr (.inr (.inr (textStep_kind h).1))

/-- What a rule for a cut gives. `Z` is the new text behind it, or nothing. -/
structure Mode (unicode : Unicode) (lexer : Lexer) (context : Context) (tokens : List Token)
    (X Z : Text) : Prop where
  x : Start X
  full : X ≠ []
  z : Start Z
  scanned : ∀ last q b s later above t below,
    Point unicode lexer context tokens X last q b s later above t below →
    blank (line (b ++ X)) = false → Scanned lexer context last b X Z s
  title : tokens.getLast?.any (·.isDefinition) = true → ¬ [10, 10] <:+ raws Token.raw tokens →
    Checkpoint.title Z = false

section
variable {tokens rest : List Token} {fenced : Token → Nat}

/-- Under each of the rules the steps read the same text, whatever follows. -/
theorem Mode.reads {steps : List Step} (mode : Mode unicode lexer context tokens X Z)
    (plain : context.column = none) (rows : Rows (raws Token.raw tokens))
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (labels : Cut.settled Token.kind Token.raw Token.isDefinition fenced [] tokens X = true)
    (free : Cut.closed (raws Token.raw tokens) = true ∨ Cut.fits Z = true)
    (reads : Reads unicode lexer context X none steps (raws Token.raw tokens))
    (all : made none steps = tokens) : Reads unicode lexer context Z none steps (raws Token.raw tokens) := by
  refine reads_same plain rows mode.x mode.full mode.z reads all ?_
  intro last q b s later above t below point text
  have rowsB : Rows b := Rows.later (q := q) (by rw [point.whole]; exact rows)
  have scanned := mode.scanned _ _ _ _ _ _ _ _ point text
  exact {
    quotes := scanned.quotes
    lists := scanned.lists
    tables := scanned.tables
    prose := scanned.prose
    defines := point.defined shown labels rowsB mode.x mode.full text mode.title
    labels := point.labels shown labels rowsB text free }

end

/-! ## A blank line before the cut -/

theorem Halts.prepend {prose : Prop} {p w : Text} (rows : Rows p) (h : Halts prose X Z w) :
    Halts prose X Z (p ++ w) := by
  induction rows with
  | nil => exact h
  | @cons l a one rows ih => rw [append_assoc, cons_append]; exact .more one ih

theorem halts_foot {prose : Prop} {c : Text} (rows : Rows c) (more : c ≠ [])
    (foot : blank (lastRow c) = true) : Halts prose X Z c := by
  induction rows with
  | nil => exact (more rfl).elim
  | @cons l a one rows ih =>
    by_cases last : a = []
    · subst last
      rw [lastRow_line one] at foot
      exact .wall one (by simp [wall, foot]) .nil
    · rw [lastRow_cons rows last] at foot
      exact .more one (ih last foot)

/-- With a blank line at the end, no scan from a line with text gets behind the cut. -/
theorem held_foot (rows : Rows b) (more : b ≠ []) (text : blank (line (b ++ X)) = false)
    (foot : blank (lastRow b) = true) : Held False X Z b := by
  obtain ⟨l, c, rfl, one, rows⟩ := rows_line rows more
  rw [append_assoc, cons_append, line_line one] at text
  have later : c ≠ [] := by
    rintro rfl
    rw [lastRow_line one, text] at foot; contradiction
  exact ⟨l, c, rfl, one, halts_foot rows later (by rw [lastRow_cons rows later] at foot; exact foot)⟩

/-! ## A finished line before the cut -/

/-- A rule or a fence is what the step at its start says. -/
theorem step_barrier {src : Text} (h : step unicode lexer context last src = some s)
    (alone : s.amends = false) (kind : s.token.kind = .hr ∨ s.token.kind = .fence) :
    hr 3 src = true ∨ fenceStart 3 src = true := by
  have no {k : Cut.Kind} (eq : s.token.kind = k) (other : k ≠ .hr ∧ k ≠ .fence) :
      hr 3 src = true ∨ fenceStart 3 src = true := by
    rw [eq] at kind
    exact (kind.elim other.1 other.2).elim
  rcases step_rule h with h' | ⟨_, k, _⟩ | ⟨h', _, _⟩ | ⟨_, k, _⟩ | ⟨h', _, _⟩ | ⟨_, k, _⟩ | ⟨_, ⟨_, k⟩, _⟩ |
    ⟨_, k, _⟩ | h' | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩
  · rcases spaceStep_kind h' with amends | ⟨k, _⟩
    · rw [alone] at amends; contradiction
    · exact no k (by decide)
  · exact no k (by decide)
  · right
    simp only [fenceStep, Option.map_eq_some_iff] at h'
    obtain ⟨f, found, _⟩ := h'
    unfold fence at found
    split at found
    · assumption
    · contradiction
  · exact no k (by decide)
  · left
    unfold hrStep at h'
    split at h'
    · assumption
    · contradiction
  · exact no k (by decide)
  · exact no k ⟨by simp, by simp⟩
  · exact no k (by decide)
  · obtain ⟨_, _, _, ⟨_, defines, _⟩ | ⟨amends, _⟩⟩ := definitionStep_some h'
    · exact no (definition_kind defines) (by decide)
    · rw [alone] at amends; contradiction
  all_goals exact no k (by decide)

theorem headingStart_of_atx {raw : Text} (h : BlockCuts.atx raw = true) : headingStart 3 raw = true := by
  unfold BlockCuts.atx at h
  have cut : raw.dropWhile (· == 32) = raw.drop (indent raw) := by
    have whole := takeWhile_append_dropWhile (p := (· == (32 : UInt16))) (l := raw)
    exact append_cancel_left (whole.trans (drop_prefix (takeWhile_prefix (l := raw) (· == 32))).symm)
  simp only [cut, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨near, some⟩, most⟩, next⟩ := h
  simp only [headingStart, within, Bool.and_eq_true, decide_eq_true_eq]
  refine ⟨near, ⟨some, most⟩, ?_⟩
  generalize (raw.drop (indent raw)).drop _ = after at next ⊢
  cases after with
  | nil => simp at next
  | cons u t =>
    simp only [head?_cons, Option.any_some, contains_eq_mem, mem_cons, not_mem_nil, or_false,
      decide_eq_true_eq] at next
    unfold breaks
    rcases next with rfl | rfl | rfl <;> rfl

/-- A token of whole lines that no later text can change starts with a line that stops
every scan. -/
theorem solid_barrier {src : Text} {ts₀ ts₁ : List Token} {t : Token}
    (split : (run unicode lexer context none src).1 = ts₀ ++ t :: ts₁)
    (solid : Cut.solid Token.kind Token.raw t = true) :
    ∃ m r, t.raw = m ++ 10 :: r ∧ 10 ∉ m ∧ wall m = true ∧ Rows r ∧ ¬ t.raw.all blankUnit = true := by
  simp only [Cut.solid, Bool.and_eq_true, beq_iff_eq] at solid
  obtain ⟨last, kind⟩ := solid
  have rows : Rows t.raw := rows_iff.mpr (.inr last)
  obtain ⟨m, r, eq, one, rows⟩ := rows_line rows (by rintro none; simp [none] at last)
  have first : hr 3 (m ++ [10]) = true ∨ headingStart 3 (m ++ [10]) = true ∨
      fenceStart 3 (m ++ [10]) = true := by
    have other (kind : t.kind = .hr ∨ t.kind = .fence) :
        hr 3 (m ++ [10]) = true ∨ headingStart 3 (m ++ [10]) = true ∨
          fenceStart 3 (m ++ [10]) = true := by
      rcases run_opens (fun _ h => by simp at h) split with ⟨_, _, no, _⟩ | ⟨last', s, h, alone, _, k, _⟩
      · contradiction
      · rw [k] at kind
        have := step_barrier h alone kind
        rw [eq, append_assoc, cons_append, hr_line, fenceStart_line] at this
        exact this.imp_right .inr
    split at kind
    · rename_i k; exact other (.inl k)
    · rename_i k; exact other (.inr k)
    · have := headingStart_of_atx kind
      rw [eq, headingStart_line] at this
      exact .inr (.inl this)
    · contradiction
  refine ⟨m, r, eq, one, ?_, rows, fun all => ?_⟩
  · unfold wall
    rcases first with h | h | h <;> simp [h]
  · obtain ⟨u, head, shown⟩ : ∃ u, ((m ++ [10]).drop (indent (m ++ [10]))).head? = some u ∧
        blankUnit u = false := by
      rcases first with h | h | h
      · obtain ⟨_, u, head, kind⟩ := hr_head h
        exact ⟨u, head, by rcases kind with rfl | rfl | rfl <;> decide⟩
      · obtain ⟨_, u, head, rfl⟩ := heading_head h
        exact ⟨_, head, by decide⟩
      · obtain ⟨_, u, head, kind⟩ := fence_head h
        exact ⟨u, head, by rcases kind with rfl | rfl <;> decide⟩
    have member : u ∈ t.raw := by
      have := mem_of_mem_drop (mem_of_mem_head? head)
      rw [eq]
      simp only [mem_append, mem_cons, not_mem_nil, or_false] at this ⊢
      exact this.imp_right .inl
    have := all_eq_true.mp all u member
    rw [shown] at this; contradiction

section
variable {tokens rest : List Token} {q : Text} {later : List Step} {above below : List Token} {t : Token}

/-- A finished block at the end: the scans of all blocks above it stop there. -/
theorem Point.held_solid (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (solid : tokens.getLast?.any (Cut.solid Token.kind Token.raw) = true) :
    (Scans s.token.kind → Held False X Z b) ∧ ((∃ ordered, s.token.kind = .list ordered) →
      ¬ (b.drop s.size).all blankUnit = true) := by
  obtain ⟨m, raw, left⟩ := point.part
  by_cases last' : below = []
  · subst last'
    rw [point.split] at solid
    simp only [getLast?_append, getLast?_singleton, Option.some_or, Option.any_some, Cut.solid,
      Bool.and_eq_true] at solid
    have kind := solid.2
    rw [point.kind] at kind
    constructor
    · rintro (h | h | h | h) <;> · rw [h] at kind; contradiction
    · rintro ⟨ordered, h⟩; rw [h] at kind; contradiction
  · obtain ⟨ts, P, rfl⟩ : ∃ ts P, below = ts ++ [P] :=
      ⟨_, _, (dropLast_concat_getLast last').symm⟩
    have split : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 =
        (above ++ t :: ts) ++ P :: rest := by rw [shown, point.split]; simp
    have solid : Cut.solid Token.kind Token.raw P = true := by
      rw [point.split, show above ++ t :: (ts ++ [P]) = (above ++ t :: ts) ++ [P] by simp,
        getLast?_concat] at solid
      exact solid
    obtain ⟨m₀, r, eq, one, stop, rows, shownP⟩ := solid_barrier split solid
    rw [raws_append, show raws Token.raw [P] = P.raw by simp [raws]] at left
    refine ⟨fun _ => ?_, fun _ all => shownP ?_⟩
    · -- The text above the finished block has the first line.
      have took := step_took point.ready (by simp [point.more]) point.step
      have whole : b = (b.take s.size ++ (m ++ raws Token.raw ts)) ++ P.raw := by
        conv => lhs; rw [← take_append_drop s.size b, left]
        simp
      have some : b.take s.size ++ (m ++ raws Token.raw ts) ≠ [] := by
        have := took.pos
        have := length_pos_iff.mpr point.more
        have : 0 < (b.take s.size).length := by rw [length_take]; omega
        simp [length_pos_iff.mp this]
      have place := laid split
      have sum : q ++ (b.take s.size ++ (m ++ raws Token.raw ts)) = raws Token.raw (above ++ t :: ts) := by
        refine append_cancel_right (bs := P.raw) ?_
        rw [append_assoc, ← whole, point.whole, point.split,
          show above ++ t :: (ts ++ [P]) = (above ++ t :: ts) ++ [P] by simp, raws_append _ [P]]
        simp [raws]
      have lf : (b.take s.size ++ (m ++ raws Token.raw ts)).getLast? = Option.some 10 := by
        rcases place.start with ⟨_, blank⟩ | none | lf
        · exact (shownP (all_eq_true.mpr blank)).elim
        · rw [← sum] at none; exact (some (append_eq_nil_iff.mp none).2).elim
        · rwa [← sum, last_append q some] at lf
      obtain ⟨l, c, parts, single, rowsC⟩ := rows_line (rows_iff.mpr (.inr lf)) some
      refine ⟨l, c ++ P.raw, ?_, single, .prepend rowsC ?_⟩
      · rw [whole, parts]; simp
      · rw [eq]; exact .wall one stop rows
    · rw [left] at all
      simp only [all_append, Bool.and_eq_true] at all
      exact all.2.2

/-- The last line is blank, if there is a blank line before the cut. -/
theorem Point.last_blank (point : Point unicode lexer context tokens X last q b s later above t below)
    (rows : Rows b) (text : blank (line (b ++ X)) = false) (gap : [10, 10] <:+ raws Token.raw tokens) :
    blank (lastRow b) = true := by
  have two : 2 ≤ b.length := by
    obtain ⟨l, c, rfl, one, _⟩ := rows_line rows point.more
    rw [append_assoc, cons_append, line_line one] at text
    have : l ≠ [] := by rintro rfl; simp [blank] at text
    have := length_pos_iff.mpr this
    simp only [length_append, length_cons]; omega
  obtain ⟨r, eq⟩ : [10, 10] <:+ b :=
    suffix_of_suffix_length_le gap (by rw [← point.whole]; exact suffix_append q b) (by simpa using two)
  rw [← eq, show r ++ [10, 10] = (r ++ [10]) ++ [10] by simp]
  unfold lastRow
  rw [dropLast_concat, reverse_append]
  rfl

/-- A step reads the first visible unit of its text. -/
theorem Took.past_indent {src : Text} (took : Took last src s) (text : blank (line src) = false) :
    indent src < s.size := by
  refine Nat.lt_of_not_le fun few => ?_
  have pos := took.pos
  have pad : src.takeWhile (· == 32) = replicate (indent src) 32 :=
    eq_replicate_iff.mpr ⟨rfl, fun u member => by
      simpa using all_eq_true.mp (all_takeWhile (p := (· == 32)) (l := src)) u member⟩
  have whole := takeWhile_append_dropWhile (p := (· == (32 : UInt16))) (l := src)
  rw [pad] at whole
  have read : src.take s.size = replicate s.size 32 := by
    rw [← whole, take_append_of_le_length (by simpa using few)]
    simp [take_replicate, Nat.min_eq_left few]
  have left : src.drop s.size = replicate (indent src - s.size) 32 ++ src.dropWhile (· == 32) := by
    conv => lhs; rw [← whole]
    rw [drop_append_of_le_length (by simpa using few)]
    simp
  have lines (n : Nat) (t : Text) : blank (line (replicate n 32 ++ t)) = blank (line t) := by
    unfold line
    rw [takeWhile_append_of_pos (by intro u m; rw [eq_of_mem_replicate m]; decide)]
    unfold blank
    rw [all_append, all_replicate]
    split <;> simp [spaceTab, HtmlGap.horizontal]
  rcases took.ended with isBlank | lf
  · rw [left, lines, ← lines (indent src), whole, text] at isBlank; contradiction
  · rw [took.rawOf, read, last_append _ (by simp; omega), getLast?_eq_some_iff] at lf
    obtain ⟨r, eq⟩ := lf
    have : (10 : UInt16) ∈ replicate s.size (32 : UInt16) := by rw [eq]; simp
    exact absurd (eq_of_mem_replicate this) (by decide)

/-- A list with only white space below it is the last block. -/
theorem Point.in_list (point : Point unicode lexer context tokens X last q b s later above t below)
    (text : blank (line (b ++ X)) = false) (h : listStep lexer context last (b ++ X) = some s)
    (gap : (b.drop s.size).all blankUnit = true) : Cut.inList Token.kind Token.raw tokens = true := by
  obtain ⟨⟨ordered, kind⟩, alone⟩ := listStep_kind h
  obtain ⟨m, raw, left⟩ := point.part
  have took := step_took point.ready (by simp [point.more]) point.step
  have shown : Cut.blank t.raw = false := by
    have starts : listStart 3 (b ++ X) = true := by
      cases c : listStart 3 (b ++ X) with
      | true => rfl
      | false =>
        rw [(listStep_none (by simp [point.more])).mpr (.inl c)] at h; contradiction
    simp only [listStart, within, Bool.and_eq_true, bne_iff_ne] at starts
    obtain ⟨u, r, eq, hit⟩ : ∃ u r, (b ++ X).drop (indent (b ++ X)) = u :: r ∧ BlockCuts.space u = false := by
      rcases bullet_cases starts.2.1 with ⟨u, r, eq, hit, _⟩ | ⟨d, ds, p, r, eq, hit, _⟩
      · refine ⟨u, r, eq, ?_⟩
        simp only [BlockCuts.bullet, Bool.or_eq_true, beq_iff_eq] at hit
        rcases hit with (rfl | rfl) | rfl <;> decide
      · refine ⟨d, _, eq, ?_⟩
        have := digit_visible hit
        cases w : BlockCuts.space d with
        | false => rfl
        | true =>
          exfalso
          simp only [digit, HtmlOpener.digit, Bool.and_eq_true, decide_eq_true_eq] at hit
          unfold BlockCuts.space at w
          simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, contains_eq_mem, mem_cons,
            not_mem_nil, or_false] at w
          obtain ⟨low, high⟩ := hit
          rcases w with (⟨_, w⟩ | ⟨w, _⟩) | w
          · exact absurd (UInt16.le_trans low w) (by decide)
          · exact absurd (UInt16.le_trans w high) (by decide)
          · rcases w with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> revert low high <;> decide
    have past := took.past_indent text
    have member : u ∈ t.raw := by
      rw [raw, took.raw alone, mem_append]
      left
      have here : ((b ++ X).take s.size)[indent (b ++ X)]? = some u := by
        rw [getElem?_take_of_lt past]
        have := congrArg head? eq
        rwa [head?_drop] at this
      exact mem_of_getElem? here
    rw [Bool.eq_false_iff]
    intro all
    have := all_eq_true.mp all u member
    rw [hit] at this; contradiction
  have blanks : ∀ t' ∈ below.reverse, (!Cut.blank t'.raw) = false := by
    intro t' member
    rw [Bool.not_eq_false']
    rw [left, all_append, Bool.and_eq_true] at gap
    refine all_eq_true.mpr fun u inside => ?_
    have : blankUnit u = true := all_eq_true.mp gap.2 u (by
      unfold Cut.raws
      exact mem_flatten.mpr ⟨_, mem_map_of_mem (mem_reverse.mp member), inside⟩)
    simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at this
    rcases this with (rfl | rfl) | rfl <;> decide
  unfold Cut.inList
  rw [point.split, reverse_append, reverse_cons, append_assoc, find?_append,
    find?_eq_none.mpr (by simpa using blanks)]
  simp only [cons_append, nil_append, find?_cons, shown, Bool.not_false, Option.none_or, Option.any_some]
  rw [point.kind, kind]

/-- The text that stands behind the cut now: nothing, or text that `follows` allows. -/
def Next (A X Z : Text) : Prop := Z = [] ∨ Cut.follows letterLike A X Z = true

theorem start_shown {u : UInt16} (r : Text) (h : BlockCuts.space u = false) : Start (u :: r) := by
  have shown := space_shown h
  have pad : u ≠ 32 := by rintro rfl; simp [blankUnit] at shown
  right
  have none : indent (u :: r) = 0 := by simp [indent, pad]
  rw [none]
  exact ⟨by omega, by simp [shown]⟩

/-- If the old text starts with a visible unit, the new one starts at most three spaces
further in. -/
theorem Next.start {A : Text} {u : UInt16} {r : Text} (next : Next A (u :: r) Z)
    (h : BlockCuts.space u = false) : Start Z := by
  rcases next with rfl | follows
  · exact .inl rfl
  rcases follows_cases follows with shares | ⟨_, gap⟩
  · obtain ⟨r', rfl⟩ := shares.start (w := [u]) ⟨r, rfl⟩ (by simp) (by simp)
    exact start_shown r' h
  · rcases gap_cases gap with calm | ⟨label, _, entry⟩
    · exact calm.begins
    · obtain ⟨_, lead, _⟩ := entry.lead; exact lead.start

theorem Next.calm {A : Text} (next : Next A X Z) (x : BlockCuts.afterList X = true) : Z = [] ∨ Calm Z := by
  refine next.imp_right fun follows => ?_
  rcases follows_cases follows with shares | ⟨_, gap⟩
  · exact shares.after x
  · refine (gap_cases gap).resolve_right ?_
    rintro ⟨label, entry, _⟩
    exact entry.not_calm (.of_after x)

/-- Below a blank line or a finished block. -/
theorem mode_ends {leaks : Token → Bool} (plain : context.column = none)
    (rows : Rows (raws Token.raw tokens))
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (h : Cut.ends Token.kind Token.raw leaks tokens X = true)
    (next : Next (raws Token.raw tokens) X Z) : Mode unicode lexer context tokens X Z := by
  simp only [Cut.ends, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨_, last⟩, text⟩ := h
  obtain ⟨u, r, rfl, visible⟩ : ∃ u r, X = u :: r ∧ BlockCuts.space u = false := by
    split at text
    · cases X with
      | nil => simp [BlockCuts.afterList] at text
      | cons u r =>
        refine ⟨u, r, rfl, ?_⟩
        rw [Bool.eq_false_iff]
        intro pad
        have := BlockCuts.no_extension (u :: r) [] text
        rw [append_nil] at this
        exact this (.indent u r pad)
    · cases X with
      | nil => simp [BlockCuts.boundary] at text
      | cons u r => exact ⟨u, r, rfl, by simpa [BlockCuts.boundary] using text⟩
  refine ⟨start_shown r visible, by simp, next.start visible, ?_, ?_⟩
  · intro last' q b s later above t below point blankless
    have rowsB : Rows b := Rows.later (q := q) (by rw [point.whole]; exact rows)
    rcases last with solid | gap
    · obtain ⟨held, full⟩ := point.held_solid (Z := Z) shown solid
      exact scanned_of_held plain (by simp) point.short held fun h all => (full (listStep_kind h).1 all).elim
    · refine scanned_of_held plain (by simp) point.short
        (fun _ => held_foot rowsB point.more blankless (point.last_blank rowsB blankless gap)) fun h all => ?_
      rw [point.last_blank rowsB blankless gap]
      rw [point.in_list blankless h all] at text
      exact .calm (.of_after text) (next.calm text)
  · intro defines noGap
    rcases last with solid | gap
    · exfalso
      cases l : tokens.getLast? with
      | none => rw [l] at solid; simp at solid
      | some t =>
        rw [l] at solid defines
        simp only [Option.any_some, Cut.solid, Bool.and_eq_true] at solid defines
        have kind := solid.2
        unfold Token.isDefinition at defines
        unfold Token.kind Info.kind at kind
        split at defines
        · rename_i eq; rw [eq] at kind; simp at kind
        · contradiction
    · exact (noGap gap).elim

/-! ## A block that starts right behind the cut -/

theorem halt_nil : Halt [] where
  prose quoted table := by simp [paragraphEnds, line]
  heading := by
    have under : underline (line []) = false := by decide
    have done : setextLines [] = none := by rw [setextLines]
    rw [setextLines_cons, under, show rest [] = [] from rfl, done]
    simp
  rows := by rw [tableRows]; rfl
  second := by decide
  quote := by decide
  text := by decide

theorem held_cut (x : Halt X) (z : Halt Z) (rows : Rows b) (more : b ≠ []) : Held False X Z b := by
  obtain ⟨l, c, rfl, one, rows⟩ := rows_line rows more
  refine ⟨l, c, rfl, one, ?_⟩
  have := Halts.prepend (prose := False) rows (.cut x z)
  rwa [append_nil] at this

theorem shares_self (X : Text) : Shares X X := .inl prefix_rfl

/-- What a witness at the start of the old text says about the new text. -/
theorem Twin.under {A : Text} (self : Twin X X) (twin : Shares X Z → Twin X Z) (next : Next A X Z) :
    Below ([10, 10] <:+ A) X Z := by
  rcases next with rfl | follows
  · cases self with
    | block i x _ => exact .block i x (.inl rfl)
    | entry i label _ x _ => exact .entry i label x (.inl rfl)
  rcases follows_cases follows with shares | ⟨gap, next⟩
  · cases twin shares with
    | block i x z => exact .block i x (.inr (.inl z))
    | entry i label _ x z => exact .entry i label x (.inr (.inl z))
  · rcases gap_cases next with calm | ⟨label, x, z⟩
    · cases self with
      | block i x _ => exact .block i x (.inr (.inr ⟨gap, calm⟩))
      | entry i label _ x _ => exact .entry i label x (.inr (.inr ⟨gap, calm⟩))
    · exact .entry 0 label x (.inr (.inl z))

/-- A definition has a bracket in its raw. -/
theorem definition_shown {src : Text} {ts₀ ts₁ : List Token} {t : Token}
    (split : (run unicode lexer context none src).1 = ts₀ ++ t :: ts₁) (defines : t.isDefinition = true) :
    93 ∈ t.raw := by
  rcases run_opens (fun _ h => by simp at h) split with ⟨_, _, no, _⟩ | ⟨last', s, h, alone, pre, _, d⟩
  · contradiction
  · rw [defines] at d
    have found : definitionStep unicode last' (t.raw ++ (ts₁.map Token.raw).flatten) = some s := by
      have no {P : Prop} (eq : s.token.isDefinition = false) : P := by rw [← d] at eq; contradiction
      rcases step_rule h with h | ⟨_, _, k⟩ | ⟨_, _, k⟩ | ⟨_, _, k⟩ | ⟨_, _, k⟩ | ⟨_, _, k⟩ | ⟨_, _, k⟩ |
        ⟨_, _, k⟩ | h | ⟨_, _, k⟩ | ⟨_, _, k⟩ | ⟨_, _, k⟩ | ⟨_, _, k⟩
      · rcases spaceStep_kind h with amends | ⟨_, k⟩
        · rw [alone] at amends; contradiction
        · exact no k
      all_goals first | exact h | exact no k
    obtain ⟨d, hit, _, ⟨_, _, raw⟩ | ⟨amends, _⟩⟩ := definitionStep_some found
    · obtain ⟨p, r, eq⟩ := definition_own hit
      refine pre.subset ?_
      rw [raw, eq]; simp
    · rw [alone] at amends; contradiction

/-- A definition at the end is no block that a later one could go into. -/
theorem above_definition (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 =
    tokens ++ rest) (defines : tokens.getLast?.any (·.isDefinition) = true) :
    Cut.above Token.kind Token.raw tokens = .other := by
  cases l : tokens.getLast? with
  | none => rw [l] at defines; simp at defines
  | some t =>
    rw [l] at defines
    obtain ⟨ts, eq⟩ := getLast?_eq_some_iff.mp l
    have member := definition_shown (ts₀ := ts) (ts₁ := rest) (t := t) (by rw [shown, eq]; simp) defines
    have full : Cut.blank t.raw = false := by
      rw [Bool.eq_false_iff]
      intro all
      exact absurd (all_eq_true.mp all 93 member) (by decide)
    have kind : t.kind = .other := by
      simp only [Option.any_some] at defines
      unfold Token.isDefinition at defines
      unfold Token.kind Info.kind
      split at defines <;> simp_all
    unfold Cut.above Cut.upwards
    rw [eq, reverse_append]
    simp [full, kind]

/-- A heading, a fence or a list item behind the cut. -/
theorem mode_block {a : Interrupt.Above} {w : Text} (plain : context.column = none)
    (rows : Rows (raws Token.raw tokens))
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (some : Cut.above Token.kind Token.raw tokens ≠ .other)
    (pre : w <+: X) (h : Interrupt.blockWitness a w = true)
    (next : Next (raws Token.raw tokens) X Z) : Mode unicode lexer context tokens X Z := by
  have self := Twin.of_witness h pre (shares_self X)
  have below := self.under (fun s => Twin.of_witness h pre s) next
  obtain ⟨x, full, z⟩ := below.begins
  refine ⟨x, full, z, ?_, fun defines _ => (some (above_definition shown defines)).elim⟩
  intro last' q b s later above t below' point text
  have rowsB : Rows b := Rows.later (q := q) (by rw [point.whole]; exact rows)
  refine scanned_of_held plain full point.short (fun _ => ?_) fun _ _ =>
    below.apart fun gap => point.last_blank rowsB text gap
  rcases next with rfl | follows
  · exact held_cut self.halt.1 halt_nil rowsB point.more
  rcases follows_cases follows with shares | ⟨gap, _⟩
  · have twin := (Twin.of_witness h pre shares).halt
    exact held_cut twin.1 twin.2 rowsB point.more
  · exact held_foot rowsB point.more text (point.last_blank rowsB text gap)

/-! ## The last block before the cut -/

/-- The last block, and the gaps below it. -/
theorem above_split {a : Interrupt.Above} (h : Cut.above Token.kind Token.raw tokens = a) (some : a ≠ .other) :
    ∃ ts P gaps, tokens = ts ++ P :: gaps ∧ Cut.upwards Token.kind Token.raw tokens = P :: ts.reverse ∧
      (∀ g ∈ gaps, Cut.blank g.raw = true ∧ g.kind = .other) ∧ Cut.blank P.raw = false ∧
      (a = .list → ∃ ordered, P.kind = .list ordered) ∧ (a = .paragraph → P.kind = .paragraph) := by
  unfold Cut.above at h
  have whole := takeWhile_append_dropWhile (p := fun t : Token => Cut.blank t.raw && t.kind == .other)
    (l := tokens.reverse)
  have gap := all_eq_true.mp (all_takeWhile (p := fun t : Token => Cut.blank t.raw && t.kind == .other)
    (l := tokens.reverse))
  have same : Cut.upwards Token.kind Token.raw tokens =
      tokens.reverse.dropWhile fun t => Cut.blank t.raw && t.kind == .other := rfl
  rw [same] at h ⊢
  split at h
  · exact (some h.symm).elim
  · rename_i P ts eq
    rw [eq] at whole ⊢
    split at h
    · exact (some h.symm).elim
    · rename_i full
      refine ⟨ts.reverse, P, (tokens.reverse.takeWhile fun t => Cut.blank t.raw && t.kind == .other).reverse,
        ?_, by simp, fun g member => ?_, by simpa using full, ?_, ?_⟩
      · have := congrArg reverse whole
        simpa using this.symm
      · have := gap g (mem_reverse.mp member)
        simpa using this
      · rintro rfl
        split at h <;> first | contradiction | exact ⟨_, by assumption⟩
      · rintro rfl
        split at h <;> first | contradiction | assumption

/-- `isProse` for the tokens of the model. -/
theorem isProse_iff {t : Token} : Cut.isProse Token.kind t = true ↔ t.kind = .paragraph ∨ t.kind = .text := by
  simp [Cut.isProse]

/-- If less prose is open than stands below this one, then a block below it closes it. -/
theorem closed_below {above below : List Token} {t : Token} (split : tokens = above ++ t :: below)
    (prose : Cut.isProse Token.kind t = true)
    (few : Cut.openProse Token.kind Token.raw tokens ≤ below.countP (Cut.isProse Token.kind)) :
    ∃ W ∈ below, Cut.closes W.raw = true := by
  refine Classical.byContradiction fun no => ?_
  have pass : ∀ W ∈ below.reverse, (Cut.isProse Token.kind W || !Cut.closes W.raw) = true := by
    intro W member
    rw [Bool.or_eq_true, Bool.not_eq_true', ← Bool.not_eq_true]
    exact .inr fun closes => no ⟨W, mem_reverse.mp member, closes⟩
  unfold Cut.openProse at few
  rw [split, reverse_append, reverse_cons, append_assoc, takeWhile_append_of_pos pass, singleton_append,
    takeWhile_cons_of_pos (by rw [prose, Bool.true_or]), countP_append, countP_reverse, countP_cons_of_pos prose] at few
  omega

theorem hollow_split {s : Text} (h : Cut.hollow s = true) :
    ∃ a v b, s = a ++ 10 :: (v ++ 10 :: b) ∧ 10 ∉ v ∧ blank v = true := by
  induction s with
  | nil => contradiction
  | cons u s ih =>
    unfold Cut.hollow at h
    simp only [Bool.or_eq_true, Bool.and_eq_true, beq_iff_eq] at h
    rcases h with ⟨rfl, h⟩ | h
    · have whole := takeWhile_append_dropWhile (p := spaceTab) (l := s)
      have pad := all_takeWhile (p := spaceTab) (l := s)
      generalize s.takeWhile spaceTab = v at whole pad
      generalize s.dropWhile spaceTab = t at whole h
      cases t with
      | nil => simp at h
      | cons w b =>
        obtain rfl : w = 10 := by simpa using h
        refine ⟨[], v, b, by simp [whole], fun lf => ?_, pad⟩
        exact absurd (all_eq_true.mp pad 10 lf) (by decide)
    · obtain ⟨a, v, b, rfl, single, pad⟩ := ih h
      exact ⟨u :: a, v, b, rfl, single, pad⟩

/-- Prose above a block that closes it: its scans do not get behind the cut. -/
theorem Point.held_closed (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (rows : Rows b) {W : Token} (member : W ∈ below) (closes : Cut.closes W.raw = true) :
    Held True X Z b := by
  obtain ⟨c, d, rfl⟩ := append_of_mem member
  obtain ⟨m, _, left⟩ := point.part
  rw [raws_append, raws_first] at left
  have parts : b = (b.take s.size ++ (m ++ raws Token.raw c)) ++ (W.raw ++ raws Token.raw d) := by
    conv => lhs; rw [← take_append_drop s.size b, left]
    simp
  have some : b.take s.size ++ (m ++ raws Token.raw c) ≠ [] := by
    have := (step_took point.ready (by simp [point.more]) point.step).pos
    intro none
    have := congrArg length none
    rw [length_append, length_take_of_le point.short, length_nil] at this; omega
  have sum : q ++ (b.take s.size ++ (m ++ raws Token.raw c)) = raws Token.raw (above ++ t :: c) := by
    refine append_cancel_right (bs := W.raw ++ raws Token.raw d) ?_
    rw [append_assoc, ← parts, point.whole, point.split,
      show above ++ t :: (c ++ W :: d) = (above ++ t :: c) ++ (W :: d) by simp,
      raws_append _ (W :: d), raws_first]
  have whole : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 =
      (above ++ t :: c) ++ W :: (d ++ rest) := by rw [shown, point.split]; simp
  have place := (laid whole).start
  rw [← sum] at place
  generalize b.take s.size ++ (m ++ raws Token.raw c) = a at parts some place
  -- Complete lines above the line that closes, and then this line.
  have held {p l r : Text} (eq : b = p ++ (l ++ 10 :: r)) (last : p.getLast? = Option.some 10) (single : 10 ∉ l)
      (stop : wall l = true ∨ setextEnds (l ++ [10]) = true) : Held True X Z b := by
    have below : Rows r := Rows.later (q := p ++ (l ++ [10])) (by rw [eq] at rows; simpa using rows)
    obtain ⟨l', e, rfl, one, rows'⟩ := rows_line (rows_iff.mpr (.inr last)) (by rintro rfl; simp at last)
    refine ⟨l', e ++ (l ++ 10 :: r), by rw [eq]; simp, one, .prepend rows' ?_⟩
    exact stop.elim (fun stop => .wall single stop below) fun stop => .other trivial single stop below
  simp only [Cut.closes, Bool.or_eq_true, Bool.and_eq_true, Bool.not_eq_true'] at closes
  rcases closes with h | ⟨⟨text, lf⟩, stop⟩
  · obtain ⟨u, v, r, eq, single, pad⟩ := hollow_split h
    exact held (p := a ++ (u ++ [10])) (l := v) (r := r ++ raws Token.raw d) (by rw [parts, eq]; simp)
      (by simp [getLast?_append]) single (.inl (by simp [wall, pad]))
  · obtain ⟨l, r, eq, single⟩ : ∃ l r, W.raw = l ++ 10 :: r ∧ 10 ∉ l := by
      have member : (10 : UInt16) ∈ W.raw := by simpa using lf
      obtain ⟨l, r, eq, first⟩ := eq_append_cons_of_mem member
      exact ⟨l, r, eq, first⟩
    rw [eq, setextEnds_line] at stop
    refine held (p := a) (l := l) (r := r ++ raws Token.raw d) (by rw [parts, eq]; simp) ?_ single (.inr stop)
    rcases place with ⟨_, isBlank⟩ | none | last
    · exfalso
      rw [← Bool.not_eq_true] at text
      refine text (all_eq_true.mpr fun u inside => ?_)
      have := isBlank u inside
      simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at this
      rcases this with (rfl | rfl) | rfl <;> decide
    · exact (some (append_eq_nil_iff.mp none).2).elim
    · rwa [last_append q some] at last

/-- A token of white space comes from the rule for blank lines. -/
theorem step_shown {src : Text} (h : step unicode lexer context last src = some s)
    (text : blank (line src) = false) (alone : s.amends = false) (kind : s.token.kind = .other) :
    Cut.blank s.token.raw = false := by
  have shown {u : UInt16} (member : u ∈ s.token.raw) (hit : BlockCuts.space u = false) :
      Cut.blank s.token.raw = false := by
    rw [Bool.eq_false_iff]
    intro all
    have := all_eq_true.mp all u member
    rw [hit] at this; contradiction
  have no {k : Cut.Kind} (eq : s.token.kind = k) (other : k ≠ .other) : Cut.blank s.token.raw = false :=
    (other (eq.symm.trans kind)).elim
  rcases step_rule h with h | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, ⟨_, k⟩, _⟩ |
    ⟨h, _, _⟩ | h | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩ | ⟨_, k, _⟩
  · exfalso
    have some : space src = [] := space_empty text
    simp [spaceStep, some] at h
  · exact no k (by decide)
  · exact no k (by decide)
  · exact no k (by decide)
  · exact no k (by decide)
  · exact no k (by decide)
  · exact no k (by simp)
  · refine shown (u := 60) ?_ (by decide)
    simp only [htmlStep, Option.bind_eq_some_iff] at h
    obtain ⟨⟨body, name⟩, found, h⟩ := h
    split at h
    · contradiction
    · cases h
      simp only [html] at found
      split at found
      · rename_i hit
        simp only [Bool.and_eq_true, beq_iff_eq] at hit
        simp only [Option.map_eq_some_iff] at found
        obtain ⟨⟨after, _⟩, _, eq⟩ := found
        cases eq
        have cut : src.take (indent src + 1) = src.take (indent src) ++ [60] := by
          have := hit.2
          rw [head?_drop] at this
          rw [take_add_one, this]; rfl
        have keeps := trimBlankLines_keeps (a := src.take (indent src)) (b := after) (u := 60) (by decide)
        show 60 ∈ trimBlankLines (src.take (indent src + 1) ++ after)
        rw [cut, append_assoc]
        exact keeps.subset (by simp)
      · contradiction
  · obtain ⟨d, hit, _, ⟨_, _, raw⟩ | ⟨amends, _⟩⟩ := definitionStep_some h
    · obtain ⟨p, r, eq⟩ := definition_own hit
      refine shown (u := 93) ?_ (by decide)
      rw [raw, eq]; simp
    · rw [alone] at amends; contradiction
  all_goals exact no k (by decide)

/-- White space that starts with an LF is a gap. -/
theorem gap_kind {src : Text} {ts₀ ts₁ : List Token} {t : Token}
    (split : (run unicode lexer context none src).1 = ts₀ ++ t :: ts₁) (lf : t.raw.head? = some 10) :
    t.kind = .other := by
  rcases run_opens (fun _ h => by simp at h) split with ⟨_, _, no, _⟩ | ⟨last', s, h, alone, _, kind, _⟩
  · contradiction
  · obtain ⟨r, eq⟩ : ∃ r, t.raw = 10 :: r := by
      cases raw : t.raw with
      | nil => rw [raw] at lf; simp at lf
      | cons u r => rw [raw] at lf; exact ⟨r, by simpa using lf⟩
    rw [kind]
    rcases (step_made (by simp [eq]) h).2 alone with ⟨info, _⟩ | ⟨text, _⟩
    · simp [Token.kind, info, Info.kind]
    · rw [eq, cons_append] at text
      simp [line, blank] at text

theorem split_cases {α : Type} {above below ts gaps : List α} {t P : α}
    (h : above ++ t :: below = ts ++ P :: gaps) : (above = ts ∧ t = P ∧ below = gaps) ∨
      (t ∈ ts ∧ P ∈ below) ∨ (t ∈ gaps ∧ P ∈ above) := by
  rcases append_eq_append_iff.mp h with ⟨c, rfl, eq⟩ | ⟨c, rfl, eq⟩
  · cases c with
    | nil => obtain ⟨rfl, rfl⟩ := cons.inj eq; exact .inl ⟨by simp, rfl, rfl⟩
    | cons v c => obtain ⟨rfl, rfl⟩ := cons.inj eq; exact .inr (.inl (by simp))
  · cases c with
    | nil => obtain ⟨rfl, rfl⟩ := cons.inj eq; exact .inl ⟨by simp, rfl, rfl⟩
    | cons v c => obtain ⟨rfl, rfl⟩ := cons.inj eq; exact .inr (.inr (by simp))

/-- A table above another block ends before the cut. -/
theorem Point.table_ends (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (rows : Rows b) {ts gaps : List Token} {P : Token} (split : tokens = ts ++ P :: gaps)
    (gap : ∀ g ∈ gaps, g.kind = .other) (kind : P.kind ≠ .table ∧ P.kind ≠ .other)
    (h : tableStep context (b ++ X) = some s) (l m b' : Text) (eq : b = l ++ 10 :: (m ++ 10 :: b'))
    (one : 10 ∉ l) (two : 10 ∉ m) : tableRows (b' ++ X) = tableRows (b' ++ Z) := by
  have rows' : Rows b' := Rows.later (q := l ++ 10 :: (m ++ [10])) (by rw [eq] at rows; simpa using rows)
  rcases tableRows_rows rows' with ⟨r, same, _⟩ | through
  · rw [same, same]
  exfalso
  obtain ⟨is, _, alone⟩ := tableStep_kind h
  have size : s.size = (trimEnd (· == 10) (b ++ tableRows X)).length := by
    subst eq
    simp only [tableStep, Option.map_eq_some_iff] at h
    obtain ⟨_, _, rfl⟩ := h
    simp only [append_assoc, cons_append, next_line one, next_line two, line_line one,
      line_line two, rest_line two, take_succ_cons, take_zero, through X, single, nil_append]
  have short := point.short
  -- No row of this table stands behind the cut.
  have none : ∀ u ∈ tableRows X, (u == 10) = true := fun u member => by
    cases keep : u == 10 with
    | true => rfl
    | false =>
      have := trimEnd_past (p := (· == 10)) (s := b) member keep
      omega
  have cut : trimEnd (· == 10) (b ++ tableRows X) = trimEnd (· == 10) b := by
    unfold trimEnd
    rw [reverse_append, dropWhile_append_of_pos fun u m => none u (mem_reverse.mp m)]
  rw [cut] at size
  obtain ⟨t', whole, lf⟩ := trimEnd_split (· == 10) b
  have left : b.drop s.size = t' := by
    conv => lhs; rw [whole, size]
    exact drop_left
  obtain ⟨m', raw, below'⟩ := point.part
  rw [left] at below'
  have only : ∀ g ∈ below, g.raw.head? = some 10 ∧ g.kind = .other := fun g member => by
    have full := run_full (unicode := unicode) (lexer := lexer) (context := context) (last := Option.none)
      (src := raws Token.raw tokens ++ X) (fun _ h => by simp at h) (fun _ h => by simp at h)
    rw [shown, point.split] at full
    have first : g.raw.head? = some 10 := by
      cases r : g.raw with
      | nil => exact (full g (by simp [member]) r).elim
      | cons u r' =>
        have : u ∈ t' := by
          rw [below', mem_append]
          right
          unfold Cut.raws
          exact mem_flatten.mpr ⟨_, mem_map_of_mem member, by simp [r]⟩
        simpa using lf u this
    obtain ⟨c, d, parts⟩ := append_of_mem member
    refine ⟨first, gap_kind (unicode := unicode) (lexer := lexer) (context := context)
      (src := raws Token.raw tokens ++ X) (ts₀ := above ++ t :: c) (ts₁ := d ++ rest) ?_ first⟩
    rw [shown, point.split, parts]; simp
  rw [point.split] at split
  rw [← point.kind] at is
  rcases split_cases split with ⟨_, rfl, _⟩ | ⟨_, member⟩ | ⟨member, _⟩
  · exact kind.1 is
  · exact kind.2 (only P member).2
  · rw [gap t member] at is; contradiction

/-- A quote above a list or a paragraph is the same quote, whatever stands below the cut: it ends above the
first line of this block, and so it does not see what stands below this line. -/
theorem Point.quote_ends (steady : lexer.Steady) (plain : context.column = none)
    (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (rows : Rows b) {ts gaps : List Token} {P : Token} (split : tokens = ts ++ P :: gaps)
    (gap : ∀ g ∈ gaps, g.kind = .other) (kind : P.kind = .paragraph ∨ ∃ ordered, P.kind = .list ordered)
    (h : quoteStep lexer context (b ++ X) = some s) : quoteStep lexer context (b ++ Z) = some s := by
  have is := point.kind.trans (quoteStep_kind h).1
  have other {k : Cut.Kind} (eq : P.kind = k) (no : k ≠ .paragraph ∧ ∀ ordered, k ≠ .list ordered) : False := by
    rcases kind with h | ⟨ordered, h⟩
    · exact no.1 (eq.symm.trans h)
    · exact no.2 ordered (eq.symm.trans h)
  rw [point.split] at split
  obtain ⟨ts₁, gaps', eq⟩ : ∃ ts₁ gaps', below = ts₁ ++ P :: gaps' := by
    rcases split_cases split with ⟨_, rfl, _⟩ | ⟨_, member⟩ | ⟨member, _⟩
    · exact (other is ⟨by simp, by simp⟩).elim
    · exact append_of_mem member
    · rw [gap t member] at is; contradiction
  subst eq
  have whole : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 =
      (above ++ t :: ts₁) ++ P :: (gaps' ++ rest) := by rw [shown, point.split]; simp
  have after : raws Token.raw (gaps' ++ rest) = raws Token.raw gaps' ++ X := by rw [raws_append, rest_raws shown]
  have place := laid whole
  obtain ⟨last', s', hP, alone, _, kindP, _⟩ :=
    (run_opens (fun _ h => by simp at h) whole).resolve_left (by rintro ⟨_, _, no, _⟩; contradiction)
  rw [show ((gaps' ++ rest).map Token.raw).flatten = raws Token.raw gaps' ++ X from after] at hP
  -- The block below the quote starts with a line of text, and no quote starts there.
  have someP : P.raw ≠ [] := by
    intro none
    have full := run_full (unicode := unicode) (lexer := lexer) (context := context) (last := Option.none)
      (src := raws Token.raw tokens ++ X) (fun _ h => by simp at h) (fun _ h => by simp at h)
    exact full P (by rw [whole]; simp) none
  have text : blank (line (P.raw ++ (raws Token.raw gaps' ++ X))) = false := by
    rcases (step_made (by simp [someP]) hP).2 alone with ⟨info, _⟩ | ⟨text, _⟩
    · refine (other (k := .other) ?_ ⟨by simp, by simp⟩).elim
      rw [kindP]; simp [Token.kind, info, Info.kind]
    · exact text
  have marker : quoteStart 3 (P.raw ++ (raws Token.raw gaps' ++ X)) = false := by
    rw [← quoteStep_none (lexer := lexer) (context := context)]
    rw [step_iff] at hP
    rcases hP with h | ⟨_, h | ⟨_, h | ⟨_, h | ⟨_, h | ⟨_, h | ⟨none, _⟩⟩⟩⟩⟩⟩
    · exfalso
      have some : space (P.raw ++ (raws Token.raw gaps' ++ X)) = [] := space_empty text
      simp [spaceStep, some] at h
    · exact (other (kindP.trans (codeStep_kind h).1) ⟨by simp, by simp⟩).elim
    · exact (other (kindP.trans (fenceStep_kind h).1) ⟨by simp, by simp⟩).elim
    · exact (other (kindP.trans (headingStep_kind h).1) ⟨by simp, by simp⟩).elim
    · exact (other (kindP.trans (hrStep_kind h).1) ⟨by simp, by simp⟩).elim
    · exact (other (kindP.trans (quoteStep_kind h).1) ⟨by simp, by simp⟩).elim
    · exact none
  -- All lines above it, with the source of the step
  obtain ⟨m, raw, left⟩ := point.part
  rw [raws_append, raws_first] at left
  have parts : b = (b.take s.size ++ (m ++ raws Token.raw ts₁)) ++ (P.raw ++ raws Token.raw gaps') := by
    conv => lhs; rw [← take_append_drop s.size b, left]
    simp
  have size : (b.take s.size).length = s.size := length_take_of_le point.short
  have some : b.take s.size ++ (m ++ raws Token.raw ts₁) ≠ [] := by
    have := (step_took point.ready (by simp [point.more]) point.step).pos
    intro none
    have := congrArg length none
    rw [length_append, size, length_nil] at this; omega
  have sum : q ++ (b.take s.size ++ (m ++ raws Token.raw ts₁)) = raws Token.raw (above ++ t :: ts₁) := by
    refine append_cancel_right (bs := P.raw ++ raws Token.raw gaps') ?_
    rw [append_assoc, ← parts, point.whole, point.split,
      show above ++ t :: (ts₁ ++ P :: gaps') = (above ++ t :: ts₁) ++ (P :: gaps') by simp,
      raws_append _ (P :: gaps'), raws_first]
  have rowsA : Rows (b.take s.size ++ (m ++ raws Token.raw ts₁)) := by
    refine rows_iff.mpr (.inr ?_)
    rcases place.start with ⟨info, _⟩ | none | lf
    · exact (other (k := .other) (by simp [Token.kind, info, Info.kind]) ⟨by simp, by simp⟩).elim
    · rw [← sum] at none; exact (some (append_eq_nil_iff.mp none).2).elim
    · rwa [← sum, last_append q some] at lf
  obtain ⟨l, c, first, single, _⟩ := rows_line (Rows.later (by rw [← parts]; exact rows)) (by simp [someP] :
    P.raw ++ raws Token.raw gaps' ≠ [])
  rw [← append_assoc, first, append_assoc, cons_append] at text marker
  rw [line_line single] at text
  rw [← quoteStart_line_self, line_line single] at marker
  have long : s.size ≤ (b.take s.size ++ (m ++ raws Token.raw ts₁)).length := by rw [length_append, size]; omega
  generalize b.take s.size ++ (m ++ raws Token.raw ts₁) = a at parts rowsA long
  rw [parts, first, append_assoc, append_assoc, cons_append] at h ⊢
  exact quoteStep_below steady plain rowsA single marker text h long

/-- What `splits` says about the last block. -/
structure Foot (tokens ts : List Token) (P : Token) (gaps : List Token) : Prop where
  split : tokens = ts ++ P :: gaps
  gap : ∀ g ∈ gaps, Cut.blank g.raw = true ∧ g.kind = .other
  few : Cut.openProse Token.kind Token.raw tokens ≤ if P.kind = .paragraph then 1 else 0

theorem foot {a : Interrupt.Above} (is : Cut.above Token.kind Token.raw tokens = a) (some : a ≠ .other)
    (alone : Cut.alone Token.kind Token.raw tokens = true) : ∃ ts P gaps, Foot tokens ts P gaps ∧
      Cut.blank P.raw = false ∧ (a = .list → ∃ ordered, P.kind = .list ordered) ∧
      (a = .paragraph → P.kind = .paragraph) := by
  obtain ⟨ts, P, gaps, split, _, gap, full, list, paragraph⟩ := above_split is some
  refine ⟨ts, P, gaps, ⟨split, gap, ?_⟩, full, list, paragraph⟩
  simp only [Cut.alone, is, decide_eq_true_eq] at alone
  refine Nat.le_trans alone ?_
  split
  · rename_i h; rw [ite_eq_left (paragraph (by simpa using h))]; exact Nat.le_refl 1
  · exact Nat.zero_le _

/-- Other prose than the last block has a block below it that closes it. -/
theorem Foot.closed {ts gaps above below : List Token} {P t : Token} (here : Foot tokens ts P gaps)
    (split : tokens = above ++ t :: below) (prose : t.kind = .paragraph ∨ t.kind = .text)
    (other : P.kind = .paragraph → P ∈ below) : ∃ W ∈ below, Cut.closes W.raw = true := by
  refine closed_below split (isProse_iff.mpr prose) (Nat.le_trans here.few ?_)
  split
  · rename_i is
    exact countP_pos_iff.mpr ⟨P, other is, isProse_iff.mpr (.inl is)⟩
  · exact Nat.zero_le _

theorem Foot.no_definition {ts gaps : List Token} {P : Token} (here : Foot tokens ts P gaps)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (kind : P.kind ≠ .other) : tokens.getLast?.any (·.isDefinition) = false := by
  rw [Bool.eq_false_iff]
  intro defines
  cases l : tokens.getLast? with
  | none => rw [l] at defines; simp at defines
  | some t =>
    rw [l] at defines
    obtain ⟨ts', eq⟩ := getLast?_eq_some_iff.mp l
    have member := definition_shown (ts₀ := ts') (ts₁ := rest) (t := t) (by rw [shown, eq]; simp) defines
    have here' := here.split
    rw [eq] at here'
    rcases split_cases (below := []) here' with ⟨_, rfl, _⟩ | ⟨_, no⟩ | ⟨inside, _⟩
    · refine kind ?_
      simp only [Option.any_some] at defines
      unfold Token.isDefinition at defines
      unfold Token.kind Info.kind
      split at defines <;> simp_all
    · simp at no
    · exact absurd (all_eq_true.mp (here.gap t inside).1 93 member) (by decide)

theorem Mark.under {A : Text} {i : Nat} {label w : Text} (mark : Mark i label w) (pre : w <+: X)
    (next : Next A X Z) : Below ([10, 10] <:+ A) X Z := by
  rcases next with rfl | follows
  · exact .entry i label (mark.entry pre) (.inl rfl)
  rcases follows_cases follows with shares | ⟨gap, next⟩
  · exact (mark.entry pre).below (.inl (mark.both pre shares).2)
  · exact (mark.entry pre).below (.inr ⟨gap, gap_cases next⟩)

/-- A list is the last block, and all prose above it is closed. The text below it is another
item, or nothing that a list can take in. -/
theorem mode_items {ts gaps : List Token} {P : Token} {ordered : Bool} (steady : lexer.Steady)
    (plain : context.column = none) (rows : Rows (raws Token.raw tokens))
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (here : Foot tokens ts P gaps) (kind : P.kind = .list ordered)
    (below : Below ([10, 10] <:+ raws Token.raw tokens) X Z) : Mode unicode lexer context tokens X Z := by
  obtain ⟨x, full, z⟩ := below.begins
  refine ⟨x, full, z, ?_, fun defines _ => ?_⟩
  · intro last' q b s later above t below' point text
    have rowsB : Rows b := Rows.later (q := q) (by rw [point.whole]; exact rows)
    exact {
      quotes := point.quote_ends steady plain shown rowsB here.split (fun g m => (here.gap g m).2) (.inr ⟨_, kind⟩)
      lists := fun _ _ => below.apart fun gap => point.last_blank rowsB text gap
      tables := point.table_ends shown rowsB here.split (fun g m => (here.gap g m).2)
        (by rw [kind]; simp)
      prose := fun noTable noHeading h => by
        have prose : t.kind = .paragraph ∨ t.kind = .text := by
          rw [point.kind]
          exact h.imp (fun h => (paragraphStep_kind h).1) fun h => (textStep_kind h.2).1
        obtain ⟨W, member, closes⟩ := here.closed point.split prose (by rw [kind]; simp)
        exact (point.held_closed shown rowsB member closes).prose plain noTable noHeading h }
  · rw [here.no_definition shown (by rw [kind]; simp)] at defines
    contradiction

/-- A number below a list. -/
theorem mode_number {w : Text} (steady : lexer.Steady) (plain : context.column = none)
    (rows : Rows (raws Token.raw tokens))
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (is : Cut.above Token.kind Token.raw tokens = .list)
    (alone : Cut.alone Token.kind Token.raw tokens = true)
    (pre : w <+: X) (h : Interrupt.numberWitness w = true)
    (next : Next (raws Token.raw tokens) X Z) : Mode unicode lexer context tokens X Z := by
  obtain ⟨ts, P, gaps, here, _, list, _⟩ := foot is (by simp) alone
  obtain ⟨ordered, kind⟩ := list rfl
  obtain ⟨i, label, mark, _⟩ := Mark.of_number h
  exact mode_items steady plain rows shown here kind (mark.under pre next)

/-- What the rule for two kinds of lists says. -/
theorem other_foot {k : Option Cut.Kind}
    (h : Cut.otherList Token.kind Token.raw tokens k X = true) :
    ∃ P gaps ordered, Foot tokens [] P gaps ∧ P.kind = .list ordered ∧
      ∃ i label w, w <+: X ∧ Mark i label w := by
  unfold Cut.otherList at h
  split at h
  · rename_i first gap ordered
    simp only [Bool.and_eq_true, beq_iff_eq] at h
    obtain ⟨⟨⟨kind, _⟩, text⟩, gaps⟩ := h
    obtain ⟨i, label, w, pre, mark, _⟩ := Mark.of_text text
    have blanks : ∀ g ∈ gap, Cut.blank g.raw = true ∧ g.kind = .other := by
      split at gaps
      · simp
      · rename_i t
        simp only [Bool.and_eq_true, beq_iff_eq] at gaps
        intro g member
        obtain rfl := mem_singleton.mp member
        refine ⟨all_eq_true.mpr fun u inside => ?_, gaps.1.1⟩
        have := all_eq_true.mp gaps.2 u inside
        simp only [Bool.or_eq_true, beq_iff_eq] at this
        rcases this with rfl | rfl <;> decide
      · contradiction
    refine ⟨first, gap, _, ⟨rfl, blanks, ?_⟩, kind, i, label, w, pre, mark⟩
    refine Nat.le_trans (Nat.le_of_eq (countP_eq_zero.mpr fun t member => ?_)) (Nat.zero_le _)
    have member := (takeWhile_sublist _).subset member
    rw [isProse_iff]
    rcases mem_cons.mp (mem_reverse.mp member) with rfl | member
    · simp [kind]
    · simp [(blanks t member).2]
  · contradiction

/-- A list of the other kind, at most after a gap. -/
theorem mode_other {k : Option Cut.Kind} (steady : lexer.Steady) (plain : context.column = none)
    (rows : Rows (raws Token.raw tokens))
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (h : Cut.otherList Token.kind Token.raw tokens k X = true)
    (next : Next (raws Token.raw tokens) X Z) : Mode unicode lexer context tokens X Z := by
  obtain ⟨P, gaps, ordered, here, kind, i, label, w, pre, mark⟩ := other_foot h
  exact mode_items steady plain rows shown here kind (mark.under pre next)

/-! ## Only definitions above the cut -/

theorem indented_split' {X : Text} (h : Checkpoint.indented X = true) :
    ∃ n r, n ≤ 3 ∧ X = replicate n 32 ++ 91 :: r := by
  unfold Checkpoint.indented at h
  split at h
  · exact ⟨1, _, by omega, rfl⟩
  · exact ⟨2, _, by omega, rfl⟩
  · exact ⟨3, _, by omega, rfl⟩
  · contradiction

theorem start_at {n : Nat} {u : UInt16} (r : Text) (near : n ≤ 3) (h : blankUnit u = false) :
    Start (replicate n 32 ++ u :: r) := by
  have pad : (u == 32) = false := by
    cases e : u == 32 with
    | false => rfl
    | true => obtain rfl : u = 32 := by simpa using e
              revert h; decide
  have width : indent (replicate n 32 ++ u :: r) = n := by
    unfold indent
    rw [takeWhile_append_of_pos (by intro v m; rw [eq_of_mem_replicate m]; rfl), takeWhile_cons, pad]
    simp
  right
  rw [width, drop_left' (by simp)]
  exact ⟨near, by simp [h]⟩

/-- What the rule for definitions says. -/
theorem run_labels (h : Cut.run Token.raw Token.isDefinition tokens X = true) :
    (∀ t ∈ tokens, t.isDefinition = true) ∧ ∃ n r, n ≤ 3 ∧ X = replicate n 32 ++ 91 :: r := by
  simp only [Cut.run, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at h
  obtain ⟨⟨all, _⟩, label⟩ := h
  refine ⟨all_eq_true.mp all, ?_⟩
  rcases label with first | label
  · cases X with
    | nil => simp at first
    | cons u r => exact ⟨0, r, by omega, by simpa using first⟩
  · exact indented_split' label

theorem Shares.label {n : Nat} {r : Text} (s : Shares (replicate n 32 ++ 91 :: r) Z) :
    ∃ r', Z = replicate n 32 ++ 91 :: r' := by
  have units : ∀ v : UInt16, v ≠ 32 → v ∉ (replicate n (32 : UInt16) ++ [91]).dropLast := by
    intro v other member
    rw [dropLast_concat] at member
    exact other (eq_of_mem_replicate member)
  obtain ⟨r', eq⟩ := s.start (w := replicate n 32 ++ [91]) ⟨r, by simp⟩
    (units 10 (by decide)) (units 60 (by decide))
  exact ⟨r', by rw [← eq]; simp⟩

/-- Only definitions stand above another label. -/
theorem mode_run (h : Cut.run Token.raw Token.isDefinition tokens X = true)
    (next : Next (raws Token.raw tokens) X Z) : Mode unicode lexer context tokens X Z := by
  obtain ⟨all, n, r, near, rfl⟩ := run_labels h
  refine ⟨start_at r near (by decide), by simp, ?_, ?_, fun _ noGap => ?_⟩
  · rcases next with rfl | follows
    · exact .inl rfl
    rcases follows_cases follows with s | ⟨_, gap⟩
    · obtain ⟨r', rfl⟩ := s.label; exact start_at r' near (by decide)
    · rcases gap_cases gap with calm | ⟨_, _, entry⟩
      · exact calm.begins
      · obtain ⟨_, lead, _⟩ := entry.lead; exact lead.start
  · intro last' q b s later above t below point _
    have kind : s.token.kind = .other := by
      rw [← point.kind]
      exact definition_kind (all t (by rw [point.split]; simp))
    exact {
      quotes := fun h => by rw [(quoteStep_kind h).1] at kind; contradiction
      lists := fun h => by obtain ⟨_, is⟩ := (listStep_kind h).1; rw [is] at kind; contradiction
      tables := fun h => by rw [(tableStep_kind h).1] at kind; contradiction
      prose := fun _ _ h => by
        rcases h with h | ⟨_, h⟩
        · rw [(paragraphStep_kind h).1] at kind; contradiction
        · rw [(textStep_kind h).1] at kind; contradiction }
  · rcases next with rfl | follows
    · rfl
    rcases follows_cases follows with s | ⟨gap, _⟩
    · obtain ⟨r', rfl⟩ := s.label
      have : n = 0 ∨ n = 1 ∨ n = 2 ∨ n = 3 := by omega
      rcases this with rfl | rfl | rfl | rfl <;> rfl
    · exact (noGap gap).elim

end

end

end Incremental.Marked
