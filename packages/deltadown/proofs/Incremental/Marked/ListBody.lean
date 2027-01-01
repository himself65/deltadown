import Incremental.Marked.ListRows
import Incremental.Marked.ProseLaws

/-!
# One item

The stream reads the inside of the last item as a text of its own. Here the model does the same:
an item whose lines have the indentation of its text takes all of them, and its text is the
projection of the source.
-/
namespace Incremental.Marked
open List

/-! ## Lines of an item -/

theorem expandTabs_same {column : Nat} {l : Text} (tab : 9 ∉ l) : expandTabs column l = l := by
  induction l generalizing column with
  | nil => rfl
  | cons u l ih =>
    simp only [mem_cons, not_or] at tab
    have : (u == 9) = false := by simpa using Ne.symm tab.1
    rw [expandTabs, this, ih tab.2]
    rfl

theorem expandIndent_same {column : Nat} {l : Text} (tab : 9 ∉ l) : expandIndent column l = l := by
  unfold expandIndent
  dsimp only
  have pre := takeWhile_prefix (l := l) spaceTab
  rw [expandTabs_same fun member => tab (pre.subset member)]
  generalize l.takeWhile spaceTab = pad at pre
  obtain ⟨t, rfl⟩ := pre
  rw [drop_left]

theorem blank_padding {l : Text} (tab : 9 ∉ l) (h : blank l = true) : l = spaces l.length := by
  refine eq_replicate_iff.mpr ⟨rfl, fun u member => ?_⟩
  have := all_eq_true.mp h u member
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
  rcases this with rfl | rfl
  · rfl
  · exact absurd member tab

theorem indent_padding (n : Nat) : indent (spaces n) = n := by
  unfold indent spaces
  rw [takeWhile_all (by simp)]
  simp

theorem stops_spaces (shape : Shape) (n : Nat) : shape.stops (spaces n) = false := by
  have no {test : Text → Bool} (h : test [] = false) : within shape.most test (spaces n) = false := by
    unfold within
    rw [indent_padding]
    simp [spaces, h]
  unfold Shape.stops listStart quoteStart fenceStart headingStart htmlStart hr
  rw [no (by decide), no (by decide), no (by decide), no (by decide), no (by decide), no (by decide)]
  rfl

/-- A line with the indentation of the text goes into the item. So does a blank one. -/
theorem next_deep {shape : Shape} {opens : Option (Nat → Int) → Text → Bool} {ahead : Nat} {s : Loop}
    {l : Text} (tab : 9 ∉ l) (width : 0 < shape.width) (deep : blank l = true ∨ shape.width ≤ indent l) :
    Loop.next shape opens ahead s l = ({ s with
      contents := s.contents ++ 10 :: l.drop shape.width, isLazy := false
      blank := Marked.blank l, line := l.drop shape.width }, true) := by
  have on : shape.stops l = false := by
    cases h : blank l with
    | true => rw [blank_padding tab h]; exact stops_spaces ..
    | false =>
      have := deep.resolve_left (by simp [h])
      exact stops_far (by unfold Shape.most; omega)
  have take : (decide (shape.width ≤ search l) || blank l) = true := by
    cases h : blank l with
    | true => simp
    | false =>
      have deep := deep.resolve_left (by simp [h])
      have other : indent l ≠ l.length := by
        intro all
        have := (takeWhile_prefix (l := l) (· == 32)).eq_of_length all
        have : blank l = true := by
          refine all_eq_true.mpr fun u member => ?_
          rw [← this] at member
          have := all_eq_true.mp all_takeWhile u member
          simp only [beq_iff_eq] at this
          subst this; decide
        rw [h] at this; contradiction
      unfold search
      simp [other, deep]
  unfold Loop.next
  rw [on, expandIndent_same tab]
  dsimp only
  rw [take]
  rfl

/-! ## The projection line by line -/

theorem drop_pad (p : UInt16 → Bool) (l : Text) : l.drop (l.takeWhile p).length = l.dropWhile p := by
  have whole := takeWhile_append_dropWhile (p := p) (l := l)
  generalize l.takeWhile p = a at whole
  generalize l.dropWhile p = b at whole
  subst whole
  exact drop_left

/-- The line is blank, or it has the indentation of the item. -/
def Deep (width : Nat) (l : Text) : Prop := blank l = true ∨ width ≤ indent l

theorem project_all (width : Nat) {l : Text} (single : 10 ∉ l) (x : Text) :
    ItemBody.project width 0 (l ++ x) = (ItemBody.project width 0 x).map (l ++ ·) := by
  induction l with
  | nil => simp
  | cons u l ih =>
    simp only [mem_cons, not_or] at single
    rw [cons_append, ItemBody.project_unit _ _ _ (Ne.symm single.1), ih single.2, Option.map_map]
    rfl

/-- Each line loses its indentation. -/
theorem project_row {width : Nat} {l x t : Text} (single : 10 ∉ l)
    (h : ItemBody.project width width (l ++ x) = some t) :
    Deep width l ∧ ∃ need t', ItemBody.project width need x = some t' ∧ t = l.drop width ++ t' := by
  have pad : l = spaces (indent l) ++ l.drop (indent l) := by
    have : l.take (indent l) = spaces (indent l) := by
      unfold spaces indent
      rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
      exact eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp all_takeWhile w member⟩
    conv => lhs; rw [← take_append_drop (indent l) l, this]
  by_cases deep : width ≤ indent l
  · refine ⟨.inr deep, 0, ?_⟩
    have split : l = spaces width ++ l.drop width := by
      have : l.take width = spaces width := by
        rw [pad, take_append_of_le_length (by simpa [spaces] using deep)]
        unfold spaces
        rw [take_replicate, Nat.min_eq_left deep]
      conv => lhs; rw [← take_append_drop width l, this]
    rw [split, append_assoc] at h
    unfold spaces at h
    rw [ItemBody.strip_indent _ _ _ _ (Nat.le_refl _), Nat.sub_self,
      project_all _ fun member => single ((drop_sublist _ _).subset member)] at h
    obtain ⟨t', read, rfl⟩ := Option.map_eq_some_iff.mp h
    exact ⟨t', read, rfl⟩
  · cases eq : l.drop (indent l) with
    | nil =>
      rw [eq, append_nil] at pad
      generalize indent l = k at pad deep
      subst pad
      refine ⟨.inl (by simp [blank, spaces, spaceTab, HtmlGap.horizontal]), width - k, ?_⟩
      unfold spaces at h ⊢
      rw [ItemBody.strip_indent _ _ _ _ (by omega)] at h
      exact ⟨t, h, by rw [drop_replicate, Nat.sub_eq_zero_of_le (by omega)]; rfl⟩
    | cons u r =>
      rw [eq] at pad
      have other : u ≠ 32 := by
        have first := head?_dropWhile_not (· == 32) l
        rw [← drop_pad] at first
        unfold indent at eq
        rw [eq] at first
        simpa using first
      have lf : u ≠ 10 := by
        rintro rfl; exact single (by rw [pad]; simp)
      rw [pad, append_assoc, cons_append] at h
      unfold spaces at h
      rw [ItemBody.short_line _ _ _ (by omega) _ other, ite_eq_right lf] at h
      contradiction

