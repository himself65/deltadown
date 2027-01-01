import Incremental.Marked.Scan

/-!
# Scans over complete lines

A rule with more than one line reads line after line until something stops it.
Before a cut there are only complete lines. So such a scan either stops in them, and
then the text after the cut does not matter, or it goes on with that text as if it
started there.
-/
namespace Incremental.Marked
open List

/-- What can follow a cut: nothing, or a line that is not blank. -/
def Fresh (s : Text) : Prop := s = [] ∨ (s.dropWhile spaceTab).head?.any (· != 10) = true

theorem rows_suffix {l a b : Text} (h : b <:+ a) : b <:+ l ++ 10 :: a :=
  h.trans ((suffix_cons 10 a).trans (suffix_append l _))

theorem dropLast_line (l a : Text) :
    (10 :: (l ++ 10 :: a)).dropLast = 10 :: l ++ (10 :: a).dropLast := by
  rw [← cons_append, dropLast_append_of_ne_nil (by simp)]

/-! ## Paragraphs -/

theorem moreLines_cons (ends : Text → Bool) (u : UInt16) (s : Text) : moreLines ends (u :: s) =
    if ends s then [] else u :: line s ++ moreLines ends (rest s) := by rw [moreLines]

theorem moreLines_rows (ends : Text → Bool) {a X Y : Text} (rows : Rows a)
    (same : ∀ b, b <:+ a → b ≠ [] → Rows b → ends (b ++ X) = ends (b ++ Y)) :
    (moreLines ends (10 :: (a ++ X)) = moreLines ends (10 :: (a ++ Y)) ∧
      (moreLines ends (10 :: (a ++ X))).length < a.length) ∨
    (moreLines ends (10 :: (a ++ X)) = (10 :: a).dropLast ++ moreLines ends (10 :: X) ∧
      moreLines ends (10 :: (a ++ Y)) = (10 :: a).dropLast ++ moreLines ends (10 :: Y)) := by
  induction rows with
  | nil => exact .inr ⟨rfl, rfl⟩
  | @cons l a single rows ih =>
    have here := same _ suffix_rfl (by simp) (.cons single rows)
    simp only [append_assoc, cons_append] at here ⊢
    rw [moreLines_cons, moreLines_cons, here]
    cases stop : ends (l ++ 10 :: (a ++ Y)) with
    | true => exact .inl ⟨rfl, by simp; omega⟩
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte, line_line single, rest_line single,
        dropLast_line]
      rcases ih fun b h => same b (rows_suffix h) with ⟨eq, short⟩ | ⟨x, y⟩
      · refine .inl ⟨by rw [eq], ?_⟩
        simp only [length_append, length_cons]; omega
      · exact .inr ⟨by rw [x]; simp, by rw [y]; simp⟩

/-! ## Setext headings -/

theorem setextLines_cons (u : UInt16) (s : Text) : setextLines (u :: s) =
    if underline (line s) then some ([], line s) else if setextEnds s then none
    else (setextLines (rest s)).map fun (text, last) => (u :: line s ++ text, last) := by
  rw [setextLines]

theorem setextLines_rows {a : Text} (rows : Rows a) :
    (∃ r, (∀ Z, setextLines (10 :: (a ++ Z)) = r) ∧
      ∀ text last, r = some (text, last) → text.length + 1 + last.length ≤ a.length) ∨
    ∀ Z, setextLines (10 :: (a ++ Z)) =
      (setextLines (10 :: Z)).map fun (text, last) => ((10 :: a).dropLast ++ text, last) := by
  induction rows with
  | nil => refine .inr fun Z => ?_; simp
  | @cons l a single rows ih =>
    have step (Z : Text) : setextLines (10 :: (l ++ 10 :: (a ++ Z))) =
        if underline l then some ([], l) else if setextEnds (l ++ [10]) then none
        else (setextLines (10 :: (a ++ Z))).map fun (text, last) => (10 :: l ++ text, last) := by
      rw [setextLines_cons, line_line single, rest_line single, setextEnds_line]
    simp only [append_assoc, cons_append, step, dropLast_line]
    split
    · refine .inl ⟨_, fun _ => rfl, fun text last h => ?_⟩
      cases h; simp; omega
    · split
      · exact .inl ⟨_, fun _ => rfl, fun _ _ h => by contradiction⟩
      · rcases ih with ⟨r, all, short⟩ | through
        · refine .inl ⟨_, fun Z => by rw [all Z], fun text last h => ?_⟩
          cases r with
          | none => contradiction
          | some r =>
            simp only [Option.map_some, Option.some.injEq, Prod.mk.injEq] at h
            have := short r.1 r.2 rfl
            obtain ⟨rfl, rfl⟩ := h
            simp only [length_append, length_cons]; omega
        · refine .inr fun Z => ?_
          rw [through Z]
          cases setextLines (10 :: Z) with
          | none => rfl
          | some r => simp

