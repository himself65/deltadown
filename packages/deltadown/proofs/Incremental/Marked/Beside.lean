import Incremental.Marked.Opening

/-!
# The line below a list

The line behind a cut is no more text of the last item and no item of the same list, if
it starts another block, or if a blank line stands above it and it is not indented.
-/
namespace Incremental.Marked
open List

/-- A rule that reads one line and does not care whether an LF ends it. -/
theorem self_line {α : Type} {f : Text → α} (same : ∀ l x, 10 ∉ l → f (l ++ 10 :: x) = f l) (s : Text) :
    f (line s) = f s := by
  by_cases has : 10 ∈ s
  · obtain ⟨l, b, rfl, single⟩ := first_line' has
    rw [line_line single, same l b single]
  · rw [line, takeWhile_all]
    intro u h
    simp only [bne_iff_ne, ne_eq]
    rintro rfl
    exact has h
where
  first_line' {t : Text} (lf : 10 ∈ t) : ∃ l r, t = l ++ 10 :: r ∧ 10 ∉ l := by
    have single : 10 ∉ line t := fun inside => by
      simpa using all_eq_true.mp (all_takeWhile (p := (· != 10)) (l := t)) 10 inside
    have more : rest t ≠ [] := by
      intro none
      have whole := line_rest t
      rw [none, append_nil] at whole
      exact single (by rw [whole]; exact lf)
    exact ⟨line t, next t, by rw [← next_eq more, line_rest], single⟩

theorem within_self {most : Nat} {test : Text → Bool}
    (same : ∀ l x, test (l ++ 10 :: x) = test l) (s : Text) : within most test (line s) = within most test s :=
  self_line (fun l x _ => by
    unfold within
    rw [indent_line, drop_line (indent_le l), same]) s

theorem indent_self (s : Text) : indent (line s) = indent s := self_line (fun _ _ _ => indent_line) s

theorem listStart_self (most : Nat) (s : Text) : listStart most (line s) = listStart most s :=
  within_self (fun l x => by rw [bullet_line, drop_line (bullet_le l), breaks_line]) s

theorem headingStart_self (most : Nat) (s : Text) : headingStart most (line s) = headingStart most s :=
  within_self (fun l x => by
    dsimp only
    rw [takeWhile_line (by decide), drop_line (takeWhile_prefix _).length_le, breaks_line]) s

theorem fenceStart_self (most : Nat) (s : Text) : fenceStart most (line s) = fenceStart most s :=
  within_self (fun l x => by
    rw [isPrefixOf_line (by decide), isPrefixOf_line (by decide), line_eq]) s

/-- `i` spaces and then a heading, a fence or a list item with text. -/
def Opens (i : Nat) (Y : Text) : Prop := Block i Y ∨ ∃ label, Entry i label Y

/-- No indentation and no list item. -/
structure Calm (Y : Text) : Prop where
  lead : ∃ u, Lead 0 u Y
  other : listStart 3 Y = false

section
variable {i : Nat} {Y X Z : Text} {shape : Shape} {opens : Option (Nat → Int) → Text → Bool} {ahead : Nat}
  {s : Loop}

theorem Opens.lead (here : Opens i Y) : ∃ u, Lead i u Y := by
  rcases here with block | ⟨label, entry⟩
  · obtain ⟨u, lead, _⟩ := block.lead; exact ⟨u, lead⟩
  · obtain ⟨u, lead, _⟩ := entry.lead; exact ⟨u, lead⟩

theorem Opens.stops (here : Opens i Y) (near : i ≤ shape.most) : shape.stops (line Y) = true := by
  unfold Shape.stops
  rw [listStart_self, headingStart_self, fenceStart_self]
  rcases here with block | ⟨label, entry⟩
  · have := block.starts _ near
    rw [Bool.or_eq_true] at this
    rcases this with h | h <;> simp [h]
  · simp [entry.listStart near]

theorem expandTabs_spaces (column n : Nat) : expandTabs column (replicate n 32) = replicate n 32 := by
  induction n generalizing column with
  | zero => rfl
  | succ n ih => rw [replicate_succ, expandTabs, ih]; rfl

