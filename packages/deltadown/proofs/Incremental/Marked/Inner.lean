import Incremental.Marked.SameList

/-!
# The text inside of a container

Lists and quotes read their lines without the markers, and some tabs become spaces.
For two laws it is enough to know little about such a text: it has fewer visible units
than the source, and it has no `]:` or no `[` if the source has none.
-/
namespace Incremental.Marked
open List
open Cut (Quiet)

/-! ## Visible units -/

/-- How many units are not white space. -/
def weight (s : Text) : Nat := s.countP fun u => !blankUnit u

@[simp] theorem weight_nil : weight [] = 0 := rfl

@[simp] theorem weight_append (a b : Text) : weight (a ++ b) = weight a + weight b := countP_append

theorem weight_blank {s : Text} (h : ∀ u ∈ s, blankUnit u = true) : weight s = 0 := by
  rw [weight, countP_eq_zero]
  intro u member
  simp [h u member]

theorem weight_cons (u : UInt16) (s : Text) :
    weight (u :: s) = (if blankUnit u = true then 0 else 1) + weight s := by
  rw [weight, countP_cons, ← weight]
  cases blankUnit u <;> simp <;> omega

@[simp] theorem weight_lf (s : Text) : weight (10 :: s) = weight s := by
  simp [weight_cons, show blankUnit 10 = true by decide]

theorem weight_sub {a b : Text} (h : a.Sublist b) : weight a ≤ weight b := h.countP_le

theorem weight_pos {s : Text} {u : UInt16} (member : u ∈ s) (seen : blankUnit u = false) : 0 < weight s :=
  countP_pos_iff.mpr ⟨u, member, by simp [seen]⟩

theorem weight_le (s : Text) : weight s ≤ s.length := countP_le_length

/-! ## No definition -/

/-- Why no definition can be in a text: no label ends in it, or none starts. -/
def Inert (ends : Bool) (s : Text) : Prop := match ends with
  | true => Quiet s
  | false => 91 ∉ s

theorem inert_nil {k : Bool} : Inert k [] := by
  cases k with
  | true => exact (by decide : Quiet [])
  | false => exact not_mem_nil

theorem inert_sub {k : Bool} {a b : Text} (inert : Inert k b) (h : a <:+: b) : Inert k a := by
  cases k with
  | true => exact fun found => inert (found.trans h)
  | false => exact fun member => inert (h.subset member)

theorem inert_join {k : Bool} {a b : Text} (x : Inert k a) (y : Inert k b)
    (apart : a.getLast? ≠ some 93 ∨ b.head? ≠ some 58) : Inert k (a ++ b) := by
  cases k with
  | false => exact fun found => (mem_append.mp found).elim x y
  | true =>
    intro found
    rcases infix_append_iff_ne_nil.mp found with h | h | ⟨t, r, some, more, eq, suf, pre⟩
    · exact x h
    · exact y h
    · have size := congrArg length eq
      match t, r with
      | [u], [v] =>
        simp only [cons_append, nil_append, cons.injEq, and_true] at eq
        obtain ⟨rfl, rfl⟩ := eq
        obtain ⟨a', rfl⟩ := suf
        obtain ⟨b', rfl⟩ := pre
        simp at apart
      | u :: u' :: t, v :: r => simp at size
      | u :: t, v :: v' :: r => simp at size; omega

/-- Text without brackets before it changes nothing. -/
theorem inert_clean {k : Bool} {a b : Text} (clean : ∀ u ∈ a, u ≠ 93 ∧ u ≠ 91) (inert : Inert k b) :
    Inert k (a ++ b) := by
  refine inert_join ?_ inert (.inl fun last => (clean 93 (mem_of_getLast? last)).1 rfl)
  cases k with
  | true => exact fun found => (clean 93 (found.subset (by simp))).1 rfl
  | false => exact fun member => (clean 91 member).2 rfl