/-! ## The rows of a table -/

theorem tableRows_rows {a : Text} (rows : Rows a) :
    (∃ r, (∀ Z, tableRows (a ++ Z) = r) ∧ r.length < a.length) ∨
    ∀ Z, tableRows (a ++ Z) = a ++ tableRows Z := by
  induction rows with
  | nil => exact .inr fun _ => rfl
  | @cons l a single rows ih =>
    have step (Z : Text) : tableRows (l ++ 10 :: (a ++ Z)) =
        if rowEnds (l ++ [10]) then [] else l ++ 10 :: tableRows (a ++ Z) := by
      rw [tableRows, rowEnds_line, line_line single, rest_line single, next_line single]
      simp
    simp only [append_assoc, cons_append, step]
    split
    · exact .inl ⟨_, fun _ => rfl, by simp; omega⟩
    · rcases ih with ⟨r, all, short⟩ | through
      · refine .inl ⟨_, fun Z => by rw [all Z], ?_⟩
        simp only [length_append, length_cons]; omega
      · exact .inr fun Z => by rw [through Z]

/-! ## Fences -/

theorem fenceBody_rows (run : Text) {a : Text} (rows : Rows a) :
    (∃ r, (∀ Z, fenceBody run (a ++ Z) = r) ∧ (r.1 ++ r.2).length < a.length) ∨
    ∀ Z, fenceBody run (a ++ Z) = (a ++ (fenceBody run Z).1, (fenceBody run Z).2) := by
  induction rows with
  | nil => exact .inr fun _ => rfl
  | @cons l a single rows ih =>
    have step (Z : Text) : fenceBody run (l ++ 10 :: (a ++ Z)) =
        if closing run l then ([], l)
        else (l ++ 10 :: (fenceBody run (a ++ Z)).1, (fenceBody run (a ++ Z)).2) := by
      rw [fenceBody, line_line single, rest_line single, next_line single]
      simp
    simp only [append_assoc, cons_append, step]
    split
    · exact .inl ⟨_, fun _ => rfl, by simp⟩
    · rcases ih with ⟨r, all, short⟩ | through
      · refine .inl ⟨_, fun Z => by rw [all Z], ?_⟩
        simp only [length_append, length_cons] at short ⊢; omega
      · exact .inr fun Z => by rw [through Z]

/-! ## Text in an item -/

theorem indentedLines_cons (u : UInt16) (s : Text) : indentedLines (u :: s) =
    if codeStart s && !blank (line s) then u :: line s ++ indentedLines (rest s) else [] := by
  rw [indentedLines]

theorem indentedLines_rows {a : Text} (rows : Rows a) :
    (∃ r, (∀ Z, indentedLines (10 :: (a ++ Z)) = r) ∧ r.length < a.length) ∨
    ∀ Z, indentedLines (10 :: (a ++ Z)) = (10 :: a).dropLast ++ indentedLines (10 :: Z) := by
  induction rows with
  | nil => exact .inr fun _ => rfl
  | @cons l a single rows ih =>
    have step (Z : Text) : indentedLines (10 :: (l ++ 10 :: (a ++ Z))) =
        if codeStart (l ++ [10]) && !blank l then 10 :: l ++ indentedLines (10 :: (a ++ Z))
        else [] := by
      rw [indentedLines_cons, line_line single, rest_line single, codeStart_line]
    simp only [append_assoc, cons_append, step, dropLast_line]
    split
    · rcases ih with ⟨r, all, short⟩ | through
      · refine .inl ⟨_, fun Z => by rw [all Z], ?_⟩
        simp only [length_append, length_cons]; omega
      · exact .inr fun Z => by rw [through Z]
    · exact .inl ⟨_, fun _ => rfl, by simp; omega⟩

/-! ## Blank lines -/

theorem trimEnd_all {p : UInt16 → Bool} {s t : Text} (h : ∀ u ∈ t, p u = true) :
    trimEnd p (s ++ t) = trimEnd p s := by
  unfold trimEnd
  rw [reverse_append, dropWhile_append, dropWhile_all (by simpa using h)]
  rfl

