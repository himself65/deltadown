import Incremental.Marked.Same

/-!
# Lists before other text

A list reads its lines one by one, and each line changes only its own state. So the lines
before a cut do not know what follows. If the list is the last block there, then the next
line has to end it, both in the old and in the new text. That is `Apart`.
-/
namespace Incremental.Marked
open List

/-- The last line of some complete lines. -/
def lastRow (a : Text) : Text := (a.dropLast.reverse.takeWhile (· != 10)).reverse

theorem lastRow_line {l : Text} (single : 10 ∉ l) : lastRow (l ++ [10]) = l := by
  unfold lastRow
  rw [dropLast_concat, takeWhile_all, reverse_reverse]
  intro u member
  simp only [bne_iff_ne]
  rintro rfl
  exact single (mem_reverse.mp member)

theorem lastRow_cons {l a : Text} (rows : Rows a) (more : a ≠ []) :
    lastRow (l ++ 10 :: a) = lastRow a := by
  unfold lastRow
  obtain ⟨b, rfl⟩ := getLast?_eq_some_iff.mp (rows_last rows more)
  rw [show l ++ 10 :: (b ++ [10]) = (l ++ 10 :: b) ++ [10] by simp, dropLast_concat, dropLast_concat,
    show (l ++ 10 :: b).reverse = b.reverse ++ 10 :: l.reverse by simp,
    takeWhile_line (by simp)]

theorem lastRow_append {p b : Text} (rows : Rows p) (later : Rows b) (more : b ≠ []) :
    lastRow (p ++ b) = lastRow b := by
  induction rows with
  | nil => rfl
  | @cons l p _ rows ih =>
    rw [append_assoc, cons_append, lastRow_cons (rows.append later) (by simp [more]), ih]

section
variable {lexer : Lexer} {context : Context} {last : Option Token} {a X Z : Text}

theorem scanLines_cons {σ : Type} (step : σ → Text → σ × Bool) (s : σ) {l : Text} (single : 10 ∉ l)
    (y : Text) : scanLines step s (l ++ 10 :: y) =
      if (step s l).2 then scanLines step (step s l).1 y else ((step s l).1, l ++ 10 :: y) := by
  rw [scanLines, line_line single, rest_line single, next_line single]
  cases h : step s l with
  | mk t more => cases more <;> simp

/-- The scan stops in the complete lines, or it goes on behind them from some state. -/
theorem scanLines_rows {σ : Type} (step : σ → Text → σ × Bool) (rows : Rows a) (s : σ) :
    (∃ t p b, a = p ++ b ∧ Rows p ∧ Rows b ∧ b ≠ [] ∧ ∀ Y, scanLines step s (a ++ Y) = (t, b ++ Y)) ∨
    ∃ t, (∀ Y, scanLines step s (a ++ Y) = scanLines step t Y) ∧
      (a = [] ∧ t = s ∨ a ≠ [] ∧ ∃ r, step r (lastRow a) = (t, true)) := by
  induction rows generalizing s with
  | nil => exact .inr ⟨s, fun _ => rfl, .inl ⟨rfl, rfl⟩⟩
  | @cons l a single rows ih =>
    simp only [append_assoc, cons_append, scanLines_cons step s single]
    cases h : step s l with
    | mk t more =>
      cases more with
      | false =>
        exact .inl ⟨t, [], l ++ 10 :: a, rfl, .nil, .cons single rows, by simp, fun Y => by simp⟩
      | true =>
        simp only [↓reduceIte]
        rcases ih t with ⟨r, p, b, split, before, later, some, all⟩ | ⟨r, all, own⟩
        · exact .inl ⟨r, l ++ 10 :: p, b, by simp [split], .cons single before, later, some, all⟩
        · refine .inr ⟨r, all, .inr ⟨by simp, ?_⟩⟩
          rcases own with ⟨rfl, rfl⟩ | ⟨more, own⟩
          · exact ⟨s, by rw [lastRow_line single]; exact h⟩
          · rw [lastRow_cons rows more]; exact own