theorem inert_blank {k : Bool} {pad s : Text} (all : ∀ u ∈ pad, blankUnit u = true) (inert : Inert k s) :
    Inert k (pad ++ s) := by
  refine inert_clean (fun u member => ?_) inert
  have := all u member
  constructor <;> (rintro rfl; revert this; decide)

theorem inert_lf {k : Bool} {a b : Text} (x : Inert k a) (y : Inert k b) : Inert k (a ++ 10 :: b) := by
  have pad : ∀ u ∈ ([10] : Text), blankUnit u = true := by simp [blankUnit]
  exact inert_join x (inert_blank pad y) (.inr (by simp))

/-- White space behind it changes nothing either. -/
theorem inert_gap {k : Bool} {a pad : Text} (all : ∀ u ∈ pad, blankUnit u = true) (inert : Inert k a) :
    Inert k (a ++ pad) := by
  refine inert_join inert ?_ (.inr fun first => absurd (all 58 (mem_of_head? first)) (by decide))
  have := inert_blank all (inert_nil (k := k))
  rwa [append_nil] at this

/-! ## Both -/

/-- `t` comes from `s` and has no more than it. -/
def Inner (s t : Text) : Prop := weight t ≤ weight s ∧ ∀ k, Inert k s → Inert k t

/-- `t` comes from `s` without a marker. -/
def Less (s t : Text) : Prop := weight t < weight s ∧ ∀ k, Inert k s → Inert k t

theorem Inner.refl (s : Text) : Inner s s := ⟨Nat.le_refl _, fun _ => id⟩

theorem Inner.trans {s t r : Text} (x : Inner s t) (y : Inner t r) : Inner s r :=
  ⟨Nat.le_trans y.1 x.1, fun k => y.2 k ∘ x.2 k⟩

theorem Less.inner {s t : Text} (x : Less s t) : Inner s t := ⟨Nat.le_of_lt x.1, x.2⟩

theorem Less.trans {s t r : Text} (x : Less s t) (y : Inner t r) : Less s r :=
  ⟨Nat.lt_of_le_of_lt y.1 x.1, fun k => y.2 k ∘ x.2 k⟩

theorem Inner.less {s t r : Text} (x : Inner s t) (y : Less t r) : Less s r :=
  ⟨Nat.lt_of_lt_of_le y.1 x.1, fun k => y.2 k ∘ x.2 k⟩

theorem Inner.part {s t : Text} (h : t <:+: s) : Inner s t := ⟨weight_sub h.sublist, fun _ q => inert_sub q h⟩

theorem Inner.pad {pad : Text} (all : ∀ u ∈ pad, blankUnit u = true) (s : Text) : Inner s (pad ++ s) :=
  ⟨by rw [weight_append, weight_blank all]; omega, fun _ => inert_blank all⟩

theorem Inner.lines {a a' b b' : Text} (x : Inner a a') (y : Inner b b') :
    Inner (a ++ 10 :: b) (a' ++ 10 :: b') :=
  ⟨by have := x.1; have := y.1; simp only [weight_append, weight_lf]; omega,
    fun k q => inert_lf (x.2 k (inert_sub q infix_append_left))
      (y.2 k (inert_sub q ((suffix_cons 10 b).isInfix.trans infix_append_right)))⟩

theorem Less.lines {a a' b b' : Text} (x : Less a a') (y : Inner b b') :
    Less (a ++ 10 :: b) (a' ++ 10 :: b') :=
  ⟨by have := x.1; have := y.1; simp only [weight_append, weight_lf]; omega, (x.inner.lines y).2⟩

/-- The marker is a visible unit before the text. -/
theorem Inner.marker {m s t : Text} (x : Inner s t) {u : UInt16} (member : u ∈ m) (seen : blankUnit u = false) :
    Less (m ++ s) t :=
  ⟨by have := x.1; have := weight_pos member seen; simp only [weight_append]; omega,
    fun k q => x.2 k (inert_sub q infix_append_right)⟩

theorem blank_spaces {n : Nat} : ∀ u ∈ spaces n, blankUnit u = true := fun u member => by
  rw [eq_of_mem_replicate member]; decide

