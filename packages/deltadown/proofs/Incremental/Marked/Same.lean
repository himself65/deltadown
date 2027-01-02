import Incremental.Marked.Halt
import Incremental.Marked.Steps

/-!
# Other text after a cut

A step reads complete lines and ends before the cut. Here each rule reads the same if
`Z` stands after the cut and not `X`. A rule can look at more than it takes. So some of
them need to know that their scans do not get behind the cut, and that is `Halts`.
-/
namespace Incremental.Marked
open List

section
variable {prose : Prop} {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token}
  {a X Z : Text}

/-- A function that looks at one line. -/
theorem one_line {α : Type} {f : Text → α} (rows : Rows a) (more : a ≠ [])
    (same : ∀ l x, 10 ∉ l → f (l ++ 10 :: x) = f (l ++ [10])) : f (a ++ X) = f (a ++ Z) := by
  obtain ⟨l, b, rfl, single, _⟩ := rows_line rows more
  simp only [append_assoc, cons_append]
  rw [same _ _ single, same l (b ++ Z) single]

theorem Start.line_ne {X : Text} (x : Start X) (full : X ≠ []) :
    ∃ u ∈ line X, blankUnit u = false := by
  obtain ⟨u, t, eq, hit⟩ := x.pad full
  refine ⟨u, ?_, hit⟩
  have lf : u ≠ 10 := by rintro rfl; simp [blankUnit] at hit
  rw [eq, line, takeWhile_append_of_pos]
  · simp [lf]
  · intro v member; rw [eq_of_mem_replicate member]; decide

theorem Start.visible {X : Text} (x : Start X) (full : X ≠ []) : blank (line X) = false := by
  obtain ⟨u, member, hit⟩ := x.line_ne full
  refine all_eq_false.mpr ⟨u, member, ?_⟩
  intro pad
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at pad
  rcases pad with rfl | rfl <;> simp [blankUnit] at hit

theorem space_same (rows : Rows a) (x : Start X) (z : Start Z) : space (a ++ X) = space (a ++ Z) := by
  rw [space_rows rows x.fresh, space_rows rows z.fresh]

theorem spaceStep_same (rows : Rows a) (x : Start X) (z : Start Z) :
    spaceStep last (a ++ X) = spaceStep last (a ++ Z) := by
  unfold spaceStep
  rw [space_same rows x z]

theorem codeStep_same (rows : Rows a) (more : a ≠ []) (x : Start X) (z : Start Z) :
    codeStep last (a ++ X) = codeStep last (a ++ Z) := by
  have first : codeLine (a ++ X) = codeLine (a ++ Z) :=
    one_line rows more fun l x _ => codeLine_line
  have body : codeRaw (a ++ X) = codeRaw (a ++ Z) := by
    obtain ⟨r, _, all⟩ := code_rows rows
    unfold codeRaw
    rw [all X x.fresh (codeLine_of_start x.code), all Z z.fresh (codeLine_of_start z.code)]
  unfold codeStep
  rw [first, body]

theorem fenceBody_ne (run : Text) {s : Text} (h : line s ≠ []) :
    0 < ((fenceBody run s).1 ++ (fenceBody run s).2).length := by
  have := length_pos_iff.mpr h
  unfold fenceBody
  split
  · simpa using this
  · split
    · simpa using this
    · simp only [length_append, length_cons]; omega

theorem fence_line_eq {l y : Text} (single : 10 ∉ l) : fence (l ++ 10 :: y) =
    if fenceStart 3 (l ++ [10]) then
      let first := l.drop (indent l)
      let run := first.takeWhile fun u => some u == first.head?
      let (body, last) := fenceBody run y
      let content := if body.isEmpty then none
        else if body.getLast? == some 10 then some body.dropLast else some body
      some ⟨l ++ 10 :: (body ++ last), run, first.drop run.length, content⟩
    else none := by
  unfold fence
  simp only [fenceStart_line 3 (x := y), line_line single, rest_line single, indent_line]