/-- All lines go into the item, and its text is the projection. A final LF is not in the text. -/
theorem scan_deep {shape : Shape} {opens : Option (Nat → Int) → Text → Bool} {ahead : Nat}
    (width : 0 < shape.width) {more t : Text} (full : more ≠ []) (tab : 9 ∉ more)
    (h : ItemBody.project shape.width shape.width more = some t) (s : Loop) :
    ∃ s' e, scanLines (Loop.next shape opens ahead) s more = (s', []) ∧ (e = [] ∨ e = [10]) ∧
      s'.contents ++ e = s.contents ++ 10 :: t ∧ s'.rows = s.rows ∧ s'.ended = s.ended := by
  generalize size : more.length = n
  induction n using Nat.strongRecOn generalizing more t s with
  | ind n ih =>
    have single := line_single more
    have whole := line_rest more
    have tabs : 9 ∉ line more := fun member => tab ((line_prefix more).subset member)
    rcases rest_cases more with last | ⟨x, eq⟩
    · rw [last, append_nil] at whole
      rw [whole] at single tabs
      obtain ⟨deep, need, t', read, rfl⟩ := project_row (x := []) single (by rwa [append_nil])
      obtain rfl : t' = [] := by simpa [ItemBody.project] using read.symm
      have taken := next_deep (opens := opens) (ahead := ahead) (s := s) tabs width deep
      rw [scanLines, ite_eq_right full, whole, taken, last]
      exact ⟨_, [], rfl, .inl rfl, by simp, rfl, rfl⟩
    · rw [eq] at whole
      generalize line more = l at single whole tabs
      subst whole
      obtain ⟨deep, need, _, found, rfl⟩ := project_row single h
      rw [ItemBody.project_lf] at found
      obtain ⟨t', read, rfl⟩ := Option.map_eq_some_iff.mp found
      have taken := next_deep (opens := opens) (ahead := ahead) (s := s) tabs width deep
      rw [scanLines_cons _ _ single, taken]
      dsimp only
      rw [ite_eq_left rfl]
      by_cases more : x = []
      · subst more
        obtain rfl : t' = [] := by simpa [ItemBody.project] using read.symm
        rw [scanLines, ite_eq_left rfl]
        exact ⟨_, [10], rfl, .inr rfl, by simp, rfl, rfl⟩
      · obtain ⟨s', e, scan, final, contents, rows, ended⟩ := ih x.length (by simp at size; omega) more
          (fun member => tab (by simp [member])) read _ rfl
        exact ⟨s', e, scan, final, by rw [contents]; simp, rows, ended⟩

/-! ## The line with the marker -/

/-- The parts of a marker. -/
theorem marker_parts {mark : Text} (h : Lists.marker mark = true) :
    ∃ i label k, mark = spaces i ++ (label ++ spaces k) ∧ i ≤ 3 ∧ Label label ∧ 1 ≤ k ∧ k ≤ 4 := by
  unfold Lists.marker at h
  dsimp only at h
  have pad : mark = spaces (indent mark) ++ mark.dropWhile (· == 32) := by
    rw [← drop_pad, show (mark.takeWhile (· == 32)).length = indent mark from rfl]
    have : mark.take (indent mark) = spaces (indent mark) := by
      unfold spaces indent
      rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
      exact eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp all_takeWhile w member⟩
    conv => lhs; rw [← take_append_drop (indent mark) mark, this]
  generalize mark.dropWhile (· == 32) = line at h pad
  have digits := takeWhile_append_dropWhile (p := BlockCuts.digit) (l := line)
  have all : ∀ d ∈ line.takeWhile BlockCuts.digit, digit d = true := all_eq_true.mp all_takeWhile
  generalize line.takeWhile BlockCuts.digit = ds at h digits all
  generalize line.dropWhile BlockCuts.digit = body at h digits
  cases body with
  | nil => simp at h
  | cons u after =>
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    obtain ⟨near, ⟨label, size⟩, white⟩ := h
    have white : after = spaces after.length :=
      eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp white w member⟩
    refine ⟨indent mark, ds ++ [u], after.length, ?_, near, ?_, size.1, size.2⟩
    · conv => lhs; rw [pad, ← digits, white]
      simp
    · cases ds with
      | nil => exact .inl ⟨u, rfl, by simpa using label⟩
      | cons d ds =>
        simp only [isEmpty_cons, Bool.false_eq_true, ↓reduceIte, Bool.and_eq_true, decide_eq_true_eq] at label
        exact .inr ⟨d :: ds, u, rfl, label.1, by simp, label.2, all⟩

theorem marker_tab {mark : Text} (h : Lists.marker mark = true) : 9 ∉ mark ∧ 10 ∉ mark := by
  obtain ⟨i, label, k, rfl, _, valid, _⟩ := marker_parts h
  have inside : ∀ u ∈ label, blankUnit u = false := by
    rcases valid with ⟨u, rfl, hit⟩ | ⟨ds, p, rfl, hit, _, _, all⟩
    · simpa using (bullet_visible' hit).1
    · intro u member
      rcases mem_append.mp member with member | member
      · exact (digit_visible (all u member)).1
      · obtain rfl := mem_singleton.mp member
        simp only [BlockCuts.stop, Bool.or_eq_true, beq_iff_eq] at hit
        rcases hit with rfl | rfl <;> decide
  have no (v : UInt16) (white : blankUnit v = true) (other : v ≠ 32) : v ∉ spaces i ++ (label ++ spaces k) := by
    simp only [mem_append, spaces, mem_replicate, not_or]
    refine ⟨fun h => other h.2, fun h => ?_, fun h => other h.2⟩
    rw [inside v h] at white; contradiction
  exact ⟨no 9 (by decide) (by decide), no 10 (by decide) (by decide)⟩

theorem openItem_body (context : Context) {mark t : Text} {u : UInt16} (h : Lists.marker mark = true)
    (seen : blankUnit u = false) (tab : 9 ∉ u :: t) : openItem context 0 (mark ++ u :: t) =
      (⟨mark.length, 0⟩, { contents := u :: t, line := u :: t, blank := false }) := by
  have tabs := (marker_tab h).1
  obtain ⟨i, label, k, rfl, near, valid, some, short⟩ := marker_parts h
  obtain ⟨v, r, first, shown, _⟩ := valid.first
  have lead : spaces i ++ (label ++ spaces k) ++ u :: t = spaces i ++ (label ++ (spaces k ++ u :: t)) := by simp
  have pad : indent (spaces i ++ (label ++ (spaces k ++ u :: t))) = i := by
    rw [first, cons_append]; exact indent_shown shown
  have behind : (spaces i ++ (label ++ (spaces k ++ u :: t))).drop i = label ++ (spaces k ++ u :: t) := by
    rw [first, cons_append]; exact drop_shown
  have after : (spaces i ++ (label ++ (spaces k ++ u :: t))).drop (i + label.length) = spaces k ++ u :: t := by
    rw [← drop_drop, behind, drop_left]
  have inside : 9 ∉ spaces k ++ u :: t := by
    intro member
    rcases mem_append.mp member with member | member
    · exact tabs (by simp [member])
    · exact tab member
  have full : blank (spaces k ++ u :: t) = false := by
    refine all_eq_false.mpr ⟨u, by simp, ?_⟩
    rw [blank_tab seen]; simp
  unfold openItem
  rw [lead, pad, behind, valid.bullet]
  dsimp only
  rw [after, expandIndent_same inside, full, indent_shown seen]
  have four : decide (4 < k) = false := by simpa using short
  have no : (u :: t).contains 9 = false := by simpa using tab
  simp only [Bool.false_or, four, Bool.false_eq_true, ↓reduceIte, drop_shown, no, Bool.and_false]
  simp [spaces, Nat.add_assoc]

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer}

