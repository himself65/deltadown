import Incremental.Marked.ItemLines

/-!
# More text in an item

If the last line of an item gets longer and lines with its indentation follow, the item takes all
of it. What it had before stays, and its text grows by the new lines without their indentation.
-/
namespace Incremental.Marked
open List

/-! ## The line with the marker -/

theorem expandTabs_same {column : Nat} {l : Text} (tab : 9 ∉ l) : expandTabs column l = l := by
  induction l generalizing column with
  | nil => rfl
  | cons u l ih =>
    simp only [mem_cons, not_or] at tab
    have : (u == 9) = false := by simpa using Ne.symm tab.1
    rw [expandTabs, this, ih tab.2]
    rfl

theorem expandIndent_same {column : Nat} {l : Text} (tab : 9 ∉ l) : expandIndent column l = l := by
  rw [expandIndent_eq, expandTabs_same fun member => tab ((takeWhile_sublist _).subset member),
    takeWhile_append_dropWhile]

/-- If a marker can end in this text, it does not depend on more. -/
theorem bullet_more {s : Text} (other : ∃ u ∈ s, digit u = false) (x : Text) : bullet (s ++ x) = bullet s := by
  obtain ⟨v, member, no⟩ := other
  have run : (s ++ x).takeWhile digit = s.takeWhile digit := takeWhile_append_not fun all => by
    rw [all v member] at no; contradiction
  have left : s.dropWhile digit ≠ [] := fun none => by
    have whole := takeWhile_append_dropWhile (p := digit) (l := s)
    rw [none, append_nil] at whole
    rw [← whole] at member
    rw [all_eq_true.mp all_takeWhile v member] at no; contradiction
  have first : (s ++ x).head? = s.head? := by
    cases s with
    | nil => simp at member
    | cons u s => rfl
  have drop : ((s ++ x).drop (s.takeWhile digit).length).head? = (s.drop (s.takeWhile digit).length).head? := by
    rw [drop_append_of_le_length (takeWhile_sublist _).length_le, drop_pad]
    cases eq : s.dropWhile digit with
    | nil => exact absurd eq left
    | cons u r => rfl
  unfold bullet
  dsimp only
  rw [first, run, drop]

theorem expandMarkerTabs_same {n column : Nat} {s : Text} (tab : 9 ∉ s) : expandMarkerTabs n column s = s := by
  induction n generalizing column s with
  | zero => rfl
  | succ n ih =>
    unfold expandMarkerTabs
    dsimp only
    split
    · rfl
    · rw [expandTabs_same fun member => tab ((take_sublist _ _).subset member),
        ih fun member => tab ((drop_sublist _ _).subset member)]
      split <;> exact take_append_drop _ _

/-- The last unit of this text stays visible. -/
def Shown (s : Text) : Prop := ∃ u, s.getLast? = some u ∧ blankUnit u = false

theorem Shown.more {s : Text} (h : Shown s) : s ≠ [] := by
  obtain ⟨u, last, _⟩ := h; rintro rfl; simp at last

theorem Shown.blank {s : Text} (h : Shown s) : blank s = false := by
  obtain ⟨u, last, seen⟩ := h
  exact all_eq_false.mpr ⟨u, mem_of_getLast? last, by rw [blank_tab seen]; simp⟩

theorem Shown.tail {a b : Text} (h : Shown (a ++ b)) (more : b ≠ []) : Shown b := by
  obtain ⟨u, last, seen⟩ := h
  refine ⟨u, ?_, seen⟩
  rw [getLast?_append] at last
  cases eq : b.getLast? with
  | none => exact absurd (getLast?_eq_none_iff.mp eq) more
  | some v => rw [eq] at last; exact last

theorem expandMarkerTabs_more {n m column : Nat} {t x : Text} (shown : Shown t) (tab : 9 ∉ x)
    (one : t.length ≤ n) (two : t.length ≤ m) :
    expandMarkerTabs m column (t ++ x) = expandMarkerTabs n column t ++ x := by
  generalize size : t.length = k
  induction k using Nat.strongRecOn generalizing n m column t with
  | ind k ih =>
    by_cases has : 9 ∈ t
    · have some := shown.more
      obtain ⟨n, rfl⟩ : ∃ j, n = j + 1 := ⟨n - 1, by have := length_pos_iff.mpr some; omega⟩
      obtain ⟨m, rfl⟩ : ∃ j, m = j + 1 := ⟨m - 1, by have := length_pos_iff.mpr some; omega⟩
      have marker := bullet_more ⟨9, has, by decide⟩ x
      unfold expandMarkerTabs
      dsimp only
      rw [marker]
      by_cases none : bullet t = 0
      · rw [none]; rfl
      have le := bullet_le t
      have parts := take_append_drop (bullet t) t
      have inside : 9 ∈ t.drop (bullet t) := by
        rw [← parts] at has
        refine (mem_append.mp has).resolve_left fun member => ?_
        obtain ⟨label, rest, eq, valid⟩ := bullet_label none
        rw [eq, valid.bullet, take_left] at member
        rcases valid with ⟨u, rfl, hit⟩ | ⟨ds, p, rfl, hit, _, _, all⟩
        · rw [← mem_singleton.mp member] at hit; revert hit; decide
        · rcases mem_append.mp member with member | member
          · have := all 9 member; revert this; decide
          · rw [← mem_singleton.mp member] at hit; revert hit; decide
      have behind : Shown (t.drop (bullet t)) := by
        rw [← parts] at shown
        exact shown.tail fun none => by rw [none] at inside; simp at inside
      have pad : ((t ++ x).drop (bullet t)).takeWhile spaceTab = (t.drop (bullet t)).takeWhile spaceTab := by
        rw [drop_append_of_le_length le]
        refine takeWhile_append_not fun all => ?_
        have := behind.blank
        rw [show Marked.blank (t.drop (bullet t)) = true from all_eq_true.mpr all] at this; contradiction
      rw [pad]
      generalize hpad : (t.drop (bullet t)).takeWhile spaceTab = pad
      have short : bullet t + pad.length ≤ t.length := by
        have := (takeWhile_sublist (l := t.drop (bullet t)) spaceTab).length_le
        rw [hpad, length_drop] at this; omega
      have rest : t.drop (bullet t + pad.length) ≠ [] := by
        rw [← drop_drop, ← hpad, drop_pad]
        intro none
        have all := takeWhile_append_dropWhile (p := spaceTab) (l := t.drop (bullet t))
        rw [none, append_nil] at all
        have := behind.blank
        rw [← all, show blank _ = true from all_takeWhile] at this; contradiction
      rw [take_append_of_le_length short, drop_append_of_le_length short]
      split
      · rfl
      · split
        · rw [append_assoc]
        · have less : (t.drop (bullet t + pad.length)).length < t.length := by
            rw [length_drop]; have := length_pos_iff.mpr rest; rw [length_drop] at this; omega
          have shown' : Shown (t.drop (bullet t + pad.length)) := by
            rw [← take_append_drop (bullet t + pad.length) t] at shown
            exact shown.tail rest
          have next (c : Nat) : expandMarkerTabs m c (t.drop (bullet t + pad.length) ++ x) =
              expandMarkerTabs n c (t.drop (bullet t + pad.length)) ++ x :=
            ih _ (size ▸ less) shown' (by omega) (by omega) rfl
          rw [next, append_assoc]
    · rw [expandMarkerTabs_same has, expandMarkerTabs_same (by simp [has, tab])]

theorem expandMarkerTabs_some {n column : Nat} {s : Text} (more : s ≠ []) : expandMarkerTabs n column s ≠ [] := by
  cases n with
  | zero => exact more
  | succ n =>
    unfold expandMarkerTabs
    dsimp only
    split
    · exact more
    · rename_i some
      intro none
      have none := (append_eq_nil_iff.mp none).1
      obtain ⟨u, s, rfl⟩ := exists_cons_of_ne_nil more
      obtain ⟨k, size⟩ : ∃ k, bullet (u :: s) + (((u :: s).drop (bullet (u :: s))).takeWhile spaceTab).length = k + 1 :=
        ⟨bullet (u :: s) + (((u :: s).drop (bullet (u :: s))).takeWhile spaceTab).length - 1, by
          simp only [Bool.or_eq_true, beq_iff_eq, not_or] at some; have := some.1; omega⟩
      rw [size, take_succ_cons, expandTabs] at none
      split at none
      · have := congrArg length none
        simp [spaces] at this
        omega
      · simp at none

