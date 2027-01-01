import Incremental.Marked.Beside
import Incremental.Marked.SameStep

/-!
# A quote that ends above a line

The source of a quote goes on over lines without a marker, and then the loop of `blockquote`
decides which of them belong to the quote. For a list or a quote at its end it lexes all of them
once more. So text far below a quote can be in its source.

This text makes no difference. If a quote ends above a line with text, then it is the same quote,
whatever stands below this line. The same holds for a list.
-/
namespace Incremental.Marked
open List

section
variable {a l T T' : Text}

/-! ## The line itself -/

theorem line_tail (single : 10 ∉ l) (tail : AtLF T) : line (l ++ T) = l ∧ rest (l ++ T) = T := by
  cases T with
  | nil =>
    rw [append_nil]
    have all : ∀ u ∈ l, (u != 10) = true := fun u h => by
      simp only [bne_iff_ne]; rintro rfl; exact single h
    exact ⟨takeWhile_all all, dropWhile_all all⟩
  | cons u T =>
    obtain rfl : u = 10 := by simpa [AtLF] using tail
    exact ⟨line_line single, rest_line single⟩

theorem quoteStart_tail (single : 10 ∉ l) (tail : AtLF T) : quoteStart 3 (l ++ T) = quoteStart 3 l := by
  rw [← quoteStart_line_self, (line_tail single tail).1]

theorem hr_self (most : Nat) (s : Text) : hr most (line s) = hr most s :=
  within_self (fun l x => by rw [line_eq]; cases l <;> rfl) s

theorem markOf_self {s : Text} (start : listStart 3 s = true) : markOf (line s) = markOf s := by
  by_cases has : 10 ∈ s
  · obtain ⟨l, b, rfl, single⟩ := first_line has
    have marker := listStart_marker start
    have inside := bullet_le (l.drop (indent l))
    rw [line_line single]
    unfold markOf
    simp only [indent_line, drop_line (indent_le l), bullet_line]
    rw [getElem?_append_left (by omega)]
  · rw [line, takeWhile_all]
    intro u h
    simp only [bne_iff_ne, ne_eq]
    rintro rfl
    exact has h

theorem itemStart_self (mark : Option UInt16) (s : Text) : itemStart mark (line s) = itemStart mark s := by
  unfold itemStart
  rw [listStart_self, hr_self]
  cases start : listStart 3 s with
  | false => rfl
  | true => rw [markOf_self start]

/-- No text below this line can make it the start of a block in a quote. So a quote can go on
with it. -/
structure Lazy (l : Text) : Prop where
  single : 10 ∉ l
  goes : ∀ T, AtLF T → paragraphEnds true false (l ++ T) = false

theorem Lazy.text (lazy : Lazy l) : blank l = false := by
  have := lazy.goes [10] (.inr rfl)
  simp only [paragraphEnds, line_line lazy.single, rest_line lazy.single, Bool.or_eq_false_iff] at this
  simpa using this.1.1.1.1.1.1.1.2

theorem Lazy.marker (lazy : Lazy l) : quoteStart 3 l = false := by
  have := lazy.goes [] (.inl rfl)
  simp only [append_nil, paragraphEnds, Bool.or_eq_false_iff] at this
  exact this.1.1.1.1.2

/-- An LF behind the line takes nothing away from the rules for the start of a block. -/
theorem lazy_of_line (single : 10 ∉ l) (goes : paragraphEnds true false (l ++ [10]) = false) : Lazy l := by
  refine ⟨single, fun T tail => ?_⟩
  cases T with
  | cons u T =>
    obtain rfl : u = 10 := by simpa [AtLF] using tail
    rw [paragraphEnds_line _ _ single, goes]; rfl
  | nil =>
    rw [append_nil]
    have whole : line l = l := by simpa using (line_tail (T := []) single (.inl rfl)).1
    have own : line (l ++ [10]) = l := line_line single
    simp only [paragraphEnds, own, rest_line single, Bool.or_eq_false_iff] at goes
    obtain ⟨⟨⟨⟨⟨⟨⟨⟨some, text⟩, rule⟩, title⟩, quote⟩, code⟩, item⟩, html⟩, _⟩ := goes
    have text : blank l = false := by simpa using text
    rw [← hr_self, own] at rule
    rw [← headingStart_self, own] at title
    rw [← quoteStart_line_self, own] at quote
    rw [← fenceStart_self, own] at code
    have item : listStart 3 l = false := by
      simp only [↓reduceIte] at item
      rwa [← listStart_self, own] at item
    have html : htmlStart 3 false false l = false := by
      rw [Bool.eq_false_iff] at html ⊢
      refine fun starts => html ?_
      unfold htmlStart within at starts ⊢
      simp only [Bool.and_eq_true] at starts ⊢
      rw [indent_line, drop_line (indent_le l)]
      refine ⟨starts.1, ?_⟩
      have inner := starts.2
      cases text : l.drop (indent l) with
      | nil => rw [text] at inner; simp at inner
      | cons u t =>
        rw [text] at inner
        by_cases lt : u = 60
        · subst lt
          simp only [cons_append] at inner ⊢
          rw [blockTag_line, rawTag_line, cdata_line, declaration_line,
            isPrefixOf_line (mark := units "!--") (by decide), head_line (u := 63) (by decide)]
          simp only [Bool.or_eq_true] at inner ⊢
          refine inner.imp_left (.imp_left (.imp_left (.imp_left (.imp_left fun tag => ?_))))
          simp only [blockTag, Bool.and_eq_true] at tag ⊢
          refine ⟨tag.1, ?_⟩
          have ends := tag.2
          revert ends
          generalize List.drop _ _ = after
          cases after <;> simp [tagEnds]
        · simp [lt] at inner
    simp only [paragraphEnds, whole, some, text, rule, title, quote, code, item, html]
    rfl

/-! ## The source of a quote -/

/-- The scan of a paragraph stops in these lines, or it goes through them. -/
theorem moreLines_stop {ends : Text → Bool} (rows : Rows a)
    (own : ∀ m x y, 10 ∉ m → ends (m ++ 10 :: x) = ends (m ++ 10 :: y)) :
    (∃ p c, 10 :: a = p ++ 10 :: c ∧ Rows c ∧ ∀ W, moreLines ends (10 :: (a ++ W)) = p) ∨
      ∀ W, moreLines ends (10 :: (a ++ W)) = (10 :: a).dropLast ++ moreLines ends (10 :: W) := by
  induction rows with
  | nil => exact .inr fun W => rfl
  | @cons m a one rows ih =>
    have step (W : Text) : moreLines ends (10 :: (m ++ 10 :: a ++ W)) =
        if ends (m ++ [10]) then [] else 10 :: m ++ moreLines ends (10 :: (a ++ W)) := by
      rw [append_assoc, cons_append, moreLines_cons, line_line one, rest_line one, own m _ [] one]
    cases stop : ends (m ++ [10]) with
    | true => exact .inl ⟨[], _, rfl, .cons one rows, fun W => by rw [step, stop]; rfl⟩
    | false =>
      simp only [stop, Bool.false_eq_true, ↓reduceIte] at step
      rcases ih with ⟨p, c, eq, later, all⟩ | all
      · exact .inl ⟨10 :: m ++ p, c, by rw [append_assoc, ← eq]; rfl, later, fun W => by rw [step, all]⟩
      · exact .inr fun W => by rw [step, all, dropLast_line, append_assoc]

theorem dropLast_rows (rows : Rows a) : (10 :: a).dropLast ++ [10] = 10 :: a := by
  have last : (10 :: a).getLast? = some 10 := by
    rcases rows_iff.mp rows with rfl | last
    · rfl
    · rw [getLast?_cons, last]; rfl
  obtain ⟨b, eq⟩ := getLast?_eq_some_iff.mp last
  rw [eq, dropLast_concat]

/-- The source ends above the line, or it has all lines up to this one. -/
theorem quoteSource_below (rows : Rows a) (single : 10 ∉ l) (marker : quoteStart 3 l = false)
    (tail : AtLF T) (tail' : AtLF T')
    (same : paragraphEnds true false (l ++ T) = paragraphEnds true false (l ++ T')) (first : Bool) :
    quoteSource first (a ++ (l ++ T)) = quoteSource first (a ++ (l ++ T')) ∨
      paragraphEnds true false (l ++ T) = false ∧ a ++ l <+: quoteSource first (a ++ (l ++ T)) ∧
        a ++ l <+: quoteSource first (a ++ (l ++ T')) := by
  generalize size : a.length = n
  induction n using Nat.strongRecOn generalizing a first with
  | ind n ih =>
    by_cases more : a = []
    · subst more
      have stop {W : Text} (w : AtLF W) : quoteSource first ([] ++ (l ++ W)) = [] := by
        rw [nil_append, quoteSource_eq, ite_eq_right (by rw [quoteStart_tail single w, marker]; simp)]
      rw [stop tail, stop tail']
      exact .inl rfl
    obtain ⟨m, b, rfl, one, rowsB⟩ := rows_line rows more
    have step (W : Text) : quoteSource first (m ++ 10 :: b ++ W) = if quoteStart 3 (m ++ [10]) = true then
        quoteLine first (m ++ 10 :: (b ++ W)) ++ quoteSource false
          ((m ++ 10 :: (b ++ W)).drop (quoteLine first (m ++ 10 :: (b ++ W))).length) else [] := by
      rw [append_assoc, cons_append, quoteSource_eq, quoteStart_line 3 (x := b ++ W)]
      cases quote : quoteStart 3 (m ++ [10]) with
      | false => simp
      | true =>
        obtain ⟨_, all⟩ := quoteLine_line first one quote
        have some : m ≠ [] := by rintro rfl; revert quote; decide
        rw [ite_eq_left ⟨rfl, by rw [all]; simp [some], by simp⟩]; rfl
    cases quote : quoteStart 3 (m ++ [10]) with
    | false => left; rw [step, step, quote]; rfl
    | true =>
      rw [step, step, quote, ite_eq_left rfl, ite_eq_left rfl]
      -- The first line and its paragraph end above the lines `c`.
      have above {p c : Text} (eq : 10 :: b = p ++ 10 :: c) (rowsC : Rows c)
          (x : quoteLine first (m ++ 10 :: (b ++ (l ++ T))) = m ++ p ++ [10])
          (z : quoteLine first (m ++ 10 :: (b ++ (l ++ T'))) = m ++ p ++ [10]) :
          quoteLine first (m ++ 10 :: (b ++ (l ++ T))) ++ quoteSource false
              ((m ++ 10 :: (b ++ (l ++ T))).drop (quoteLine first (m ++ 10 :: (b ++ (l ++ T)))).length) =
            quoteLine first (m ++ 10 :: (b ++ (l ++ T'))) ++ quoteSource false
              ((m ++ 10 :: (b ++ (l ++ T'))).drop (quoteLine first (m ++ 10 :: (b ++ (l ++ T')))).length) ∨
          paragraphEnds true false (l ++ T) = false ∧
            m ++ 10 :: b ++ l <+: quoteLine first (m ++ 10 :: (b ++ (l ++ T))) ++ quoteSource false
              ((m ++ 10 :: (b ++ (l ++ T))).drop (quoteLine first (m ++ 10 :: (b ++ (l ++ T)))).length) ∧
            m ++ 10 :: b ++ l <+: quoteLine first (m ++ 10 :: (b ++ (l ++ T'))) ++ quoteSource false
              ((m ++ 10 :: (b ++ (l ++ T'))).drop (quoteLine first (m ++ 10 :: (b ++ (l ++ T')))).length) := by
        have whole (W : Text) : m ++ 10 :: (b ++ W) = (m ++ p ++ [10]) ++ (c ++ W) := by
          rw [← cons_append, eq]; simp
        have left (W : Text) : (m ++ 10 :: (b ++ W)).drop (m ++ p ++ [10]).length = c ++ W := by
          rw [whole]; exact drop_left
        have own : m ++ 10 :: b ++ l = (m ++ p ++ [10]) ++ (c ++ l) := by rw [eq]; simp
        have less : c.length < n := by
          have := congrArg length eq
          simp only [length_append, length_cons] at this size
          omega
        rw [x, z, left, left, own, prefix_append_right_inj, prefix_append_right_inj]
        exact (ih _ less rowsC false rfl).imp_left fun eq => by rw [eq]
      obtain ⟨alone, all⟩ := quoteLine_line first one quote
      cases alone with
      | true =>
        exact above (p := []) (c := b) rfl rowsB (by rw [all]; exact quoteLine_ends (m := []) rfl)
          (by rw [all]; exact quoteLine_ends (m := []) rfl)
      | false =>
        simp only [Bool.false_eq_true, ↓reduceIte] at all
        rcases moreLines_stop (ends := paragraphEnds true false) rowsB (fun m x y one => by
            rw [paragraphEnds_line _ _ one, paragraphEnds_line (x := y) _ _ one]; rfl) with
          ⟨p, c, eq, rowsC, stops⟩ | through
        · have whole (W : Text) : 10 :: (b ++ W) = p ++ 10 :: (c ++ W) := by rw [← cons_append, eq]; simp
          exact above eq rowsC (by rw [all, stops]; exact quoteLine_ends (whole _))
            (by rw [all, stops]; exact quoteLine_ends (whole _))
        · have line := dropLast_rows rowsB
          cases ends : paragraphEnds true false (l ++ T) with
          | true =>
            have whole (W : Text) : 10 :: (b ++ W) = (10 :: b).dropLast ++ 10 :: W := by
              rw [← cons_append, ← line]; simp
            have stop {W : Text} (h : paragraphEnds true false (l ++ W) = true) :
                quoteLine first (m ++ 10 :: (b ++ (l ++ W))) = m ++ (10 :: b).dropLast ++ [10] := by
              rw [all, through, moreLines_cons, h, ite_eq_left rfl, append_nil]
              exact quoteLine_ends (whole _)
            rw [← ends]
            exact above (c := []) line.symm .nil (stop ends) (stop (same.symm.trans ends))
          | false =>
            have goes {W : Text} (w : AtLF W) (h : paragraphEnds true false (l ++ W) = false) (more : Text) :
                m ++ 10 :: b ++ l <+: quoteLine first (m ++ 10 :: (b ++ (l ++ W))) ++ more := by
              rw [all, through, moreLines_cons, h, (line_tail single w).1]
              simp only [Bool.false_eq_true, ↓reduceIte]
              have : m ++ 10 :: b ++ l = m ++ ((10 :: b).dropLast ++ 10 :: l) := by
                conv => lhs; rw [← line]
                simp
              rw [this]
              simp only [append_assoc, cons_append]
              rw [prefix_append_right_inj, prefix_append_right_inj, cons_prefix_cons]
              exact ⟨rfl, prefix_append _ _⟩
            exact .inr ⟨rfl, goes tail ends _, goes tail' (same.symm.trans ends) _⟩

/-! ## The lines -/

theorem lines_rows (rows : Rows a) : ∃ B, a = packed B ∧ ∀ x, lines (a ++ x) = B ++ lines x := by
  induction rows with
  | nil => exact ⟨[], rfl, fun _ => rfl⟩
  | @cons m a one rows ih =>
    obtain ⟨B, rfl, all⟩ := ih
    refine ⟨m :: B, by simpa using (packed_cons m B []).symm, fun x => ?_⟩
    rw [append_assoc, cons_append, lines, splitOn_append_cons_self_of_not_mem one]
    exact congrArg (m :: ·) (all x)

theorem width_packed (B : List Text) : width B = (packed B).length := by
  simp [width, packed, length_flatten, map_map, Function.comp_def]

/-- The lines of a source that has all lines up to this one. -/
theorem body_lines {source : Text} {B : List Text} (all : ∀ x, lines (a ++ x) = B ++ lines x) (single : 10 ∉ l)
    (text : blank l = false) (tail : AtLF T) (pre : a ++ l <+: source) (whole : source <+: a ++ (l ++ T)) :
    ∃ R, lines (trimEnd (· == 10) source) = B ++ l :: R := by
  have some : l ≠ [] := by rintro rfl; simp [blank] at text
  obtain ⟨more, rfl⟩ := pre
  have keeps : a ++ l <+: trimEnd (· == 10) (a ++ l ++ more) := by
    have last := dropLast_concat_getLast some
    have other : (l.getLast some == 10) = false := by
      simpa using fun lf : l.getLast some = 10 => single (lf ▸ getLast_mem some)
    have := trimEnd_keeps (p := (· == 10)) (a := a ++ l.dropLast) (b := more) other
    rwa [append_assoc, last, append_assoc, show l.getLast some :: more = [l.getLast some] ++ more from rfl,
      ← append_assoc l.dropLast, last, ← append_assoc] at this
  obtain ⟨V, eq⟩ := keeps
  have short : V <+: T := by
    have := (trimEnd_prefix (· == 10) (a ++ l ++ more)).trans whole
    rwa [← eq, append_assoc, prefix_append_right_inj, prefix_append_right_inj] at this
  rw [← eq, append_assoc, all]
  cases V with
  | nil => exact ⟨[], by rw [append_nil, lines, splitOn_eq_singleton single]⟩
  | cons u V =>
    obtain rfl : u = 10 := by
      obtain ⟨r, rfl⟩ := short
      simpa [AtLF] using tail
    exact ⟨lines V, by rw [lines, splitOn_append_cons_self_of_not_mem single]; rfl⟩

theorem unlines_below (C : List Text) (l : Text) (R : List Text) :
    ∃ T, AtLF T ∧ unlines (C ++ l :: R) = packed C ++ (l ++ T) := by
  induction C with
  | nil =>
    by_cases more : R = []
    · subst more; exact ⟨[], .inl rfl, by simp [unlines, packed]⟩
    · exact ⟨10 :: unlines R, .inr rfl, by rw [nil_append, unlines_cons l more]; rfl⟩
  | cons m C ih =>
    obtain ⟨T, tail, eq⟩ := ih
    exact ⟨T, tail, by rw [cons_append, unlines_cons m (by simp), eq, packed_cons]⟩

end

/-! ## Tabs -/

/-- Spaces up to this place stay as they are. -/
theorem take_spaces {l : Text} {start i : Nat} (le : start ≤ i) (short : i ≤ l.length)
    (pad : ∀ j, start ≤ j → j < i → l[j]? = some 32) :
    l.take start ++ spaces (i - (l.take start).length) = l.take i := by
  have size : (l.take start).length = start := by rw [length_take]; omega
  rw [size]
  refine ext_getElem? fun j => ?_
  by_cases low : j < start
  · rw [getElem?_append_left (by omega), getElem?_take_of_lt low, getElem?_take_of_lt (by omega)]
  · rw [getElem?_append_right (by omega), size]
    by_cases high : j < i
    · rw [getElem?_take_of_lt high, pad j (by omega) high, spaces, getElem?_replicate, ite_eq_left (by omega)]
    · rw [getElem?_eq_none (by simp [spaces]; omega), getElem?_eq_none (by simp; omega)]

/-- Without tabs all columns are places, and no line changes. -/
theorem quotePrefix_plain {l : Text} (plain : 9 ∉ l) (fence : Text) (fenceDepth n i content depth start : Nat)
    (le : start ≤ i) (short : i ≤ l.length) (pad : ∀ j, start ≤ j → j < i → l[j]? = some 32) :
    let out := quotePrefix fence fenceDepth l n i i content depth start (l.take start)
    out.2.1 = out.1 ∧ out.2.2.2.2.2 ++ spaces (out.1 - out.2.2.2.2.2.length) = l.take out.1 ∧
      out.2.2.2.2.2 = l.take out.2.2.2.2.1 := by
  induction n generalizing i content depth start with
  | zero => exact ⟨rfl, take_spaces le short pad, rfl⟩
  | succ n ih =>
    unfold quotePrefix
    split
    · exact ⟨rfl, take_spaces le short pad, rfl⟩
    · split
      · exact ⟨rfl, take_spaces le short pad, rfl⟩
      · rename_i u here
        obtain ⟨more, hit⟩ := List.getElem?_eq_some_iff.mp here
        split
        · rename_i tab
          obtain rfl : u = 32 := by
            simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at tab
            exact tab.resolve_right fun h => plain (h ▸ mem_of_getElem? here)
          exact ih (i + 1) _ _ _ (by omega) more fun j low high => by
            rcases Nat.lt_or_eq_of_le (Nat.le_of_lt_succ high) with less | rfl
            · exact pad j low less
            · exact here
        · split
          · rename_i mark
            obtain rfl : u = 62 := by simp only [Bool.and_eq_true, beq_iff_eq] at mark; exact mark.1
            have taken : l.take start ++ spaces (i - (l.take start).length) ++ [62] = l.take (i + 1) := by
              rw [take_spaces le short pad, take_succ_eq_append_getElem more, hit]
            dsimp only
            rw [taken]
            exact ih (i + 1) _ _ _ (Nat.le_refl _) more fun j low high => by omega
          · exact ⟨rfl, take_spaces le short pad, rfl⟩

theorem expandQuoteTabs_plain (fence : Text) (fenceDepth : Nat) {rows : List Text} (plain : ∀ m ∈ rows, 9 ∉ m) :
    expandQuoteTabs fence fenceDepth rows = rows := by
  induction rows generalizing fence fenceDepth with
  | nil => rfl
  | cons l rows ih =>
    have rest := fun fence fenceDepth => ih fence fenceDepth fun m h => plain m (mem_cons_of_mem _ h)
    have plain := plain l mem_cons_self
    unfold expandQuoteTabs
    have place := quotePrefix_plain plain fence fenceDepth l.length 0 0 0 0 (Nat.le_refl _) (Nat.zero_le _) (by omega)
    rw [take_zero] at place
    generalize quotePrefix fence fenceDepth l l.length 0 0 0 0 0 [] = out at place
    obtain ⟨i, column, content, depth, start, marked⟩ := out
    dsimp only at place ⊢
    obtain ⟨rfl, whole, rfl⟩ := place
    have tab : (l[start]? == some 9) = false := by
      simpa using fun h => plain (mem_of_getElem? h)
    rw [whole, tab]
    simp only [rest, Bool.false_and, Bool.false_eq_true, ↓reduceIte, take_append_drop, ite_self]

/-! ## One chunk of lines -/

/-- A chunk that ends above a line without a marker does not see what stands below this line. -/
theorem chunkSize_below {C : List Text} {l : Text} (marker : quoteStart 3 l = false) (R R' : List Text)
    (short : chunkSize (C ++ l :: R) ≤ C.length) : chunkSize (C ++ l :: R') = chunkSize (C ++ l :: R) := by
  cases C with
  | nil => simp [chunkSize, marker] at short
  | cons m C =>
    unfold chunkSize at short ⊢
    simp only [cons_append] at short ⊢
    cases first : quoteStart 3 m with
    | true => simp only [↓reduceIte, length_nil, drop_zero, ← cons_append, (takeWhile_stop marker ..).1]
    | false =>
      simp only [first, Bool.false_eq_true, ↓reduceIte] at short ⊢
      -- The lines of text stop in `C` or right behind it.
      have stop (D : List Text) : (C ++ l :: D).takeWhile (fun l => !quoteStart 3 l && !delimiterRow l) =
          C.takeWhile fun l => !quoteStart 3 l && !delimiterRow l := by
        cases own : !quoteStart 3 l && !delimiterRow l with
        | false => exact (takeWhile_stop (p := fun l => !quoteStart 3 l && !delimiterRow l) own C D).1
        | true =>
          rw [takeWhile_append]
          split
          · rename_i all
            have whole : C.takeWhile (fun l => !quoteStart 3 l && !delimiterRow l) = C :=
              (takeWhile_prefix _).eq_of_length all
            rw [takeWhile_append, ite_eq_left all] at short
            simp only [takeWhile_cons, own, ↓reduceIte, length_cons, length_append] at short
            omega
          · rfl
      rw [stop, stop]
      have fits : (C.takeWhile fun l => !quoteStart 3 l && !delimiterRow l).length ≤ C.length :=
        (takeWhile_prefix _).length_le
      simp only [length_cons, drop_succ_cons]
      rw [drop_append_of_le_length fits, drop_append_of_le_length fits, (takeWhile_stop marker ..).1,
        (takeWhile_stop marker ..).1]

/-! ## Two states that differ in columns only

Nothing reads `inside` and `columns`, if the quote does not stand in an item whose lines have
columns. -/

def Quote.Near (s s' : Quote) : Prop := ∃ inside columns, s' = { s with inside, columns }

theorem Quote.Near.refl (s : Quote) : s.Near s := ⟨_, _, rfl⟩

/-- Two quotes with the same lines up to this one. If only one of them has tabs, then they stand
below it. -/
structure Twins (q q' : QuoteInput) (B : List Text) (l : Text) : Prop where
  plain : q.context.column = none
  same : q'.context = q.context
  rows : ∃ R, q.lines = B ++ l :: R
  rows' : ∃ R, q'.lines = B ++ l :: R
  tabs : q'.tabs = q.tabs ∨ ∀ m ∈ B ++ [l], 9 ∉ m

section
variable {q q' : QuoteInput} {s s' : Quote} {B : List Text} {l : Text}

theorem columnAt_plain (plain : q.context.column = none) (n : Nat) : q.context.columnAt n = 0 := by
  simp [Context.columnAt, plain]

theorem strip_near (plain : q.context.column = none) (same : q'.context = q.context) (near : s.Near s')
    {m : Text} (tabs : q'.tabs = q.tabs ∨ 9 ∉ m) (isFirst : Bool) (offset : Nat) :
    q'.strip s' isFirst offset m = q.strip s isFirst offset m := by
  obtain ⟨inside, columns, rfl⟩ := near
  unfold QuoteInput.strip
  simp only [same, columnAt_plain plain]
  rcases tabs with eq | none
  · rw [eq]
  · have no : ((m.drop (m.idxOf 62 + 1)).head? == some 9) = false := by
      simpa using fun h => none (mem_of_mem_drop (mem_of_mem_head? h))
    simp only [no, Bool.and_false, Bool.false_and]

theorem stripAll_cons (isFirst : Bool) (m : Text) (source rows : List Text) (offset : Nat) (s : Quote) :
    (q.stripAll isFirst (m :: source) rows offset s).1 = (q.strip s isFirst offset (rows.headD [])).1 ::
      (q.stripAll false source (rows.drop 1) (offset + m.length + 1) { s with
        inside := s.inside + (q.strip s isFirst offset (rows.headD [])).1.length + 1
        columns := match (q.strip s isFirst offset (rows.headD [])).2 with
          | some column => (s.inside, column) :: s.columns
          | none => s.columns }).1 := rfl

theorem stripAll_near (plain : q.context.column = none) (same : q'.context = q.context) (near : s.Near s')
    {source rows : List Text} (tabs : q'.tabs = q.tabs ∨ ∀ m ∈ rows, 9 ∉ m) (isFirst : Bool) (offset : Nat) :
    (q'.stripAll isFirst source rows offset s').1 = (q.stripAll isFirst source rows offset s).1 ∧
      (q'.stripAll isFirst source rows offset s').2.1 = (q.stripAll isFirst source rows offset s).2.1 ∧
      (q.stripAll isFirst source rows offset s).2.2.Near (q'.stripAll isFirst source rows offset s').2.2 := by
  obtain ⟨count, inside, columns, eq⟩ := stripAll_rest q isFirst source rows offset s
  obtain ⟨count', inside', columns', eq'⟩ := stripAll_rest q' isFirst source rows offset s'
  refine ⟨?_, count'.trans count.symm, inside', columns', ?_⟩
  · clear count inside columns eq count' inside' columns' eq'
    induction source generalizing isFirst rows offset s s' with
    | nil => rfl
    | cons m source ih =>
      have one := strip_near plain same near (m := rows.headD []) (tabs.imp_right fun none => by
        cases rows with
        | nil => simp
        | cons r rows => exact none r mem_cons_self) isFirst offset
      rw [stripAll_cons, stripAll_cons, one]
      refine congrArg _ (ih ?_ (tabs.imp_right fun none r h => none r (mem_of_mem_drop h)) _ _)
      obtain ⟨_, _, rfl⟩ := near
      exact ⟨_, _, rfl⟩
  · obtain ⟨_, _, rfl⟩ := near
    rw [eq, eq']

/-- How a line stands if a list or a quote is read again. -/
def QuoteInput.bare (q : QuoteInput) (old : Token) (m : Text) : Text := (q.strip { replay := some old } false 0 m).1

theorem strip_bare (plain : q.context.column = none) {old : Token} (again : s.replay = some old) (isFirst : Bool)
    (offset : Nat) (m : Text) : (q.strip s isFirst offset m).1 = q.bare old m := by
  unfold QuoteInput.bare QuoteInput.strip
  simp only [again, columnAt_plain plain, Option.isNone_some, Bool.false_and]
  repeat' split
  all_goals rfl

theorem stripAll_bare (plain : q.context.column = none) {old : Token} (again : s.replay = some old) (isFirst : Bool)
    (source : List Text) (offset : Nat) :
    (q.stripAll isFirst source source offset s).1 = source.map (q.bare old) := by
  induction source generalizing isFirst offset s with
  | nil => rfl
  | cons m source ih =>
    rw [stripAll_cons, headD_cons, strip_bare plain again]
    refine congrArg _ (ih ?_ _ _)
    exact again

theorem bare_line (marker : quoteStart 3 l = false) (old : Token) :
    q.bare old l = if old.isList && delimiterRow l then trimStart white l else l := by
  unfold QuoteInput.bare QuoteInput.strip
  simp only [marker, Bool.false_eq_true, ↓reduceIte, Option.isNone_some, Bool.false_and, Option.any_some]
  unfold Token.isList
  split <;> rfl

theorem bare_near (plain : q.context.column = none) (same : q'.context = q.context) (old : Token) {m : Text}
    (tabs : q'.tabs = q.tabs ∨ 9 ∉ m) : q'.bare old m = q.bare old m := by
  unfold QuoteInput.bare
  rw [strip_near plain same (.refl _) tabs]

/-! ## One step of the loop -/

theorem row_below {i : Nat} (fits : i ≤ B.length) (R R' : List Text) :
    (B ++ l :: R)[i]? = (B ++ l :: R')[i]? := by
  rcases Nat.lt_or_eq_of_le fits with less | rfl
  · rw [getElem?_append_left less, getElem?_append_left less]
  · rw [getElem?_append_right (Nat.le_refl _), getElem?_append_right (Nat.le_refl _), Nat.sub_self]; rfl

/-- The step after the lexer has read a chunk. -/
theorem after_near (twins : Twins q q' B l) (near : s.Near s') {size : Nat} (offset : Nat) (rows : List Text)
    (out : List Token × Links) (fits : s.start + size ≤ B.length) :
    (q'.after s' size offset rows out).2 = (q.after s size offset rows out).2 ∧
      (q.after s size offset rows out).1.Near (q'.after s' size offset rows out).1 := by
  obtain ⟨R, rows⟩ := twins.rows
  obtain ⟨R', rows'⟩ := twins.rows'
  obtain ⟨inside, columns, rfl⟩ := near
  have more : ¬ q.lines.length ≤ s.start + size := by rw [rows]; simp; omega
  have more' : ¬ q'.lines.length ≤ s.start + size := by rw [rows']; simp; omega
  unfold QuoteInput.after
  simp only [more, more', ↓reduceIte]
  repeat' split
  all_goals exact ⟨rfl, _, _, rfl⟩

/-- A raw with fewer LFs than these lines ends above the last one. -/
theorem raw_short {p raw e : Text} {C : List Text} (pre : raw <+: p ++ 10 :: packed C ++ e)
    (few : (raw.drop p.length).count 10 ≤ C.length) : raw.length < (p ++ 10 :: packed C).length := by
  refine Nat.lt_of_not_le fun long => ?_
  obtain ⟨d, rfl⟩ := prefix_of_prefix_length_le (prefix_append _ _) pre long
  rw [append_assoc, drop_left, cons_append, count_cons, count_append] at few
  have : C.length ≤ (packed C).count 10 := by
    clear few pre long
    induction C with
    | nil => simp
    | cons m C ih =>
      have := packed_cons m C []
      simp only [append_nil] at this
      rw [this, count_append, count_cons]
      simp; omega
  simp at few
  omega

theorem zip_front {α β : Type} {u : List α} {v : List β} (h : u.length ≤ v.length) (w : List β) :
    u.zip (v ++ w) = u.zip v := by
  induction u generalizing v with
  | nil => rfl
  | cons x u ih =>
    cases v with
    | nil => simp at h
    | cons y v => simp only [cons_append, zip_cons_cons, ih (by simpa using h)]

/-- The step after the lexer has read a list or a quote again. -/
theorem again_near (twins : Twins q q' B l) (near : s.Near s') (fits : s.start ≤ B.length) (old : Token)
    {C C' R R' S S' : List Text} {l' : Text} (own : C.length = B.length - s.start) (size : C'.length = C.length)
    (text : l' ≠ []) {result : Option (Token × Links)}
    (raw : ∀ t defs, result = some (t, defs) → t.raw <+: old.raw ++ s.trailing ++ 10 :: unlines (C' ++ l' :: S))
    (ends : (q.again s old (C ++ l :: R) (C' ++ l' :: S) result).1.start ≤ B.length) :
    (∀ t defs, result = some (t, defs) → t.raw.length < (old.raw ++ s.trailing ++ 10 :: packed C').length) ∧
      (q'.again s' old (C ++ l :: R') (C' ++ l' :: S') result).2 =
        (q.again s old (C ++ l :: R) (C' ++ l' :: S) result).2 ∧
      (q.again s old (C ++ l :: R) (C' ++ l' :: S) result).1.Near
        (q'.again s' old (C ++ l :: R') (C' ++ l' :: S') result).1 := by
  cases result with
  | none => exact ⟨fun _ _ h => by contradiction, rfl, near⟩
  | some found =>
    obtain ⟨t, defs⟩ := found
    obtain ⟨inside, columns, rfl⟩ := near
    have raw := raw t defs rfl
    obtain ⟨T, _, parts⟩ := unlines_below C' l' S
    obtain ⟨T', _, parts'⟩ := unlines_below C' l' S'
    have whole (D : Text) : old.raw ++ s.trailing ++ 10 :: (packed C' ++ D) =
        old.raw ++ s.trailing ++ 10 :: packed C' ++ D := by simp
    rw [parts, whole] at raw
    unfold QuoteInput.again at ends ⊢
    simp only [parts, parts', whole] at ends ⊢
    have visible := length_pos_iff.mpr text
    -- The number of lines comes from the LFs in the raw.
    have other : (!old.isList &&
        (old.raw ++ s.trailing ++ 10 :: packed C' ++ (l' ++ T)).drop t.raw.length == [10]) = false := by
      rw [Bool.eq_false_iff]
      intro all
      rw [all, ite_eq_left rfl, length_take, length_append, length_append, length_cons, length_cons] at ends
      omega
    rw [other, ite_eq_right (by simp), length_take, length_append (as := C), length_cons] at ends
    generalize count : (t.raw.drop (old.raw ++ s.trailing).length).count 10 = k at ends ⊢
    have few : k ≤ C.length := by omega
    have short := raw_short raw (by omega)
    have other' : (!old.isList &&
        (old.raw ++ s.trailing ++ 10 :: packed C' ++ (l' ++ T')).drop t.raw.length == [10]) = false := by
      rw [Bool.and_eq_false_iff]
      right
      rw [beq_eq_false_iff_ne]
      intro all
      have := congrArg length all
      rw [length_drop, length_append (bs := l' ++ T'), length_append (as := l')] at this
      simp only [length_cons, length_nil] at this
      omega
    refine ⟨fun _ _ h => by cases h; exact short, ?_⟩
    simp only [other, other', Bool.false_eq_true, ↓reduceIte, take_append_of_le_length few]
    have pairs (S : List Text) : (C.take k).zip (C' ++ l' :: S) = (C.take k).zip C' :=
      zip_front (by rw [length_take]; omega) _
    simp only [pairs]
    obtain ⟨_, rows⟩ := twins.rows
    obtain ⟨_, rows'⟩ := twins.rows'
    have place : s.start + (C.take k).length ≤ B.length := by rw [length_take]; omega
    refine ⟨?_, _, _, rfl⟩
    rw [rows, rows', row_below place]
    congr 1
    simp only [length_append, length_cons, decide_eq_decide]
    omega

end

/-! ## All steps -/

/-- A list or a quote of this lexer that ends above a line with text does not see what stands
below this line. -/
structure Lexer.Steady (lexer : Lexer) : Prop where
  listRaw : ∀ {context : Context} {last : Option Token} {s : Text} {t : Token} {defs : Links},
    lexer.list context last s = some (t, defs) → t.raw <+: s
  quoteRaw : ∀ {context : Context} {s : Text} {t : Token} {defs : Links},
    lexer.quote context s = some (t, defs) → t.raw <+: s
  list : ∀ {context : Context} {last : Option Token} {a l T T' : Text}, context.column = none →
    Rows a → a ≠ [] → 10 ∉ l → blank l = false → AtLF T → AtLF T' →
    (∀ t defs, lexer.list context last (a ++ (l ++ T)) = some (t, defs) → t.raw.length ≤ a.length) →
      lexer.list context last (a ++ (l ++ T')) = lexer.list context last (a ++ (l ++ T))
  quote : ∀ {context : Context} {a l T T' : Text}, context.column = none →
    Rows a → a ≠ [] → Lazy l → AtLF T → AtLF T' →
    (∀ t defs, lexer.quote context (a ++ (l ++ T)) = some (t, defs) → t.raw.length ≤ a.length) →
      lexer.quote context (a ++ (l ++ T')) = lexer.quote context (a ++ (l ++ T))

section
variable {lexer : Lexer} {q q' : QuoteInput} {s s' : Quote} {B : List Text} {l : Text}

theorem inside_near (plain : q.context.column = none) (same : q'.context = q.context) (s s' : Quote) :
    q'.inside s' = q.inside s := by
  simp [QuoteInput.inside, QuoteInput.column, same, plain]

theorem inside_plain (plain : q.context.column = none) (s : Quote) : (q.inside s).column = none := by
  simp [QuoteInput.inside, QuoteInput.column, plain]

/-- A step that reads a new chunk. -/
theorem step_fresh (fresh : s.replay = none) : q.step lexer s =
    let size := chunkSize (q.lines.drop s.start)
    let source := (q.lines.drop s.start).take size
    let given := if q.tabs && q.context.top && !q.context.inQuote then expandQuoteTabs [] 0 source else source
    let out := q.stripAll true source given s.offset s
    q.after out.2.2 size out.2.1 out.1
      (lexer.run { q.inside out.2.2 with top := true } out.2.2.tokens (unlines out.1)) := by
  unfold QuoteInput.step QuoteInput.chunk
  simp only [fresh, Option.isSome_none, Option.isNone_none, Bool.false_eq_true, ↓reduceIte, Bool.and_true]
  generalize (if (q.tabs && q.context.top && !q.context.inQuote) = true then expandQuoteTabs [] 0 _ else _) = given
  obtain ⟨_, inside, columns, eq⟩ := stripAll_rest q true
    ((q.lines.drop s.start).take (chunkSize (q.lines.drop s.start))) given s.offset s
  have : (q.stripAll true ((q.lines.drop s.start).take (chunkSize (q.lines.drop s.start))) given s.offset s).2.2.replay
      = none := by rw [eq]; exact fresh
  rw [this]

/-- A step that reads a list or a quote again. -/
theorem step_again (plain : q.context.column = none) {old : Token} (again : s.replay = some old) :
    ∃ t, s.Near t ∧ q.step lexer s =
      let source := q.lines.drop s.start
      let rows := source.map (q.bare old)
      let whole := old.raw ++ s.trailing ++ 10 :: unlines rows
      q.again t old source rows (if old.isList then lexer.list (q.inside s) s.tokens.getLast? whole
        else lexer.quote (q.inside s) whole) := by
  unfold QuoteInput.step QuoteInput.chunk
  simp only [again, Option.isSome_some, ↓reduceIte, take_length, Option.isNone_some, Bool.and_false, Bool.false_and,
    Bool.false_eq_true]
  obtain ⟨_, inside, columns, eq⟩ := stripAll_rest q true (q.lines.drop s.start) (q.lines.drop s.start) s.offset s
  have rows := stripAll_bare (q := q) plain again true (q.lines.drop s.start) s.offset
  refine ⟨_, ⟨inside, columns, eq⟩, ?_⟩
  rw [rows, inside_near plain rfl s]
  rw [eq]
  dsimp only
  rw [again]

theorem after_start (q : QuoteInput) (s : Quote) (size offset : Nat) (rows : List Text) (out : List Token × Links) :
    (q.after s size offset rows out).1.start = s.start + size := by
  unfold QuoteInput.after
  dsimp only
  repeat' split
  all_goals rfl

theorem bare_text (marker : quoteStart 3 l = false) (single : 10 ∉ l) (text : blank l = false) (old : Token) :
    10 ∉ q.bare old l ∧ blank (q.bare old l) = false := by
  rw [bare_line marker]
  split
  · rename_i row
    refine ⟨fun h => single ((dropWhile_sublist _).subset h), ?_⟩
    simp only [delimiterRow, Bool.and_eq_true] at row
    have row := row.2.1
    cases first : (l.dropWhile fun u => u == 45 || spaceTab u).head? with
    | none => rw [first] at row; contradiction
    | some u =>
      rw [first] at row
      have member : u ∈ l := (dropWhile_sublist _).subset (mem_of_mem_head? first)
      have other : white u = false ∧ spaceTab u = false := by
        simp only [Option.any_some, Bool.or_eq_true, beq_iff_eq] at row
        rcases row with rfl | rfl <;> decide
      rw [← takeWhile_append_dropWhile (p := white) (l := l), mem_append] at member
      refine all_eq_false.mpr ⟨u, member.resolve_left fun h => ?_, by rw [other.2]; simp⟩
      have := all_eq_true.mp (all_takeWhile (p := white) (l := l)) u h
      rw [other.1] at this; contradiction
  · exact ⟨single, text⟩

/-- The step is the same for both, if it ends above the line. -/
theorem step_near (steady : lexer.Steady) (twins : Twins q q' B l) (lazy : Lazy l) (near : s.Near s')
    (fits : s.start ≤ B.length) (ends : (q.step lexer s).1.start ≤ B.length) :
    (q'.step lexer s').2 = (q.step lexer s).2 ∧ (q.step lexer s).1.Near (q'.step lexer s').1 := by
  obtain ⟨R, rows⟩ := twins.rows
  obtain ⟨R', rows'⟩ := twins.rows'
  have plain' : q'.context.column = none := by rw [twins.same]; exact twins.plain
  obtain ⟨start, offset, replay, tokens, trailing⟩ : s'.start = s.start ∧ s'.offset = s.offset ∧
      s'.replay = s.replay ∧ s'.tokens = s.tokens ∧ s'.trailing = s.trailing := by
    obtain ⟨_, _, rfl⟩ := near; exact ⟨rfl, rfl, rfl, rfl, rfl⟩
  obtain ⟨C, hC⟩ : ∃ C, C = B.drop s.start := ⟨_, rfl⟩
  have own : q.lines.drop s.start = C ++ l :: R := by rw [rows, drop_append_of_le_length fits, hC]
  have own' : q'.lines.drop s'.start = C ++ l :: R' := by rw [rows', start, drop_append_of_le_length fits, hC]
  have size : C.length = B.length - s.start := by rw [hC, length_drop]
  have tabs (m : Text) (h : m ∈ C ++ [l]) : q'.tabs = q.tabs ∨ 9 ∉ m := twins.tabs.imp_right fun none => by
    refine none m ?_
    rw [mem_append] at h ⊢
    exact h.imp_left fun h => mem_of_mem_drop (hC ▸ h)
  cases again : s.replay with
  | none =>
    rw [step_fresh again] at ends ⊢
    rw [step_fresh (replay.trans again)]
    dsimp only at ends ⊢
    rw [after_start, own] at ends
    rw [own, own']
    have reach : chunkSize (C ++ l :: R) ≤ C.length := by
      obtain ⟨_, inside, columns, eq⟩ := stripAll_rest q true
        ((C ++ l :: R).take (chunkSize (C ++ l :: R))) (if (q.tabs && q.context.top && !q.context.inQuote) = true
          then expandQuoteTabs [] 0 ((C ++ l :: R).take (chunkSize (C ++ l :: R)))
          else (C ++ l :: R).take (chunkSize (C ++ l :: R))) s.offset s
      rw [eq] at ends
      dsimp only at ends
      omega
    rw [take_append_of_le_length reach] at ends
    rw [chunkSize_below lazy.marker R R' reach, take_append_of_le_length reach, take_append_of_le_length reach]
    generalize chunkSize (C ++ l :: R) = k at ends reach ⊢
    have inner (none : ∀ m ∈ B ++ [l], 9 ∉ m) : ∀ m ∈ C.take k, 9 ∉ m := fun m h =>
      none m (mem_append_left _ (mem_of_mem_drop (hC ▸ mem_of_mem_take h)))
    have given : (if (q'.tabs && q'.context.top && !q'.context.inQuote) = true then expandQuoteTabs [] 0 (C.take k)
        else C.take k) = if (q.tabs && q.context.top && !q.context.inQuote) = true then expandQuoteTabs [] 0 (C.take k)
        else C.take k := by
      rw [twins.same]
      rcases twins.tabs with eq | none
      · rw [eq]
      · rw [expandQuoteTabs_plain [] 0 (inner none), ite_self, ite_self]
    rw [given, offset]
    have tabs : q'.tabs = q.tabs ∨ ∀ m ∈ (if (q.tabs && q.context.top && !q.context.inQuote) = true
        then expandQuoteTabs [] 0 (C.take k) else C.take k), 9 ∉ m := by
      rcases twins.tabs with eq | none
      · exact .inl eq
      · rw [expandQuoteTabs_plain [] 0 (inner none), ite_self]
        exact .inr (inner none)
    generalize (if (q.tabs && q.context.top && !q.context.inQuote) = true
      then expandQuoteTabs [] 0 (C.take k) else C.take k) = given at ends tabs ⊢
    obtain ⟨text, place, near⟩ := stripAll_near twins.plain twins.same near (source := C.take k) tabs true s.offset
    obtain ⟨_, inside, columns, eq⟩ := stripAll_rest q true (C.take k) given s.offset s
    rw [text, place, inside_near twins.plain twins.same (q.stripAll true (C.take k) given s.offset s).2.2]
    have tokens : (q'.stripAll true (C.take k) given s.offset s').2.2.tokens =
        (q.stripAll true (C.take k) given s.offset s).2.2.tokens := by
      obtain ⟨_, _, eq⟩ := near; rw [eq]
    rw [tokens]
    exact after_near twins near _ _ _ ends
  | some old =>
    obtain ⟨t, near₁, eq⟩ := step_again (lexer := lexer) twins.plain again
    obtain ⟨t', near₂, eq'⟩ := step_again (lexer := lexer) plain' (replay.trans again)
    have near₃ : t.Near t' := by
      obtain ⟨_, _, rfl⟩ := near
      obtain ⟨_, _, rfl⟩ := near₁
      obtain ⟨_, _, rfl⟩ := near₂
      exact ⟨_, _, rfl⟩
    have start₁ : t.start = s.start := by obtain ⟨_, _, rfl⟩ := near₁; rfl
    have trailing₁ : t.trailing = s.trailing := by obtain ⟨_, _, rfl⟩ := near₁; rfl
    dsimp only at eq eq'
    have bare : C.map (q'.bare old) = C.map (q.bare old) := map_congr_left fun m h =>
      bare_near twins.plain twins.same old (tabs m (mem_append_left _ h))
    rw [own, map_append, map_cons, inside_near twins.plain rfl t s, ← trailing₁] at eq
    rw [own', map_append, map_cons, bare, bare_near twins.plain twins.same old (tabs l (by simp)), tokens, trailing,
      inside_near twins.plain twins.same t s', ← trailing₁] at eq'
    obtain ⟨single, text⟩ := bare_text (q := q) lazy.marker lazy.single lazy.text old
    have some : q.bare old l ≠ [] := by intro none; rw [none] at text; simp [blank] at text
    rw [eq] at ends ⊢
    rw [eq']
    obtain ⟨T, tail, parts⟩ := unlines_below (C.map (q.bare old)) (q.bare old l) (R.map (q.bare old))
    obtain ⟨T', tail', parts'⟩ := unlines_below (C.map (q.bare old)) (q.bare old l) (R'.map (q'.bare old))
    obtain ⟨short, result⟩ := again_near twins near₃ (start₁ ▸ fits) old (by rw [start₁]; exact size)
      (by simp) some (by
        intro t₁ defs h
        split at h
        · exact steady.listRaw h
        · exact steady.quoteRaw h) ends
    have plain := inside_plain twins.plain t
    have rowsA : Rows (old.raw ++ t.trailing ++ 10 :: packed (C.map (q.bare old))) := by
      refine rows_iff.mpr (.inr ?_)
      rw [last_append _ (by simp)]
      generalize C.map (q.bare old) = D
      induction D with
      | nil => rfl
      | cons m D ih =>
        have := packed_cons m D []
        simp only [append_nil] at this
        rw [this, ← cons_append, last_append _ (by simp)]
        exact ih
    have same : (if old.isList = true then lexer.list (q.inside t) s.tokens.getLast?
          (old.raw ++ t.trailing ++ 10 :: unlines (C.map (q.bare old) ++ q.bare old l :: R'.map (q'.bare old)))
        else lexer.quote (q.inside t)
          (old.raw ++ t.trailing ++ 10 :: unlines (C.map (q.bare old) ++ q.bare old l :: R'.map (q'.bare old)))) =
      if old.isList = true then lexer.list (q.inside t) s.tokens.getLast?
          (old.raw ++ t.trailing ++ 10 :: unlines (C.map (q.bare old) ++ q.bare old l :: R.map (q.bare old)))
        else lexer.quote (q.inside t)
          (old.raw ++ t.trailing ++ 10 :: unlines (C.map (q.bare old) ++ q.bare old l :: R.map (q.bare old))) := by
      have whole (W : Text) : old.raw ++ t.trailing ++ 10 :: (packed (C.map (q.bare old)) ++ (q.bare old l ++ W)) =
          (old.raw ++ t.trailing ++ 10 :: packed (C.map (q.bare old))) ++ (q.bare old l ++ W) := by simp
      rw [parts, whole] at short
      rw [parts, parts', whole, whole]
      cases list : old.isList with
      | true =>
        rw [list] at short
        exact steady.list plain rowsA (by simp) single text tail tail' fun t₁ defs h =>
          Nat.le_of_lt (short t₁ defs h)
      | false =>
        have line : q.bare old l = l := by rw [bare_line lazy.marker, list]; rfl
        rw [list] at short
        rw [line] at short ⊢
        exact steady.quote plain rowsA (by simp) lazy tail tail' fun t₁ defs h => Nat.le_of_lt (short t₁ defs h)
    rw [same]
    exact result

/-- How many steps are left at most until the loop is below the line: two for each line, as a list or a quote
can be read again behind each chunk. -/
def Quote.left (s : Quote) (B : List Text) : Nat := 2 * (B.length + 1 - s.start) + if s.replay.isSome then 1 else 0

theorem step_left (twins : Twins q q' B l) (fits : s.start ≤ B.length)
    (ends : (q.step lexer s).1.start ≤ B.length) (more : (q.step lexer s).2 = true) :
    (q.step lexer s).1.left B < s.left B := by
  obtain ⟨R, rows⟩ := twins.rows
  have own : q.lines.drop s.start ≠ [] := by
    rw [rows, drop_append_of_le_length fits]; simp
  have least (r : Option Token) : (if r.isSome = true then 1 else 0) ≤ 1 := by split <;> omega
  cases again : s.replay with
  | none =>
    have start : (q.step lexer s).1.start = s.start + chunkSize (q.lines.drop s.start) := by
      rw [step_fresh again]
      dsimp only
      rw [after_start]
      obtain ⟨_, _, _, eq⟩ := stripAll_rest q true
        ((q.lines.drop s.start).take (chunkSize (q.lines.drop s.start))) (if (q.tabs && q.context.top &&
          !q.context.inQuote) = true then expandQuoteTabs [] 0 ((q.lines.drop s.start).take
            (chunkSize (q.lines.drop s.start))) else (q.lines.drop s.start).take (chunkSize (q.lines.drop s.start)))
        s.offset s
      rw [eq]
    have pos : 1 ≤ chunkSize (q.lines.drop s.start) := by
      cases h : q.lines.drop s.start with
      | nil => contradiction
      | cons m D =>
        cases quote : quoteStart 3 m with
        | true => exact chunkSize_pos D quote
        | false => simp [chunkSize, quote]; omega
    have := least (q.step lexer s).1.replay
    unfold Quote.left
    rw [again]
    simp only [Option.isSome_none, Bool.false_eq_true, ↓reduceIte]
    omega
  | some old =>
    obtain ⟨t, near, eq⟩ := step_again (lexer := lexer) twins.plain again
    have start : t.start = s.start := by obtain ⟨_, _, rfl⟩ := near; rfl
    rw [eq] at more ⊢
    dsimp only at more ⊢
    generalize (if old.isList = true then _ else _) = result at more ⊢
    unfold Quote.left
    rw [again]
    cases result with
    | none => simp [QuoteInput.again] at more
    | some found =>
      unfold QuoteInput.again
      simp only [Option.isSome_none, Option.isSome_some, Bool.false_eq_true, ↓reduceIte, start]
      omega

/-- The loop is the same for both, if it ends above the line. -/
theorem loop_near (steady : lexer.Steady) (twins : Twins q q' B l) (lazy : Lazy l) {n n' : Nat}
    (near : s.Near s')
    (counts : q.Counts s) (fits : s.start ≤ B.length) (fuel : s.left B ≤ n) (fuel' : s.left B ≤ n')
    (ends : (q.loop lexer n s).start ≤ B.length) : (q.loop lexer n s).Near (q'.loop lexer n' s') := by
  obtain ⟨R, rows⟩ := twins.rows
  obtain ⟨R', rows'⟩ := twins.rows'
  have some : 2 ≤ s.left B := by unfold Quote.left; omega
  induction n generalizing n' s s' with
  | zero => omega
  | succ n ih =>
    obtain ⟨n', rfl⟩ : ∃ k, n' = k + 1 := ⟨n' - 1, by omega⟩
    rw [QuoteInput.loop] at ends ⊢
    rw [QuoteInput.loop]
    dsimp only at ends ⊢
    obtain ⟨later, _, _⟩ := quoteStep_counts q lexer counts
    have reach : (q.step lexer s).1.start ≤ B.length := by
      split at ends
      · exact Nat.le_trans (quoteLoop_counts q lexer n later).2 ends
      · exact ends
    obtain ⟨more, near⟩ := step_near steady twins lazy near fits reach
    have start : (q'.step lexer s').1.start = (q.step lexer s).1.start := by obtain ⟨_, _, eq⟩ := near; rw [eq]
    have long : (q.step lexer s).1.start < q.lines.length := by rw [rows]; simp; omega
    have long' : (q.step lexer s).1.start < q'.lines.length := by rw [rows']; simp; omega
    rw [more, start]
    simp only [long, long', decide_true, Bool.and_true] at ends ⊢
    cases goes : (q.step lexer s).2 with
    | false => simpa [goes] using near
    | true =>
      have less := step_left twins fits reach goes
      simp only [goes, ↓reduceIte] at ends ⊢
      exact ih near later reach (by omega) (by omega) ends (by unfold Quote.left; omega)

end

/-! ## The laws -/

section
variable {lexer : Lexer} {context : Context} {last : Option Token} {a l T T' : Text}

theorem line_apart (single : 10 ∉ l) (text : blank l = false) (tail : AtLF T) (tail' : AtLF T') (isBlank : Bool) :
    Apart isBlank (l ++ T) (l ++ T') := by
  have some : l ≠ [] := by rintro rfl; simp [blank] at text
  refine ⟨fun shape opens s t _ _ h => ⟨fun none => by simp [some] at none, fun _ => ?_⟩, fun mark h => ?_⟩
  · rwa [(line_tail single tail').1, ← (line_tail single tail).1]
  · rwa [← itemStart_self, (line_tail single tail').1, ← (line_tail single tail).1, itemStart_self]

/-- A list that ends above a line with text does not see what stands below this line. -/
theorem listToken_below (plain : context.column = none) (rows : Rows a) (more : a ≠ []) (single : 10 ∉ l)
    (text : blank l = false) (tail : AtLF T) (tail' : AtLF T')
    (short : ∀ t defs, listToken lexer context last (a ++ (l ++ T)) = some (t, defs) → t.raw.length ≤ a.length) :
    listToken lexer context last (a ++ (l ++ T')) = listToken lexer context last (a ++ (l ++ T)) := by
  cases h : listToken lexer context last (a ++ (l ++ T)) with
  | none =>
    have := listStep_stays (X := l ++ T) (Z := l ++ T') (lexer := lexer) (context := context) (last := last) rows more
      (by unfold listStep; rw [h]; rfl)
    simpa [listStep] using this
  | some found =>
    obtain ⟨t, defs⟩ := found
    have some : l ≠ [] := by rintro rfl; simp [blank] at text
    have := listStep_same (X := l ++ T) (Z := l ++ T') (lexer := lexer) (last := last) plain rows more
      (by rw [(line_tail single tail).1]; exact text) (by simp [some])
      (fun _ => by rw [(line_tail single tail').1]; exact text) (s := { token := t, size := t.raw.length, defs })
      (by unfold listStep; rw [h]; rfl) (short t defs h) fun _ => line_apart single text tail tail' _
    unfold listStep at this
    obtain ⟨⟨t', defs'⟩, eq, same⟩ := Option.map_eq_some_iff.mp this
    rw [eq]
    simp only [Step.mk.injEq] at same
    rw [same.1, same.2.2.2]

/-- A quote that ends above a line with text does not see what stands below this line. -/
theorem quoteToken_below (steady : lexer.Steady) (plain : context.column = none) (rows : Rows a)
    (single : 10 ∉ l) (marker : quoteStart 3 l = false) (text : blank l = false) (tail : AtLF T) (tail' : AtLF T')
    (same : paragraphEnds true false (l ++ T) = paragraphEnds true false (l ++ T'))
    (lazy : paragraphEnds true false (l ++ T) = false → Lazy l)
    (short : ∀ t defs, quoteToken lexer context (a ++ (l ++ T)) = some (t, defs) → t.raw.length ≤ a.length) :
    quoteToken lexer context (a ++ (l ++ T')) = quoteToken lexer context (a ++ (l ++ T)) := by
  have some : l ≠ [] := by rintro rfl; simp [blank] at text
  have size (rows : List Text) (tabs : Bool) (n most : Nat) :
      ({ context, size := n, lines := rows, tabs } : QuoteInput).loop lexer most {} =
        ({ context, size := 0, lines := rows, tabs } : QuoteInput).loop lexer most {} :=
    quoteLoop_size (q := { context, size := 0, lines := rows, tabs }) plain n most {}
  have cut {n : Nat} (h : ((a ++ (l ++ T)).take n).length ≤ a.length) :
      (a ++ (l ++ T')).take n = (a ++ (l ++ T)).take n := by
    have visible := length_pos_iff.mpr some
    have : n ≤ a.length := by
      rw [length_take, length_append, length_append] at h; omega
    rw [take_append_of_le_length this, take_append_of_le_length this]
  unfold quoteToken at short ⊢
  simp only [size] at short ⊢
  rcases quoteSource_below rows single marker tail tail' same true with eq | ⟨goes, pre, pre'⟩
  · rw [← eq]
    split
    · rfl
    · rename_i full
      rw [ite_eq_right full] at short
      have short := short _ _ rfl
      rw [cut short]
  · have lazy := lazy goes
    have full {source : Text} (pre : a ++ l <+: source) : source.isEmpty = false := by
      cases source with
      | nil => simp [some] at pre
      | cons => rfl
    obtain ⟨B, whole, all⟩ := lines_rows rows
    obtain ⟨R, eq⟩ := body_lines all single text tail pre (quoteSource_prefix ..)
    obtain ⟨R', eq'⟩ := body_lines all single text tail' pre' (quoteSource_prefix ..)
    rw [full pre, eq] at short
    rw [full pre, full pre', eq, eq']
    have short := short _ _ rfl
    dsimp only [Token.raw] at short
    generalize quoteSource true (a ++ (l ++ T)) = source at pre short ⊢
    generalize quoteSource true (a ++ (l ++ T')) = source' at pre' ⊢
    have tabs : source'.contains 9 = source.contains 9 ∨ ∀ m ∈ B ++ [l], 9 ∉ m := by
      by_cases has : ∃ m ∈ B ++ [l], 9 ∈ m
      · obtain ⟨m, member, hit⟩ := has
        have inside : 9 ∈ a ++ l := by
          rw [mem_append, mem_singleton] at member
          rcases member with member | rfl
          · rw [whole]
            exact mem_append_left _
              (mem_flatten.mpr ⟨m ++ [10], mem_map.mpr ⟨m, member, rfl⟩, mem_append_left _ hit⟩)
          · exact mem_append_right _ hit
        left
        rw [contains_iff_mem.mpr (pre.subset inside), contains_iff_mem.mpr (pre'.subset inside)]
      · exact .inr fun m member hit => has ⟨m, member, hit⟩
    have twins : Twins { context, size := 0, lines := B ++ l :: R, tabs := source.contains 9 }
        { context, size := 0, lines := B ++ l :: R', tabs := source'.contains 9 } B l :=
      ⟨plain, rfl, ⟨R, rfl⟩, ⟨R', rfl⟩, tabs⟩
    generalize hq : QuoteInput.mk context 0 (B ++ l :: R) (source.contains 9) = q at twins short ⊢
    have lines : q.lines = B ++ l :: R := by rw [← hq]
    have zero : q.Counts {} := ⟨Nat.zero_le _, rfl⟩
    have counts := (quoteLoop_counts q lexer (2 * (B ++ l :: R).length) zero).1
    have wide : width B = a.length := by rw [whole, width_packed]
    have visible := length_pos_iff.mpr some
    have ends : (q.loop lexer (2 * (B ++ l :: R).length) {}).start ≤ B.length := by
      refine Nat.le_of_not_lt fun past => ?_
      have offset := counts.2
      generalize q.loop lexer (2 * (B ++ l :: R).length) {} = s at short past offset
      rw [lines, show B ++ l :: R = (B ++ [l]) ++ R by simp, take_append, take_of_length_le (by simp; omega),
        width_append, width_append, wide] at offset
      have own : width [l] = l.length + 1 := by simp [width]
      rw [length_take, length_append, length_append] at short
      omega
    obtain ⟨inside, columns, eq⟩ := loop_near (n' := 2 * (B ++ l :: R').length) steady twins lazy (.refl {}) zero
      (Nat.zero_le _) (by simp [Quote.left]; omega) (by simp [Quote.left]; omega) ends
    rw [eq]
    dsimp only
    rw [cut short]

/-- The same for a step, where an LF stands behind the line in both texts. -/
theorem quoteStep_below (steady : lexer.Steady) (plain : context.column = none) (rows : Rows a) (single : 10 ∉ l)
    (marker : quoteStart 3 l = false) (text : blank l = false) {x z : Text} {s : Step}
    (h : quoteStep lexer context (a ++ (l ++ 10 :: x)) = some s) (short : s.size ≤ a.length) :
    quoteStep lexer context (a ++ (l ++ 10 :: z)) = some s := by
  have all (y : Text) : paragraphEnds true false (l ++ 10 :: y) = paragraphEnds true false (l ++ [10]) := by
    rw [paragraphEnds_line _ _ single]; simp
  unfold quoteStep at h ⊢
  rw [quoteToken_below (T := 10 :: x) steady plain rows single marker text (.inr rfl) (.inr rfl) (by rw [all x, all z])
    (fun goes => lazy_of_line single (by rwa [all] at goes)) fun t defs found => by
      rw [found, Option.map_some, Option.some.injEq] at h
      rw [← h] at short; exact short]
  exact h

end

/-- No level of the lexer sees below such a line. -/
theorem level_steady (unicode : Unicode) (n : Nat) : (level unicode n).Steady := by
  induction n with
  | zero =>
    exact ⟨fun h => by contradiction, fun h => by contradiction, fun _ _ _ _ _ _ _ _ => rfl,
      fun _ _ _ _ _ _ _ => rfl⟩
  | succ n ih =>
    exact {
      listRaw := fun h => by
        obtain ⟨_, after, _, eq⟩ := listToken_raw h
        rw [eq]; exact (trimEnd_prefix _ _).trans (take_prefix _ _)
      quoteRaw := fun h => (quoteToken_raw h).2.1
      list := fun plain rows more single text tail tail' short =>
        listToken_below plain rows more single text tail tail' short
      quote := fun plain rows _ lazy tail tail' short =>
        quoteToken_below ih plain rows lazy.single lazy.marker lazy.text tail tail'
          (by rw [lazy.goes _ tail, lazy.goes _ tail']) (fun _ => lazy) short }

end Incremental.Marked