/-- An item takes all of this text, and its own text is the projection. -/
theorem readItem_body (plain : context.column = none) {mark src out : Text} (h : Lists.marker mark = true)
    (tab : 9 ∉ src) (first : src.head?.any (fun u => !BlockCuts.space u) = true)
    (projected : ItemBody.project mark.length 0 src = some out) :
    ∃ text e, readItem lexer context (mark ++ src) = (⟨mark ++ src, text, ⟨mark.length, 0⟩, none⟩, []) ∧
      (e = [] ∨ e = [10]) ∧ text ++ e = out := by
  have some : 0 < mark.length := by
    obtain ⟨i, label, k, rfl, _, _, some, _⟩ := marker_parts h
    simp [spaces]; omega
  have lf := (marker_tab h).2
  have inside : ∀ u ∈ mark, (u != 10) = true := fun u member => by
    simpa using fun h : u = 10 => lf (h ▸ member)
  have line₁ : line (mark ++ src) = mark ++ line src := takeWhile_append_all inside
  have next₁ : next (mark ++ src) = next src := by
    unfold next rest
    rw [dropWhile_append_of_pos inside]
  have tabs : 9 ∉ out := fun member => tab (ItemBody.project_units projected 9 member)
  obtain ⟨u, t, rfl⟩ : ∃ u t, src = u :: t := by
    cases src with
    | nil => simp at first
    | cons u t => exact ⟨u, t, rfl⟩
  have seen : blankUnit u = false := space_shown (by simpa using first)
  have start : line (u :: t) = u :: line t := by
    unfold line
    rw [takeWhile_cons_of_pos (by simpa using fun h : u = 10 => by subst h; simp [blankUnit] at seen)]
  have opened := openItem_body context (t := line t) h seen fun member => tab ((line_prefix (u :: t)).subset (start ▸ member))
  have column : context.columnAt (mark ++ u :: t).length = 0 := by simp [Context.columnAt, plain]
  have whole := line_rest (u :: t)
  generalize hsrc : u :: t = src at *
  suffices scan : ∀ opens, ∃ s e, scanLines (Loop.next ⟨mark.length, 0⟩ opens context.ahead)
      { contents := line src, line := line src, blank := false } (next src) = (s, []) ∧
      (e = [] ∨ e = [10]) ∧ s.contents ++ e = out ∧ s.rows = [] ∧ s.ended = false by
    unfold readItem
    rw [column, line₁, next₁, start, opened]
    dsimp only
    obtain ⟨s, e, eq, final, contents, rows, ended⟩ := scan fun column text => endsInParagraph false
      (lexer.run { context with top := false, column, ahead := context.ahead + 1 } [] text).1
    rw [start] at eq
    rw [Bool.false_and, ite_eq_right (by simp), eq]
    have none : hasTabbedTable s.contents = false := by
      have : s.contents.contains 9 = false := by
        simpa using fun member : 9 ∈ s.contents => tabs (by rw [← contents]; simp [member])
      unfold hasTabbedTable
      rw [this]; rfl
    refine ⟨s.contents, e, ?_, final, contents⟩
    rw [rows, ended, none, length_nil, Nat.sub_zero, take_length]
    rfl
  intro opens
  have single := line_single src
  have parts : ItemBody.project mark.length 0 (line src ++ rest src) = Option.some out := by rw [whole]; exact projected
  rw [project_all _ single] at parts
  obtain ⟨t', read, rfl⟩ := Option.map_eq_some_iff.mp parts
  rcases rest_cases src with last | ⟨x, eq⟩
  · rw [last] at read
    obtain rfl : t' = [] := by simpa [ItemBody.project] using read.symm
    rw [next, last, drop_nil, scanLines, ite_eq_left rfl]
    exact ⟨_, [], rfl, .inl rfl, rfl, rfl, rfl⟩
  · rw [eq, ItemBody.project_lf] at read
    obtain ⟨t', found, rfl⟩ := Option.map_eq_some_iff.mp read
    have behind : next src = x := by rw [next, eq]; rfl
    rw [behind]
    by_cases more : x = []
    · subst more
      obtain rfl : t' = [] := by simpa [ItemBody.project] using found.symm
      rw [scanLines, ite_eq_left rfl]
      exact ⟨_, [10], rfl, .inr rfl, rfl, rfl, rfl⟩
    · obtain ⟨s, e, scan, final, contents, rows, ended⟩ := scan_deep (shape := ⟨mark.length, 0⟩)
        (opens := opens) (ahead := context.ahead) some more
        (fun member => tab (by rw [← whole, eq]; simp [member])) found
        { contents := line src, line := line src, blank := false }
      exact ⟨s, e, scan, final, contents, rows, ended⟩

/-- The item of a body, as its row has it. -/
def bodyItem (mark : Text) (s : ItemBody.State) : Item := ⟨mark ++ s.outer.body, s.text, ⟨mark.length, 0⟩, none⟩

/-- The blank lines behind the body are in the item, and trimming takes them away. -/
theorem readItem_full (plain : context.column = none) {mark src : Text} {s : ItemBody.State}
    (h : Lists.marker mark = true) (tab : 9 ∉ src)
    (first : src.head?.any (fun u => !BlockCuts.space u) = true)
    (full : ItemBody.full mark.length src = some s) :
    ∃ item, readItem lexer context (mark ++ src) = (item, []) ∧ item.trimmed = bodyItem mark s ∧
      (src = s.outer.body → item = bodyItem mark s) := by
  unfold ItemBody.full at full
  obtain ⟨text, projected, rfl⟩ := Option.map_eq_some_iff.mp full
  obtain ⟨more, whole, blanks⟩ := ItemBody.project_cut projected
  obtain ⟨text₀, e, read, final, out⟩ := readItem_body (lexer := lexer) plain h tab first whole
  refine ⟨_, read, ?_⟩
  have restore := ItemBody.restore src
  have blank (u : UInt16) (member : u ∈ (ItemBody.trim src).spaces) : blankUnit u = true := by
    rcases ItemBody.trim_blank u member with rfl | rfl <;> decide
  have full : (ItemBody.trim src).body ≠ [] := by
    intro none
    rw [none, nil_append] at restore
    cases src with
    | nil => simp at first
    | cons u t =>
      have := ItemBody.trim_blank (src := u :: t) u (by rw [restore]; simp)
      rcases this with rfl | rfl <;> simp [BlockCuts.space] at first
  obtain ⟨v, last⟩ : ∃ v, (ItemBody.trim src).body.getLast? = some v :=
    Option.ne_none_iff_exists'.mp (by simpa using full)
  have other := ItemBody.trim_last last
  have seen : blankUnit v = false := by
    have : v ≠ 9 := by
      rintro rfl; exact tab (by rw [← restore]; simp [mem_of_getLast? last])
    simp [blankUnit, other, this]
  have textLast := ItemBody.project_last projected last other.1
  have trimmed : trimEnd blankUnit text₀ = text := by
    have one : trimEnd blankUnit (text₀ ++ e) = trimEnd blankUnit text₀ :=
      trimEnd_all (by rcases final with rfl | rfl <;> simp [blankUnit])
    have two : trimEnd blankUnit (text ++ more) = trimEnd blankUnit text :=
      trimEnd_all fun u member => blank u (blanks u member)
    rw [← one, out, two]
    exact trimEnd_self fun u h => by rw [textLast] at h; cases h; exact seen
  have raw : trimEnd blankUnit (mark ++ src) = mark ++ (ItemBody.trim src).body := by
    conv => lhs; rw [← restore, ← append_assoc]
    rw [trimEnd_all blank]
    refine trimEnd_self fun u h => ?_
    rw [getLast?_append, last] at h
    cases h; exact seen
  constructor
  · unfold Item.trimmed bodyItem
    dsimp only
    rw [raw, trimmed]
  · intro same
    have none : (ItemBody.trim src).spaces = [] := by
      dsimp only at same
      conv at restore => rhs; rw [same]
      simpa using restore
    have nothing : more = [] := eq_nil_iff_forall_not_mem.mpr fun u member => by
      have := blanks u member; rw [none] at this; simp at this
    rw [nothing, append_nil] at out
    have ends : e = [] := by
      rcases final with rfl | rfl
      · rfl
      · rw [← out, getLast?_append] at textLast
        cases textLast; exact absurd seen (by decide)
    rw [ends, append_nil] at out
    unfold bodyItem
    dsimp only at same ⊢
    rw [out, ← same]

