import Incremental.Marked.Beside

/-!
# Other text behind the cut

`Cut.follows` says which text can replace the one behind a cut. Here this becomes facts
about the first line: the new text starts like the old one, or there is a blank line
above it and it starts no list item that could go on.
-/
namespace Incremental.Marked
open List
open Cut (common listHead)

/-- The two texts have the same start, as far as the rules of `Cut` need it. -/
def Shares (X Y : Text) : Prop :=
  X <+: Y ∨ 2 ≤ (common X Y).count 10 ∨ ((common X Y).count 10 = 1 ∧ X.count 10 = 1) ∨
    (X.count 10 = 0 ∧ 60 ∈ common X Y)

theorem common_left (a b : Text) : common a b <+: a := Cut.common_prefix a b

theorem common_right (a b : Text) : common a b <+: b := by
  induction a generalizing b with
  | nil => simp [common]
  | cons u a ih =>
    cases b with
    | nil => simp [common]
    | cons v b =>
      unfold common
      split
      · rename_i same; exact cons_prefix_cons.mpr ⟨same, ih b⟩
      · exact nil_prefix

section
variable {A X Y w : Text}

/-- A proper prefix ends before the last unit. -/
theorem prefix_dropLast {c w : Text} (pre : c <+: w) (other : c ≠ w) : c <+: w.dropLast := by
  obtain ⟨t, rfl⟩ := pre
  have more : t ≠ [] := by rintro rfl; simp at other
  rw [dropLast_append_of_ne_nil more]
  exact prefix_append ..

/-- The shared part has the whole of a short text, or the old text is all shared. -/
theorem Shares.most (h : Shares X Y) (line : 10 ∉ w.dropLast) (tag : 60 ∉ w.dropLast)
    (pre : w <+: X ∨ w <+: Y) : w <+: common X Y ∨ X <+: Y := by
  rcases h with h | h
  · exact .inr h
  left
  have hit : 10 ∈ common X Y ∨ 60 ∈ common X Y := by
    rcases h with h | ⟨h, _⟩ | ⟨_, h⟩
    · exact .inl (count_pos_iff.mp (by omega))
    · exact .inl (count_pos_iff.mp (by omega))
    · exact .inr h
  have both : w <+: common X Y ∨ common X Y <+: w := by
    rcases pre with pre | pre
    · exact prefix_or_prefix_of_prefix pre (common_left X Y)
    · exact prefix_or_prefix_of_prefix pre (common_right X Y)
  rcases both with h | h
  · exact h
  · by_cases same : common X Y = w
    · rw [same]; exact prefix_rfl
    · have short := (prefix_dropLast h same).subset
      rcases hit with hit | hit
      · exact (line (short hit)).elim
      · exact (tag (short hit)).elim

theorem Shares.start (h : Shares X Y) (pre : w <+: X) (line : 10 ∉ w.dropLast) (tag : 60 ∉ w.dropLast) :
    w <+: Y := by
  rcases h.most line tag (.inl pre) with all | all
  · exact all.trans (common_right X Y)
  · exact pre.trans all

theorem Shares.back (h : Shares X Y) (pre : w <+: Y) (line : 10 ∉ w.dropLast) (tag : 60 ∉ w.dropLast) :
    w <+: X ∨ X <+: Y :=
  (h.most line tag (.inr pre)).imp_left (·.trans (common_left X Y))