theorem trimEnd_prefix (p : UInt16 → Bool) (s : Text) : trimEnd p s <+: s := by
  obtain ⟨t, h⟩ := dropWhile_suffix (l := s.reverse) p
  exact ⟨t.reverse, by rw [trimEnd, ← reverse_append, h, reverse_reverse]⟩

theorem trimEnd_self {p : UInt16 → Bool} {s : Text} (h : ∀ u, s.getLast? = some u → p u = false) :
    trimEnd p s = s := by
  unfold trimEnd
  rw [← head?_reverse] at h
  generalize eq : s.reverse = t at h ⊢
  cases t with
  | nil => simpa using eq.symm
  | cons u t => rw [dropWhile_cons, h u rfl]; simp [← eq]

theorem rows_tail {u : UInt16} {a : Text} (rows : Rows (u :: a)) : Rows a := by
  rw [rows_iff] at rows ⊢
  cases a with
  | nil => exact .inl rfl
  | cons v a => exact .inr (by simpa [getLast?_cons_cons] using rows)

theorem rows_drop {a : Text} (rows : Rows a) (n : Nat) : Rows (a.drop n) := by
  induction n generalizing a with
  | zero => exact rows
  | succ n ih =>
    cases a with
    | nil => exact rows
    | cons u a => exact ih (rows_tail rows)

theorem takeWhile_append_all {p : UInt16 → Bool} {s t : Text} (h : ∀ u ∈ s, p u = true) :
    (s ++ t).takeWhile p = s ++ t.takeWhile p := by
  induction s with
  | nil => rfl
  | cons u s ih =>
    simp only [mem_cons, forall_eq_or_imp] at h
    simp [h.1, ih h.2]

theorem takeWhile_append_not {p : UInt16 → Bool} {s t : Text} (h : ¬ ∀ u ∈ s, p u = true) :
    (s ++ t).takeWhile p = s.takeWhile p := by
  induction s with
  | nil => simp at h
  | cons u s ih =>
    simp only [cons_append, takeWhile_cons]
    split
    · rename_i ok
      rw [ih fun all => h (by simpa [ok] using all)]
    · rfl

/-- The blank units at the start of a fresh line are its indentation. -/
theorem fresh_pad {Z : Text} (fresh : Fresh Z) : ∀ u ∈ Z.takeWhile blankUnit, spaceTab u = true := by
  rcases fresh with rfl | fresh
  · simp
  · induction Z with
    | nil => simp
    | cons u Z ih =>
      by_cases pad : spaceTab u = true
      · have : blankUnit u = true := by
          simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at pad
          rcases pad with rfl | rfl <;> decide
        simp only [takeWhile_cons, this, ↓reduceIte, mem_cons, forall_eq_or_imp, pad, true_and]
        exact ih (by simpa [pad] using fresh)
      · have lf : u ≠ 10 := by simpa [pad] using fresh
        have : blankUnit u = false := by
          simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq, not_or] at pad
          simp [blankUnit, pad, lf]
        simp [this]

theorem fresh_first {Z : Text} (fresh : Fresh Z) : Z.head? ≠ some 10 := by
  rcases fresh with rfl | fresh
  · simp
  · intro h
    cases Z with
    | nil => simp at h
    | cons u Z => obtain rfl : u = 10 := by simpa using h
                  simp [spaceTab, HtmlGap.horizontal] at fresh

/-- The blank lines at a place before the cut end before the cut. -/
theorem blank_rows {a Z : Text} (fresh : Fresh Z) :
    trimEnd spaceTab ((a ++ Z).takeWhile blankUnit) =
      trimEnd spaceTab (a.takeWhile blankUnit) := by
  by_cases all : ∀ u ∈ a, blankUnit u = true
  · rw [takeWhile_append_all all, trimEnd_all (fresh_pad fresh), takeWhile_all all]
  · rw [takeWhile_append_not all]

theorem rows_last {a : Text} (rows : Rows a) (more : a ≠ []) : a.getLast? = some 10 :=
  (rows_iff.mp rows).resolve_left more

theorem trimEnd_rows {a : Text} (rows : Rows a) : trimEnd spaceTab a = a :=
  trimEnd_self fun u h => by
    rcases rows_iff.mp rows with rfl | last
    · simp at h
    · rw [last] at h; cases h; decide