/-! ## The text is an item -/

/-- A rule has its mark three times, so two of them are in the text. -/
theorem undecided_rule {text : Text} {u : UInt16} (mark : u = 42 ∨ u = 95 ∨ u = 45)
    (all : ∀ v ∈ line text, v = u ∨ v = 32) (two : 2 ≤ (line text).count u) : Lists.undecided text = true := by
  have marks : ∀ v ∈ (line text).filter (· != 32), v = u := by
    intro v member
    obtain ⟨member, other⟩ := mem_filter.mp member
    exact (all v member).resolve_right (by simpa using other)
  have many : 2 ≤ ((line text).filter (· != 32)).length := by
    have other : (u != 32) = true := by rcases mark with rfl | rfl | rfl <;> decide
    have same : (line text).count u = ((line text).filter (· != 32)).count u :=
      (count_filter (p := (· != 32)) other).symm
    have := count_le_length (a := u) (l := (line text).filter (· != 32))
    omega
  have sets : ((line text).filter (· != 32)).all (fun u => u == 42 || u == 95 || u == 45) = true := by
    refine all_eq_true.mpr fun v member => ?_
    rw [marks v member]
    rcases mark with rfl | rfl | rfl <;> decide
  unfold line at sets many
  unfold Lists.undecided
  dsimp only
  rw [sets, decide_eq_true many]
  simp

theorem undecided_task {text : Text} (h : isTask text = true) : Lists.undecided text = true := by
  unfold isTask taskMarker at h
  simp only [Bool.and_eq_true] at h
  have box := h.1.1
  have white := h.1.2
  clear h
  split at box
  · rename_i u rest
    cases rest with
    | nil => simp at white
    | cons v rest =>
      have : v = 32 ∨ v = 9 := by simpa [spaceTab, HtmlGap.horizontal, or_comm] using white
      unfold Lists.undecided
      rcases this with rfl | rfl <;> simp [box]
  · contradiction

theorem project_first {width : Nat} {src out : Text} (h : ItemBody.project width 0 src = some out) :
    line out = line src := by
  have whole := line_rest src
  have single := line_single src
  rw [← whole, project_all _ single] at h
  obtain ⟨t, read, rfl⟩ := Option.map_eq_some_iff.mp h
  rcases rest_cases src with last | ⟨x, eq⟩
  · rw [last] at read
    obtain rfl : t = [] := by simpa [ItemBody.project] using read.symm
    rw [append_nil]; exact (line_whole single).1
  · rw [eq, ItemBody.project_lf] at read
    obtain ⟨t', _, rfl⟩ := Option.map_eq_some_iff.mp read
    exact line_line single

theorem line_append_blank {text more : Text} {u : UInt16} (blanks : ∀ v ∈ more, v = 32 ∨ v = 10)
    (other : u ≠ 32 ∧ u ≠ 10) : line text <+: line (text ++ more) ∧ (line (text ++ more)).count u = (line text).count u := by
  by_cases lf : 10 ∈ text
  · have : line (text ++ more) = line text := takeWhile_append_not fun all => by
      have := all 10 lf; simp at this
    rw [this]; exact ⟨prefix_refl _, rfl⟩
  · have : line (text ++ more) = text ++ line more := takeWhile_append_all fun v member => by
      simpa using fun h : v = 10 => lf (h ▸ member)
    rw [this, (line_whole lf).1, count_append]
    refine ⟨prefix_append _ _, ?_⟩
    have : (line more).count u = 0 := count_eq_zero.mpr fun member => by
      rcases blanks u ((line_prefix more).subset member) with h | h
      · exact other.1 h
      · exact other.2 h
    omega

/-- The marker and the text are no rule. -/
theorem hr_body {mark src : Text} {s : ItemBody.State} (h : Lists.marker mark = true) (tab : 9 ∉ src)
    (full : ItemBody.full mark.length src = some s) (free : Lists.undecided s.text = false) :
    hr 3 (mark ++ src) = false := by
  unfold ItemBody.full at full
  obtain ⟨text, projected, rfl⟩ := Option.map_eq_some_iff.mp full
  obtain ⟨more, whole, blanks⟩ := ItemBody.project_cut projected
  have first := project_first whole
  refine Bool.eq_false_iff.mpr fun rule => ?_
  obtain ⟨i, label, k, rfl, near, valid, some, short⟩ := marker_parts h
  obtain ⟨v, r, start, shown, _⟩ := valid.first
  unfold hr at rule
  rw [show spaces i ++ (label ++ spaces k) ++ src = spaces i ++ v :: (r ++ (spaces k ++ src)) by rw [start]; simp,
    within_shown shown near] at rule
  simp only [head?_cons, Option.any_some, Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq,
    all_eq_true] at rule
  obtain ⟨⟨which, all⟩, three⟩ := rule
  have which : v = 42 ∨ v = 95 ∨ v = 45 := by rcases which with (h | h) | h <;> simp [h]
  have bullet : r = [] := by
    rcases valid with ⟨u, eq, _⟩ | ⟨ds, p, eq, _, more, _, digits⟩
    · rw [start] at eq; exact (cons.inj eq).2
    · obtain ⟨d, ds, rfl⟩ := exists_cons_of_ne_nil more
      rw [start, cons_append] at eq
      obtain rfl := (cons.inj eq).1
      have := digits v (by simp)
      exfalso
      rcases which with rfl | rfl | rfl <;> revert this <;> decide
  subst bullet
  have other : v ≠ 32 ∧ v ≠ 10 := by rcases which with rfl | rfl | rfl <;> decide
  have line₁ : line (v :: ([] ++ (spaces k ++ src))) = v :: (spaces k ++ line src) := by
    unfold line
    rw [nil_append, takeWhile_cons_of_pos (by simpa using other.2),
      takeWhile_append_of_pos fun w member => by rw [eq_of_mem_replicate member]; rfl]
  rw [line₁] at all three
  have count : (spaces k).count v = 0 := count_eq_zero.mpr fun member => other.1 (eq_of_mem_replicate member)
  rw [count_cons_self, count_append, count] at three
  have ⟨pre, same⟩ := line_append_blank (text := text) (u := v) (fun w member => ItemBody.trim_blank w (blanks w member)) other
  rw [first] at pre same
  have := undecided_rule (text := text) which (fun w member => ?_) (by omega)
  · rw [this] at free; contradiction
  · have member := pre.subset member
    rcases all w (by simp [member]) with rfl | white
    · exact .inl rfl
    · simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at white
      rcases white with rfl | rfl
      · exact .inr rfl
      · exact absurd ((line_prefix src).subset member) tab