theorem fence_same (rows : Rows a) (more : a ≠ []) (x : Start X) (full : X ≠ [])
    (short : ∀ f, fence (a ++ X) = some f → f.raw.length ≤ a.length) :
    fence (a ++ X) = fence (a ++ Z) := by
  obtain ⟨l, b, rfl, single, rows⟩ := rows_line rows more
  simp only [append_assoc, cons_append, fence_line_eq single] at short ⊢
  split
  · rename_i opens
    simp only [opens, ↓reduceIte, Option.some.injEq, forall_eq', length_append, length_cons] at short ⊢
    rcases fenceBody_rows ((l.drop (indent l)).takeWhile fun u => some u == (l.drop (indent l)).head?)
      rows with ⟨r, all, _⟩ | through
    · rw [all X, all Z]
    · exfalso
      rw [through X] at short
      obtain ⟨u, member, _⟩ := x.line_ne full
      have := fenceBody_ne ((l.drop (indent l)).takeWhile fun u => some u == (l.drop (indent l)).head?)
        (ne_nil_of_mem member)
      simp only [length_append] at short this
      omega
  · rfl

theorem fenceStep_same (rows : Rows a) (more : a ≠ []) (x : Start X) (full : X ≠ [])
    (short : ∀ s, fenceStep context (a ++ X) = some s → s.size ≤ a.length) :
    fenceStep context (a ++ X) = fenceStep context (a ++ Z) := by
  have := fence_same (Z := Z) rows more x full fun f found =>
    short _ (by unfold fenceStep; rw [found]; rfl)
  unfold fenceStep
  rw [this]

theorem headingStep_same (rows : Rows a) (more : a ≠ []) :
    headingStep (a ++ X) = headingStep (a ++ Z) :=
  one_line rows more fun l x single => by
    simp only [headingStep, heading, headingStart_line 3 (x := x), line_line single, indent_line]

theorem hrStep_same (rows : Rows a) (more : a ≠ []) : hrStep (a ++ X) = hrStep (a ++ Z) :=
  one_line rows more fun l x single => by
    simp only [hrStep, hr_line 3 (x := x), line_line single]

/-! ## HTML -/

/-- The text either ends before the cut, whatever follows, or it has all of `a` and then
something visible from behind the cut. -/
def Settled (f : Text → Option (Text × Text)) (a : Text) : Prop :=
  (∃ r, (∀ t, r = some t → t.1.length ≤ a.length) ∧ ∀ Z, Fresh Z → f (a ++ Z) = r) ∨
    ∃ (name : Text) (g : Text → Text), ∀ Z, Fresh Z →
      f (a ++ Z) = some (a ++ g Z, name) ∧ (Z ≠ [] → visible (g Z) = true)

theorem Decided.settled {f : Text → Option (Text × Text)} {g : Text → Text} {name : Text} {n : Nat}
    (short : n ≤ a.length) (h : Decided g (a.drop n))
    (eq : ∀ Z, f (a ++ Z) = some ((a ++ Z).take n ++ g ((a ++ Z).drop n), name)) : Settled f a := by
  have parts (Z : Text) : (a ++ Z).take n = a.take n ∧ (a ++ Z).drop n = a.drop n ++ Z :=
    ⟨take_append_of_le_length short, drop_append_of_le_length short⟩
  rcases h with ⟨r, size, all⟩ | through
  · refine .inl ⟨some (a.take n ++ r, name), fun t h => ?_, fun Z fresh => ?_⟩
    · cases h
      simp only [length_append, length_take, length_drop] at size ⊢; omega
    · rw [eq, (parts Z).1, (parts Z).2, all Z fresh]
  · refine .inr ⟨name, g, fun Z fresh => ⟨?_, (through Z fresh).2⟩⟩
    rw [eq, (parts Z).1, (parts Z).2, (through Z fresh).1, ← append_assoc, take_append_drop]

theorem next_settled {a : Text} (rows : Rows a) (more : a ≠ []) : Decided toNextBlock a := by
  obtain ⟨r, size, all⟩ := toNextBlock_rows rows more
  exact .inl ⟨r, size, all⟩

theorem blockTagLength_line (l : Text) : ∃ n, n ≤ l.length + 1 ∧
    ∀ x, blockTagLength (l ++ 10 :: x) = n := by
  have inner (slash : Nat) (fits : slash ≤ l.length) : ∃ n, n ≤ l.length + 1 ∧ ∀ x,
      (slash + (((l ++ 10 :: x).drop slash).takeWhile alphanumeric).length +
        match (l ++ 10 :: x).drop (slash + (((l ++ 10 :: x).drop slash).takeWhile alphanumeric).length) with
        | u :: after => if u == 47 then 2
            else if spaceTab u then 1 + (after.takeWhile spaceTab).length else 1
        | [] => 0) = n := by
    have short : slash + ((l.drop slash).takeWhile alphanumeric).length ≤ l.length := by
      have := (takeWhile_sublist (l := l.drop slash) alphanumeric).length_le
      rw [length_drop] at this; omega
    have size : (l.drop (slash + ((l.drop slash).takeWhile alphanumeric).length)).length =
        l.length - (slash + ((l.drop slash).takeWhile alphanumeric).length) := length_drop
    simp only [drop_line fits, takeWhile_line (p := alphanumeric) (by decide), drop_line short]
    generalize slash + ((l.drop slash).takeWhile alphanumeric).length = n at short size ⊢
    generalize l.drop n = k at size
    cases k with
    | nil => exact ⟨n + 1, by omega, fun x => rfl⟩
    | cons u k =>
      simp only [cons_append, takeWhile_line (p := spaceTab) (by decide)]
      refine ⟨_, ?_, fun _ => rfl⟩
      have pads : (k.takeWhile spaceTab).length ≤ k.length := (takeWhile_sublist _).length_le
      have bound : ∀ L K pad : Nat, n ≤ L → K + 1 = L - n → pad ≤ K → n + (1 + pad) ≤ L + 1 := by omega
      have two : ∀ L K : Nat, n ≤ L → K + 1 = L - n → n + 2 ≤ L + 1 := by omega
      split
      · exact two _ _ short size
      · split
        · exact bound _ _ _ short size pads
        · exact Nat.add_le_add_right short 1
  unfold blockTagLength
  simp only [head_line (u := 47) (by decide)]
  by_cases slash : l.head? = some 47
  · simp only [slash, beq_self_eq_true, ↓reduceIte]
    exact inner 1 (by cases l <;> simp at slash ⊢)
  · simp only [beq_eq_false_iff_ne.mpr slash, Bool.false_eq_true, ↓reduceIte]
    exact inner 0 (Nat.zero_le _)

theorem prefix_length {mark l : Text} (h : mark.isPrefixOf l = true) : mark.length ≤ l.length :=
  (isPrefixOf_iff_prefix.mp h).length_le

theorem htmlAfter_settled (rows : Rows a) (more : a ≠ []) : Settled htmlAfter a := by
  obtain ⟨l, b, rfl, single, rest'⟩ := rows_line rows more
  have from' {n : Nat} (short : n ≤ l.length + 1) : Rows ((l ++ 10 :: b).drop n) := by
    by_cases inside : n ≤ l.length
    · rw [drop_line inside]; exact .cons (notMem_drop single) rest'
    · obtain rfl : n = l.length + 1 := by omega
      simpa using rest'
  have size {n : Nat} (short : n ≤ l.length + 1) : n ≤ (l ++ 10 :: b).length := by
    simp only [length_append, length_cons]; omega
  have inside {n : Nat} (short : n ≤ l.length) : (l ++ 10 :: b).drop n ≠ [] := by
    rw [drop_line short]; simp
  have start (Z : Text) : l ++ 10 :: b ++ Z = l ++ 10 :: (b ++ Z) := by simp
  by_cases c1 : rawTag true l = true
  · refine Decided.settled (n := (l.takeWhile letter).length + 1) (g := htmlBody rawCloser)
      (name := l.takeWhile letter) (size ?_) (htmlBody_rows raw_closer (from' ?_)) fun Z => ?_
    · have := (takeWhile_sublist (l := l) letter).length_le; omega
    · have := (takeWhile_sublist (l := l) letter).length_le; omega
    · simp only [start, htmlAfter, rawTag_line, c1, ↓reduceIte, takeWhile_line (p := letter) (by decide)]
  by_cases c2 : (units "!-->").isPrefixOf l = true
  · have := prefix_length c2
    rw [show (units "!-->").length = 4 by decide] at this
    refine Decided.settled (n := 4) (g := toNextBlock) (name := []) (size (Nat.le_succ_of_le this))
      (next_settled (from' (Nat.le_succ_of_le this)) (inside this)) fun Z => ?_
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      ↓reduceIte, Bool.false_eq_true]
  by_cases c3 : (units "!--->").isPrefixOf l = true
  · have := prefix_length c3
    rw [show (units "!--->").length = 5 by decide] at this
    refine Decided.settled (n := 5) (g := toNextBlock) (name := []) (size (Nat.le_succ_of_le this))
      (next_settled (from' (Nat.le_succ_of_le this)) (inside this)) fun Z => ?_
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3, ↓reduceIte, Bool.false_eq_true]
  by_cases c4 : (units "!--").isPrefixOf l = true
  · have := prefix_length c4
    rw [show (units "!--").length = 3 by decide] at this
    refine Decided.settled (n := 3) (g := htmlBody (literal (units "-->"))) (name := [])
      (size (Nat.le_succ_of_le this)) (htmlBody_rows (literal_closer (by decide) (by decide))
        (from' (Nat.le_succ_of_le this))) fun Z => ?_
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3,
      isPrefixOf_line (mark := units "!--") (by decide), c4, ↓reduceIte, Bool.false_eq_true]
  by_cases c5 : (l.head? == some 63) = true
  · refine Decided.settled (n := 0) (g := htmlBody (literal (units "?>"))) (name := [])
      (size (Nat.zero_le _)) (htmlBody_rows (literal_closer (by decide) (by decide))
        (from' (Nat.zero_le _))) fun Z => ?_
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3,
      isPrefixOf_line (mark := units "!--") (by decide), c4, head_line (u := 63) (by decide), c5,
      ↓reduceIte, Bool.false_eq_true]
  by_cases c6 : declaration l = true
  · have : 2 ≤ l.length := by
      match l with
      | [] | [_] => simp [declaration] at c6
      | _ :: _ :: _ => simp
    refine Decided.settled (n := 2) (g := htmlBody (literal (units ">"))) (name := [])
      (size (Nat.le_succ_of_le this)) (htmlBody_rows (literal_closer (by decide) (by decide))
        (from' (Nat.le_succ_of_le this))) fun Z => ?_
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3,
      isPrefixOf_line (mark := units "!--") (by decide), c4, head_line (u := 63) (by decide), c5,
      declaration_line, c6, ↓reduceIte, Bool.false_eq_true]
  by_cases c7 : cdata true l = true
  · have : 8 ≤ l.length := by
      have := prefix_length (by simpa [cdata] using c7)
      rw [show (units "![cdata[").length = 8 by decide] at this
      simpa using this
    refine Decided.settled (n := 8) (g := htmlBody (literal (units "]]>"))) (name := [])
      (size (Nat.le_succ_of_le this)) (htmlBody_rows (literal_closer (by decide) (by decide))
        (from' (Nat.le_succ_of_le this))) fun Z => ?_
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3,
      isPrefixOf_line (mark := units "!--") (by decide), c4, head_line (u := 63) (by decide), c5,
      declaration_line, c6, cdata_line, c7, ↓reduceIte, Bool.false_eq_true]
  by_cases c8 : blockTag true true l = true
  · obtain ⟨n, short, all⟩ := blockTagLength_line l
    refine Decided.settled (n := n) (g := htmlGap) (name := []) (size short)
      (htmlGap_rows (from' short)) fun Z => ?_
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3,
      isPrefixOf_line (mark := units "!--") (by decide), c4, head_line (u := 63) (by decide), c5,
      declaration_line, c6, cdata_line, c7, blockTag_line, c8, all, ↓reduceIte, Bool.false_eq_true]
  by_cases c9 : tagLine l = true
  · refine Decided.settled (n := l.length) (g := htmlGap) (name := []) (size (Nat.le_succ _))
      (htmlGap_rows (from' (Nat.le_succ _))) fun Z => ?_
    have : (l ++ 10 :: (b ++ Z)).length - (10 :: (b ++ Z)).length = l.length := by simp
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3,
      isPrefixOf_line (mark := units "!--") (by decide), c4, head_line (u := 63) (by decide), c5,
      declaration_line, c6, cdata_line, c7, blockTag_line, c8, tagLine_line, c9, rest_line single, this,
      ↓reduceIte, Bool.false_eq_true]
  · refine .inl ⟨none, fun _ h => by contradiction, fun Z _ => ?_⟩
    simp only [start, htmlAfter, rawTag_line, c1, isPrefixOf_line (mark := units "!-->") (by decide), c2,
      isPrefixOf_line (mark := units "!--->") (by decide), c3,
      isPrefixOf_line (mark := units "!--") (by decide), c4, head_line (u := 63) (by decide), c5,
      declaration_line, c6, cdata_line, c7, blockTag_line, c8, tagLine_line, c9,
      ↓reduceIte, Bool.false_eq_true]

theorem trimBlankLines_past {s : Text} (h : visible s = true) (a : Text) :
    a.length < (trimBlankLines (a ++ s)).length := by
  obtain ⟨b, u, c, rfl, hit⟩ := visible_split h
  have := (trimBlankLines_keeps (a := a ++ b) (b := c) hit).length_le
  simp only [append_assoc, length_append, length_cons, length_nil] at this ⊢
  omega

theorem htmlStep_same (rows : Rows a) (more : a ≠ []) (x : Start X) (full : X ≠ []) (z : Start Z)
    (short : ∀ s, htmlStep last (a ++ X) = some s → s.size ≤ a.length) :
    htmlStep last (a ++ X) = htmlStep last (a ++ Z) := by
  have first : htmlStart 3 true true (a ++ X) = htmlStart 3 true true (a ++ Z) :=
    one_line rows more fun l x _ => htmlStart_line ..
  obtain ⟨l, b, eq, single, rest'⟩ := rows_line rows more
  have pads (Y : Text) : indent (a ++ Y) = indent l := by
    rw [eq, append_assoc, cons_append, indent_line]
  have head (Y : Text) : ((a ++ Y).drop (indent l)).head? = some ((l.drop (indent l)).head?.getD 10) := by
    rw [eq, append_assoc, cons_append, drop_line (indent_le l), head?_line]
  by_cases opens : indent l ≤ 3 ∧ (l.drop (indent l)).head?.getD 10 = 60
  · obtain ⟨near, lt⟩ := opens
    have inside : indent l + 1 ≤ l.length := by
      have := indent_le l
      cases h : l.drop (indent l) with
      | nil => rw [h] at lt; simp at lt
      | cons u t =>
        have := congrArg length h
        simp only [length_drop, length_cons] at this
        omega
    have size : indent l + 1 ≤ a.length := by rw [eq]; simp; omega
    have body : a.drop (indent l + 1) = l.drop (indent l + 1) ++ 10 :: b := by rw [eq, drop_line inside]
    have from' (Y : Text) : html (a ++ Y) = (htmlAfter (a.drop (indent l + 1) ++ Y)).map
        fun (body, name) => (a.take (indent l + 1) ++ body, name) := by
      unfold html
      simp only [pads, head, lt, near, decide_true, beq_self_eq_true, Bool.and_self, ↓reduceIte,
        take_append_of_le_length size, drop_append_of_le_length size]
    have settled := htmlAfter_settled (a := a.drop (indent l + 1))
      (by rw [body]; exact .cons (notMem_drop single) rest') (by rw [body]; simp)
    rcases settled with ⟨r, _, all⟩ | ⟨name, g, through⟩
    · have same : html (a ++ X) = html (a ++ Z) := by
        rw [from', from', all X x.fresh, all Z z.fresh]
      unfold htmlStep
      rw [same, first]
    · obtain ⟨taken, seen⟩ := through X x.fresh
      have taken : html (a ++ X) = some (a ++ g X, name) := by
        rw [from', taken]
        simp [← append_assoc, take_append_drop]
      have passed : html (a ++ Z) = some (a ++ g Z, name) := by
        rw [from', (through Z z.fresh).1]
        simp [← append_assoc, take_append_drop]
      unfold htmlStep at short ⊢
      rw [taken] at short ⊢
      rw [passed, ← first]
      simp only [Option.bind_some] at short ⊢
      split
      · rfl
      · rename_i no
        exfalso
        rw [ite_eq_right no] at short
        have fits : (trimBlankLines (a ++ g X)).length ≤ a.length := short _ rfl
        exact Nat.not_le_of_lt (trimBlankLines_past (seen full) a) fits
  · have none (Y : Text) : html (a ++ Y) = none := by
      unfold html
      simp only [pads, head]
      refine ite_eq_right fun h => opens ?_
      simpa using h
    unfold htmlStep
    rw [none, none]
    rfl

/-! ## Tables -/

theorem tableAt_eq (plain : context.column = none) (s : Text) :
    tableAt context s = (tableHeader s).bind tableColumns := by
  unfold tableAt
  congr 1
  funext header
  simp [Context.isLazy, plain]

theorem tableHeader_two {l m x y : Text} (one : 10 ∉ l) (two : 10 ∉ m) :
    tableHeader (l ++ 10 :: (m ++ 10 :: x)) = tableHeader (l ++ 10 :: (m ++ 10 :: y)) := by
  simp only [tableHeader, line_line one, next_line one, line_line two, rest_line one, isEmpty_cons]

theorem tableHeader_none {l x : Text} (one : 10 ∉ l) (no : delimited x = false) :
    tableHeader (l ++ 10 :: x) = none := by
  have := tableHeader_line (x := x) one
  rw [no, Bool.and_false] at this
  simpa using this

/-- The two lines at the start of a table. -/
theorem Halts.header {l b : Text} (one : 10 ∉ l) (halts : Halts prose X Z b) :
    tableHeader (l ++ 10 :: (b ++ X)) = tableHeader (l ++ 10 :: (b ++ Z)) := by
  cases halts with
  | cut x z => rw [nil_append, nil_append, tableHeader_none one x.second, tableHeader_none one z.second]
  | wall single | other _ single | more single => simpa using tableHeader_two one single

theorem trimEnd_past {p : UInt16 → Bool} {s b : Text} {u : UInt16} (member : u ∈ b) (keep : p u = false) :
    s.length < (trimEnd p (s ++ b)).length := by
  obtain ⟨c, d, rfl⟩ := append_of_mem member
  have := (trimEnd_keeps (a := s ++ c) (b := d) keep).length_le
  simp only [append_assoc, length_append, length_cons, length_nil] at this ⊢
  omega

/-- A table takes its first two lines. So it has both before the cut. -/
theorem table_lines (rows : Rows a) (more : a ≠ []) (x : Start X) (full : X ≠ []) {s : Step}
    (h : tableStep context (a ++ X) = some s) (short : s.size ≤ a.length) :
    ∃ l m b, a = l ++ 10 :: (m ++ 10 :: b) ∧ 10 ∉ l ∧ 10 ∉ m ∧ Rows b := by
  obtain ⟨l, b, rfl, one, rows⟩ := rows_line rows more
  cases rows with
  | @cons m b two later => exact ⟨l, m, b, rfl, one, two, later⟩
  | nil =>
    exfalso
    unfold tableStep at h
    simp only [Option.map_eq_some_iff] at h
    obtain ⟨_, _, rfl⟩ := h
    obtain ⟨u, member, hit⟩ := x.line_ne full
    have lf : (u == 10) = false := by
      cases h : u == 10 with
      | false => rfl
      | true => rw [show u = 10 by simpa using h] at hit; simp [blankUnit] at hit
    have size : l.length + 1 < (trimEnd (· == 10) ((l ++ [10]) ++ (line X ++
        ((rest X).take 1 ++ tableRows (next X))))).length := by
      have := trimEnd_past (p := (· == 10)) (s := l ++ [10]) (b := line X ++
        ((rest X).take 1 ++ tableRows (next X))) (mem_append_left _ member) lf
      simpa using this
    simp only [append_assoc, cons_append, nil_append, line_line one, next_line one, single, length_append,
      length_cons, length_nil] at short size
    omega

theorem tableStep_same (plain : context.column = none) (rows : Rows a) (more : a ≠ [])
    (x : Start X) (full : X ≠ []) {s : Step}
    (h : tableStep context (a ++ X) = some s) (short : s.size ≤ a.length)
    (body : ∀ l m b, a = l ++ 10 :: (m ++ 10 :: b) → 10 ∉ l → 10 ∉ m →
      tableRows (b ++ X) = tableRows (b ++ Z)) :
    tableStep context (a ++ Z) = some s := by
  obtain ⟨l, m, b, rfl, one, two, _⟩ := table_lines rows more x full h short
  rw [← h]
  unfold tableStep
  simp only [append_assoc, cons_append, tableAt_eq plain, next_line one, next_line two, line_line one,
    line_line two, rest_line two, take_succ_cons, take_zero, body l m b rfl one two,
    tableHeader_two one two (x := b ++ X) (y := b ++ Z)]

/-! ## Headings with an underline -/

/-- Whether a heading can start here depends only on its first line. -/
theorem setext_line_eq {l : Text} (afterDef : Bool) (single : 10 ∉ l) : ∃ stop : Bool, ∀ y,
    setext afterDef (l ++ 10 :: y) =
      if stop then none else (setextLines (10 :: y)).map fun (text, last) => (l ++ text, last) := by
  have item (y : Text) : within 3 (fun s => bullet s != 0 && (s.drop (bullet s)).head? == some 32)
      (l ++ 10 :: y) = within 3 (fun s => bullet s != 0 && (s.drop (bullet s)).head? == some 32)
      (l ++ [10]) := within_line fun l y => by
    simp only [bullet_line, drop_line (bullet_le l), head_line (u := 32) (by decide)]
  refine ⟨(if afterDef then listInterrupts (l ++ [10]) else within 3 (fun s =>
      bullet s != 0 && (s.drop (bullet s)).head? == some 32) (l ++ [10]) || codeStart (l ++ [10])) ||
    fenceStart 3 (l ++ [10]) || quoteStart 3 (l ++ [10]) || headingStart 3 (l ++ [10]) ||
    htmlStart 3 false false (l ++ [10]) || l.isEmpty, fun y => ?_⟩
  unfold setext
  simp only [item y, listInterrupts_line (x := y), codeStart_line (x := y), fenceStart_line (x := y),
    quoteStart_line (x := y), headingStart_line (x := y), htmlStart_line (x := y), line_line single,
    rest_line single]

theorem tableInside_eq (plain : context.column = none) (n : Nat) (text x z : Text) :
    tableInside context n text x = tableInside context n text z := by
  induction n generalizing text x z with
  | zero => rfl
  | succ n ih =>
    unfold tableInside
    simp only [Context.isLazy, plain, Option.any_none, Bool.false_eq_true, ↓reduceIte, ih _ (next x) (next z)]

theorem setextStep_same (plain : context.column = none)
    (same : ∀ afterDef, setext afterDef (a ++ X) = setext afterDef (a ++ Z)) :
    setextStep context last (a ++ X) = setextStep context last (a ++ Z) := by
  unfold setextStep
  simp only [same, tableInside_eq plain _ _ (a ++ X) (a ++ Z)]

theorem underline_ne {l : Text} (h : underline l = true) : l ≠ [] := by
  rintro rfl
  simp [underline, within] at h

theorem setextLines_last {s text last : Text} (h : setextLines s = some (text, last)) :
    underline last = true := by
  fun_induction setextLines s generalizing text last with
  | case1 => contradiction
  | case2 u after hit => cases h; exact hit
  | case3 => contradiction
  | case4 u after _ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    exact ih found

/-- The underline is before the cut. Then the heading is the same. -/
theorem setextStep_inside (plain : context.column = none) (rows : Rows a) (more : a ≠ []) {s : Step}
    (h : setextStep context last (a ++ X) = some s) (short : s.size ≤ a.length) :
    setextStep context last (a ++ Z) = some s := by
  obtain ⟨l, b, rfl, single, rows⟩ := rows_line rows more
  have same : setext (last.any (·.isDefinition)) (l ++ 10 :: b ++ X) =
      setext (last.any (·.isDefinition)) (l ++ 10 :: b ++ Z) := by
    unfold setextStep at h
    simp only [Option.bind_eq_some_iff] at h
    obtain ⟨⟨text, below⟩, found, h⟩ := h
    have size : text.length + 1 + below.length ≤ l.length + 1 + b.length := by
      dsimp only at h
      split at h
      · contradiction
      · cases h
        have short : (text ++ 10 :: below).length ≤ (l ++ 10 :: b).length := short
        simp only [length_append, length_cons] at short; omega
    obtain ⟨stop, all⟩ := setext_line_eq (last.any (·.isDefinition)) single
    rw [append_assoc, cons_append, all] at found
    rw [append_assoc, cons_append, append_assoc, cons_append, all, all]
    cases stop with
    | true => rfl
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte] at found ⊢
      rcases setextLines_rows rows with ⟨r, all, _⟩ | through
      · rw [all X, all Z]
      · exfalso
        rw [through X] at found
        simp only [Option.map_map, Option.map_eq_some_iff, Function.comp, Prod.mk.injEq] at found
        obtain ⟨⟨t, last⟩, hit, rfl, rfl⟩ := found
        have := length_pos_iff.mpr (underline_ne (setextLines_last hit))
        simp only [length_append, length_dropLast, length_cons] at size
        omega
  rw [← h]
  unfold setextStep
  simp only [same, tableInside_eq plain _ _ (l ++ 10 :: b ++ X) (l ++ 10 :: b ++ Z)]

/-- Nothing behind the cut can become a part of the heading. -/
theorem Halts.setextStep {l b : Text} (plain : context.column = none) (single : 10 ∉ l)
    (halts : Halts prose X Z b) :
    setextStep context last (l ++ 10 :: (b ++ X)) = setextStep context last (l ++ 10 :: (b ++ Z)) := by
  have same (afterDef : Bool) : setext afterDef (l ++ 10 :: (b ++ X)) =
      setext afterDef (l ++ 10 :: (b ++ Z)) := by
    obtain ⟨stop, all⟩ := setext_line_eq afterDef single
    rw [all, all, halts.setextLines]
  unfold Marked.setextStep
  simp only [same, tableInside_eq plain _ _ (l ++ 10 :: (b ++ X)) (l ++ 10 :: (b ++ Z))]

/-! ## Paragraphs and text -/

theorem Halts.paragraph {l b : Text} (single : 10 ∉ l) (halts : Halts prose X Z b) :
    paragraphStep context last (l ++ 10 :: (b ++ X)) =
      paragraphStep context last (l ++ 10 :: (b ++ Z)) := by
  have same : Marked.paragraph false (tableHeader (l ++ 10 :: (b ++ X))).isNone (l ++ 10 :: (b ++ X)) =
      Marked.paragraph false (tableHeader (l ++ 10 :: (b ++ Z))).isNone (l ++ 10 :: (b ++ Z)) := by
    rw [halts.header single]
    obtain ⟨m, c, _, _, x, z⟩ := halts.moreLines false (tableHeader (l ++ 10 :: (b ++ Z))).isNone
    unfold Marked.paragraph
    rw [line_line single, line_line single, rest_line single, rest_line single, x, z]
  unfold paragraphStep
  rw [same]

theorem last_row {s p m : Text} (single : 10 ∉ m) (last : p.getLast? = some 10) :
    ((p ++ m).reverse.dropWhile (· != 10)).length - 1 + 1 = p.length ∧
      (p ++ m ++ s).drop p.length = m ++ s := by
  have more : p ≠ [] := by rintro rfl; simp at last
  constructor
  · rw [reverse_append, dropWhile_append_of_pos]
    · have : p.reverse.dropWhile (· != 10) = p.reverse := by
        obtain ⟨q, rfl⟩ := getLast?_eq_some_iff.mp last
        simp
      rw [this, length_reverse]
      have := length_pos_iff.mpr more
      omega
    · intro u member
      simp only [bne_iff_ne]
      rintro rfl
      exact single (mem_reverse.mp member)
  · rw [append_assoc, drop_left]

theorem Halts.textStep {l b : Text} (plain : context.column = none) (single : 10 ∉ l)
    (halts : Halts prose X Z b) :
    textStep context last (l ++ 10 :: (b ++ X)) = textStep context last (l ++ 10 :: (b ++ Z)) := by
  have lazy (s : Text) : context.isLazy s = false := by simp [Context.isLazy, plain]
  unfold Marked.textStep
  simp only [line_line single, rest_line single, lazy]
  rcases halts.indented with ⟨x, z⟩ | ⟨p, m, c, rfl, one, rows, later, x, z⟩
  · simp only [x, z, isEmpty_nil, Bool.not_true, Bool.false_and]
  · have last' : (l ++ 10 :: p).getLast? = some 10 := by
      rcases rows_iff.mp rows with rfl | h
      · simp
      · rw [show l ++ 10 :: p = (l ++ [10]) ++ p by simp,
          last_append _ (by rintro rfl; simp at h)]
        exact h
    have below (Y : Text) : (l ++ 10 :: (p ++ (m ++ 10 :: c) ++ Y)).drop
        (((l ++ 10 :: (p ++ m)).reverse.dropWhile (· != 10)).length - 1 + 1) = m ++ 10 :: (c ++ Y) := by
      obtain ⟨size, drop⟩ := last_row (s := 10 :: (c ++ Y)) one last'
      simp only [append_assoc, cons_append] at size drop ⊢
      rw [size, drop]
    simp only [x, z, below, tableAt_eq plain, later.header one]

end

end Incremental.Marked