theorem space_rows {a Z : Text} (rows : Rows a) (fresh : Fresh Z) :
    space (a ++ Z) = trimEnd spaceTab (a.takeWhile blankUnit) := by
  rw [← blank_rows fresh]
  unfold space
  dsimp only
  split
  · rename_i full
    have full : (a ++ Z).takeWhile blankUnit = a ++ Z :=
      (takeWhile_prefix _).eq_of_length (by simpa using full)
    have none : Z = [] := by
      rcases fresh with h | h
      · exact h
      · exfalso
        have all : ∀ u ∈ a ++ Z, blankUnit u = true := by
          rw [← full]; exact fun u h => all_eq_true.mp all_takeWhile u h
        have pad : ∀ u ∈ Z, spaceTab u = true := by
          have := fresh_pad (.inr h)
          rwa [takeWhile_all fun u h => all u (mem_append_right _ h)] at this
        rw [dropWhile_all pad] at h
        simp at h
    subst none
    rw [full, append_nil, trimEnd_rows rows]
  · rfl

/-! ## Indented code -/

theorem code_step (s : Text) : code s = if codeLine s then
    line s ++ gapAfter (rest s) ++ code (s.drop (line s ++ gapAfter (rest s)).length) else [] := by
  rw [code]

theorem codeLine_nil : codeLine [] = false := by decide

theorem code_rows {a : Text} (rows : Rows a) : ∃ r, r.length ≤ a.length ∧
    ∀ Z, Fresh Z → codeLine Z = false → code (a ++ Z) = r := by
  generalize size : a.length = n
  induction n using Nat.strongRecOn generalizing a with
  | ind n ih =>
    cases rows with
    | nil => exact ⟨[], by simp, fun Z _ h => by rw [code_step]; simp [h]⟩
    | @cons l b single rows =>
      let gap := trimEnd spaceTab (b.takeWhile blankUnit)
      have sub : gap <+: b := (trimEnd_prefix _ _).trans (takeWhile_prefix _)
      obtain ⟨c, split⟩ := sub
      obtain ⟨r, short, same⟩ := ih (b.drop gap.length).length (by
        simp at size ⊢; omega) (rows_drop rows _) rfl
      have step (Z : Text) (fresh : Fresh Z) (stop : codeLine Z = false) :
          code (l ++ 10 :: b ++ Z) = if codeLine (l ++ [10]) then l ++ 10 :: gap ++ r else [] := by
        simp only [append_assoc, cons_append]
        rw [code_step, codeLine_line, line_line single, rest_line single]
        simp only [gapAfter, space_rows rows fresh]
        have : (l ++ 10 :: (b ++ Z)).drop (l ++ 10 :: gap).length = b.drop gap.length ++ Z := by
          rw [← split, append_assoc]
          simp [gap]
        rw [show trimEnd spaceTab (b.takeWhile blankUnit) = gap from rfl, this, same Z fresh stop]
        simp
      refine ⟨_, ?_, step⟩
      have := congrArg length split
      simp only [length_append] at this
      simp only [length_drop] at short
      simp only [length_append, length_cons] at size
      split
      · simp only [length_append, length_cons]; omega
      · simp

/-! ## HTML -/

/-- The scan ends before the cut, or it takes all text up to the cut and goes on. Then
it also takes the line there. -/
def Decided (f : Text → Text) (a : Text) : Prop :=
  (∃ r, r.length ≤ a.length ∧ ∀ Z, Fresh Z → f (a ++ Z) = r) ∨
    ∀ Z, Fresh Z → f (a ++ Z) = a ++ f Z ∧
      (Z ≠ [] → (f Z).any (fun u => !blankUnit u) = true)

theorem fresh_tail {u : UInt16} {Z : Text} (fresh : Fresh (u :: Z)) (pad : blankUnit u = true) :
    u ≠ 10 ∧ Z ≠ [] ∧ Fresh Z := by
  have lf : u ≠ 10 := by rintro rfl; exact fresh_first fresh rfl
  have : spaceTab u = true := by
    simp only [blankUnit, Bool.or_eq_true, beq_iff_eq, lf, or_false] at pad
    simpa [spaceTab, HtmlGap.horizontal] using pad
  have fresh := fresh.resolve_left (by simp)
  rw [dropWhile_cons, ite_eq_left this] at fresh
  exact ⟨lf, by rintro rfl; simp at fresh, .inr fresh⟩

theorem htmlGap_cons (u : UInt16) (s : Text) : htmlGap (u :: s) =
    if u == 10 && 2 ≤ (trimEnd spaceTab ((u :: s).takeWhile blankUnit)).count 10
    then trimEnd spaceTab ((u :: s).takeWhile blankUnit) else u :: htmlGap s := by rw [htmlGap]