theorem start_body {mark src : Text} {s : ItemBody.State} (h : Lists.marker mark = true) (tab : 9 ∉ src)
    (full : ItemBody.full mark.length src = some s) (free : Lists.undecided s.text = false) :
    itemStart (markOf (mark ++ src)) (mark ++ src) = true := by
  have rule := hr_body h tab full free
  unfold itemStart
  rw [rule]
  simp only [beq_self_eq_true, Bool.not_false, Bool.and_true]
  obtain ⟨i, label, k, rfl, near, valid, some, _⟩ := marker_parts h
  obtain ⟨v, r, start, shown, _⟩ := valid.first
  obtain ⟨k, rfl⟩ : ∃ m, k = m + 1 := ⟨k - 1, by omega⟩
  have shape : spaces i ++ (label ++ spaces (k + 1)) ++ src = spaces i ++ v :: (r ++ (spaces (k + 1) ++ src)) := by
    rw [start]; simp
  unfold listStart
  rw [shape, within_shown shown near, ← cons_append, ← start, valid.bullet, drop_left]
  have : label.length ≠ 0 := by rw [start]; simp
  simp [this, breaks, spaces, replicate_succ, blankUnit]

/-- A blank line separates two blocks of this text in an item. -/
def gapIn (context : Context) (unicode : Unicode) (text : Text) : Bool :=
  (blocks { context with top := false } unicode text).1.any Token.isGap

/-- An item without a task. -/
def plainItem (loose : Bool) (raw text : Text) (tokens : List Token) : Token :=
  .node raw (.item text false none loose) (tokens.map (promote loose))

theorem bodyItem_blocks (plain : context.column = none) {mark src : Text} {s : ItemBody.State}
    (h : Lists.marker mark = true) (tab : 9 ∉ src) (full : ItemBody.full mark.length src = some s) :
    (bodyItem mark s).blocks context unicode = blocks { context with top := false } unicode s.text := by
  obtain ⟨top, inQuote, column, ahead⟩ := context
  obtain rfl : column = Option.none := plain
  have no : (mark ++ s.outer.body).contains 9 = false := by
    have restore := ItemBody.restore src
    unfold ItemBody.full at full
    obtain ⟨text, _, rfl⟩ := Option.map_eq_some_iff.mp full
    have := (marker_tab h).1
    have : 9 ∉ (ItemBody.trim src).body := fun member => tab (by rw [← restore]; simp [member])
    simp_all
  unfold Item.blocks bodyItem
  dsimp only [Option.map_none]
  rw [no]
  rfl

theorem behind_blank {z : Text} (h : ∀ u ∈ z, blankUnit u = true) : behind context unicode z =
    if z.length ≤ 1 then (z, [], []) else ([], [spaceToken z], []) := by
  have all : space z = z := by
    unfold space
    dsimp only
    rw [takeWhile_all h, ite_eq_left (by simp)]
  unfold behind
  dsimp only
  rw [all, drop_length, blocks_nil]

/-- The item of a body is the same alone, without the blank lines behind it. -/
theorem bodyItem_alone (plain : context.column = none) {mark src : Text} {s : ItemBody.State}
    (h : Lists.marker mark = true) (tab : 9 ∉ src) (full : ItemBody.full mark.length src = some s)
    (first : src.head?.any (fun u => !BlockCuts.space u) = true) :
    readItem lexer context (bodyItem mark s).raw = (bodyItem mark s, []) := by
  unfold ItemBody.full at full
  obtain ⟨text, projected, rfl⟩ := Option.map_eq_some_iff.mp full
  have restore := ItemBody.restore src
  have some : (ItemBody.trim src).body ≠ [] := by
    intro none
    rw [none, nil_append] at restore
    cases src with
    | nil => simp at first
    | cons u t =>
      have := ItemBody.trim_blank (src := u :: t) u (by rw [restore]; simp)
      rcases this with rfl | rfl <;> simp [BlockCuts.space] at first
  have head : (ItemBody.trim src).body.head? = src.head? := by
    conv => rhs; rw [← restore]
    rw [head?_append]
    cases eq : (ItemBody.trim src).body with
    | nil => exact absurd eq some
    | cons v t => rfl
  obtain ⟨item, read, _, same⟩ := readItem_full (lexer := lexer) (src := (ItemBody.trim src).body)
    (s := ⟨⟨(ItemBody.trim src).body, []⟩, text⟩) plain h
    (fun member => tab (by rw [← restore]; simp [member])) (by rw [head]; exact first)
    (by unfold ItemBody.full; rw [ItemBody.trim_twice, projected]; rfl)
  have same := same rfl
  change readItem lexer context (mark ++ (ItemBody.trim src).body) = _
  rw [read, same]; rfl

/-- The token of an item without a task. -/
theorem emit_plain {item : Item} (alone : itemAt context unicode item.raw = item) (task : isTask item.text = false)
    (same : (item.blocks context unicode).1 = (blocks { context with top := false } unicode item.text).1)
    (links : Links) (loose : Bool) : emitItem context unicode links loose (item.row context unicode) =
      plainItem loose item.raw item.text (parse { context with top := false } unicode links item.text) := by
  rw [emit_row alone, same]
  unfold itemToken
  rw [task]
  dsimp only
  rw [ite_eq_left (by rfl)]
  unfold plainItem parse
  simp only [fill, Info.job, fillAll_eq]
  cases loose with
  | true => rw [promote_filled]
  | false => rw [promote_false, promote_false]