/-- One or two whole lines. -/
theorem Shares.lines (h : Shares X Y) (pre : w <+: X) (last : w.getLast? = some 10)
    (two : w.count 10 ≤ 2) : w <+: Y := by
  have has : 1 ≤ w.count 10 := count_pos_iff.mpr (mem_of_getLast? last)
  have most := pre.sublist.count_le (10 : UInt16)
  have enough : X <+: Y ∨ w.count 10 ≤ (common X Y).count 10 := by
    rcases h with h | h | ⟨a, b⟩ | ⟨a, _⟩
    · exact .inl h
    · exact .inr (by omega)
    · exact .inr (by omega)
    · omega
  rcases enough with h | enough
  · exact pre.trans h
  rcases prefix_or_prefix_of_prefix pre (common_left X Y) with h | h
  · exact h.trans (common_right X Y)
  · by_cases same : common X Y = w
    · rw [← same]; exact common_right X Y
    · obtain ⟨t, rfl⟩ := h
      have more : t ≠ [] := by rintro rfl; simp at same
      rw [last_append _ more] at last
      have := count_pos_iff.mpr (mem_of_getLast? last)
      rw [count_append] at enough
      omega

theorem follows_cases (h : Cut.follows letterLike A X Y = true) :
    Shares X Y ∨ [10, 10] <:+ A ∧ ((∃ u, Y.head? = some u ∧ Rewind.simple A u = true) ∨
      listHead letterLike (common X Y) = true) := by
  rw [Cut.follows_iff] at h
  unfold Shares
  rcases h with h | h | h | h | h
  · exact .inl (.inl h)
  · exact .inl (.inr (.inl h))
  · exact .inl (.inr (.inr (.inl h)))
  · exact .inl (.inr (.inr (.inr h)))
  · exact .inr h

/-! ## Text that goes on with no list -/

theorem bullet_cases {s : Text} (h : bullet s ≠ 0) :
    (∃ u r, s = u :: r ∧ BlockCuts.bullet u = true ∧ bullet s = 1) ∨
      ∃ d ds p r, s = d :: (ds ++ p :: r) ∧ digit d = true ∧ ds.all digit = true ∧ ds.length ≤ 8 ∧
        BlockCuts.stop p = true ∧ bullet s = ds.length + 2 := by
  unfold bullet at h ⊢
  split at h
  · rename_i mark
    left
    cases s with
    | nil => simp at mark
    | cons u r => exact ⟨u, r, rfl, by simpa using mark, by simp only [mark, ↓reduceIte]⟩
  · rename_i mark
    right
    dsimp only at h ⊢
    split at h
    · rename_i hit
      rw [ite_eq_right mark, ite_eq_left hit]
      simp only [Bool.and_eq_true, decide_eq_true_eq] at hit
      obtain ⟨⟨some, most⟩, stop⟩ := hit
      have whole := drop_prefix (takeWhile_prefix (l := s) digit)
      have all := all_eq_true.mp (all_takeWhile (p := digit) (l := s))
      generalize s.takeWhile digit = ds at *
      generalize s.drop ds.length = t at *
      subst whole
      obtain ⟨d, ds, rfl⟩ := exists_cons_of_ne_nil (length_pos_iff.mp some)
      obtain ⟨p, r, rfl⟩ : ∃ p r, t = p :: r := by
        cases t with
        | nil => simp at stop
        | cons p r => exact ⟨p, r, rfl⟩
      refine ⟨d, ds, p, r, rfl, all d mem_cons_self, all_eq_true.mpr fun v m => all v (mem_cons_of_mem _ m),
        ?_, by simpa using stop, rfl⟩
      rw [length_cons] at most; omega
    · contradiction

theorem breaks_boundary {s : Text} (h : breaks s = true) : BlockCuts.boundary s = true := by
  cases s with
  | nil => rfl
  | cons u s =>
    cases b : BlockCuts.space u with
    | true => exact b
    | false => simp [breaks, space_shown b] at h

