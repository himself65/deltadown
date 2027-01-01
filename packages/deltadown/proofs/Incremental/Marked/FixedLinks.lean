import Incremental.Marked.Targets

/-!
# Links that no later text changes

These have a label that only the first bracket behind it can end, and a destination and a title
without special characters.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## What `Settle.simpleLink` says -/

/-- The destination and the title, and nothing in them that opens a span -/
structure Target (href title : Text) : Prop where
  pair : Settle.paired false href = true
  free : ∀ u ∈ href ++ title, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60
  name : ∀ u ∈ title, u ≠ 40 ∧ u ≠ 41

theorem free_units {units text : Text} (h : Settle.free units text = true) : ∀ u ∈ text, u ∉ units := by
  intro u isIn mark
  have : text.any units.contains = true := any_eq_true.mpr ⟨u, isIn, contains_iff_mem.mpr mark⟩
  unfold Settle.free at h
  rw [this] at h
  exact absurd h (by decide)

theorem simple_raw {s : Settle.Span} {text raw : Text} (auto : (s.kind == .link && s.autolink) = false)
    (h : Settle.simpleLink s text raw = true) : ∃ href title : Text, Target href title ∧
      (∀ u ∈ text, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60) ∧
        raw = (if s.kind == .image then [33] else []) ++ linkRaw text href title := by
  unfold Settle.simpleLink at h
  rw [auto] at h
  simp only [Bool.false_eq_true, ↓reduceIte] at h
  obtain ⟨h, whole⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨h, title⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨h, href⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨label, pair⟩ := Bool.and_eq_true_iff.mp h
  refine ⟨s.href, if s.title.isEmpty then [] else [32, 34] ++ s.title ++ [34], ⟨pair, ?_, ?_⟩, ?_, ?_⟩
  · intro u isIn
    rcases mem_append.mp isIn with h | h
    · have := free_units href u h
      simp at this; simp [this]
    · split at h
      · contradiction
      · simp only [cons_append, nil_append, mem_cons, mem_append, not_mem_nil, or_false] at h
        rcases h with rfl | rfl | h | rfl
        · decide
        · decide
        · have := free_units title u h
          simp at this; simp [this]
        · decide
  · intro u h
    split at h
    · contradiction
    · simp only [cons_append, nil_append, mem_cons, mem_append, not_mem_nil, or_false] at h
      rcases h with rfl | rfl | h | rfl
      · decide
      · decide
      · have := free_units title u h
        simp at this; simp [this]
      · decide
  · intro u h
    have := free_units label u h
    simp at this; simp [this]
  · rw [beq_iff_eq.mp whole]
    unfold linkRaw
    simp

/-! ## The label -/

/-- Only the first bracket behind this text can end a label, and no tag and no code starts in it. -/
def SoleEnd (x : Text) : Prop := (∀ w, labelEnds (x ++ 93 :: w).length (x ++ 93 :: w).length 0 (x ++ 93 :: w) = [x.length]) ∧
  ∀ u ∈ x, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60

theorem soleEnd_free {x : Text} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60) : SoleEnd x := by
  refine ⟨fun w => ?_, fun u h => (free u h).2.2⟩
  rw [labelEnds_free (fun u h => by have := free u h; simp [this]) (by simp), Nat.zero_add]

theorem groupSize_free {x : Text} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60)
    (v : UInt16) (w : Text) : groupSize 1 (x ++ 93 :: v :: w) = some (x.length + 1) := by
  induction x with
  | nil => rfl
  | cons u x ih =>
    have no := free u mem_cons_self
    have next := ih fun v h => free v (mem_cons_of_mem _ h)
    cases rest : x ++ 93 :: v :: w with
    | nil => have := congrArg length rest; simp at this
    | cons a t =>
      rw [rest] at next
      rw [cons_append, rest, groupSize, ite_eq_right (by simpa using no.2.2.1), ite_eq_right (by simpa using no.1),
        ite_eq_right (by simpa using no.2.1), next]
      rfl