/-- One item: its rows, its token and its definitions. -/
theorem list_body (plain : context.column = none) {mark src : Text} {s : ItemBody.State}
    (h : Lists.marker mark = true) (tab : 9 ∉ src) (full : ItemBody.full mark.length src = some s)
    (first : src.head?.any (fun u => !BlockCuts.space u) = true) (free : Lists.undecided s.text = false) :
    (∃ l, findList context unicode (mark ++ src) = some l ∧
      l.rows = [⟨mark ++ s.outer.body, gapIn context unicode s.text⟩] ∧
      l.ending = Lists.tailRaw s.outer.spaces ∧
      l.rest = fun _ => if s.outer.spaces.length > 1 then [spaceToken s.outer.spaces] else []) ∧
    (∀ links loose, emitItem context unicode links loose ⟨mark ++ s.outer.body, gapIn context unicode s.text⟩ =
      plainItem loose (mark ++ s.outer.body) s.text
        (parse { context with top := false } unicode links s.text)) ∧
    (definitions { context with top := false } unicode s.text = [] →
      definitions context unicode (mark ++ src) = []) := by
  have start := start_body h tab full free
  have restore : s.outer.body ++ s.outer.spaces = src := by
    unfold ItemBody.full at full
    obtain ⟨text, _, rfl⟩ := Option.map_eq_some_iff.mp full
    exact ItemBody.restore src
  have blanks : ∀ u ∈ s.outer.spaces, blankUnit u = true := by
    unfold ItemBody.full at full
    obtain ⟨text, _, rfl⟩ := Option.map_eq_some_iff.mp full
    intro u member
    rcases ItemBody.trim_blank u member with rfl | rfl <;> decide
  obtain ⟨item, read, trimmed, _⟩ := readItem_full (lexer := level unicode (mark ++ src).length) plain h tab first full
  have more : mark ++ src ≠ [] := by intro none; rw [none, itemStart_nil] at start; contradiction
  have items : readItems (level unicode (mark ++ src).length) context (markOf (mark ++ src)) (mark ++ src) =
      ([] ++ [item], []) := by
    rw [readItems_cons, ite_eq_left ⟨more, start⟩, read, readItems_cons, ite_eq_right (by simp)]
    rfl
  have alone : itemAt context unicode (bodyItem mark s).raw = bodyItem mark s := by
    unfold itemAt
    rw [bodyItem_alone plain h tab full first]
  have row : (bodyItem mark s).row context unicode = ⟨mark ++ s.outer.body, gapIn context unicode s.text⟩ := by
    have two : doubleBlank (bodyItem mark s).raw = false := by rw [← trimmed]; exact doubleBlank_trimmed _
    unfold Item.row
    rw [two, bodyItem_blocks plain h tab full, Bool.or_false]
    rfl
  have found : findList context unicode (mark ++ src) =
      some (foundList context unicode (mark ++ src) [⟨mark ++ s.outer.body, gapIn context unicode s.text⟩]) :=
    findList_some.mpr ⟨start, [], item, [], items, by rw [trimmed]; exact alone, by
      rw [trimmed, nil_append, map_singleton, row]⟩
  have left : (mark ++ src).drop (Siblings.raw [⟨mark ++ s.outer.body, gapIn context unicode s.text⟩]).length =
      s.outer.spaces := by
    have : Siblings.raw [⟨mark ++ s.outer.body, gapIn context unicode s.text⟩] = mark ++ s.outer.body := by
      simp [Siblings.raw]
    rw [this]
    conv => lhs; rw [← restore, ← append_assoc]
    exact drop_left
  have ending : behind context unicode s.outer.spaces = (Lists.tailRaw s.outer.spaces,
      if s.outer.spaces.length > 1 then [spaceToken s.outer.spaces] else [], []) := by
    rw [behind_blank blanks]
    match s.outer.spaces with
    | [] => rfl
    | [_] => rfl
    | _ :: _ :: _ => simp [Lists.tailRaw]
  refine ⟨⟨_, found, rfl, ?_, ?_⟩, fun links loose => ?_, fun nothing => ?_⟩
  · unfold foundList
    dsimp only
    rw [left, ending]
  · unfold foundList
    dsimp only
    rw [left, ending]
    funext links
    split <;> rfl
  · rw [← row]
    exact emit_plain alone (Bool.eq_false_iff.mpr fun task =>
        absurd (undecided_task task) (by rw [show (bodyItem mark s).text = s.text from rfl, free]; simp))
      (by rw [bodyItem_blocks plain h tab full]; rfl) links loose
  · have rows : (foundList context unicode (mark ++ src)
        [⟨mark ++ s.outer.body, gapIn context unicode s.text⟩]).rows =
          [⟨mark ++ s.outer.body, gapIn context unicode s.text⟩] := rfl
    rw [list_defs plain found, rows, left, ending, append_nil, flatMap_singleton]
    change ((itemAt context unicode (bodyItem mark s).raw).blocks context unicode).2 = []
    rw [alone, bodyItem_blocks plain h tab full]
    exact nothing

/-! ## An item with one line -/

theorem prose_padded {u : UInt16} {t : Text} (h : Textual u t) :
    bullet (u :: t) = 0 ∨ ((u :: t).drop (bullet (u :: t))).takeWhile spaceTab = [] := by
  refine h.bullet.imp_right fun no => ?_
  cases eq : (u :: t).drop (bullet (u :: t)) with
  | nil => rfl
  | cons v r =>
    rw [eq] at no
    rw [takeWhile_cons, blank_tab no]; rfl

theorem expandMarkerTabs_prose {u : UInt16} {t : Text} (h : Textual u t) (n column : Nat) :
    expandMarkerTabs n column (u :: t) = u :: t := by
  cases n with
  | zero => rfl
  | succ n =>
    unfold expandMarkerTabs
    dsimp only
    rcases prose_padded h with none | none <;> simp [none]

theorem dropContainers_prose {u : UInt16} {t : Text} (h : Textual u t) (n : Nat) :
    dropContainers n (u :: t) = u :: t := by
  cases n with
  | zero => rfl
  | succ n =>
    have pad : indent (u :: t) = 0 := by simp [indent, h.not32]
    have quote : ((u :: t).head? == some 62) = false := by
      have : u ≠ 62 := h.not (by decide)
      simpa using this
    have marker : (bullet (u :: t) != 0 && ((u :: t).drop (bullet (u :: t))).head?.any spaceTab) = false := by
      rcases prose_padded h with none | none
      · simp [none]
      · cases eq : (u :: t).drop (bullet (u :: t)) with
        | nil => simp
        | cons v r =>
          rw [eq, takeWhile_cons] at none
          cases tab : spaceTab v with
          | true => simp [tab] at none
          | false => simp [tab]
    unfold dropContainers
    dsimp only
    rw [pad, drop_zero, quote, marker]
    rfl

theorem hasTabbedTable_prose {u : UInt16} {t : Text} (single : 10 ∉ u :: t) (h : Textual u t) :
    hasTabbedTable (u :: t) = false := by
  have solid : trimStart white (u :: t) = u :: t := by
    have : white u = false := h.seen
    simp [trimStart, this]
  have none := h.delimiter (pad := []) (by simp)
  rw [nil_append, (line_whole single).1] at none
  have pad : indent (u :: t) = 0 := by simp [indent, h.not32]
  have none : delimiter (u :: t) = false := by simpa [within, pad] using none
  have tab : spaceTab u = false := blank_tab h.solid
  unfold hasTabbedTable
  rw [lines, splitOn_eq_singleton single]
  simp only [any_cons, any_nil, Bool.or_false, solid, dropContainers_prose h]
  unfold delimiterRow
  rw [show (u :: t).dropWhile spaceTab = u :: t by simp [tab], none]
  simp