/-- Here starts nothing that `BlockCuts` calls an opener. -/
theorem Calm.of_opener {Y : Text} (h : ¬ BlockCuts.Opener Y) (more : Y ≠ []) : Calm Y := by
  obtain ⟨u, t, rfl⟩ := exists_cons_of_ne_nil more
  have shown : blankUnit u = false := by
    cases b : BlockCuts.space u with
    | true => exact (h (.indent u t b)).elim
    | false => exact space_shown b
  have lead : Lead 0 u (u :: t) := ⟨by decide, ⟨t, rfl⟩, shown⟩
  refine ⟨⟨u, lead⟩, Bool.eq_false_iff.mpr fun list => h ?_⟩
  unfold listStart at list
  rw [lead.within (by decide), drop_zero, Bool.and_eq_true, bne_iff_ne] at list
  obtain ⟨some, ends⟩ := list
  rcases bullet_cases some with ⟨v, r, eq, mark, size⟩ | ⟨d, ds, p, r, eq, first, all, short, stop, size⟩
  · obtain ⟨rfl, rfl⟩ := cons.inj eq
    rw [size] at ends
    exact .unordered _ _ mark (breaks_boundary ends)
  · rw [size, eq] at ends
    rw [eq]
    refine .ordered d ds p r first all short stop (breaks_boundary ?_)
    have : (d :: (ds ++ p :: r)).drop (ds.length + 2) = r := by
      rw [show d :: (ds ++ p :: r) = (d :: ds ++ [p]) ++ r by simp]
      exact drop_left' (by simp)
    rw [← this]; exact ends

theorem Calm.of_after (h : BlockCuts.afterList Y = true) : Calm Y := by
  refine .of_opener (fun opens => ?_) (by rintro rfl; revert h; decide)
  exact BlockCuts.no_extension Y [] h (by rwa [append_nil])

theorem Calm.of_simple {u : UInt16} (first : Y.head? = some u) (h : Rewind.simple A u = true) : Calm Y := by
  obtain ⟨t, rfl⟩ : ∃ t, Y = u :: t := by
    cases Y with
    | nil => simp at first
    | cons v t => exact ⟨t, by simpa using first⟩
  exact .of_opener (Rewind.no_opener A u t h).1 (by simp)

theorem Calm.of_strong {u : UInt16} (h : [42, 42, u] <+: Y) : Calm Y := by
  obtain ⟨t, rfl⟩ := h
  have other {s : Text} (opens : BlockCuts.Opener s) (eq : s = 42 :: 42 :: u :: t) : False := by
    cases opens with
    | indent v rest ws =>
      obtain ⟨rfl, _⟩ := cons.inj eq
      revert ws; decide
    | unordered v rest mark ends =>
      obtain ⟨_, rfl⟩ := cons.inj eq
      simp only [BlockCuts.boundary] at ends
      revert ends; decide
    | ordered v ds p rest first =>
      obtain ⟨rfl, _⟩ := cons.inj eq
      revert first; decide
  exact .of_opener (fun opens => other opens rfl) (by simp)

theorem Entry.not_calm {i : Nat} {label : Text} (entry : Entry i label Y) : ¬ Calm Y := fun calm => by
  have := entry.listStart (most := 3) entry.near
  rw [calm.other] at this; contradiction

/-- After a blank line: no list, or the same label without indentation in both texts. -/
theorem gap_cases (h : (∃ u, Y.head? = some u ∧ Rewind.simple A u = true) ∨
      listHead letterLike (common X Y) = true) :
    Calm Y ∨ (∃ label, Entry 0 label X ∧ Entry 0 label Y) := by
  rcases h with ⟨u, first, simple⟩ | head
  · exact .inl (.of_simple first simple)
  · rcases head_cases head with ⟨label, w, pre, mark⟩ | ⟨u, pre⟩
    · exact .inr ⟨label, mark.entry (pre.trans (common_left X Y)), mark.entry (pre.trans (common_right X Y))⟩
    · exact .inl (.of_strong (pre.trans (common_right X Y)))

/-! ## The same block in both texts -/