/-- The scan takes the first line behind the cut, or it stops there. -/
theorem scanLines_cut {σ : Type} (step : σ → Text → σ × Bool) (s : σ) (full : X ≠ []) :
    (scanLines step s X).2.length < X.length ∨
      (step s (line X)).2 = false ∧ scanLines step s X = ((step s (line X)).1, X) := by
  rw [scanLines, ite_eq_right full]
  cases h : step s (line X) with
  | mk t more =>
    cases more with
    | false => right; simp
    | true =>
      left
      by_cases rest' : rest X = []
      · simpa [rest'] using length_pos_iff.mpr full
      · simp only [rest', Bool.true_and, ne_eq, not_false_eq_true, decide_true, ↓reduceDIte]
        exact Nat.lt_of_le_of_lt (scanLines_length ..) (next_length rest')

/-- If the line after the cut ends an item, then the other text ends it as well, in the same state.
And if no new item of the list starts there, then none does in the other text. `isBlank` says that
a blank line stands before the cut. -/
structure Apart (isBlank : Bool) (X Z : Text) : Prop where
  item : ∀ (shape : Shape) (opens : CanContinue) (s t : Loop), 0 < shape.width →
    (isBlank = true → s.blank = true) → Loop.next shape opens s (line X) = (t, false) →
      (Z = [] → t = s) ∧ (Z ≠ [] → Loop.next shape opens s (line Z) = (t, false))
  start : ∀ mark, itemStart mark X = false → itemStart mark Z = false

theorem next_blank {shape : Shape} {opens : CanContinue} {s t : Loop}
    {l : Text} (h : Loop.next shape opens s l = (t, true)) : t.blank = blank l := by
  unfold Loop.next at h
  dsimp only at h
  repeat' split at h
  all_goals simp only [Prod.mk.injEq, Bool.false_eq_true, and_false, and_true] at h
  all_goals rw [← h]

theorem bullet_visible {s : Text} (h : bullet s ≠ 0) : ∃ u, s.head? = some u ∧ blankUnit u = false := by
  cases s with
  | nil => simp [bullet] at h
  | cons u s =>
    refine ⟨u, rfl, ?_⟩
    unfold bullet at h
    dsimp only at h
    split at h
    · rename_i mark
      simp only [head?_cons, Option.any_some, BlockCuts.bullet, Bool.or_eq_true, beq_iff_eq] at mark
      rcases mark with (rfl | rfl) | rfl <;> decide
    · split at h
      · rename_i count
        cases pad : blankUnit u with
        | false => rfl
        | true =>
          have : digit u = false := by
            simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at pad
            rcases pad with (rfl | rfl) | rfl <;> decide
          simp [this] at count
      · contradiction

theorem openItem_width {β : Type} {parent : Int} {l : Text} {count : β}
    (marker : bullet (l.drop (indent l)) ≠ 0) : 0 < (openItem context parent l count).1.width := by
  unfold openItem
  dsimp only
  omega

/-- The scan stops right at the cut, or it takes the first line behind it. -/
theorem Apart.scan {isBlank : Bool} {shape : Shape} {opens : CanContinue}
    {t : Loop} (full : X ≠ []) (width : 0 < shape.width)
    (known : isBlank = true → t.blank = true)
    (apart : (scanLines (Loop.next shape opens) t X).2.length ≤ X.length → Apart isBlank X Z) :
    (scanLines (Loop.next shape opens) t X).2.length < X.length ∨
      ∃ r, scanLines (Loop.next shape opens) t X = (r, X) ∧
        scanLines (Loop.next shape opens) t Z = (r, Z) ∧ (Z = [] → r = t) := by
  rcases scanLines_cut (Loop.next shape opens) t full with past | ⟨stop, eq⟩
  · exact .inl past
  · have ⟨empty, stays⟩ := (apart (by rw [eq]; exact Nat.le_refl _)).item shape opens t _ width known
      (Prod.ext rfl stop)
    refine .inr ⟨_, eq, ?_, empty⟩
    rw [scanLines]
    split
    · rename_i h; exact Prod.ext (empty h).symm h.symm
    · rename_i h; rw [stays h]; rfl

theorem skipBlank_text {Y : Text} (y : Y ≠ [] → blank (line Y) = false) : skipBlank Y = Y := by
  unfold skipBlank
  rw [scanLines]
  split
  · rename_i none; rw [none]
  · rename_i some; rw [y some]; rfl

/-- The lines of an item after the first one. -/
theorem itemBody_rows {shape : Shape} {start : Loop} {opens : CanContinue}
    {l b : Text} (rows : Rows b) (text : blank l = false)
    (x : blank (line X) = false) (full : X ≠ []) (z : Z ≠ [] → blank (line Z) = false) (width : 0 < shape.width)
    (body : Text → Loop × Text) (eq : ∀ y, body y = if start.blank && blank (line y)
      then (start, skipBlank y) else scanLines (Loop.next shape opens) start y)
    (apart : (body (b ++ X)).2.length ≤ X.length → Apart (blank (lastRow (l ++ 10 :: b))) X Z)
    (single : 10 ∉ l) :
    (body (b ++ X)).2.length < X.length ∨
    ∃ t p c, b = p ++ c ∧ Rows p ∧ Rows c ∧ body (b ++ X) = (t, c ++ X) ∧ body (b ++ Z) = (t, c ++ Z) := by
  by_cases more : b = []
  · subst more
    rw [lastRow_line single, text] at apart
    simp only [nil_append] at apart ⊢
    have first : body X = scanLines (Loop.next shape opens) start X := by
      rw [eq, x, Bool.and_false]; rfl
    rw [first] at apart ⊢
    rcases Apart.scan full width (by simp) apart with past | ⟨r, x', z', empty⟩
    · exact .inl past
    · refine .inr ⟨r, [], [], rfl, .nil, .nil, x', ?_⟩
      rw [eq, z', skipBlank_text z]
      split
      · rename_i gap
        have : Z = [] := Classical.byContradiction fun some => by rw [z some] at gap; simp at gap
        rw [empty this]; rfl
      · rfl
  · obtain ⟨m, c, split, one, _⟩ := rows_line rows more
    have same (Y : Text) : line (b ++ Y) = m := by
      rw [split, append_assoc, cons_append, line_line one]
    rw [lastRow_cons rows more] at apart
    rw [eq, same] at apart
    rw [eq, eq, same, same]
    cases gap : start.blank && blank m with
    | true =>
      simp only [gap, ↓reduceIte] at apart ⊢
      rcases scanLines_rows (fun (_ : Unit) l => ((), blank l)) rows () with
        ⟨_, p, c, split, before, later, _, all⟩ | ⟨_, all, _⟩
      · exact .inr ⟨start, p, c, split, before, later, by simp only [skipBlank, all],
          by simp only [skipBlank, all]⟩
      · have cut {Y : Text} (y : Y ≠ [] → blank (line Y) = false) : skipBlank (b ++ Y) = Y := by
          have := skipBlank_text y
          unfold skipBlank at this ⊢
          rw [all]; exact this
        exact .inr ⟨start, b, [], by simp, rows, .nil, by rw [cut fun _ => x]; rfl, by rw [cut z]; rfl⟩
    | false =>
      simp only [gap, Bool.false_eq_true, ↓reduceIte] at apart ⊢
      rcases scanLines_rows (Loop.next shape opens) rows start with
        ⟨t, p, c, split, before, later, _, all⟩ | ⟨t, all, own⟩
      · exact .inr ⟨t, p, c, split, before, later, all X, all Z⟩
      · rw [all] at apart
        rw [all, all]
        obtain ⟨_, r, read⟩ := own.resolve_left fun h => more h.1
        rcases Apart.scan full width (fun h => by rw [next_blank read]; exact h) apart with past | ⟨r, x', z', _⟩
        · exact .inl past
        · exact .inr ⟨r, b, [], by simp, rows, .nil, x', z'⟩

/-- An item reads the same lines, or it takes some of what is behind the cut. -/
theorem readItem_rows (plain : context.column = none) (rows : Rows a) (more : a ≠ [])
    (marker : ∀ l b, a = l ++ 10 :: b → 10 ∉ l → bullet (l.drop (indent l)) ≠ 0)
    (x : blank (line X) = false) (full : X ≠ []) (z : Z ≠ [] → blank (line Z) = false)
    (apart : (readItem lexer context (a ++ X)).2.length ≤ X.length → Apart (blank (lastRow a)) X Z) :
    (readItem lexer context (a ++ X)).2.length < X.length ∨
    ∃ item p b, a = p ++ b ∧ Rows p ∧ Rows b ∧ b.length < a.length ∧
      readItem lexer context (a ++ X) = (item, b ++ X) ∧
      readItem lexer context (a ++ Z) = (item, b ++ Z) := by
  obtain ⟨l, b, rfl, single, later⟩ := rows_line rows more
  have marker := marker l b rfl single
  have width := openItem_width (context := context) (parent := 0) (count := ({} : Allowance)) marker
  have text : blank l = false := by
    obtain ⟨u, first, hit⟩ := bullet_visible marker
    refine all_eq_false.mpr ⟨u, mem_of_mem_drop (mem_of_mem_head? first), ?_⟩
    intro pad
    simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at pad
    rcases pad with rfl | rfl <;> simp [blankUnit] at hit
  have column (n : Nat) : context.columnAt n = 0 := by simp [Context.columnAt, plain]
  unfold readItem at apart ⊢
  simp only [append_assoc, cons_append, line_line single, next_line single, column] at apart ⊢
  generalize openItem context 0 l ({} : Allowance) = opened at width apart ⊢
  obtain ⟨shape, start⟩ := opened
  dsimp only at width apart ⊢
  generalize Allowance.opens (lexer.ahead context.inQuote) = opens at apart ⊢
  rcases itemBody_rows later text x full z width (fun y => if start.blank && blank (line y)
      then (start, skipBlank y) else scanLines (Loop.next shape opens) start y)
      (fun _ => rfl) apart single with past | ⟨t, p, c, rfl, before, after, x', z'⟩
  · exact .inl past
  · right
    rw [x', z']
    have raw (Y : Text) : (l ++ 10 :: (p ++ c ++ Y)).take ((l ++ 10 :: (p ++ c ++ Y)).length -
        (c ++ Y).length) = l ++ 10 :: p := by
      rw [show l ++ 10 :: (p ++ c ++ Y) = (l ++ 10 :: p) ++ (c ++ Y) by simp, length_append,
        Nat.add_sub_cancel, take_left]
    simp only [raw]
    exact ⟨_, l ++ 10 :: p, c, by simp, .cons single before, after, by simp; omega, rfl, rfl⟩

theorem markOf_line (l y : Text) : markOf (l ++ 10 :: y) = markOf (l ++ [10]) := by
  have inside := bullet_le (l.drop (indent l))
  have short : bullet (l.drop (indent l)) - 1 ≤ (l.drop (indent l)).length := by omega
  unfold markOf
  simp only [indent_line, drop_line (indent_le l), bullet_line]
  rcases Nat.lt_or_eq_of_le short with less | eq
  · rw [getElem?_append_left less, getElem?_append_left less]
  · rw [eq, getElem?_append_right (Nat.le_refl _), getElem?_append_right (Nat.le_refl _)]
    simp

theorem itemStart_line (mark : Option UInt16) (l y : Text) :
    itemStart mark (l ++ 10 :: y) = itemStart mark (l ++ [10]) := by
  unfold itemStart
  rw [listStart_line 3 (x := y), markOf_line, hr_line 3 (x := y)]

theorem listStart_marker {l y : Text} (h : listStart 3 (l ++ 10 :: y) = true) :
    bullet (l.drop (indent l)) ≠ 0 := by
  unfold listStart within at h
  simp only [indent_line, drop_line (indent_le l), bullet_line, Bool.and_eq_true, bne_iff_ne] at h
  exact h.2.1

theorem readItems_length (lexer : Lexer) (context : Context) (mark : Option UInt16) (src : Text) :
    (readItems lexer context mark src).2.length ≤ src.length := by
  rcases readItems_past lexer context mark src with ⟨_, same⟩ | ⟨c, eq, _⟩
  · rw [same]; exact Nat.le_refl _
  · have := congrArg length eq
    rw [length_append] at this
    omega

/-- The items stop in the complete lines or right at the cut, in both texts. -/
theorem readItems_rows (plain : context.column = none) (rows : Rows a) (mark : Option UInt16)
    (x : blank (line X) = false) (full : X ≠ []) (z : Z ≠ [] → blank (line Z) = false) {isBlank : Bool}
    (same : a ≠ [] → blank (lastRow a) = isBlank)
    (apart : (readItems lexer context mark (a ++ X)).2.length ≤ X.length → Apart isBlank X Z) :
    (readItems lexer context mark (a ++ X)).2.length < X.length ∨
    ∃ items p b, a = p ++ b ∧ readItems lexer context mark (a ++ X) = (items, b ++ X) ∧
      readItems lexer context mark (a ++ Z) = (items, b ++ Z) := by
  have step (s : Text) : readItems lexer context mark s = if s ≠ [] ∧ itemStart mark s = true then
      ((readItem lexer context s).1 :: (readItems lexer context mark (readItem lexer context s).2).1,
        (readItems lexer context mark (readItem lexer context s).2).2) else ([], s) := by
    rw [readItems]; simp only [dite_eq_ite]
  generalize size : a.length = n
  induction n using Nat.strongRecOn generalizing a with
  | ind n ih =>
    by_cases more : a = []
    · subst more
      rw [nil_append] at apart ⊢
      cases start : itemStart mark X with
      | true =>
        left
        rw [step, ite_eq_left ⟨full, start⟩]
        exact Nat.lt_of_le_of_lt (readItems_length ..) (readItem_length lexer context full)
      | false =>
        have eq : readItems lexer context mark X = ([], X) := by rw [step]; simp [start]
        have none := (apart (by rw [eq]; exact Nat.le_refl _)).start mark start
        exact .inr ⟨[], [], [], rfl, eq, by rw [nil_append, step]; simp [none]⟩
    · obtain ⟨l, r, eq, single, _⟩ := rows_line rows more
      have first (Y : Text) : itemStart mark (a ++ Y) = itemStart mark (l ++ [10]) := by
        rw [eq, append_assoc, cons_append, itemStart_line]
      have some (Y : Text) : a ++ Y ≠ [] := by simp [more]
      cases start : itemStart mark (l ++ [10]) with
      | false =>
        right
        exact ⟨[], [], a, rfl, by rw [step, first, start]; simp, by rw [step, first, start]; simp⟩
      | true =>
        have marker : ∀ l b, a = l ++ 10 :: b → 10 ∉ l → bullet (l.drop (indent l)) ≠ 0 := by
          intro l' b eq' _
          have := first []
          rw [start, append_nil, eq'] at this
          simp only [itemStart, Bool.and_eq_true] at this
          exact listStart_marker this.1.1
        have unfold' (Y : Text) := step (a ++ Y)
        simp only [first, start, some, ne_eq, not_false_eq_true, and_self, ↓reduceIte] at unfold'
        rw [unfold'] at apart ⊢
        have least := readItems_length lexer context mark (readItem lexer context (a ++ X)).2
        rcases readItem_rows (lexer := lexer) plain rows more marker x full z (fun reach => by
          rw [same more]; exact apart (Nat.le_trans least reach)) with past | ⟨item, p, b, split,
            _, later, less, x', z'⟩
        · exact .inl (Nat.lt_of_le_of_lt least past)
        · rw [x'] at apart ⊢
          rcases ih b.length (by omega) later (fun b' => by
            rw [← same more, split, lastRow_append (by assumption) later b']) apart rfl with
            past | ⟨items, q, c, split', xs, zs⟩
          · exact .inl past
          · refine .inr ⟨item :: items, p ++ q, c, by rw [split, split', append_assoc], ?_, ?_⟩
            · dsimp only; rw [xs]
            · rw [unfold', z']; dsimp only; rw [zs]

/-- A list stays the same. If it is the last block before the cut, the next line has to end it. -/
theorem listStep_same (plain : context.column = none) (rows : Rows a) (more : a ≠ [])
    (x : blank (line X) = false) (full : X ≠ []) (z : Z ≠ [] → blank (line Z) = false) {s : Step}
    (h : listStep lexer context last (a ++ X) = some s) (short : s.size ≤ a.length)
    (apart : (a.drop s.size).all blankUnit = true → Apart (blank (lastRow a)) X Z) :
    listStep lexer context last (a ++ Z) = some s := by
  obtain ⟨l, r, eq, single, _⟩ := rows_line rows more
  have first (Y : Text) : noList last (a ++ Y) = noList last (l ++ [10]) ∧
      markOf (a ++ Y) = markOf (l ++ [10]) ∧
      ∀ raw all results, listOf (a ++ Y) raw all results = listOf (l ++ [10]) raw all results := by
    rw [eq, append_assoc, cons_append]
    refine ⟨?_, markOf_line .., fun raw all results => ?_⟩
    · unfold noList
      rw [listStart_line 3, listInterrupts_line]
    · have number : numberOf (l ++ 10 :: (r ++ Y)) = numberOf (l ++ [10]) := by
        simp only [numberOf, indent_line, drop_line (indent_le l), bullet_line,
          takeWhile_line (p := digit) (by decide)]
      simp only [listOf, number]
  unfold listStep listToken at h ⊢
  have ⟨x₁, x₂, x₃⟩ := first X
  have ⟨z₁, z₂, z₃⟩ := first Z
  rw [x₁, x₂] at h
  rw [z₁, z₂]
  simp only [x₃] at h
  simp only [z₃]
  generalize markOf (l ++ [10]) = mark at h ⊢
  split at h
  · contradiction
  · rename_i start
    rw [ite_eq_right start]
    have past := readItems_past lexer context mark (a ++ X)
    have raw {s : Step} (own : s.size = (trimEnd blankUnit ((a ++ X).take ((a ++ X).length -
        (readItems lexer context mark (a ++ X)).2.length))).length) (short : s.size ≤ a.length)
        (reach : (readItems lexer context mark (a ++ X)).2.length ≤ X.length) :
        ∃ c, X = c ++ (readItems lexer context mark (a ++ X)).2 ∧
          ∀ u ∈ a.drop s.size ++ c, blankUnit u = true := by
      generalize (readItems lexer context mark (a ++ X)).2 = after at own reach past
      have whole : ∃ c, X = c ++ after := by
        rcases past with ⟨_, rfl⟩ | ⟨c, eq, _⟩
        · exact ⟨[], by
            have := length_pos_iff.mpr more
            rw [length_append] at reach; omega⟩
        · have fits : a.length ≤ c.length := by
            have := congrArg length eq
            simp only [length_append] at this; omega
          refine ⟨c.drop a.length, ?_⟩
          have := congrArg (drop a.length) eq
          rwa [drop_left, drop_append_of_le_length fits] at this
      obtain ⟨c, rfl⟩ := whole
      refine ⟨c, rfl, ?_⟩
      have taken : (a ++ (c ++ after)).take ((a ++ (c ++ after)).length - after.length) = a ++ c := by
        rw [← append_assoc, length_append, Nat.add_sub_cancel, take_left]
      rw [taken] at own
      obtain ⟨t, split, blank⟩ := trimEnd_split blankUnit (a ++ c)
      have := congrArg (drop s.size) split
      rw [own] at this short
      rw [drop_left, drop_append_of_le_length short] at this
      rw [own, this]
      exact blank
    cases found : (readItems lexer context mark (a ++ X)).1.getLast? with
    | none => rw [found] at h; contradiction
    | some final =>
      have own : s.size = (trimEnd blankUnit ((a ++ X).take ((a ++ X).length -
          (readItems lexer context mark (a ++ X)).2.length))).length := by
        rw [found] at h
        simp only [Option.map_some, Option.some.injEq] at h
        rw [← h]; rfl
      rcases readItems_rows plain rows mark x full z (fun _ => rfl) (fun reach => apart (by
          obtain ⟨c, _, blank⟩ := raw own short reach
          exact all_eq_true.mpr fun u member => blank u (mem_append_left _ member))) with
        less | ⟨items, p, b, split, xs, zs⟩
      · exfalso
        obtain ⟨c, eq, blank⟩ := raw own short (Nat.le_of_lt less)
        obtain ⟨u, member, hit⟩ := visible_of_line x
        have filled : c ≠ [] := by
          rintro rfl
          have := congrArg length eq
          rw [length_append, length_nil] at this; omega
        have ends : (readItems lexer context mark (a ++ X)).2 = [] ∨ c.getLast? = some 10 := by
          rcases past with ⟨_, same⟩ | ⟨d, whole, ends⟩
          · have := congrArg length same
            rw [length_append] at this; omega
          · refine ends.imp_right fun last => ?_
            have : d = a ++ c := by
              refine (append_cancel_right (whole.symm.trans ?_))
              exact (congrArg (a ++ ·) eq).trans (append_assoc ..).symm
            rwa [this, last_append a filled] at last
        have := blank u (mem_append_right _ ((line_consumed eq ends).subset member))
        rw [this] at hit; contradiction
      · have taken (Y : Text) : (a ++ Y).take ((a ++ Y).length - (b ++ Y).length) = p := by
          rw [split, append_assoc, length_append, Nat.add_sub_cancel, take_left]
        rw [xs] at h
        rw [zs]
        simpa only [taken] using h

end

end Incremental.Marked