/-- An image in the label of a link -/
theorem soleEnd_image {alt href title : Text} (free : ∀ u ∈ alt, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60)
    (target : Target href title) : SoleEnd (33 :: linkRaw alt href title) := by
  have inner : ∀ u ∈ 40 :: href ++ title ++ [41], u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 := by
    intro u h
    simp only [cons_append, mem_cons, mem_append, not_mem_nil, or_false] at h
    rcases h with rfl | (h | h) | rfl
    · decide
    · have := target.free u (mem_append_left _ h); simp [this]
    · have := target.free u (mem_append_right _ h); simp [this]
    · decide
  refine ⟨fun w => ?_, ?_⟩
  · have shape : 33 :: linkRaw alt href title ++ 93 :: w = 33 :: 91 :: (alt ++ 93 :: 40 :: (href ++ title ++ 41 :: 93 :: w)) := by
      unfold linkRaw; simp
    have long : ∃ n, (33 :: linkRaw alt href title ++ 93 :: w).length = n + 2 ∧
        alt.length + href.length + title.length + 5 ≤ n + 1 :=
      ⟨_, by rw [shape]; rfl, by simp; omega⟩
    obtain ⟨n, size, enough⟩ := long
    have one : labelEnds (n + 2) (n + 2) 0 (33 :: 91 :: (alt ++ 93 :: 40 :: (href ++ title ++ 41 :: 93 :: w))) =
        ((groupSize 0 (91 :: (alt ++ 93 :: 40 :: (href ++ title ++ 41 :: 93 :: w)))).map fun k =>
          labelEnds n (n + 1) (1 + k) ((91 :: (alt ++ 93 :: 40 :: (href ++ title ++ 41 :: 93 :: w))).drop k)).getD [] := rfl
    have two : groupSize 0 (91 :: (alt ++ 93 :: 40 :: (href ++ title ++ 41 :: 93 :: w))) = some (alt.length + 2) := by
      cases rest : alt ++ 93 :: 40 :: (href ++ title ++ 41 :: 93 :: w) with
      | nil => have := congrArg length rest; simp at this
      | cons a t =>
        have := groupSize_free free 40 (href ++ title ++ 41 :: 93 :: w)
        rw [rest] at this
        rw [groupSize, ite_eq_right (by decide), ite_eq_left (by decide), ite_eq_right (by decide), this]
        rfl
    have three : (91 :: (alt ++ 93 :: 40 :: (href ++ title ++ 41 :: 93 :: w))).drop (alt.length + 2) =
        (40 :: href ++ title ++ [41]) ++ 93 :: w := by
      rw [show alt.length + 2 = alt.length + 1 + 1 by omega, drop_succ_cons, ← drop_drop, drop_left]
      simp
    rw [size, shape, one, two, Option.map_some, three, labelEnds_free inner (by simp; omega)]
    unfold linkRaw
    simp
    omega
  · intro u h
    unfold linkRaw at h
    simp only [cons_append, mem_cons, mem_append, not_mem_nil, or_false] at h
    rcases h with rfl | rfl | ((h | rfl | rfl | h) | h) | rfl
    · decide
    · decide
    · have := free u h; simp [this]
    · decide
    · decide
    · have := target.free u (mem_append_left _ h); simp [this]
    · have := target.free u (mem_append_right _ h); simp [this]
    · decide

/-! ## The rule -/

theorem findSome?_one {α β : Type} (f : α → Option β) (k : α) : [k].findSome? f = f k := by
  rw [findSome?_cons]; cases f k <;> rfl