/-! ## Tabs -/

/-- Some blanks of `s` are other blanks in `t`. -/
inductive Fade : Text → Text → Prop
  | nil : Fade [] []
  | keep (u : UInt16) {s t : Text} (more : Fade s t) : Fade (u :: s) (u :: t)
  | fade {u : UInt16} {b s t : Text} (isBlank : blankUnit u = true) (some : b ≠ [])
      (all : ∀ v ∈ b, blankUnit v = true) (more : Fade s t) : Fade (u :: s) (b ++ t)

theorem Fade.refl (s : Text) : Fade s s := by
  induction s with
  | nil => exact .nil
  | cons u s ih => exact .keep u ih

theorem Fade.append {a a' b b' : Text} (x : Fade a a') (y : Fade b b') : Fade (a ++ b) (a' ++ b') := by
  induction x with
  | nil => exact y
  | keep u _ ih => exact .keep u ih
  | fade isBlank some all _ ih => rw [append_assoc]; exact .fade isBlank some all ih

theorem Fade.head {s t : Text} (x : Fade s t) {u : UInt16} (seen : blankUnit u = false)
    (h : t.head? = some u) : s.head? = some u := by
  cases x with
  | nil => exact h
  | keep _ _ => exact h
  | @fade _ b _ _ _ some all _ =>
    cases b with
    | nil => contradiction
    | cons v b =>
      simp only [cons_append, head?_cons, Option.some.injEq] at h
      rw [← h, all v (by simp)] at seen
      contradiction

theorem Fade.inner {s t : Text} (x : Fade s t) : Inner s t := by
  induction x with
  | nil => exact .refl _
  | @keep u s t more ih =>
    refine ⟨by have := ih.1; simp only [weight_cons]; omega, fun k q => ?_⟩
    have here : Inert k [u] := inert_sub q ⟨[], s, rfl⟩
    have after := ih.2 k (inert_sub q (suffix_cons u s).isInfix)
    cases k with
    | false => exact fun member => (mem_append (s := [u]).mp member).elim here after
    | true =>
    refine inert_join (a := [u]) here after ?_
    by_cases close : u = 93
    · right
      intro colon
      have first := more.head (by decide) colon
      cases s with
      | nil => simp at first
      | cons v s =>
        simp only [head?_cons, Option.some.injEq] at first
        subst close first
        exact q ⟨[], s, rfl⟩
    · left; simpa using close
  | @fade u b s t isBlank some all more ih =>
    refine ⟨by have := ih.1; simp only [weight_append, weight_cons, weight_blank all]; omega, fun k q => ?_⟩
    exact inert_blank all (ih.2 k (inert_sub q (suffix_cons u s).isInfix))

theorem expandTabs_fade (column : Nat) (s : Text) : Fade s (expandTabs column s) := by
  induction s generalizing column with
  | nil => exact .nil
  | cons u s ih =>
    unfold expandTabs
    split
    · rename_i tab
      obtain rfl : u = 9 := by simpa using tab
      exact .fade (by decide) (by simp [spaces]; omega) blank_spaces (ih _)
    · exact .keep u (ih _)

theorem expandIndent_fade (column : Nat) (s : Text) : Fade s (expandIndent column s) := by
  unfold expandIndent
  dsimp only
  have whole := drop_prefix (takeWhile_prefix (l := s) spaceTab)
  conv => lhs; rw [← whole]
  exact (expandTabs_fade _ _).append (.refl _)

theorem expandMarkerTabs_fade (n column : Nat) (s : Text) : Fade s (expandMarkerTabs n column s) := by
  induction n generalizing column s with
  | zero => exact .refl _
  | succ n ih =>
    unfold expandMarkerTabs
    dsimp only
    split
    · exact .refl _
    · generalize bullet s + ((s.drop (bullet s)).takeWhile spaceTab).length = k
      conv => lhs; rw [← take_append_drop k s]
      refine (expandTabs_fade _ _).append ?_
      split
      · exact .refl _
      · exact ih _ _

end Incremental.Marked