theorem marker_eq (s : Text) : LastItem.marker s = indent s + bullet (s.drop (indent s)) := rfl

theorem blank_expand (c : Nat) (l : Text) : blank (expandIndent c l) = blank l := by
  rw [(expand_column c l).2]
  have whole := takeWhile_append_dropWhile (p := spaceTab) (l := l)
  have one : (spaces (LastItem.column c l - c)).all spaceTab = true :=
    all_eq_true.mpr fun u member => by rw [eq_of_mem_replicate member]; decide
  have two : (l.takeWhile spaceTab).all spaceTab = true := all_takeWhile
  unfold blank
  conv => rhs; rw [← whole]
  rw [all_append, all_append, one, two]

theorem indent_expand (c : Nat) {l : Text} (seen : blank l = false) :
    indent (expandIndent c l) = LastItem.column c l - c := by
  rw [(expand_column c l).2]
  have whole := takeWhile_append_dropWhile (p := spaceTab) (l := l)
  cases eq : l.dropWhile spaceTab with
  | nil =>
    rw [eq, append_nil] at whole
    rw [← whole, show blank _ = true from all_takeWhile] at seen; contradiction
  | cons u r =>
    have other := head?_dropWhile_not spaceTab l
    rw [eq, head?_cons] at other
    exact indent_spaces' (by rintro rfl; exact absurd other (by decide))

/-- The text of an item starts where `LastItem.width` says. -/
theorem openItem_shape {β : Type} (context : Context) {l : Text} (single : 10 ∉ l) (count : β) :
    (openItem context 0 l count).1 = ⟨LastItem.width l, 0⟩ := by
  have first : l.takeWhile (· != 10) = l := (line_whole single).1
  unfold openItem LastItem.width
  dsimp only
  rw [first, ← marker_eq, blank_expand, show ((0 : Int) + (LastItem.marker l : Nat)).toNat = LastItem.marker l by omega,
    show (l.drop (LastItem.marker l)).all LastItem.blank = blank (l.drop (LastItem.marker l)) from rfl]
  cases seen : blank (l.drop (LastItem.marker l)) with
  | true => simp
  | false => rw [indent_expand _ seen]

/-- The marker of this item, and a unit behind it that is blank. -/
theorem grows_parts {raw : Text} (grows : LastItem.grows raw = true) : ∃ i label behind,
    raw = spaces i ++ (label ++ behind) ∧ i ≤ 3 ∧ Label label ∧ behind.head?.any blankUnit = true ∧
      LastItem.marker raw = i + label.length := by
  unfold LastItem.grows at grows
  simp only [Bool.and_eq_true, decide_eq_true_eq] at grows
  obtain ⟨⟨⟨near, some⟩, first⟩, _⟩ := grows
  have some : bullet (raw.drop (indent raw)) ≠ 0 := by
    rw [marker_eq] at some
    change indent raw < _ at some
    omega
  obtain ⟨label, behind, eq, valid⟩ := bullet_label some
  have pad : raw = spaces (indent raw) ++ raw.drop (indent raw) := by
    have : raw.take (indent raw) = spaces (indent raw) := by
      unfold spaces indent
      rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
      exact eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp all_takeWhile w member⟩
    conv => lhs; rw [← take_append_drop (indent raw) raw, this]
  have size : LastItem.marker raw = indent raw + label.length := by rw [marker_eq, eq, valid.bullet]
  refine ⟨indent raw, label, behind, by rw [← eq]; exact pad, near, valid, ?_, size⟩
  rw [size, ← drop_drop, eq, drop_left] at first
  exact first

theorem marker_at (i : Nat) {label : Text} (valid : Label label) (r : Text) :
    indent (spaces i ++ (label ++ r)) = i ∧ (spaces i ++ (label ++ r)).drop i = label ++ r ∧
      LastItem.marker (spaces i ++ (label ++ r)) = i + label.length := by
  obtain ⟨u, t, first, seen, _⟩ := valid.first
  have pad : indent (spaces i ++ (label ++ r)) = i := by rw [first, cons_append]; exact indent_shown seen
  have drop : (spaces i ++ (label ++ r)).drop i = label ++ r := by rw [first, cons_append]; exact drop_shown
  exact ⟨pad, drop, by rw [marker_eq, pad, drop, valid.bullet]⟩