theorem htmlGap_keeps {Z : Text} (fresh : Fresh Z) (more : Z ≠ []) :
    (htmlGap Z).any (fun u => !blankUnit u) = true := by
  induction Z with
  | nil => contradiction
  | cons u Z ih =>
    have lf : (u == 10) = false := by
      have := fresh_first fresh
      simpa using this
    rw [htmlGap_cons, lf]
    simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte, any_cons, Bool.or_eq_true]
    by_cases pad : blankUnit u = true
    · obtain ⟨_, more, fresh⟩ := fresh_tail fresh pad
      exact .inr (ih fresh more)
    · exact .inl (by simpa using pad)

theorem htmlGap_rows {a : Text} (rows : Rows a) : Decided htmlGap a := by
  induction a with
  | nil => exact .inr fun Z fresh => ⟨rfl, htmlGap_keeps fresh⟩
  | cons u a ih =>
    have step (Z : Text) (fresh : Fresh Z) : htmlGap (u :: a ++ Z) =
        if u == 10 && 2 ≤ (trimEnd spaceTab ((u :: a).takeWhile blankUnit)).count 10
        then trimEnd spaceTab ((u :: a).takeWhile blankUnit) else u :: htmlGap (a ++ Z) := by
      rw [cons_append, htmlGap_cons, ← cons_append, blank_rows fresh]
    by_cases stop : (u == 10 && 2 ≤ (trimEnd spaceTab ((u :: a).takeWhile blankUnit)).count 10) = true
    · refine .inl ⟨_, ?_, fun Z fresh => by rw [step Z fresh, ite_eq_left stop]⟩
      exact ((trimEnd_prefix _ _).trans (takeWhile_prefix _)).length_le
    · rcases ih (rows_tail rows) with ⟨r, short, same⟩ | through
      · exact .inl ⟨u :: r, by simpa using short, fun Z fresh => by
          rw [step Z fresh, ite_eq_right stop, same Z fresh]⟩
      · exact .inr fun Z fresh => ⟨by
          rw [step Z fresh, ite_eq_right stop, (through Z fresh).1]; rfl, htmlGap_keeps fresh⟩

theorem rows_line {a : Text} (rows : Rows a) (more : a ≠ []) :
    ∃ l b, a = l ++ 10 :: b ∧ 10 ∉ l ∧ Rows b := by
  cases rows with
  | nil => contradiction
  | cons single rows => exact ⟨_, _, rfl, single, rows⟩

theorem toNextBlock_rows {a : Text} (rows : Rows a) (more : a ≠ []) :
    ∃ r, r.length ≤ a.length ∧ ∀ Z, Fresh Z → toNextBlock (a ++ Z) = r := by
  obtain ⟨l, b, rfl, single, rows⟩ := rows_line rows more
  refine ⟨l ++ 10 :: b.takeWhile (· == 10), ?_, fun Z fresh => ?_⟩
  · have := (takeWhile_sublist (l := b) (· == 10)).length_le
    simp only [length_append, length_cons]; omega
  · simp only [toNextBlock, append_assoc, cons_append, line_line single, rest_line single,
      takeWhile_cons, beq_self_eq_true, ↓reduceIte]
    congr 2
    have first := fresh_first fresh
    by_cases all : ∀ u ∈ b, (u == 10) = true
    · rw [takeWhile_append_all all, takeWhile_all all]
      cases Z with
      | nil => simp
      | cons u Z => simp at first; simp [first]
    · exact takeWhile_append_not all

/-- What `htmlBody` needs of a closer: it stands in one line. -/
structure Closer (closer : Text → Nat) : Prop where
  stays : ∀ l x : Text, closer (l ++ 10 :: x) = closer l
  short : ∀ l, closer l ≤ l.length
  starts : ∀ u s, blankUnit u = true → closer (u :: s) = 0

theorem htmlBody_cons (closer : Text → Nat) (u : UInt16) (s : Text) : htmlBody closer (u :: s) =
    if closer (u :: s) == 0 then u :: htmlBody closer s
    else (u :: s).take (closer (u :: s)) ++ toNextBlock ((u :: s).drop (closer (u :: s))) := by
  rw [htmlBody]