theorem openItem_line (context : Context) {b u : UInt16} {t : Text} (isBullet : BlockCuts.bullet b = true)
    (h : Textual u t) : openItem context 0 (b :: 32 :: u :: t) =
      (⟨2, 0⟩, { contents := u :: t, line := u :: t, blank := false }) := by
  have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
  have pad : indent (b :: 32 :: u :: t) = 0 := by simp [indent, other]
  have marker : bullet (b :: 32 :: u :: t) = 1 := Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: u :: t)
  have tab : spaceTab u = false := blank_tab h.solid
  have first : expandIndent 1 (32 :: u :: t) = 32 :: u :: t := by
    have run : (32 :: u :: t).takeWhile spaceTab = [32] := by
      rw [takeWhile_cons_of_pos (by decide), takeWhile_cons_of_neg (by simp [tab])]
    unfold expandIndent
    rw [run]
    rfl
  have full : blank (32 :: u :: t) = false := by simp [blank, tab]
  have one : indent (32 :: u :: t) = 1 := by simp [indent, h.not32]
  unfold openItem
  rw [pad, drop_zero, marker]
  dsimp only
  rw [show (b :: 32 :: u :: t).drop (0 + 1) = 32 :: u :: t from rfl,
    show ((0 : Int) + ((0 + 1 : Nat) : Int)).toNat = 1 from rfl, first, full, one]
  simp [expandMarkerTabs_prose h]

/-- The item of one line. -/
def lineItem (b : UInt16) (text : Text) : Item := ⟨[b, 32] ++ text ++ [10], text, ⟨2, 0⟩, none⟩

/-- An item with one line ends before the next item. -/
theorem readItem_line (plain : context.column = none) {b u : UInt16} {t X : Text} {mark : Option UInt16}
    (isBullet : BlockCuts.bullet b = true) (single : 10 ∉ u :: t) (h : Textual u t)
    (start : itemStart mark X = true) (near : indent X ≤ 1) :
    readItem lexer context ([b, 32] ++ (u :: t) ++ [10] ++ X) = (lineItem b (u :: t), X) := by
  have other : b ≠ 10 := by rintro rfl; revert isBullet; decide
  have single' : 10 ∉ b :: 32 :: u :: t := by
    simp only [mem_cons, not_or] at single ⊢
    exact ⟨Ne.symm other, by decide, single⟩
  have whole : [b, 32] ++ (u :: t) ++ [10] ++ X = (b :: 32 :: u :: t) ++ 10 :: X := by simp
  have column : context.columnAt ((b :: 32 :: u :: t) ++ 10 :: X).length = 0 := by simp [Context.columnAt, plain]
  have full : X ≠ [] := by rintro rfl; rw [itemStart_nil] at start; contradiction
  have stop (opens : Option (Nat → Int) → Text → Bool) (s : Loop) :
      scanLines (Loop.next ⟨2, 0⟩ opens context.ahead) s X = (s, X) := by
    have ends : Loop.next ⟨2, 0⟩ opens context.ahead s (line X) = (s, false) := by
      rcases itemStart_next (shape := ⟨2, 0⟩) (opens := opens) (ahead := context.ahead) (s := s) start (by decide)
        with ⟨_, eq⟩ | ⟨far, _⟩
      · exact eq
      · simp only [Shape.most] at far; omega
    rw [scanLines, ite_eq_right full, ends]
    simp
  unfold readItem
  rw [whole, column, line_line single', next_line single', openItem_line context isBullet h]
  dsimp only
  rw [Bool.false_and, ite_eq_right (by simp), stop, hasTabbedTable_prose single h]
  dsimp only
  have size : ((b :: 32 :: u :: t) ++ 10 :: X).length - X.length = ((b :: 32 :: u :: t) ++ [10]).length := by
    simp only [length_append, length_cons, length_nil]; omega
  rw [size, show (b :: 32 :: u :: t) ++ 10 :: X = ((b :: 32 :: u :: t) ++ [10]) ++ X by simp, take_left]
  simp [lineItem]

/-- One line of prose without spaces before it. -/
theorem prose_line (sound : unicode.Sound) {raw : Text} (h : Quick.prose unicode.toUnicode raw = true)
    (single : 10 ∉ raw) (start : raw.head? ≠ some 32) :
    ∃ u t, raw = u :: t ∧ Textual u t ∧ Quick.unlabelled raw = true := by
  have last : raw.getLast? ≠ some 10 := fun last => single (mem_of_getLast? last)
  obtain ⟨n, u, t, more, whole, _, _, free, _, textual⟩ := prose_parts sound (view_open last) h
  obtain rfl : more = [] := by
    cases more with
    | nil => rfl
    | cons l more => exact absurd (by rw [whole]; simp [under]) single
  obtain rfl : n = 0 := by
    cases n with
    | zero => rfl
    | succ n => exact absurd (by rw [whole]; simp [spaces, replicate_succ]) start
  have text := (textual [] rfl).1
  simp only [under, map_nil, flatten_nil, append_nil] at text
  exact ⟨u, t, by rw [whole]; simp [spaces, under], text, free⟩

/-- In an item it is one text token. -/
theorem line_item (sound : unicode.Sound) (plain : context.column = none) (item : context.top = false)
    {raw : Text} (h : Quick.prose unicode.toUnicode raw = true) (single : 10 ∉ raw) (start : raw.head? ≠ some 32) :
    blocks context unicode raw = ([.node raw (.textBlock raw raw) []], []) := by
  obtain ⟨u, t, rfl, text, free⟩ := prose_line sound h single start
  have made := prose_text (unicode := unicode) (lexer := level unicode (u :: t).length) (more := []) (after := [])
    item plain single (by simpa [under] using text) trivial (.inl rfl) (by simp) (by simpa [under] using free)
  rw [show u :: t ++ under [] [] = u :: t by simp [under]] at made
  exact blocks_single (cons_ne_nil _ _) made rfl