theorem linkRule_sole {front x : Text} (sole : SoleEnd x) (start : front = [91] ∨ front = [33, 91]) (w : Text) :
    linkRule (front ++ x ++ 93 :: 40 :: w) = (linkTarget w).map fun (href, title, after) =>
      { isImage := front == [33, 91], label := x, href, title,
        size := (front ++ x ++ 93 :: 40 :: w).length - after.length } := by
  have open' : bracketStart (front ++ x ++ 93 :: 40 :: w) = some (front == [33, 91], x ++ 93 :: 40 :: w) := by
    rcases start with rfl | rfl <;> rfl
  have rest : (x ++ 93 :: 40 :: w).drop (x.length + 1) = 40 :: w := by rw [← drop_drop, drop_left]; rfl
  unfold linkRule
  rw [open', Option.bind_some]
  dsimp only
  rw [sole.1 (40 :: w), findSome?_one, rest, take_left]
  rfl

theorem linkRule_more {front x t : Text} {b : Bracket} (sole : SoleEnd x) (start : front = [91] ∨ front = [33, 91])
    (angle : (t.dropWhile blankUnit).head? ≠ some 60) (h : linkRule (front ++ x ++ 93 :: 40 :: t) = some b) :
    b.label = x ∧ b.isImage = (front == [33, 91]) ∧ b.size ≤ (front ++ x ++ 93 :: 40 :: t).length ∧
      ∀ z, linkRule (front ++ x ++ 93 :: 40 :: t ++ z) = some b := by
  rw [linkRule_sole sole start] at h
  obtain ⟨⟨href, title, after⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
  refine ⟨rfl, rfl, Nat.sub_le _ _, fun z => ?_⟩
  have whole : front ++ x ++ 93 :: 40 :: t ++ z = front ++ x ++ 93 :: 40 :: (t ++ z) := by simp
  rw [whole, linkRule_sole sole start, linkTarget_more angle found, Option.map_some]
  dsimp only
  congr 2
  simp only [length_append, length_cons]
  omega

/-- The link and its state are the same with every text behind it. -/
theorem linkPiece_more {front x t : Text} {q : Piece} (sole : SoleEnd x) (start : front = [91] ∨ front = [33, 91])
    (angle : (t.dropWhile blankUnit).head? ≠ some 60)
    (h : linkPiece (deep unicode) {} (front ++ x ++ 93 :: 40 :: t) = some q) :
    (∀ z, linkPiece (deep unicode) {} (front ++ x ++ 93 :: 40 :: t ++ z) = some q) ∧
      q.size = q.token.raw.length ∧ q.state.like {} ∧ q.before = none ∧
        q.size ≤ (front ++ x ++ 93 :: 40 :: t).length ∧
          ∃ info, q.token = .node ((front ++ x ++ 93 :: 40 :: t).take q.size) info
            (deep unicode { inLink := true, emitted := false } x).1 := by
  obtain ⟨b, rule, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨label, image, le, more⟩ := linkRule_more sole start angle rule
  have cut (w : Text) : b.isCut (front ++ x ++ 93 :: 40 :: w) = false := by
    have inner : (front ++ x ++ 93 :: 40 :: w).drop (if b.isImage then 2 else 1) = x ++ 93 :: 40 :: w := by
      rw [image]; rcases start with rfl | rfl <;> rfl
    unfold Bracket.isCut
    rw [inner, label]
    exact endsInTag_free (fun u h => ⟨(sole.2 u h).1, (sole.2 u h).2.1, (sole.2 u h).2.2⟩) (Nat.le_refl _) _
  have whole (z : Text) : front ++ x ++ 93 :: 40 :: t ++ z = front ++ x ++ 93 :: 40 :: (t ++ z) := by simp
  have same (z : Text) : linkPiece (deep unicode) {} (front ++ x ++ 93 :: 40 :: t ++ z) =
      linkPiece (deep unicode) {} (front ++ x ++ 93 :: 40 :: t) := by
    unfold linkPiece
    rw [more, rule, Option.bind_some, Option.bind_some, cut, whole, cut, ← whole]
    unfold outputLink
    rw [take_append_of_le_length le]
  have done : linkPiece (deep unicode) {} (front ++ x ++ 93 :: 40 :: t) = some q := by
    unfold linkPiece; rw [rule]; exact h
  obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
  unfold outputLink at h
  obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
  have calm := deep_plain (unicode := unicode) (s := x) (fun h => (sole.2 _ h).2.2 rfl) { inLink := true, emitted := false }
  rw [label] at h
  cases h
  refine ⟨fun z => (same z).trans done, ?_, ⟨rfl, ?_⟩, rfl, le, _, rfl⟩
  · show b.size = (take b.size _).length
    rw [length_take]; omega
  · dsimp only
    split
    · rfl
    · exact calm.2

/-! ## Links and images -/

/-- The link piece comes before all others, because no escape and no tag starts with its first unit. -/
theorem piece_link {nested : Nested} {s masked : Text} {mails : List (Nat × Nat)} {b : Option Nat} {q : Piece}
    (head : s.headD 0 = 91 ∨ s.headD 0 = 33) (h : linkPiece nested {} s = some q) :
    piece unicode (fun _ => none) nested {} s masked mails b = q := by
  have no : s.headD 0 ≠ 92 ∧ s.headD 0 ≠ 60 := by rcases head with eq | eq <;> (rw [eq]; decide)
  unfold piece
  rw [escape_none no.1, tag_none no.2, h]
  rfl

/-- The unit behind white space in a simple target is no angle bracket. -/
theorem dropWhile_target {a : Text} (free : ∀ u ∈ a, u ≠ 60) (w : Text) :
    ((a ++ 41 :: w).dropWhile blankUnit).head? ≠ some 60 := by
  induction a with
  | nil => rw [nil_append, dropWhile_other (by decide)]; exact fun eq => absurd (Option.some.inj eq) (by decide)
  | cons u a ih =>
    rw [cons_append]
    cases blank : blankUnit u with
    | true => rw [dropWhile_cons_of_pos blank]; exact ih fun v h => free v (mem_cons_of_mem _ h)
    | false => rw [dropWhile_other blank]; exact fun eq => free u mem_cons_self (Option.some.inj eq)

theorem linkRaw_split (label href title w : Text) :
    linkRaw label href title ++ w = [91] ++ label ++ 93 :: 40 :: (href ++ title ++ 41 :: w) := by
  unfold linkRaw; simp

/-- A link or an image with a simple label, destination and title -/
theorem fixes_simple {s : Text} {q : Piece} {image : Bool} {label href title : Text} (h : linkPiece (deep unicode) {} s = some q)
    (target : Target href title) (free : ∀ u ∈ label, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60)
    (raw : q.token.raw = (if image then [33] else []) ++ linkRaw label href title) (part : q.token.raw <+: s) :
    Fixes unicode s q := by
  obtain ⟨w, eq⟩ := part
  have angle : ((href ++ title ++ 41 :: w).dropWhile blankUnit).head? ≠ some 60 :=
    dropWhile_target (fun u h => (target.free u h).2.2.2.2) w
  have shape : s = (if image then [33, 91] else [91]) ++ label ++ 93 :: 40 :: (href ++ title ++ 41 :: w) := by
    rw [← eq, raw, append_assoc, linkRaw_split]; cases image <;> rfl
  have start : (if image then ([33, 91] : Text) else [91]) = [91] ∨ (if image then ([33, 91] : Text) else [91]) = [33, 91] := by
    cases image
    · exact .inl rfl
    · exact .inr rfl
  rw [shape] at h ⊢
  obtain ⟨more, size, calm, before, _⟩ := linkPiece_more (soleEnd_free free) start angle h
  rw [← shape] at more ⊢
  refine ⟨fun z masked mails b => piece_link ?_ (more z), size, calm, before, ?_⟩
  · rw [shape]
    cases image
    · exact .inl rfl
    · exact .inr rfl
  · have simple := scan_link (unicode := unicode) (label := label) (href := href) (title := title)
      (fun u h => by have := free u h; simp [this]) (fun u h => by have := target.free u (mem_append_left _ h); simp [this])
      target.pair (fun u h => by have := target.free u (mem_append_right _ h); have := target.name u h; simp [*]) false
    have long (z : Text) : (s ++ z).drop q.size = w ++ z := by
      rw [← eq, size, append_assoc, drop_left]
    have whole (z : Text) : s ++ z = (if image then [33] else []) ++ (linkRaw label href title ++ (w ++ z)) := by
      rw [← eq, raw]; simp
    refine ⟨(if image then [33] else []) ++ cover (linkRaw label href title).length, ?_, fun z => ?_⟩
    · rw [size, raw, length_append, length_append, cover_length (by unfold linkRaw; simp; omega)]
    · rw [long, whole]
      cases image
      · exact simple (w ++ z)
      · show scan unicode false (33 :: (linkRaw label href title ++ (w ++ z))) = _
        rw [scan_unit (by decide) (by decide) (by decide) (by decide), simple]
        rfl

/-! ## A link around an image -/

theorem fixes_linked {s : Text} {q : Piece} {alt src name href title : Text}
    (h : linkPiece (deep unicode) {} s = some q) (inner : Target src name)
    (free : ∀ u ∈ alt, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60) (target : Target href title)
    (raw : q.token.raw = 91 :: (33 :: linkRaw alt src name ++ 93 :: 40 :: (href ++ title ++ [41])))
    (part : q.token.raw <+: s) : Fixes unicode s q := by
  obtain ⟨w, eq⟩ := part
  have angle : ((href ++ title ++ 41 :: w).dropWhile blankUnit).head? ≠ some 60 :=
    dropWhile_target (fun u h => (target.free u h).2.2.2.2) w
  have shape : s = [91] ++ (33 :: linkRaw alt src name) ++ 93 :: 40 :: (href ++ title ++ 41 :: w) := by
    rw [← eq, raw]; simp
  have keep := h
  rw [shape] at h
  obtain ⟨more, size, calm, before, _⟩ := linkPiece_more (soleEnd_image free inner) (.inl rfl) angle h
  rw [← shape] at more
  refine ⟨fun z masked mails b => piece_link (.inl (by rw [shape]; rfl)) (more z), size, calm, before, ?_⟩
  have simple := scan_link (unicode := unicode) (label := alt) (href := src) (title := name)
    (fun u h => by have := free u h; simp [this]) (fun u h => by have := inner.free u (mem_append_left _ h); simp [this])
    inner.pair (fun u h => by have := inner.free u (mem_append_right _ h); have := inner.name u h; simp [*]) false
  have outer : ∀ u ∈ 93 :: 40 :: (href ++ title ++ [41]), u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60 := by
    intro u h
    simp only [mem_cons, mem_append, not_mem_nil, or_false] at h
    rcases h with rfl | rfl | (h | h) | rfl
    · decide
    · decide
    · have := target.free u (mem_append_left _ h); simp [this]
    · have := target.free u (mem_append_right _ h); simp [this]
    · decide
  refine ⟨91 :: 33 :: (cover (linkRaw alt src name).length ++ 93 :: 40 :: (href ++ title ++ [41])), ?_, fun z => ?_⟩
  · rw [size, raw]
    have : (cover (linkRaw alt src name).length).length = (linkRaw alt src name).length :=
      cover_length (by unfold linkRaw; simp; omega)
    simp only [length_cons, length_append, this, cons_append]
  · have long : (s ++ z).drop q.size = w ++ z := by rw [← eq, size, append_assoc, drop_left]
    have whole : s ++ z = 91 :: 33 :: (linkRaw alt src name ++ (93 :: 40 :: (href ++ title ++ [41]) ++ (w ++ z))) := by
      rw [← eq, raw]; simp
    have first (y : Text) : scan unicode false (91 :: 33 :: (linkRaw alt src name ++ y)) =
        91 :: scan unicode false (33 :: (linkRaw alt src name ++ y)) := by
      have := scan_open (unicode := unicode) (x := [33]) (y := alt ++ 93 :: 40 :: (src ++ name ++ [41] ++ y))
        (fun u h => by rw [mem_singleton.mp h]; decide) false
      have shape : linkRaw alt src name ++ y = 91 :: (alt ++ 93 :: 40 :: (src ++ name ++ [41] ++ y)) := by
        unfold linkRaw; simp
      rw [shape]; exact this
    rw [long, whole, first, scan_unit (by decide) (by decide) (by decide) (by decide), simple, scan_units outer]
    simp only [cons_append, append_assoc]

/-- The first token of a label that is no text stands at its start. -/
theorem deep_first {state : State} {t : Text} {c : Token} {more : List Token} (raw : state.inRaw = false)
    (h : (deep unicode state t).1 = c :: more) (other : c.isWords = false) : c.raw <+: t := by
  rw [deep_pass, pass] at h
  split at h
  · contradiction
  · rename_i full
    dsimp only at h
    rw [pass_last] at h
    obtain ⟨part, words⟩ := piece_written (unicode := unicode) (nested := deep unicode) (state := state)
      (masked := veil unicode t) (mails := emails t.length 0 true t) (before := none) full
    generalize piece unicode (fun _ => none) (deep unicode) state t (veil unicode t) (emails t.length 0 true t) none = p
      at h part words
    have h : glue p.token _ = c :: more := h
    cases kind : p.token.isWords with
    | true =>
      obtain ⟨_, _, _, eq, _⟩ := (words kind).2.2.2.2 raw
      rw [eq] at h
      obtain ⟨_, _, rfl⟩ := glue_head h
      contradiction
    | false =>
      rw [glue_cons (.inl kind)] at h
      cases h
      exact part

/-! ## All links that settle -/

theorem linkPiece_parts {s : Text} {q : Piece} (h : linkPiece (deep unicode) {} s = some q) :
    ∃ label inner raw href title x image, s = (if image then [33, 91] else [91]) ++ inner ∧ label <+: inner ∧ raw <+: s ∧
      q.token = .node raw (.link image false href title x) (deep unicode { inLink := true, emitted := false } label).1 := by
  obtain ⟨b, rule, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨⟨isImage, inner⟩, start, rule⟩ := Option.bind_eq_some_iff.mp rule
  obtain ⟨k, _, rule⟩ := exists_of_findSome?_eq_some rule
  have shape : s = (if isImage then [33, 91] else [91]) ++ inner := by
    unfold bracketStart at start
    split at start
    · cases start; rfl
    · cases start; rfl
    · contradiction
  dsimp only at rule
  split at rule
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp rule
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    unfold outputLink at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact ⟨_, inner, _, _, _, _, isImage, shape, take_prefix _ _, take_prefix _ _, rfl⟩
  · contradiction

theorem viewSpan_image {c : Token} (h : ((viewSpan c).kind == .image) = true) : c.isWords = false ∧ (viewSpan c).raw = c.raw := by
  obtain ⟨raw, info, children⟩ := c
  cases info with
  | link isImage auto href title x => cases isImage <;> exact ⟨rfl, rfl⟩
  | _ => exact absurd h Bool.false_ne_true

/-- No later text changes a link that settles. -/
theorem fixes_link {s : Text} {q : Piece} (h : linkPiece (deep unicode) {} s = some q)
    (whole : Settle.selfContained (viewSpan q.token) = true) : Fixes unicode s q := by
  obtain ⟨label, inner, raw, href, title, x, image, shape, start, part, token⟩ := linkPiece_parts h
  have rawEq : q.token.raw = raw := by rw [token]; rfl
  have plain (simple : Settle.simpleLink (viewSpan q.token) (viewSpan q.token).text (viewSpan q.token).raw = true) :
      Fixes unicode s q := by
    obtain ⟨href', title', target, free, eq⟩ := simple_raw (by rw [token]; cases image <;> rfl) simple
    have kind : ((viewSpan q.token).kind == .image) = image := by rw [token]; cases image <;> rfl
    have same : (viewSpan q.token).raw = q.token.raw := by rw [token]; cases image <;> rfl
    rw [kind, same] at eq
    exact fixes_simple h target free eq (by rw [rawEq]; exact part)
  cases image with
  | true => exact plain (by rw [token] at whole ⊢; exact whole)
  | false =>
    cases list : (deep unicode { inLink := true, emitted := false } label).1 with
    | nil => exact plain (by rw [token, list] at whole ⊢; exact whole)
    | cons c more =>
      cases more with
      | cons d more => exact plain (by rw [token, list] at whole ⊢; exact whole)
      | nil =>
        have whole : (if ((viewSpan c).kind == .image && x == (viewSpan c).raw) = true then
            Settle.simpleLink (viewSpan c) (viewSpan c).text (viewSpan c).raw &&
              Settle.simpleLink (viewSpan q.token) [] (raw.take 1 ++ raw.drop ((viewSpan c).raw.length + 1))
            else Settle.simpleLink (viewSpan q.token) (viewSpan q.token).text (viewSpan q.token).raw) = true := by
          rw [token, list] at whole ⊢; exact whole
        split at whole
        · rename_i image
          obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp whole
          have image := (Bool.and_eq_true_iff.mp image).1
          obtain ⟨other, same⟩ := viewSpan_image image
          obtain ⟨src, name, inside, free, eq⟩ := simple_raw (by rw [beq_iff_eq.mp image]; rfl) one
          obtain ⟨href', title', target, _, rest⟩ := simple_raw (by rw [token]; rfl) two
          have kind : ((viewSpan q.token).kind == .image) = false := by rw [token]; rfl
          rw [image, same] at eq
          rw [kind, same] at rest
          have first : c.raw <+: inner := (deep_first rfl list other).trans start
          obtain ⟨u, r, rfl⟩ : ∃ u r, raw = u :: r := by
            cases raw with
            | nil => rw [drop_nil] at rest; exact absurd rest.symm (cons_ne_nil _ _)
            | cons u r => exact ⟨u, r, rfl⟩
          have rest : u :: r.drop c.raw.length = 91 :: 93 :: 40 :: (href' ++ title' ++ [41]) := by
            rw [drop_succ_cons] at rest
            refine rest.trans ?_
            unfold linkRaw; simp
          obtain ⟨rfl, tail⟩ := cons.inj rest
          have part : 91 :: r <+: 91 :: inner := by rw [shape] at part; exact part
          have long : c.raw.length ≤ r.length := by
            refine Nat.le_of_not_lt fun less => ?_
            rw [drop_eq_nil_of_le (Nat.le_of_lt less)] at tail
            exact cons_ne_nil _ _ tail.symm
          obtain ⟨w, eq'⟩ := prefix_of_prefix_length_le first ((prefix_cons_inj _).mp part) long
          rw [← eq', drop_left] at tail
          refine fixes_linked h inside free target ?_ (by rw [rawEq, shape]; exact part)
          rw [rawEq, ← eq', tail, eq]; rfl
        · exact plain whole

end Incremental.Marked