/-- A shared part that is long enough to decide about the first line. -/
theorem Shares.part (h : Shares X Y) :
    X <+: Y ∨ ∃ c, c <+: X ∧ c <+: Y ∧ (10 ∈ c ∨ 60 ∈ c) := by
  rcases h with h | h
  · exact .inl h
  refine .inr ⟨_, common_left X Y, common_right X Y, ?_⟩
  rcases h with h | ⟨h, _⟩ | ⟨_, h⟩
  · exact .inl (count_pos_iff.mp (by omega))
  · exact .inl (count_pos_iff.mp (by omega))
  · exact .inr h

theorem opener_shared {c : Text} (x : c <+: X) (y : c <+: Y) (hit : 10 ∈ c ∨ 60 ∈ c)
    (h : BlockCuts.Opener Y) : BlockCuts.Opener X := by
  have past {p rest : Text} (y : c <+: p ++ rest) (no : 10 ∉ p ∧ 60 ∉ p) :
      ∃ v t more, rest = v :: t ∧ X = p ++ v :: more := by
    rcases prefix_or_prefix_of_prefix y (prefix_append p rest) with short | ⟨t, rfl⟩
    · rcases hit with hit | hit
      · exact (no.1 (short.subset hit)).elim
      · exact (no.2 (short.subset hit)).elim
    · rcases hit with hit | hit <;>
      · have inside : t ≠ [] := by
          rintro rfl
          simp only [append_nil] at hit
          first | exact no.1 hit | exact no.2 hit
        obtain ⟨v, t, rfl⟩ := exists_cons_of_ne_nil inside
        obtain ⟨more, rfl⟩ := x
        obtain ⟨s, eq⟩ := (prefix_append_right_inj p).mp y
        exact ⟨v, t ++ s, t ++ more, eq.symm, by simp⟩
  have digits {v : UInt16} (h : digit v = true) : v ≠ 10 ∧ v ≠ 60 := by
    constructor <;> rintro rfl <;> revert h <;> decide
  have stops {v : UInt16} (h : BlockCuts.stop v = true) : v ≠ 10 ∧ v ≠ 60 := by
    constructor <;> rintro rfl <;> revert h <;> decide
  cases h with
  | indent u rest ws =>
    cases c with
    | nil => simp at hit
    | cons v c =>
      obtain ⟨rfl, _⟩ := cons_prefix_cons.mp y
      obtain ⟨more, rfl⟩ := x
      exact .indent _ _ ws
  | unordered u rest mark ends =>
    obtain ⟨v, t, more, rfl, rfl⟩ := past (p := [u]) y (by
      constructor <;> intro inside <;>
      · obtain rfl := mem_singleton.mp inside
        revert mark; decide)
    exact .unordered u _ mark ends
  | ordered u ds p rest first all width punct ends =>
    obtain ⟨v, t, more, rfl, eq⟩ := past (p := u :: (ds ++ [p])) (by simpa using y) (by
      constructor <;> intro inside <;>
      · rcases mem_cons.mp inside with rfl | inside
        · first | exact (digits first).1 rfl | exact (digits first).2 rfl
        · rcases mem_append.mp inside with m | m
          · first | exact (digits (all_eq_true.mp all _ m)).1 rfl | exact (digits (all_eq_true.mp all _ m)).2 rfl
          · obtain rfl := mem_singleton.mp m
            first | exact (stops punct).1 rfl | exact (stops punct).2 rfl)
    rw [eq, cons_append, append_assoc]
    exact .ordered u ds p _ first all width punct ends