theorem htmlBody_keeps {closer : Text → Nat} (law : Closer closer) {Z : Text} (fresh : Fresh Z)
    (more : Z ≠ []) : (htmlBody closer Z).any (fun u => !blankUnit u) = true := by
  induction Z with
  | nil => contradiction
  | cons u Z ih =>
    rw [htmlBody_cons]
    by_cases pad : blankUnit u = true
    · obtain ⟨lf, more, fresh⟩ := fresh_tail fresh pad
      simp [law.starts u Z pad, ih fresh more]
    · split
      · simp [pad]
      · rename_i n
        obtain ⟨k, hk⟩ := Nat.exists_eq_succ_of_ne_zero (n := closer (u :: Z)) (by simpa using n)
        rw [hk]; simp [pad]

theorem htmlBody_rows {closer : Text → Nat} (law : Closer closer) {a : Text} (rows : Rows a) :
    Decided (htmlBody closer) a := by
  induction a with
  | nil => exact .inr fun Z fresh => ⟨rfl, htmlBody_keeps law fresh⟩
  | cons u a ih =>
    obtain ⟨l, b, eq, single, rest⟩ := rows_line rows (by simp)
    have here (Z : Text) : closer (u :: a ++ Z) = closer l := by
      rw [eq, append_assoc, cons_append, law.stays]
    have fits : closer l ≤ (u :: a).length := by
      have := law.short l
      rw [eq, length_append]; omega
    have step (Z : Text) : htmlBody closer (u :: a ++ Z) = if closer l == 0
        then u :: htmlBody closer (a ++ Z)
        else (u :: a).take (closer l) ++ toNextBlock ((u :: a).drop (closer l) ++ Z) := by
      rw [cons_append, htmlBody_cons, ← cons_append, here, take_append_of_le_length fits,
        drop_append_of_le_length fits]
    by_cases stop : (closer l == 0) = true
    · rcases ih (rows_tail rows) with ⟨r, short, same⟩ | through
      · exact .inl ⟨u :: r, by simpa using short, fun Z fresh => by
          rw [step Z, ite_eq_left stop, same Z fresh]⟩
      · exact .inr fun Z fresh => ⟨by
          rw [step Z, ite_eq_left stop, (through Z fresh).1]; rfl, htmlBody_keeps law fresh⟩
    · have less : closer l < (u :: a).length := by
        have := law.short l
        rw [eq, length_append, length_cons]; omega
      obtain ⟨r, short, same⟩ := toNextBlock_rows (rows_drop rows (closer l)) (by
        intro none
        have := congrArg length none
        simp only [length_drop, length_nil] at this; omega)
      refine .inl ⟨(u :: a).take (closer l) ++ r, ?_, fun Z fresh => by
        rw [step Z, ite_eq_right stop, same Z fresh]⟩
      simp only [length_append, length_take, length_drop] at short ⊢; omega

theorem literal_closer {mark : Text} (single : 10 ∉ mark)
    (starts : mark.head?.all (!blankUnit ·) = true) : Closer (literal mark) where
  stays l x := by simp only [literal, isPrefixOf_line single]
  short l := by
    unfold literal
    split
    · rename_i h; exact (isPrefixOf_iff_prefix.mp h).length_le
    · exact Nat.zero_le _
  starts u s pad := by
    unfold literal
    cases mark with
    | nil => rfl
    | cons v mark =>
      have : ((v == u) = false) := by
        simp only [head?_cons, Option.all_some, Bool.not_eq_true'] at starts
        rw [beq_eq_false_iff_ne]; rintro rfl; simp [starts] at pad
      simp [isPrefixOf, this]

theorem raw_closer : Closer rawCloser where
  stays l x := by
    match l with
    | [] => rfl
    | [u] => by_cases h : u = 60 <;> simp [rawCloser, h]
    | u :: v :: l =>
      by_cases h : u = 60
      · by_cases k : v = 47
        · subst h k
          simp only [cons_append, rawCloser, takeWhile_line (p := letter) (by decide),
            drop_line (takeWhile_sublist _).length_le, head_line (u := 62) (by decide)]
        · simp [rawCloser, k]
      · simp [rawCloser, h]
  short l := by
    unfold rawCloser
    split
    · rename_i s
      dsimp only
      split
      · rename_i h
        simp only [Bool.and_eq_true, beq_iff_eq] at h
        have := congrArg Option.isSome h.2
        have : (s.takeWhile letter).length < s.length := by simpa [head?_drop] using this
        simp only [length_cons]; omega
      · exact Nat.zero_le _
    · exact Nat.zero_le _
  starts u s pad := by
    have : u ≠ 60 := by rintro rfl; revert pad; decide
    unfold rawCloser
    split
    · rename_i h; cases h; contradiction
    · rfl

end Incremental.Marked