/-- More text behind the first line of an item. -/
theorem openItem_more {β : Type} (context : Context) {raw x : Text} (single : 10 ∉ raw) (shown : Shown raw)
    (grows : LastItem.grows raw = true) (tab : 9 ∉ x) (count : β) :
    (openItem context 0 raw count).2.blank = false ∧ (openItem context 0 raw count).2.contents ≠ [] ∧
      openItem context 0 (raw ++ x) count = ((openItem context 0 raw count).1,
        { (openItem context 0 raw count).2 with
          contents := (openItem context 0 raw count).2.contents ++ x
          line := (openItem context 0 raw count).2.line ++ x }) := by
  obtain ⟨i, label, behind, eq, _, valid, _, size⟩ := grows_parts grows
  have size' : LastItem.marker (raw ++ x) = LastItem.marker raw := by
    rw [size, eq, append_assoc, append_assoc]; exact (marker_at i valid _).2.2
  have cut : raw.drop (LastItem.marker raw) = behind := by
    rw [size, eq, ← drop_drop, (marker_at i valid _).2.1, drop_left]
  have cut' : (raw ++ x).drop (LastItem.marker raw) = behind ++ x := by
    rw [size, eq, append_assoc, append_assoc, ← drop_drop, (marker_at i valid _).2.1, drop_left]
  have seen : blank behind = false := by
    unfold LastItem.grows at grows
    have lf : raw.contains 10 = false := by simpa using single
    rw [lf, cut] at grows
    simp only [Bool.false_eq_true, ↓reduceIte, Bool.and_eq_true] at grows
    exact Bool.not_eq_true' _ ▸ grows.2
  have final : Shown behind := by
    rw [eq, ← append_assoc] at shown
    exact shown.tail fun none => by rw [none] at seen; simp [blank] at seen
  generalize hm : LastItem.marker raw = m at size' cut cut'
  obtain ⟨more, grow⟩ := expand_more m seen x
  have parts := (expand_column m behind).2
  have inner := indent_expand m seen
  generalize hk : LastItem.column m behind - m = k at parts inner
  have left : Shown (behind.dropWhile spaceTab) := by
    have whole := takeWhile_append_dropWhile (p := spaceTab) (l := behind)
    rw [← whole] at final
    refine final.tail fun none => ?_
    rw [none, append_nil] at whole
    rw [← whole, show blank _ = true from all_takeWhile] at seen; contradiction
  have inner' : indent (expandIndent m (behind ++ x)) = k := by
    rw [indent_expand m (by unfold blank at seen ⊢; rw [all_append, seen]; rfl), grow, hk]
  have text {pad : Nat} (le : pad ≤ k) : (expandIndent m (behind ++ x)).drop pad = (expandIndent m behind).drop pad ++ x ∧
      Shown ((expandIndent m behind).drop pad) := by
    rw [more, parts]
    have len : pad ≤ (spaces k ++ behind.dropWhile spaceTab).length := by simp [spaces]; omega
    refine ⟨drop_append_of_le_length len, ?_⟩
    rw [drop_append_of_le_length (by simpa [spaces] using le)]
    obtain ⟨u, last, seen⟩ := left
    exact ⟨u, by rw [getLast?_append, last]; rfl, seen⟩
  have pads : (if false || decide (4 < k) then 1 else k) ≤ k := by
    split
    · rename_i h; simp at h; omega
    · exact Nat.le_refl _
  obtain ⟨drop, shown'⟩ := text pads
  have tabs (t : Text) : (t ++ x).contains 9 = t.contains 9 := by
    rw [Bool.eq_iff_iff]; simp [tab]
  have mark : ((0 : Int) + (m : Nat)).toNat = m := by omega
  have blanks : blank (behind ++ x) = false := by unfold blank at seen ⊢; rw [all_append, seen]; rfl
  unfold openItem
  dsimp only
  simp only [← marker_eq, hm, size', mark, cut, cut', blank_expand, seen, blanks, inner, inner', drop, tabs,
    Bool.false_eq_true, ↓reduceIte]
  generalize (if (false || decide (4 < k)) = true then 1 else k) = pad at shown' ⊢
  rw [expandMarkerTabs_more (n := ((expandIndent m behind).drop pad).length) shown' tab (Nat.le_refl _) (by simp)]
  refine ⟨trivial, ?_, ?_⟩
  · split
    · exact expandMarkerTabs_some shown'.more
    · exact shown'.more
  · split <;> rfl

/-! ## The new lines -/

theorem project_all (width : Nat) {l : Text} (single : 10 ∉ l) (x : Text) :
    ItemBody.project width 0 (l ++ x) = (ItemBody.project width 0 x).map (l ++ ·) := by
  induction l with
  | nil => simp
  | cons u l ih =>
    simp only [mem_cons, not_or] at single
    rw [cons_append, ItemBody.project_unit _ _ _ (Ne.symm single.1), ih single.2, Option.map_map]
    rfl

theorem deep_blank {width : Nat} {l : Text} (h : blank l = true) : LastItem.deep width l = true := by
  unfold LastItem.deep
  rw [show l.all LastItem.blank = blank l from rfl, h]; rfl

theorem deep_far {width : Nat} {l : Text} (h : width ≤ LastItem.column 0 l) : LastItem.deep width l = true := by
  unfold LastItem.deep
  rw [decide_eq_true h, Bool.or_true]

theorem indent_column (l : Text) : indent l ≤ LastItem.column 0 l := by
  rcases column_indent 0 l with tab | same
  · have whole := take_append_drop (indent l) l
    have pad : l.take (indent l) = spaces (indent l) := by
      unfold spaces indent
      rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
      exact eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp all_takeWhile w member⟩
    have far (n c : Nat) (r : Text) : c + n ≤ LastItem.column c (spaces n ++ r) := by
      induction n generalizing c with
      | zero => exact (expand_column c r).1
      | succ n ih =>
        have := ih (c + 1)
        rw [show spaces (n + 1) ++ r = 32 :: (spaces n ++ r) from rfl, LastItem.column, ite_eq_left (by rfl)]
        omega
    have := far (indent l) 0 (l.drop (indent l))
    rwa [← pad, whole, Nat.zero_add] at this
  · omega

/-- Each line loses its indentation. -/
theorem project_row {width : Nat} {l x t : Text} (single : 10 ∉ l)
    (h : ItemBody.project width width (l ++ x) = some t) : LastItem.deep width l = true ∧
      ∃ need t', ItemBody.project width need x = some t' ∧ t = l.drop width ++ t' := by
  have pad : l = spaces (indent l) ++ l.drop (indent l) := by
    have : l.take (indent l) = spaces (indent l) := by
      unfold spaces indent
      rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
      exact eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp all_takeWhile w member⟩
    conv => lhs; rw [← take_append_drop (indent l) l, this]
  by_cases deep : width ≤ indent l
  · refine ⟨deep_far (Nat.le_trans deep (indent_column l)), 0, ?_⟩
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
      refine ⟨deep_blank (by simp [blank, spaces, spaceTab, HtmlGap.horizontal]), width - k, ?_⟩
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

section
variable {shape : Shape} {opens : CanContinue}

/-- All lines go into the item, and its text is the projection. A final LF is not in the text. -/
theorem scan_deep (width : 0 < shape.width) {more t : Text} (full : more ≠ []) (tab : 9 ∉ more)
    (h : ItemBody.project shape.width shape.width more = some t) (s : Loop) :
    ∃ s' e, scanLines (Loop.next shape opens) s more = (s', []) ∧ (e = [] ∨ e = [10]) ∧
      s'.contents ++ e = s.contents ++ 10 :: t ∧ s'.rows = s.rows ∧ s'.ended = s.ended ∧ s'.count = s.count := by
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
      have taken := next_inner (opens := opens) (s := s) width deep
      rw [expandIndent_same tabs] at taken
      rw [scanLines, ite_eq_right full, whole, taken, last]
      exact ⟨_, [], rfl, .inl rfl, by simp, rfl, rfl, rfl⟩
    · rw [eq] at whole
      generalize line more = l at single whole tabs
      subst whole
      obtain ⟨deep, need, _, found, rfl⟩ := project_row single h
      rw [ItemBody.project_lf] at found
      obtain ⟨t', read, rfl⟩ := Option.map_eq_some_iff.mp found
      have taken := next_inner (opens := opens) (s := s) width deep
      rw [expandIndent_same tabs] at taken
      rw [scanLines_cons _ _ single, taken]
      dsimp only
      rw [ite_eq_left rfl]
      by_cases more : x = []
      · subst more
        obtain rfl : t' = [] := by simpa [ItemBody.project] using read.symm
        rw [scanLines, ite_eq_left rfl]
        exact ⟨_, [10], rfl, .inr rfl, by simp, rfl, rfl, rfl⟩
      · obtain ⟨s', e, scan, final, contents, same⟩ := ih x.length (by simp at size; omega) more
          (fun member => tab (by simp [member])) read _ rfl
        exact ⟨s', e, scan, final, by rw [contents]; simp, same⟩

/-- The lines below the first one of the new text. -/
theorem scan_below (width : 0 < shape.width) {delta out : Text} (tab : 9 ∉ delta)
    (h : ItemBody.project shape.width 0 delta = some out) : ∃ t, out = line delta ++ t ∧ ∀ s : Loop,
      ∃ s' e, scanLines (Loop.next shape opens) s (next delta) = (s', []) ∧ (e = [] ∨ e = [10]) ∧
        s'.contents ++ e = s.contents ++ t ∧ s'.rows = s.rows ∧ s'.ended = s.ended ∧ s'.count = s.count := by
  have whole := line_rest delta
  rw [← whole, project_all _ (line_single delta)] at h
  obtain ⟨t, read, rfl⟩ := Option.map_eq_some_iff.mp h
  refine ⟨t, rfl, fun s => ?_⟩
  rcases rest_cases delta with last | ⟨x, eq⟩
  · rw [last] at read
    obtain rfl : t = [] := by simpa [ItemBody.project] using read.symm
    rw [next, last, drop_nil, scanLines, ite_eq_left rfl]
    exact ⟨_, [], rfl, .inl rfl, rfl, rfl, rfl, rfl⟩
  · rw [eq, ItemBody.project_lf] at read
    obtain ⟨t', found, rfl⟩ := Option.map_eq_some_iff.mp read
    rw [show next delta = x by rw [next, eq]; rfl]
    by_cases more : x = []
    · subst more
      obtain rfl : t' = [] := by simpa [ItemBody.project] using found.symm
      rw [scanLines, ite_eq_left rfl]
      exact ⟨_, [10], rfl, .inr rfl, rfl, rfl, rfl, rfl⟩
    · exact scan_deep width more (fun member => tab (by rw [← whole, eq]; simp [member])) found s

/-- The scan goes on behind a line of the item. -/
theorem scanLines_first {σ : Type} {step : σ → Text → σ × Bool} {s t : σ} {src : Text} (more : src ≠ [])
    (taken : step s (line src) = (t, true)) : scanLines step s src = scanLines step t (next src) := by
  rw [scanLines, ite_eq_right more, taken]
  dsimp only
  by_cases last : rest src = []
  · rw [next, last, drop_nil, scanLines]; simp
  · simp [last]

end

/-! ## The item -/