theorem search_lead {u : UInt16} {t : Text} (shown : blankUnit u = false) :
    search (expandIndent 0 (replicate i 32 ++ u :: t)) = i := by
  have tab := blank_tab shown
  have pad : (replicate i 32 ++ u :: t).takeWhile spaceTab = replicate i 32 := by
    rw [takeWhile_append_of_pos (fun v m => by rw [eq_of_mem_replicate m]; decide),
      takeWhile_cons_of_neg (by simp [tab]), append_nil]
  have other : u ≠ 32 := by rintro rfl; revert shown; decide
  have same : expandIndent 0 (replicate i 32 ++ u :: t) = replicate i 32 ++ u :: t := by
    unfold expandIndent
    dsimp only
    rw [pad, expandTabs_spaces, drop_left' rfl]
  unfold search
  rw [same, indent_spaces' other]
  simp

theorem Lead.shownLine {u : UInt16} (lead : Lead i u Y) : blank (Marked.line Y) = false := by
  obtain ⟨t, first, _⟩ := lead.line
  rw [first]
  exact all_eq_false.mpr ⟨u, by simp, by simp [blank_tab lead.shown]⟩

/-- Every rule that ends an item allows only so many spaces. -/
theorem stops_far {l : Text} (far : shape.most < indent l) : shape.stops l = false := by
  have no (test : Text → Bool) : within shape.most test l = false := by
    unfold within
    simp only [Bool.and_eq_false_iff, decide_eq_false_iff_not]
    exact .inl (by omega)
  simp [Shape.stops, listStart, quoteStart, fenceStart, headingStart, htmlStart, hr, no]

theorem Opens.next (here : Opens i Y) (width : 0 < shape.width) :
    i ≤ shape.most ∧ Loop.next shape opens ahead s (line Y) = (s, false) ∨
      shape.most < i ∧ (Loop.next shape opens ahead s (line Y)).2 = true := by
  by_cases near : i ≤ shape.most
  · left
    refine ⟨near, ?_⟩
    unfold Loop.next
    rw [here.stops near]; rfl
  · right
    refine ⟨by omega, ?_⟩
    obtain ⟨u, lead⟩ := here.lead
    obtain ⟨t, first, _⟩ := lead.line
    have inside : shape.width ≤ i := by
      have := lead.near
      unfold Shape.most at near
      omega
    unfold Loop.next
    rw [stops_far (by rw [indent_self, lead.pad.1]; omega), first]
    dsimp only
    rw [search_lead lead.shown]
    simp [inside]

/-- After a blank line an item needs indentation. -/
theorem Calm.next (calm : Calm Y) (width : 0 < shape.width) (known : s.blank = true) :
    Loop.next shape opens ahead s (line Y) = (s, false) := by
  obtain ⟨u, lead⟩ := calm.lead
  obtain ⟨t, first, _⟩ := lead.line
  have shown := lead.shownLine
  unfold Loop.next
  split
  · rfl
  · rw [shown, first]
    dsimp only
    rw [search_lead lead.shown]
    have : shape.width ≠ 0 := by omega
    simp [this]

theorem Calm.start (calm : Calm Y) (mark : Option UInt16) : itemStart mark Y = false := by
  simp [itemStart, calm.other]

theorem itemStart_nil (mark : Option UInt16) : itemStart mark [] = false := by
  have : listStart 3 [] = false := by decide
  simp [itemStart, this]

/-- No item can go on here, if there was a blank line. -/
theorem Apart.calm (x : Calm X) (z : Z = [] ∨ Calm Z) : Apart true X Z where
  item shape opens ahead s width known _ :=
    ⟨x.next width (known rfl), z.imp_right fun z => z.next width (known rfl)⟩
  start mark _ := by
    rcases z with rfl | z
    · exact itemStart_nil mark
    · exact z.start mark

/-- The line starts another block. -/
theorem Apart.start_block {isBlank : Bool} (x : Opens i X)
    (z : Z = [] ∨ Opens i Z ∨ isBlank = true ∧ Calm Z)
    (start : ∀ mark, itemStart mark X = false → itemStart mark Z = false) : Apart isBlank X Z where
  item shape opens ahead s width known stop := by
    rcases x.next (opens := opens) (ahead := ahead) (s := s) width with ⟨near, eq⟩ | ⟨_, on⟩
    · refine ⟨eq, z.imp_right fun z => ?_⟩
      rcases z with z | ⟨isBlank, z⟩
      · rcases z.next (opens := opens) (ahead := ahead) (s := s) width with ⟨_, eq⟩ | ⟨far, _⟩
        · exact eq
        · omega
      · exact z.next width (known isBlank)
    · rw [on] at stop; contradiction
  start := start

end

end Incremental.Marked