/-- After a list and a blank line. -/
theorem Shares.after (h : Shares X Y) (x : BlockCuts.afterList X = true) : Calm Y := by
  rcases h.part with ⟨t, rfl⟩ | ⟨c, x', y, hit⟩
  · exact .of_after (BlockCuts.afterList_append X t x)
  · refine .of_opener (fun opens => ?_) ?_
    · exact BlockCuts.no_extension X [] x (by rw [append_nil]; exact opener_shared x' y hit opens)
    · rintro rfl
      rw [prefix_nil.mp y] at hit
      simp at hit

/-- The units of a short text before its last one. -/
theorem Mark.units {i : Nat} {label : Text} (mark : Mark i label w) : 10 ∉ w.dropLast ∧ 60 ∉ w.dropLast := by
  obtain ⟨r, u, rfl, marks, _, _⟩ := mark.text
  have split : (replicate i 32 ++ (label ++ 32 :: (r ++ [u]))).dropLast =
      replicate i 32 ++ (label ++ 32 :: r) := by
    rw [show replicate i 32 ++ (label ++ 32 :: (r ++ [u])) = (replicate i 32 ++ (label ++ 32 :: r)) ++ [u] by simp,
      dropLast_concat]
  have inLabel : ∀ v ∈ label, v ≠ 10 ∧ v ≠ 60 := by
    intro v member
    rcases mark.valid with ⟨u, rfl, hit⟩ | ⟨ds, p, rfl, hit, _, _, all⟩
    · obtain rfl := mem_singleton.mp member
      constructor <;> rintro rfl <;> revert hit <;> decide
    · rcases mem_append.mp member with m | m
      · have hit := all v m
        constructor <;> rintro rfl <;> revert hit <;> decide
      · obtain rfl := mem_singleton.mp m
        constructor <;> rintro rfl <;> revert hit <;> decide
  have all : ∀ v ∈ replicate i 32 ++ (label ++ 32 :: r), v ≠ 10 ∧ v ≠ 60 := by
    intro v member
    simp only [mem_append, mem_cons] at member
    rcases member with m | m | rfl | m
    · rw [eq_of_mem_replicate m]; decide
    · exact inLabel v m
    · decide
    · rcases marks v m with rfl | rfl | rfl <;> decide
  rw [split]
  exact ⟨fun m => (all _ m).1 rfl, fun m => (all _ m).2 rfl⟩

theorem Mark.both {i : Nat} {label : Text} (mark : Mark i label w) (pre : w <+: X) (h : Shares X Y) :
    Entry i label X ∧ Entry i label Y :=
  ⟨mark.entry pre, mark.entry (h.start pre mark.units.1 mark.units.2)⟩

/-- The same block starts in both texts, and it ends everything above it. -/
inductive Twin (X Y : Text) : Prop
  | block (i : Nat) (x : Block i X) (y : Block i Y)
  | entry (i : Nat) (label : Text) (one : Interrupts label) (x : Entry i label X) (y : Entry i label Y)

theorem heading_split {v : Text} (h : Interrupt.atx v = true ∨ Interrupt.headingLine v = true) :
    (10 ∉ v.dropLast ∧ 60 ∉ v.dropLast) ∨ ∃ l, v = l ++ [10] ∧ 10 ∉ l := by
  have run : ∀ u ∈ v.takeWhile (· == 35), u ≠ 10 ∧ u ≠ 60 := by
    intro u member
    obtain rfl : u = 35 := by simpa using all_eq_true.mp all_takeWhile u member
    decide
  have whole := drop_prefix (takeWhile_prefix (l := v) (· == 35))
  rcases h with h | h
  · left
    unfold Interrupt.atx at h
    dsimp only at h
    rw [Bool.and_eq_true] at h
    obtain ⟨_, h⟩ := h
    split at h
    · rename_i u one
      rw [one] at whole
      rw [← whole, dropLast_concat]
      exact ⟨fun m => (run _ m).1 rfl, fun m => (run _ m).2 rfl⟩
    · contradiction
  · right
    unfold Interrupt.headingLine at h
    dsimp only at h
    rw [Bool.and_eq_true] at h
    obtain ⟨_, h⟩ := h
    split at h
    · rename_i title parts
      obtain ⟨eq, single⟩ := two_parts parts
      rw [eq] at whole
      refine ⟨v.takeWhile (· == 35) ++ title, by rw [append_assoc]; exact whole.symm, fun m => ?_⟩
      rcases mem_append.mp m with m | m
      · exact (run _ m).1 rfl
      · exact single m
    · contradiction

theorem spaces_units {i : Nat} {v : UInt16} (m : v ∈ replicate i (32 : UInt16)) : v ≠ 10 ∧ v ≠ 60 := by
  rw [eq_of_mem_replicate m]; decide

/-- One complete line. -/
theorem Shares.line {i : Nat} {l : Text} (h : Shares X Y) (single : 10 ∉ l)
    (pre : replicate i 32 ++ (l ++ [10]) <+: X) : replicate i 32 ++ (l ++ [10]) <+: Y := by
  refine h.lines pre (by simp [getLast?_append]) ?_
  have one : (replicate i (32 : UInt16)).count 10 = 0 :=
    count_eq_zero.mpr fun m => (spaces_units m).1 rfl
  have two : l.count 10 = 0 := count_eq_zero.mpr single
  simp [count_append, one, two]

theorem Twin.of_witness {above : Interrupt.Above} (h : Interrupt.blockWitness above w = true)
    (pre : w <+: X) (s : Shares X Y) : Twin X Y := by
  unfold Interrupt.blockWitness at h
  rw [Bool.or_eq_true] at h
  rcases h with h | h
  · obtain ⟨i, v, near, rfl, _, test⟩ := indented_split h
    rw [Bool.or_eq_true] at test
    have other (starts : ∀ t, Block i (replicate i 32 ++ (v ++ t))) (y : replicate i 32 ++ v <+: Y) :
        Twin X Y := by
      obtain ⟨t, rfl⟩ := pre
      obtain ⟨t', rfl⟩ := y
      rw [append_assoc, append_assoc]
      exact .block i (starts t) (starts t')
    rcases test with h | h
    · have h : Interrupt.atx v = true ∨ Interrupt.headingLine v = true := by
        split at h
        · exact .inr h
        · exact .inl h
      refine other (fun t => .of_heading near h) ?_
      rcases heading_split h with no | ⟨l, rfl, single⟩
      · have more : v ≠ [] := by rintro rfl; revert h; decide
        have drop : (replicate i 32 ++ v).dropLast = replicate i 32 ++ v.dropLast :=
          dropLast_append_of_ne_nil more
        refine s.start pre ?_ ?_ <;> rw [drop, mem_append] <;> rintro (m | m)
        · exact (spaces_units m).1 rfl
        · exact no.1 m
        · exact (spaces_units m).2 rfl
        · exact no.2 m
      · exact s.line single pre
    · refine other (fun t => .of_fence near h) ?_
      unfold Interrupt.fence at h
      split at h
      · rename_i l parts
        obtain ⟨rfl, single⟩ := two_parts parts
        exact s.line single pre
      · contradiction
  · obtain ⟨i, label, mark, one⟩ := Mark.of_item h
    obtain ⟨x, y⟩ := mark.both pre s
    exact .entry i label one x y

theorem Twin.halt (h : Twin X Y) : Halt X ∧ Halt Y := by
  cases h with
  | block i x y => exact ⟨x.halt, y.halt⟩
  | entry i label one x y => exact ⟨x.halt one, y.halt one⟩

/-! ## What stands below a list -/

/-- No item can take in the line behind the cut. `gap` says that there is a blank line
above it. -/
inductive Below (gap : Prop) (X Z : Text) : Prop
  | calm (above : gap) (x : Calm X) (z : Z = [] ∨ Calm Z)
  | block (i : Nat) (x : Block i X) (z : Z = [] ∨ Block i Z ∨ gap ∧ Calm Z)
  | entry (i : Nat) (label : Text) (x : Entry i label X) (z : Z = [] ∨ Entry i label Z ∨ gap ∧ Calm Z)

theorem Block.noList {i : Nat} (block : Block i Y) : listStart 3 Y = false := by
  obtain ⟨u, lead, kind⟩ := block.lead
  obtain ⟨_, t, drop⟩ := lead.pad
  unfold listStart
  rw [lead.within lead.near, drop]
  have : bullet (u :: t) = 0 := by
    have no : BlockCuts.bullet u = false ∧ digit u = false := by
      rcases kind with rfl | rfl | rfl <;> decide
    simp [bullet, no.1, no.2]
  simp [this]

theorem Block.itemStart {i : Nat} (block : Block i Y) (mark : Option UInt16) : itemStart mark Y = false := by
  simp [Marked.itemStart, block.noList]

theorem Below.apart {gap : Prop} {Z : Text} {isBlank : Bool} (h : Below gap X Z)
    (known : gap → isBlank = true) : Apart isBlank X Z := by
  cases h with
  | calm above x z => rw [known above]; exact .calm x z
  | block i x z =>
    refine .start_block (.inl x) (z.imp_right (Or.imp .inl fun h => ⟨known h.1, h.2⟩)) fun mark _ => ?_
    rcases z with rfl | z | ⟨_, z⟩
    · exact itemStart_nil mark
    · exact z.itemStart mark
    · exact z.start mark
  | entry i label x z =>
    refine .start_block (.inr ⟨label, x⟩) (z.imp_right (Or.imp (fun h => .inr ⟨label, h⟩)
      fun h => ⟨known h.1, h.2⟩)) fun mark no => ?_
    rcases z with rfl | z | ⟨_, z⟩
    · exact itemStart_nil mark
    · rw [z.itemStart]; rw [x.itemStart] at no; exact no
    · exact z.start mark

/-- The text below is the same list item, or nothing that a list can take in. -/
theorem Entry.below {i : Nat} {label : Text} {gap : Prop} (x : Entry i label X)
    (y : Entry i label Y ∨ gap ∧ (Calm Y ∨ ∃ label, Entry 0 label X ∧ Entry 0 label Y)) :
    Below gap X Y := by
  rcases y with y | ⟨above, y | ⟨label, x, y⟩⟩
  · exact .entry i label x (.inr (.inl y))
  · exact .entry i label x (.inr (.inr ⟨above, y⟩))
  · exact .entry 0 label x (.inr (.inl y))

theorem Below.none {gap : Prop} (h : Below gap X Y) : Below gap X [] := by
  cases h with
  | calm above x _ => exact .calm above x (.inl rfl)
  | block i x _ => exact .block i x (.inl rfl)
  | entry i label x _ => exact .entry i label x (.inl rfl)

theorem Calm.begins (calm : Calm Y) : Start Y := by
  obtain ⟨u, lead⟩ := calm.lead
  exact lead.start

theorem Below.begins {gap : Prop} (h : Below gap X Y) : Start X ∧ X ≠ [] ∧ Start Y := by
  have block {i : Nat} {Y : Text} (h : Block i Y) : Start Y ∧ Y ≠ [] := by
    obtain ⟨u, lead, _⟩ := h.lead; exact ⟨lead.start, lead.full⟩
  have entry {i : Nat} {label Y : Text} (h : Entry i label Y) : Start Y ∧ Y ≠ [] := by
    obtain ⟨u, lead, _⟩ := h.lead; exact ⟨lead.start, lead.full⟩
  cases h with
  | calm above x z =>
    obtain ⟨u, lead⟩ := x.lead
    refine ⟨lead.start, lead.full, ?_⟩
    rcases z with rfl | z
    · exact .inl rfl
    · exact z.begins
  | block i x z =>
    refine ⟨(block x).1, (block x).2, ?_⟩
    rcases z with rfl | z | z
    · exact .inl rfl
    · exact (block z).1
    · exact z.2.begins
  | entry i label x z =>
    refine ⟨(entry x).1, (entry x).2, ?_⟩
    rcases z with rfl | z | z
    · exact .inl rfl
    · exact (entry z).1
    · exact z.2.begins

end

end Incremental.Marked