/-- The complete lines of a text, and its last line. -/
theorem last_split (s : Text) : ∃ a l, s = a ++ l ∧ Rows a ∧ 10 ∉ l := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing s with
  | ind n ih =>
    by_cases has : 10 ∈ s
    · obtain ⟨l, b, rfl, single⟩ := first_line has
      obtain ⟨a, l', rfl, rows, last⟩ := ih b.length (by simp at size; omega) b rfl
      exact ⟨l ++ 10 :: a, l', by simp, .cons single rows, last⟩
    · exact ⟨[], s, rfl, .nil, has⟩

theorem last_of {a l : Text} (rows : Rows a) (single : 10 ∉ l) :
    ((a ++ l).reverse.takeWhile (· != 10)).reverse = l := by
  have inside : ∀ u ∈ l.reverse, (u != 10) = true := fun u member => by
    simpa using fun h : u = 10 => single (h ▸ mem_reverse.mp member)
  rw [reverse_append, takeWhile_append_of_pos inside]
  rcases rows_iff.mp rows with rfl | last
  · simp
  · rw [← head?_reverse] at last
    cases eq : a.reverse with
    | nil => simp
    | cons u r =>
      rw [eq] at last
      obtain rfl : u = 10 := by simpa using last
      simp

/-- The blanks at the end of a text, without the LF that is not in it. -/
theorem cut_last {c e t z : Text} (h : c ++ e = t ++ z) (ends : e = [] ∨ e = [10]) (shown : Shown t)
    (blanks : ∀ u ∈ z, u = 32 ∨ u = 10) :
    ∃ z', c = t ++ z' ∧ (∀ u ∈ z', u = 32 ∨ u = 10) ∧ (z = [] → z' = []) := by
  rcases ends with rfl | rfl
  · exact ⟨z, by simpa using h, blanks, id⟩
  · rcases eq_nil_or_concat z with rfl | ⟨z', w, rfl⟩
    · obtain ⟨u, last, seen⟩ := shown
      rw [append_nil] at h
      rw [← h, getLast?_concat] at last
      cases last
      exact absurd seen (by decide)
    · rw [concat_eq_append, ← append_assoc] at h
      have := (append_inj' h rfl).1
      exact ⟨z', this, fun u member => blanks u (by simp [member]), fun none => by simp at none⟩

theorem marker_self (s : Text) : LastItem.marker (line s) = LastItem.marker s :=
  self_line (fun l x _ => by rw [marker_eq, marker_eq, indent_line, drop_line (indent_le l), bullet_line]) s

theorem width_self (s : Text) : LastItem.width (line s) = LastItem.width s := by
  have first : (line s).takeWhile (· != 10) = s.takeWhile (· != 10) := (line_whole (line_single s)).1
  unfold LastItem.width
  rw [marker_self, first]

theorem width_some {raw : Text} (grows : LastItem.grows raw = true) : 0 < LastItem.width raw := by
  obtain ⟨i, label, _, _, _, valid, _, size⟩ := grows_parts grows
  obtain ⟨u, t, rfl, _⟩ := valid.first
  rw [length_cons] at size
  unfold LastItem.width
  dsimp only
  omega

theorem line_behind {l : Text} (single : 10 ∉ l) (x : Text) : line (l ++ x) = l ++ line x ∧ next (l ++ x) = next x := by
  have inside : ∀ u ∈ l, (u != 10) = true := fun u member => by
    simpa using fun h : u = 10 => single (h ▸ member)
  exact ⟨takeWhile_append_all inside, by unfold next rest; rw [dropWhile_append_of_pos inside]⟩

theorem width_more {raw x : Text} (shown : Shown raw) (grows : LastItem.grows raw = true) (tab : 9 ∉ x) :
    LastItem.width (raw ++ x) = LastItem.width raw := by
  by_cases has : 10 ∈ raw
  · have : line (raw ++ x) = line raw := takeWhile_append_not fun all => by
      have := all 10 has; simp at this
    rw [← width_self, this, width_self]
  · have tab' : 9 ∉ line x := fun member => tab ((line_prefix x).subset member)
    have single : 10 ∉ raw ++ line x := by simp [has, line_single x]
    have one := openItem_shape {} single ()
    rw [(openItem_more {} has shown grows tab' ()).2.2, openItem_shape {} has ()] at one
    rw [← width_self, (line_behind has x).1]
    exact (Shape.mk.inj one).1.symm

/-- `readItem` without a name for what it asks the lexer. -/
private def readWith (context : Context) (opens : CanContinue) (src : Text) : Item × Text :=
  let (shape, start) := openItem context (context.columnAt src.length) (line src) ({} : Allowance)
  let (s, after) := if start.blank && blank (line (next src)) then (start, skipBlank (next src))
    else scanLines (Loop.next shape opens) start (next src)
  let columns := if !s.rows.isEmpty || s.ended || hasTabbedTable s.contents then some s.rows else none
  ({ raw := src.take (src.length - after.length), text := s.contents, shape, columns
     drawn := s.count.spare != ({} : Allowance).spare }, after)

section
variable {context : Context} {lexer : Lexer}

private theorem readItem_with (lexer : Lexer) (context : Context) :
    ∃ opens, ∀ src, readItem lexer context src = readWith context opens src := ⟨_, fun _ => rfl⟩

/-- An item takes more text at its end. -/
theorem readItem_grow (plain : context.column = none) {raw delta text z : Text} {item : Item}
    (read : readItem lexer context raw = (item, [])) (shown : Shown raw)
    (ends : ∀ u, item.text.getLast? = some u → blankUnit u = false)
    (grows : LastItem.grows raw = true) (tab : 9 ∉ delta)
    (projected : ItemBody.project (LastItem.width raw) 0 delta = some (text ++ z))
    (blanks : ∀ u ∈ z, u = 32 ∨ u = 10) (last : text = [] ∨ Shown text)
    (quiet : LastItem.quiet raw (item.text ++ text) = true) :
    ∃ z', readItem lexer context (raw ++ delta) =
        (⟨raw ++ delta, item.text ++ text ++ z', ⟨LastItem.width raw, 0⟩, none, item.drawn⟩, []) ∧
      (∀ u ∈ z', u = 32 ∨ u = 10) ∧ (z = [] → z' = []) := by
  have column (n : Nat) : context.columnAt n = 0 := by simp [Context.columnAt, plain]
  have width := width_some grows
  have tab' : 9 ∉ line delta := fun member => tab ((line_prefix delta).subset member)
  simp only [LastItem.quiet, Bool.and_eq_true] at quiet
  obtain ⟨opens, same⟩ := readItem_with lexer context
  rw [same] at read ⊢
  suffices key : item.text ≠ [] ∧ ∃ s : Loop, s.contents = item.text ++ line delta ∧ s.rows = [] ∧ s.ended = false ∧
      (s.count.spare != ({} : Allowance).spare) = item.drawn ∧ ∀ s', scanLines (Loop.next ⟨LastItem.width raw, 0⟩ opens) s (next delta) = (s', []) →
        readWith context opens (raw ++ delta) =
          ({ raw := raw ++ delta, text := s'.contents, shape := ⟨LastItem.width raw, 0⟩
             columns := if !s'.rows.isEmpty || s'.ended || hasTabbedTable s'.contents then some s'.rows
               else none
             drawn := s'.count.spare != ({} : Allowance).spare }, []) by
    obtain ⟨some, s, contents, rows, ended, count, found⟩ := key
    have both : Shown (item.text ++ text) := by
      rcases last with rfl | last
      · obtain ⟨u, at'⟩ := Option.ne_none_iff_exists'.mp (mt getLast?_eq_none_iff.mp some)
        rw [append_nil]; exact ⟨u, at', ends u at'⟩
      · obtain ⟨u, at', seen⟩ := last
        exact ⟨u, by rw [getLast?_append, at']; rfl, seen⟩
    obtain ⟨t, split, below⟩ := scan_below (shape := ⟨LastItem.width raw, 0⟩) (opens := opens)
      width tab projected
    obtain ⟨s', e, scan, final, contents', rows', ended', count'⟩ := below s
    rw [contents, append_assoc, ← split, ← append_assoc] at contents'
    obtain ⟨z', eq, blanks', same⟩ := cut_last contents' final both blanks
    refine ⟨z', ?_, blanks', same⟩
    rw [found s' scan, rows', ended', count', rows, ended, count, eq, quiet_table blanks' quiet.2]
    rfl
  have shape := openItem_shape context (line_single raw) ({} : Allowance)
  rw [width_self] at shape
  by_cases has : 10 ∈ raw
  · obtain ⟨first, behind, rfl, single⟩ := first_line has
    obtain ⟨mid, l, rfl, rows, last⟩ := last_split behind
    have split : first ++ 10 :: (mid ++ l) = (first ++ 10 :: mid) ++ l := by simp
    have some : l ≠ [] := by
      rintro rfl
      obtain ⟨u, final, seen⟩ := shown
      rw [append_nil, rows_last (.cons single rows) (by simp)] at final
      cases final; exact absurd seen (by decide)
    have seen : blank l = false := (Shown.tail (by rw [← split]; exact shown) some).blank
    have far : LastItem.width (first ++ 10 :: (mid ++ l)) ≤ LastItem.column 0 l := by
      have := grows
      unfold LastItem.grows at this
      rw [split, last_of (.cons single rows) last] at this
      simp only [Bool.and_eq_true] at this
      have := this.2
      rw [ite_eq_left (by simp)] at this
      rw [split]; exact of_decide_eq_true this
    have calm := quiet.1
    rw [show LastItem.lines (first ++ 10 :: (mid ++ l)) = first :: lines (mid ++ l) from lines_cons single _,
      tail_cons] at calm
    unfold readWith at read ⊢
    rw [column, line_line single, next_line single] at read
    rw [line_line single] at shape
    generalize LastItem.width (first ++ 10 :: (mid ++ l)) = w at shape width far calm ⊢
    have clean : (openItem context 0 first ({} : Allowance)).2.rows = [] ∧
      (openItem context 0 first ({} : Allowance)).2.ended = false := ⟨rfl, rfl⟩
    generalize opened : openItem context 0 first ({} : Allowance) = start at read shape clean
    obtain ⟨shape', start⟩ := start
    obtain rfl : shape' = ⟨w, 0⟩ := shape
    dsimp only at read clean
    have on : (start.blank && blank (line (mid ++ l))) = false := by
      refine Bool.eq_false_iff.mpr fun white => ?_
      rw [ite_eq_left white] at read
      have none : skipBlank (mid ++ l) = [] := (Prod.mk.inj read).2
      have scan : scanLines (fun (_ : Unit) l => ((), blank l)) () (mid ++ l) = ((), []) := Prod.ext rfl none
      obtain ⟨_, here, _⟩ := scanLines_last rows last some scan
      rw [seen] at here; simp at here
    have on' : (start.blank && blank (line (mid ++ (l ++ delta)))) = false := by
      cases rows with
      | nil =>
        rw [nil_append, (line_behind last delta).1]
        unfold blank at seen ⊢
        rw [all_append, seen, Bool.false_and, Bool.and_false]
      | cons single' rows' =>
        rw [append_assoc, cons_append, line_line single'] at on ⊢
        exact on
    rw [on, ite_eq_right (by simp)] at read
    generalize scan : scanLines (Loop.next ⟨w, 0⟩ opens) start (mid ++ l) = out at read
    obtain ⟨old, after⟩ := out
    obtain rfl : after = [] := (Prod.mk.inj read).2
    have text : item.text = old.contents := by rw [← (Prod.mk.inj read).1]
    have own : item.drawn = (old.count.spare != ({} : Allowance).spare) := by rw [← (Prod.mk.inj read).1]
    have same := scan_calm (shape := ⟨w, 0⟩) width scan (all_eq_true.mp calm)
    obtain ⟨r, here, all⟩ := scanLines_last rows last some scan
    obtain ⟨grown, column'⟩ := expand_more 0 seen (line delta)
    have taken := next_inner (shape := ⟨w, 0⟩) (opens := opens) (s := r)
      (l := l ++ line delta) width (deep_far (by rw [column']; exact far))
    have long : w ≤ (expandIndent 0 l).length := by
      rw [(expand_column 0 l).2]; simp [spaces]; omega
    rw [grown, drop_append_of_le_length long] at taken
    have here' := next_inner (shape := ⟨w, 0⟩) (opens := opens) (s := r) width (deep_far far)
    obtain rfl := (Prod.mk.inj (here'.symm.trans here)).1
    refine ⟨by rw [text]; simp, { r with
      contents := r.contents ++ 10 :: ((expandIndent 0 l).drop w ++ line delta), isLazy := false
      blank := blank (l ++ line delta), line := (expandIndent 0 l).drop w ++ line delta },
      by rw [text]; simp, same.1.trans clean.1, same.2.trans clean.2, by rw [own], fun s' found => ?_⟩
    · rw [column, show first ++ 10 :: (mid ++ l) ++ delta = first ++ 10 :: (mid ++ (l ++ delta)) by simp,
        line_line single, next_line single, opened]
      dsimp only
      rw [on', ite_eq_right (by simp)]
      rw [all, scanLines_first (by simp [some]) (by rw [(line_behind last delta).1]; exact taken),
        (line_behind last delta).2, found]
      dsimp only
      rw [length_nil, Nat.sub_zero, take_length]
  · obtain ⟨full, some, more⟩ := openItem_more context has shown grows tab' ({} : Allowance)
    obtain ⟨one, two⟩ := line_whole has
    have none : next raw = [] := by rw [next, two]; rfl
    unfold readWith at read ⊢
    rw [column, one, none] at read
    rw [one] at shape
    have clean : (openItem context 0 raw ({} : Allowance)).2.rows = [] ∧
      (openItem context 0 raw ({} : Allowance)).2.ended = false := ⟨rfl, rfl⟩
    generalize opened : openItem context 0 raw ({} : Allowance) = start at read shape clean full some more
    obtain ⟨shape', start⟩ := start
    obtain rfl : shape' = ⟨LastItem.width raw, 0⟩ := shape
    dsimp only at read clean full some more
    rw [full, Bool.false_and, ite_eq_right (by simp), scanLines, ite_eq_left rfl] at read
    have text : item.text = start.contents := by rw [← (Prod.mk.inj read).1]
    have own : item.drawn = (start.count.spare != ({} : Allowance).spare) := by rw [← (Prod.mk.inj read).1]
    refine ⟨by rw [text]; exact some, { start with contents := start.contents ++ line delta, line := start.line ++ line delta },
      by rw [text], clean.1, clean.2, by rw [own], fun s' found => ?_⟩
    rw [column, (line_behind has delta).1, (line_behind has delta).2, more]
    dsimp only
    rw [full, Bool.false_and, ite_eq_right (by simp)]
    rw [full] at found
    rw [found]
    dsimp only
    rw [length_nil, Nat.sub_zero, take_length]

end

/-! ## Marker, number and task -/

theorem number_eq (s : Text) : numberOf s = LastItem.number s := by
  unfold numberOf LastItem.number
  dsimp only
  rw [show s.drop (indent s) = s.dropWhile (· == 32) from drop_pad _ s]
  by_cases h : bullet (s.dropWhile (· == 32)) = 1
  · rw [ite_eq_left (by simpa using h), ite_eq_left (show LastItem.sign _ = 1 from h)]
  · rw [ite_eq_right (by simpa using h), ite_eq_right (show LastItem.sign _ ≠ 1 from h)]
    rfl

theorem task_boxed {text : Text} (h : LastItem.boxed text = false) : isTask text = false := by
  refine Bool.eq_false_iff.mpr fun task => ?_
  unfold isTask taskMarker at task
  simp only [Bool.and_eq_true] at task
  obtain ⟨⟨box, gap⟩, seen⟩ := task
  split at box
  · rename_i u rest
    have marker : taskMarker (91 :: u :: 93 :: rest) = true := box
    have gap : rest.head?.any spaceTab = true := gap
    unfold dropTask at seen
    rw [marker, show ((91 :: u :: 93 :: rest).drop 3).head?.any spaceTab = true from gap, ite_eq_left (by rfl)] at seen
    have seen : (rest.dropWhile spaceTab).head?.any (fun u => !white u) = true := seen
    have all : LastItem.boxed (91 :: u :: 93 :: rest) = true := by
      change (BlockCuts.taskUnit u && rest.head?.any LastItem.blank &&
        (rest.dropWhile LastItem.blank).head?.any (!BlockCuts.space ·)) = true
      rw [box, show rest.head?.any LastItem.blank = true from gap,
        show (rest.dropWhile LastItem.blank).head?.any (fun u => !BlockCuts.space u) = true from seen]
      rfl
    rw [all] at h; contradiction
  · contradiction

theorem hr_rule {s : Text} (h : LastItem.isRule s = false) : hr 3 s = false := by
  refine Bool.eq_false_iff.mpr fun rule => ?_
  unfold hr within at rule
  simp only [Bool.and_eq_true] at rule
  obtain ⟨_, rule⟩ := rule
  obtain ⟨mark, first, rule⟩ := (Option.any_eq_true ..).mp rule
  simp only [Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq, all_eq_true] at rule
  obtain ⟨⟨which, all⟩, three⟩ := rule
  have pad : line s = spaces (indent s) ++ line (s.drop (indent s)) := by
    have : s.take (indent s) = spaces (indent s) := by
      unfold spaces indent
      rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
      exact eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp all_takeWhile w member⟩
    conv => lhs; rw [← take_append_drop (indent s) s, this]
    exact takeWhile_append_of_pos fun u member => by rw [eq_of_mem_replicate member]; rfl
  have seen : LastItem.blank mark = false := by rcases which with (rfl | rfl) | rfl <;> decide
  have marks : (line s).filter (!LastItem.blank ·) = replicate ((line (s.drop (indent s))).count mark) mark := by
    rw [pad, filter_append, filter_eq_nil_iff.mpr (fun u member => by rw [eq_of_mem_replicate member]; decide),
      nil_append]
    have same : (line (s.drop (indent s))).filter (!LastItem.blank ·) = (line (s.drop (indent s))).filter (· == mark) := by
      refine filter_congr fun u member => ?_
      rcases all u member with rfl | white
      · rw [seen]; simp
      · rw [show LastItem.blank u = true from white]
        have : u ≠ mark := by rintro rfl; rw [show LastItem.blank u = true from white] at seen; contradiction
        simpa using this
    rw [same, filter_beq]
  unfold LastItem.isRule at h
  dsimp only at h
  rw [show s.takeWhile (· != 10) = line s from rfl, marks, length_replicate, decide_eq_true three, Bool.true_and] at h
  simp only [all_replicate, Bool.or_eq_false_iff] at h
  rcases which with (rfl | rfl) | rfl <;> simp at h <;> omega

theorem grows_start {raw : Text} (grows : LastItem.grows raw = true) {delta : Text}
    (free : LastItem.isRule (raw ++ delta) = false) : itemStart (markOf (raw ++ delta)) (raw ++ delta) = true := by
  obtain ⟨i, label, behind, rfl, near, valid, first, _⟩ := grows_parts grows
  obtain ⟨v, r, start, seen, _⟩ := valid.first
  obtain ⟨w, more, rfl⟩ : ∃ w more, behind = w :: more := by
    cases behind with
    | nil => simp at first
    | cons w more => exact ⟨w, more, rfl⟩
  unfold itemStart
  rw [hr_rule free]
  simp only [beq_self_eq_true, Bool.not_false, Bool.and_true]
  have shape : spaces i ++ (label ++ w :: more) ++ delta = spaces i ++ v :: (r ++ (w :: more ++ delta)) := by
    rw [start]; simp
  unfold listStart
  rw [shape, within_shown seen near, ← cons_append, ← start, valid.bullet, drop_left]
  have : label.length ≠ 0 := by rw [start]; simp
  simp only [head?_cons, Option.any_some] at first
  simp [this, breaks, first]

/-! ## The tabs in the code of an item -/

/-- The blocks of an item with the tabs of the source. -/
def itemTokens (raw text : Text) (tokens : List Token) : List Token :=
  if raw.contains 9 then restoreTabs (lines raw) (LastItem.width raw) text 0 tokens else tokens

/-- One token with its tabs. -/
private def restored (rows : List Text) (width start : Nat) (t : Token) : Token :=
  let all := lines t.raw
  let own := if all.getLast?.any (·.isEmpty) then all.dropLast else all
  match t, fenceOpen (own.headD []) with
  | .node raw (.code _ (some lang)) children, some run =>
    let last := if closing run (own.getLast?.getD []) then 1 else 0
    let content := (rows.drop (start + 1)).take (own.length - last - 1)
    if content.any (·.contains 9) then
      let restored := unlines (content.map (dedent (width + fenceIndent raw) 0))
      let restored := if restored.getLast?.all (· == 10) then restored ++ [10] else restored
      .node raw (.code restored (some lang)) children
    else t
  | _, _ => t

private theorem restoreTabs_cons (rows : List Text) (width : Nat) (text : Text) (start : Nat) (t : Token)
    (tokens : List Token) : restoreTabs rows width text start (t :: tokens) =
      if !t.raw.isPrefixOf text then t :: tokens
      else restored rows width start t ::
        restoreTabs rows width (text.drop t.raw.length) (start + t.raw.count 10) tokens := rfl

private theorem restored_code (rows : List Text) (width start : Nat) (raw text lang : Text) : ∃ code, ∀ children,
    restored rows width start (.node raw (.code text (some lang)) children) =
      .node raw (.code code (some lang)) children := by
  unfold restored
  dsimp only [Token.raw]
  generalize (if (lines raw).getLast?.any (·.isEmpty) then (lines raw).dropLast else lines raw) = own
  cases fenceOpen (own.headD []) with
  | none => exact ⟨text, fun _ => rfl⟩
  | some run =>
    dsimp only
    generalize (rows.drop (start + 1)).take _ = content
    cases content.any (·.contains 9) with
    | false => exact ⟨text, fun _ => rfl⟩
    | true => exact ⟨_, fun _ => rfl⟩

private theorem restored_other (rows : List Text) (width start : Nat) {raw : Text} {info : Info}
    (other : ∀ text lang, info ≠ .code text (some lang)) (children : List Token) :
    restored rows width start (.node raw info children) = .node raw info children := by
  unfold restored
  dsimp only
  split
  · rename_i eq _
    cases eq
    exact absurd rfl (other _ _)
  · rfl

private theorem restored_same (rows : List Text) (width start : Nat) (t : Token) :
    (restored rows width start t).isGap = t.isGap ∧ ∀ read : Text → List Token,
      fill read (restored rows width start t) = restored rows width start (fill read t) := by
  obtain ⟨raw, info, children⟩ := t
  have filled (read : Text → List Token) : ∃ inner, fill read (.node raw info children) = .node raw info inner := by
    unfold fill
    split <;> exact ⟨_, rfl⟩
  by_cases kind : ∃ text lang, info = .code text (some lang)
  · obtain ⟨text, lang, rfl⟩ := kind
    obtain ⟨code, eq⟩ := restored_code rows width start raw text lang
    have filled (read : Text → List Token) (text : Text) : fill read (.node raw (.code text (some lang)) children) =
        .node raw (.code text (some lang)) (fillAll read children) := by unfold fill; rfl
    exact ⟨by rw [eq]; rfl, fun read => by rw [eq, filled, filled, eq]⟩
  · have other := restored_other rows width start (raw := raw) fun text lang eq => kind ⟨text, lang, eq⟩
    refine ⟨by rw [other], fun read => ?_⟩
    obtain ⟨inner, eq⟩ := filled read
    rw [other, eq, other]

theorem restore_gap (rows : List Text) (width : Nat) (text : Text) (start : Nat) (tokens : List Token) :
    (restoreTabs rows width text start tokens).any Token.isGap = tokens.any Token.isGap := by
  induction tokens generalizing text start with
  | nil => rfl
  | cons t tokens ih =>
    rw [restoreTabs_cons]
    split
    · rfl
    · rw [any_cons, any_cons, ih, (restored_same rows width start t).1]

theorem restore_fill (read : Text → List Token) (rows : List Text) (width : Nat) (text : Text) (start : Nat)
    (tokens : List Token) : (restoreTabs rows width text start tokens).map (fill read) =
      restoreTabs rows width text start (tokens.map (fill read)) := by
  induction tokens generalizing text start with
  | nil => rfl
  | cons t tokens ih =>
    rw [map_cons, restoreTabs_cons, restoreTabs_cons, fill_raw]
    split
    · rfl
    · rw [map_cons, ih, (restored_same rows width start t).2]

theorem restore_drawn (rows : List Text) (width : Nat) (text : Text) (start : Nat) (tokens : List Token) :
    drawnAny (restoreTabs rows width text start tokens) = drawnAny tokens := by
  induction tokens generalizing text start with
  | nil => rfl
  | cons t tokens ih =>
    rw [restoreTabs_cons]
    split
    · rfl
    · rw [drawnAny, drawnAny, ih]
      congr 1
      obtain ⟨raw, info, children⟩ := t
      by_cases kind : ∃ text lang, info = .code text (some lang)
      · obtain ⟨text, lang, rfl⟩ := kind
        obtain ⟨code, eq⟩ := restored_code rows width start raw text lang
        rw [eq]; rfl
      · rw [restored_other rows width start fun text lang eq => kind ⟨text, lang, eq⟩]

theorem itemTokens_gap (raw text : Text) (tokens : List Token) :
    (itemTokens raw text tokens).any Token.isGap = tokens.any Token.isGap := by
  unfold itemTokens
  split
  · exact restore_gap ..
  · rfl

theorem itemTokens_fill (read : Text → List Token) (raw text : Text) (tokens : List Token) :
    (itemTokens raw text tokens).map (fill read) = itemTokens raw text (tokens.map (fill read)) := by
  unfold itemTokens
  split
  · exact restore_fill ..
  · rfl

/-! ## The law -/

/-- A blank line separates two blocks of this text in an item. -/
def gapIn (context : Context) (unicode : Unicode) (text : Text) : Bool :=
  (blocks { context with top := false } unicode text).1.any Token.isGap

/-- An item without a task. -/
def plainItem (loose : Bool) (raw text : Text) (tokens : List Token) : Token :=
  .node raw (.item text false none loose) ((itemTokens raw text tokens).map (promote loose))

theorem number_more {raw : Text} (grows : LastItem.grows raw = true) (x : Text) :
    numberOf (raw ++ x) = numberOf raw := by
  obtain ⟨i, label, behind, rfl, _, valid, _⟩ := grows_parts grows
  have at' (r : Text) : numberOf (spaces i ++ (label ++ r)) = if label.length == 1 then none
      else some ((label.takeWhile digit).foldl (fun n u => 10 * n + (u.toNat - 48)) 0) := by
    obtain ⟨pad, drop, _⟩ := marker_at i valid r
    unfold numberOf
    rw [pad, drop]
    dsimp only
    rw [valid.bullet, valid.digits]
  rw [append_assoc, append_assoc, at', at']

section
variable {context : Context} {unicode : Unicode}

/-- The item that this text is, with more levels. -/
theorem readItem_self {raw : Text} {item : Item} (alone : itemAt context unicode raw = item) (own : item.raw = raw)
    (n : Nat) : readItem (level unicode n) context raw = (item, []) := by
  rw [readItem_level n raw.length]
  have whole := readItem_raw (lexer := level unicode raw.length) (context := context) raw
  unfold itemAt at alone
  rw [alone, own] at whole
  exact Prod.ext alone (by simpa using whole.symm)

theorem behind_blank {z : Text} (h : ∀ u ∈ z, blankUnit u = true) : behind context unicode z =
    if z.length ≤ 1 then (z, [], []) else ([], [spaceToken z], []) := by
  have all : space z = z := by
    unfold space
    dsimp only
    rw [takeWhile_all h, ite_eq_left (by simp)]
  unfold behind
  dsimp only
  rw [all, drop_length, blocks_nil]

theorem plain_blocks (plain : context.column = none) {item : Item} (columns : item.columns = none)
    (width : item.shape.width = LastItem.width item.raw) : item.blocks context unicode =
      (itemTokens item.raw item.text (blocks { context with top := false } unicode item.text).1,
        definitions { context with top := false } unicode item.text) := by
  obtain ⟨top, inQuote, column⟩ := context
  obtain rfl : column = Option.none := plain
  unfold Item.blocks Item.restored Item.inside itemTokens definitions
  rw [columns, width]
  rfl

/-- The token of an item without a task. -/
theorem emit_plain {item : Item} (alone : itemAt context unicode item.raw = item) (task : isTask item.text = false)
    (own : item.drawn = false)
    (same : (item.blocks context unicode).1 =
      itemTokens item.raw item.text (blocks { context with top := false } unicode item.text).1)
    (links : Links) (loose : Bool) : emitItem context unicode links loose (item.row context unicode) =
      plainItem loose item.raw item.text (parse { context with top := false } unicode links item.text) := by
  rw [emit_row alone, same]
  unfold itemToken
  rw [task, own]
  dsimp only
  rw [ite_eq_left (by rfl)]
  unfold plainItem parse
  simp only [fill, Info.job, fillAll_eq]
  rw [← itemTokens_fill]
  cases loose with
  | true => rw [promote_filled]
  | false => rw [promote_false, promote_false]

/-- The last item of a list and more text below it are a list with one item. -/
theorem list_grow (plain : context.column = none) {src delta out : Text} {before : Lists.Found Token Links}
    {kept : List Siblings.Row} {row : Siblings.Row} (found : findList context unicode src = some before)
    (last : before.rows = kept ++ [row]) (grows : LastItem.grows row.raw = true) (tab : 9 ∉ delta)
    (projected : ItemBody.project (LastItem.width row.raw) 0 (ItemBody.trim delta).body = some out)
    (rule : LastItem.isRule (row.raw ++ delta) = false)
    (free : LastItem.boxed ((itemAt context unicode row.raw).text ++ out) = false)
    (quiet : LastItem.quiet row.raw ((itemAt context unicode row.raw).text ++ out) = true)
    (nothing : definitions { context with top := false } unicode ((itemAt context unicode row.raw).text ++ out) = []) :
    let more := ItemBody.trim delta
    let text := (itemAt context unicode row.raw).text ++ out
    let after : Siblings.Row := ⟨row.raw ++ more.body, gapIn context unicode text⟩
    findList context unicode (row.raw ++ delta) = some
      { start := LastItem.number row.raw, rows := [after]
        ending := Lists.tailRaw more.spaces
        rest := fun _ => if more.spaces.length > 1 then [spaceToken more.spaces] else [] } ∧
    (∀ links loose, emitItem context unicode links loose after =
      plainItem loose after.raw text (parse { context with top := false } unicode links text)) ∧
    definitions context unicode (row.raw ++ delta) = [] := by
  obtain ⟨_, items, final, rest, _, alone, own', rfl⟩ := findList_some.mp found
  have same : row = final.trimmed.row context unicode := by
    have rows : (foundList context unicode src ((items ++ [final.trimmed]).map (Item.row context unicode))).rows =
        items.map (Item.row context unicode) ++ [final.trimmed.row context unicode] := map_append
    rw [rows] at last
    exact (append_inj' last rfl).2 |> fun h => (singleton_inj.mp h).symm
  have rawLast : ∀ u, final.trimmed.raw.getLast? = some u → blankUnit u = false := fun u h => trimEnd_last h
  have textLast : ∀ u, final.trimmed.text.getLast? = some u → blankUnit u = false := fun u h => trimEnd_last h
  have drawn : final.trimmed.drawn = false := by
    simp only [any_append, any_cons, any_nil, Bool.or_false, Bool.or_eq_false_iff] at own'
    exact own'.2
  generalize final.trimmed = item at alone same rawLast textLast drawn
  have own : row.raw = item.raw := by rw [same]; rfl
  rw [own] at grows projected rule free quiet nothing ⊢
  clear same last found
  rw [alone] at free quiet nothing ⊢
  have start := grows_start grows rule
  have mark : bullet ((line item.raw).drop (indent (line item.raw))) ≠ 0 := by
    have far : indent item.raw < LastItem.marker item.raw := by
      unfold LastItem.grows at grows
      simp only [Bool.and_eq_true, decide_eq_true_eq] at grows
      exact grows.1.1.2
    have := marker_eq (line item.raw)
    rw [marker_self, indent_self] at this
    rw [indent_self]; omega
  have shown : Shown item.raw := by
    have some : item.raw ≠ [] := by rintro none; rw [none] at mark; exact mark rfl
    obtain ⟨u, at'⟩ := Option.ne_none_iff_exists'.mp (mt getLast?_eq_none_iff.mp some)
    exact ⟨u, at', rawLast u at'⟩
  have old (n : Nat) := readItem_self (unicode := unicode) alone rfl n
  have restore := ItemBody.restore delta
  have blanks : ∀ u ∈ (ItemBody.trim delta).spaces, blankUnit u = true := fun u member => by
    rcases ItemBody.trim_blank u member with rfl | rfl <;> decide
  have final : ∀ v, (ItemBody.trim delta).body.getLast? = some v → blankUnit v = false ∧ out.getLast? = some v := by
    intro v last
    have other := ItemBody.trim_last last
    have : v ≠ 9 := by
      rintro rfl; exact tab (by rw [← restore]; simp [mem_of_getLast? last])
    exact ⟨by simp [blankUnit, other, this], ItemBody.project_last projected last other.1⟩
  have outLast : out = [] ∨ Shown out := by
    cases eq : (ItemBody.trim delta).body.getLast? with
    | none =>
      rw [getLast?_eq_none_iff.mp eq] at projected
      exact .inl (by simpa [ItemBody.project] using projected.symm)
    | some v => exact .inr ⟨v, (final v eq).2, (final v eq).1⟩
  obtain ⟨z, whole, blank⟩ := ItemBody.project_cut projected
  obtain ⟨z', read, blanks', _⟩ := readItem_grow plain (old (item.raw ++ delta).length) shown textLast grows tab
    whole (fun u member => ItemBody.trim_blank u (blank u member)) outLast quiet
  obtain ⟨_, read', _, none⟩ := readItem_grow (delta := (ItemBody.trim delta).body) (z := []) plain
    (old (item.raw ++ (ItemBody.trim delta).body).length) shown textLast grows
    (fun member => tab (by rw [← restore]; simp [member])) (by rw [append_nil]; exact projected) (by simp) outLast quiet
  rw [none rfl, append_nil, drawn] at read'
  rw [drawn] at read
  generalize hgrown : (⟨item.raw ++ (ItemBody.trim delta).body, item.text ++ out, ⟨LastItem.width item.raw, 0⟩,
    Option.none, false⟩ : Item) = grown at read'
  have alone' : itemAt context unicode grown.raw = grown := by
    rw [← hgrown] at read' ⊢
    unfold itemAt
    dsimp only
    rw [read']
  have trimmed : (⟨item.raw ++ delta, item.text ++ out ++ z', ⟨LastItem.width item.raw, 0⟩, Option.none, false⟩ :
      Item).trimmed = grown := by
    have raw : trimEnd blankUnit (item.raw ++ delta) = item.raw ++ (ItemBody.trim delta).body := by
      conv => lhs; rw [← restore, ← append_assoc]
      rw [trimEnd_all blanks]
      refine trimEnd_self fun u h => ?_
      rw [getLast?_append] at h
      cases eq : (ItemBody.trim delta).body.getLast? with
      | none => rw [eq] at h; exact rawLast u h
      | some v => rw [eq] at h; cases h; exact (final _ eq).1
    have text : trimEnd blankUnit (item.text ++ out ++ z') = item.text ++ out := by
      rw [trimEnd_all fun u member => by rcases blanks' u member with rfl | rfl <;> decide]
      refine trimEnd_self fun u h => ?_
      rw [getLast?_append] at h
      rcases outLast with none | ⟨v, eq, seen⟩
      · rw [none] at h; exact textLast u h
      · rw [eq] at h; cases h; exact seen
    unfold Item.trimmed
    dsimp only
    rw [raw, text, hgrown]
  have width : LastItem.width grown.raw = LastItem.width item.raw := by
    rw [← hgrown]
    exact width_more shown grows fun member => tab (by rw [← restore]; simp [member])
  have made : grown.blocks context unicode = (itemTokens grown.raw grown.text
      (blocks { context with top := false } unicode grown.text).1, definitions { context with top := false } unicode grown.text) :=
    plain_blocks plain (by rw [← hgrown]) (by rw [width, ← hgrown])
  have row : grown.row context unicode = ⟨grown.raw, gapIn context unicode grown.text⟩ := by
    have two : doubleBlank grown.raw = false := by rw [← trimmed]; exact doubleBlank_trimmed _
    unfold Item.row
    rw [two, made, itemTokens_gap, Bool.or_false]
    rfl
  have some : item.raw ++ delta ≠ [] := by intro none; rw [none, itemStart_nil] at start; contradiction
  have items : readItems (level unicode (item.raw ++ delta).length) context (markOf (item.raw ++ delta))
      (item.raw ++ delta) = ([] ++ [⟨item.raw ++ delta, item.text ++ out ++ z', ⟨LastItem.width item.raw, 0⟩,
        Option.none, false⟩], []) := by
    rw [readItems_cons, ite_eq_left ⟨some, start⟩, read, readItems_cons, ite_eq_right (by simp)]
    rfl
  have found : findList context unicode (item.raw ++ delta) =
      Option.some (foundList context unicode (item.raw ++ delta) [⟨grown.raw, gapIn context unicode grown.text⟩]) :=
    findList_some.mpr ⟨start, [], _, [], items, by rw [trimmed]; exact alone', rfl, by
      rw [trimmed, nil_append, map_singleton, row]⟩
  have left : (item.raw ++ delta).drop (Siblings.raw [⟨grown.raw, gapIn context unicode grown.text⟩]).length =
      (ItemBody.trim delta).spaces := by
    have : Siblings.raw [⟨grown.raw, gapIn context unicode grown.text⟩] = item.raw ++ (ItemBody.trim delta).body := by
      rw [← hgrown]; simp [Siblings.raw]
    rw [this]
    conv => lhs; arg 2; rw [← restore, ← append_assoc]
    exact drop_left
  have ending : behind context unicode (ItemBody.trim delta).spaces = (Lists.tailRaw (ItemBody.trim delta).spaces,
      if (ItemBody.trim delta).spaces.length > 1 then [spaceToken (ItemBody.trim delta).spaces] else [], []) := by
    rw [behind_blank blanks]
    match (ItemBody.trim delta).spaces with
    | [] => rfl
    | [_] => rfl
    | _ :: _ :: _ => simp [Lists.tailRaw]
  have parts : grown.raw = item.raw ++ (ItemBody.trim delta).body ∧ grown.text = item.text ++ out := by
    rw [← hgrown]; exact ⟨rfl, rfl⟩
  dsimp only
  rw [← parts.2] at free nothing ⊢
  rw [← parts.1]
  refine ⟨?_, fun links loose => ?_, ?_⟩
  · rw [found]
    unfold foundList
    rw [left, ending, number_more grows, number_eq]
    dsimp only
    congr 2
    funext links
    split <;> rfl
  · rw [← row]
    exact emit_plain alone' (task_boxed free) (by rw [← hgrown]) (by rw [made]) links loose
  · rw [list_defs plain found, show (foundList context unicode (item.raw ++ delta)
      [⟨grown.raw, gapIn context unicode grown.text⟩]).rows = [⟨grown.raw, gapIn context unicode grown.text⟩] from rfl,
      left, ending, append_nil, flatMap_singleton]
    dsimp only
    rw [alone', made]
    exact nothing

end

end Incremental.Marked