theorem start_line {b u : UInt16} {t z : Text} (isBullet : BlockCuts.bullet b = true) (single : 10 ∉ u :: t)
    (h : Textual u t) (ends : z = [] ∨ ∃ X, z = 10 :: X) : itemStart (some b) (b :: 32 :: u :: t ++ z) = true := by
  have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
  have lf : b ≠ 10 := by rintro rfl; revert isBullet; decide
  have single' : 10 ∉ b :: 32 :: u :: t := by
    simp only [mem_cons, not_or] at single ⊢
    exact ⟨Ne.symm lf, by decide, single⟩
  have pad : indent (b :: 32 :: u :: t ++ z) = 0 := by simp [indent, other]
  have marker : bullet (b :: 32 :: u :: t ++ z) = 1 :=
    Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: u :: t ++ z)
  have first : line (b :: 32 :: u :: t ++ z) = b :: 32 :: u :: t := by
    rcases ends with rfl | ⟨X, rfl⟩
    · rw [append_nil]; exact (line_whole single').1
    · exact line_line single'
  have rule : hr 3 (b :: 32 :: u :: t ++ z) = false := by
    unfold hr within
    rw [pad, drop_zero]
    dsimp only
    rw [first]
    simp only [cons_append, head?_cons, Option.any_some]
    by_cases kind : b = 45 ∨ b = 95 ∨ b = 42
    · have : (b :: 32 :: u :: t).all (fun v => v == b || spaceTab v) = false := by
        refine Bool.eq_false_iff.mpr fun all => ?_
        simp only [all_cons, Bool.and_eq_true] at all
        obtain ⟨_, _, here, after⟩ := all
        rw [blank_tab h.solid, Bool.or_false, beq_iff_eq] at here
        subst here
        have mixed := h.mixed kind
        rw [(line_whole single).1, all_cons, after] at mixed
        simp at mixed
      rw [this]; simp
    · simp only [not_or] at kind
      simp [kind]
  unfold itemStart markOf listStart within
  rw [rule, pad, drop_zero]
  dsimp only
  rw [marker]
  simp [breaks, blankUnit]

theorem lineItem_blocks (sound : unicode.Sound) (plain : context.column = none) {b : UInt16} {text : Text}
    (h : Quick.prose unicode.toUnicode text = true) (single : 10 ∉ text) (start : text.head? ≠ some 32) :
    (lineItem b text).blocks context unicode = ([.node text (.textBlock text text) []], []) ∧
      blocks { context with top := false } unicode text = ([.node text (.textBlock text text) []], []) := by
  have inside := line_item (context := { context with top := false }) sound plain rfl h single start
  refine ⟨?_, inside⟩
  obtain ⟨top, inQuote, column, ahead⟩ := context
  obtain rfl : column = Option.none := plain
  unfold Item.blocks lineItem
  dsimp only [Option.map_none] at inside ⊢
  rw [inside]
  dsimp only
  split
  · simp [restoreTabs, Token.raw]
  · rfl

/-- An item with one line stands before a list with the same marker. Nothing else changes. -/
theorem list_next (sound : unicode.Sound) (plain : context.column = none) {b : UInt16} {text line : Text}
    {after : Lists.Found Token Links} (isBullet : BlockCuts.bullet b = true)
    (h : Quick.prose unicode.toUnicode text = true) (single : 10 ∉ text)
    (first : text.head?.any BlockCuts.space = false) (last : text.getLast?.any BlockCuts.space = false)
    (free : Lists.undecided text = false) (clean : 91 ∉ line)
    (found : findList context unicode ([b, 32] ++ line) = some after) :
    findList context unicode ([b, 32] ++ text ++ [10] ++ ([b, 32] ++ line)) = some { after with
      rows := ⟨[b, 32] ++ text ++ [10], false⟩ :: after.rows } ∧
    (∀ links loose, emitItem context unicode links loose ⟨[b, 32] ++ text ++ [10], false⟩ =
      plainItem loose ([b, 32] ++ text ++ [10]) text
        (parse { context with top := false } unicode links text)) ∧
    definitions context unicode ([b, 32] ++ text ++ [10] ++ ([b, 32] ++ line)) = [] := by
  have begin : text.head? ≠ some 32 := by
    intro eq; rw [eq] at first; revert first; decide
  obtain ⟨inside, alike⟩ := lineItem_blocks (b := b) sound plain h single begin
  obtain ⟨u, t, rfl, textual, _⟩ := prose_line sound h single begin
  have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
  have marks (s : Text) : markOf ([b, 32] ++ s) = some b := by
    have pad : indent ([b, 32] ++ s) = 0 := by simp [indent, other]
    have marker : bullet ([b, 32] ++ s) = 1 := Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: s)
    unfold markOf
    rw [pad, drop_zero, marker]
    rfl
  have numbers (s : Text) : numberOf ([b, 32] ++ s) = none := by
    have pad : indent ([b, 32] ++ s) = 0 := by simp [indent, other]
    have marker : bullet ([b, 32] ++ s) = 1 := Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: s)
    unfold numberOf
    rw [pad, drop_zero]
    dsimp only
    rw [marker]
    rfl
  obtain ⟨start, items, final, out, read, same, eq⟩ := findList_some.mp found
  rw [marks] at start read
  have near : indent ([b, 32] ++ line) ≤ 1 := by simp [indent, other]
  have whole : [b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line) = [b, 32] ++ ((u :: t) ++ [10] ++ ([b, 32] ++ line)) := by
    simp
  have start' : itemStart (some b) ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = true := by
    have := start_line isBullet single textual (.inr ⟨[b, 32] ++ line, rfl⟩)
    simpa using this
  have here (lexer : Lexer) := readItem_line (lexer := lexer) plain isBullet single textual start near
  have alone : itemAt context unicode (lineItem b (u :: t)).raw = lineItem b (u :: t) := by
    have := readItem_alone (lexer := level unicode (lineItem b (u :: t)).raw.length) plain start'
      (by rw [here]; exact start)
    rw [here] at this
    unfold itemAt
    rw [this]
  have row : (lineItem b (u :: t)).row context unicode = ⟨[b, 32] ++ (u :: t) ++ [10], false⟩ := by
    have trimmed : trimEnd blankUnit ([b, 32] ++ (u :: t) ++ [10]) = [b, 32] ++ (u :: t) := by
      rw [trimEnd_all (by simp [blankUnit])]
      refine trimEnd_self fun v eq => ?_
      rw [getLast?_append] at eq
      cases final : (u :: t).getLast? with
      | none => simp at final
      | some w =>
        rw [final] at eq last
        cases eq
        exact space_shown (by simpa using last)
    have one : doubleBlank ([b, 32] ++ (u :: t) ++ [10]) = false := by
      unfold doubleBlank
      rw [trimmed, drop_left]
      rfl
    unfold Item.row
    rw [inside, show (lineItem b (u :: t)).raw = [b, 32] ++ (u :: t) ++ [10] from rfl, one]
    rfl
  have items' : readItems (level unicode ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)).length) context
      (markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)))
      ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = ((lineItem b (u :: t) :: items) ++ [final], out) := by
    have mark : markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = some b := by rw [whole]; exact marks _
    rw [mark, readItems_cons, ite_eq_left ⟨by simp, start'⟩, here]
    dsimp only
    rw [readItems_level (by simp only [length_append]; omega), read]
    rfl
  have rest (rows : List Siblings.Row) :
      ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)).drop
        (Siblings.raw (⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: rows)).length =
      ([b, 32] ++ line).drop (Siblings.raw rows).length := by
    have : Siblings.raw (⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: rows) =
        [b, 32] ++ (u :: t) ++ [10] ++ Siblings.raw rows := by simp [Siblings.raw]
    rw [this, length_append, ← drop_drop, drop_left]
  have found' : findList context unicode ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = some { after with
      rows := ⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: after.rows } := by
    have start'' : itemStart (markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)))
        ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = true := by
      rw [show markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = some b by rw [whole]; exact marks _]
      exact start'
    refine findList_some.mpr ⟨start'', lineItem b (u :: t) :: items, final, out, items', same, ?_⟩
    have rows : (lineItem b (u :: t) :: items ++ [final.trimmed]).map (Item.row context unicode) =
        ⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: (items ++ [final.trimmed]).map (Item.row context unicode) := by
      rw [cons_append, map_cons, row]
    rw [rows, eq]
    unfold foundList
    rw [rest, whole, numbers, numbers]
  refine ⟨found', fun links loose => ?_, ?_⟩
  · rw [← row]
    refine emit_plain alone (Bool.eq_false_iff.mpr fun task =>
      absurd (undecided_task task) (by rw [show (lineItem b (u :: t)).text = u :: t from rfl, free]; simp)) ?_ links loose
    rw [inside, show (lineItem b (u :: t)).text = u :: t from rfl, alike]
  · have none : definitions context unicode ([b, 32] ++ line) = [] := by
      refine definitions_inert _ _ (k := false) ?_
      show 91 ∉ [b, 32] ++ line
      have : 91 ≠ b := by rintro rfl; revert isBullet; decide
      simp [this, clean]
    rw [list_defs plain found] at none
    rw [list_defs plain found']
    dsimp only
    rw [rest, flatMap_cons, append_assoc, none, append_nil]
    change ((itemAt context unicode (lineItem b (u :: t)).raw).blocks context unicode).2 = []
    rw [alone, inside]

end

end Incremental.Marked
