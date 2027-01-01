import Incremental.Marked.SettledRuns
import Incremental.Marked.FixedUrls

/-!
# Text before a span that settles

`Settle.advance` goes over a span if it is self-contained and the text behind it fits. Then the
text before the span is the same with every later text: something at the start of the span, or
just behind it, ends every address, and no image starts one unit before it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- What `Settle.advance` asks of a span and the token behind it -/
structure Accepts (a c : Token) : Prop where
  whole : Settle.selfContained (viewSpan a) = true
  apart : (a.raw.getLast?.any Settle.address && c.raw.head?.any Settle.address) = false
  next : ((viewSpan a).kind == .html) = true ∨ (if (viewSpan a).kind == .link && (viewSpan a).autolink then
    Settle.spaced c.raw else Settle.settles c.raw) = true

/-! ## Images -/

theorem findSome_like {α β γ : Type} {f : α → Option β} {g : α → Option γ} {R : β → γ → Prop} {l : List α} {b : β}
    (no : ∀ a, f a = none → g a = none) (yes : ∀ a b, f a = some b → ∃ c, g a = some c ∧ R b c)
    (h : l.findSome? f = some b) : ∃ c, l.findSome? g = some c ∧ R b c := by
  induction l with
  | nil => contradiction
  | cons a l ih =>
    rw [findSome?_cons] at h ⊢
    cases first : f a with
    | none => rw [first] at h; rw [no a first]; exact ih h
    | some b' =>
      obtain ⟨c, eq, rel⟩ := yes a b' first
      rw [first] at h
      cases h
      exact ⟨c, by rw [eq], rel⟩

theorem outputLink_image {nested : Nested} {state : State} {s : Text} {b : Bracket} (image : b.isImage = true)
    (target : Affected.Target) : ∃ q, outputLink nested state s b target = some q ∧ q.token.isWords = false := by
  unfold outputLink
  dsimp only
  rw [ite_eq_right (by rw [image]; exact Bool.false_ne_true)]
  exact ⟨_, rfl, rfl⟩

/-- A link with a `!` before it is an image. -/
theorem linkPiece_bang {nested : Nested} {state : State} {s : Text} {q : Piece}
    (h : linkPiece nested state (91 :: s) = some q) :
    ∃ q', linkPiece nested state (33 :: 91 :: s) = some q' ∧ q'.token.isWords = false := by
  obtain ⟨b, rule, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨b', rule', label, image, link⟩ : ∃ b', linkRule (33 :: 91 :: s) = some b' ∧ b'.label = b.label ∧
      b'.isImage = true ∧ b.isImage = false := by
    unfold linkRule at rule ⊢
    refine findSome_like (R := fun (b b' : Bracket) => b'.label = b.label ∧ b'.isImage = true ∧ b.isImage = false)
      (fun k none => ?_) (fun k b some => ?_) rule
    · dsimp only at none ⊢
      split at none
      · rw [Option.map_eq_none_iff] at none
        rw [none]; rfl
      · rfl
    · dsimp only at some ⊢
      split at some
      · obtain ⟨⟨href, title, after⟩, found, rfl⟩ := Option.map_eq_some_iff.mp some
        rw [found]
        exact ⟨_, rfl, rfl, rfl, rfl⟩
      · contradiction
  have cut : b'.isCut (33 :: 91 :: s) = b.isCut (91 :: s) := by
    unfold Bracket.isCut; rw [label, image, link]; rfl
  obtain ⟨uncut, _⟩ := Option.ite_none_left_eq_some.mp h
  obtain ⟨q', eq, other⟩ := outputLink_image (nested := nested) (state := state) (s := 33 :: 91 :: s) image
    ⟨unescape (if b'.href.head? == some 60 then (b'.href.drop 1).dropLast else b'.href), b'.title.map unescape⟩
  refine ⟨q', Option.bind_eq_some_iff.mpr ⟨b', rule', ?_⟩, other⟩
  rw [ite_eq_right (by rw [cut]; exact uncut)]
  exact eq

/-! ## The guard -/

theorem guard_of {u : Text} {o : Nat} (wall : Walled (u.drop o)) (full : ∃ v ∈ u.drop o, blankUnit v = false) :
    Guard u o := by
  refine ⟨⟨wall.mark, ?_⟩, wall, full⟩
  obtain ⟨v, isIn, no⟩ := full
  refine ⟨v, isIn, ?_⟩
  rintro rfl
  exact absurd no (by decide)

/-- At one of these units every address ends. -/
theorem guard_head {u y : Text} {o : Nat} {a : UInt16} (here : u.drop o = a :: y)
    (isIn : a ∈ ([60, 91, 33, 42, 126, 96] : Text)) : Guard u o := by
  have facts : (!Settle.address a && a != 92) = true ∧ webUnit a = false ∧ blankUnit a = false := by
    simp only [mem_cons, not_mem_nil, or_false] at isIn
    rcases isIn with rfl | rfl | rfl | rfl | rfl | rfl <;> decide
  obtain ⟨wall, web, full⟩ := facts
  obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp wall
  refine guard_of ⟨[], a, y, here, ?_, a, by simp, web⟩ ⟨a, by rw [here]; exact mem_cons_self, full⟩
  unfold barrier
  rw [one, two]; rfl

/-- What settles a span that ends with a unit of an address ends this address. -/
theorem guard_behind {u x r n : Text} {o : Nat} {a : UInt16} (here : u.drop o = a :: x ++ r)
    (web : webUnit a = false) (full : blankUnit a = false) (part : n <+: r) (settles : Settle.settles n = true)
    (apart : n.head?.any Settle.address = false) : Guard u o := by
  obtain ⟨v, w, rfl, opens, _⟩ := settles_firm settles part
  have first : Settle.address v = false := by
    cases n with
    | nil => exact absurd settles (by decide)
    | cons v' n =>
      obtain ⟨z, eq⟩ := part
      obtain ⟨rfl, _⟩ := cons.inj eq
      exact apart
  refine guard_of ⟨a :: x, v, w, here, ?_, a, by simp, web⟩ ⟨a, by rw [here]; simp, full⟩
  have slash : v ≠ 92 := by rintro rfl; exact absurd opens (by decide)
  unfold barrier
  rw [first, bne_iff_ne.mpr slash]; rfl

theorem Accepts.settles {a c : Token} (h : Accepts a c) (kind : ((viewSpan a).kind == .html) = false)
    (auto : ((viewSpan a).kind == .link && (viewSpan a).autolink) = false) : Settle.settles c.raw = true := by
  have next := h.next
  rw [kind, auto] at next
  exact next.resolve_left Bool.false_ne_true

/-- The address at the end of a span ends with it. -/
theorem Accepts.ends {a c : Token} (h : Accepts a c) {v : UInt16} (last : a.raw.getLast? = some v)
    (address : Settle.address v = true) : c.raw.head?.any Settle.address = false := by
  have apart := h.apart
  rw [last, Option.any_some, address] at apart
  exact apart

theorem spaced_split {s : Text} (h : Settle.spaced s = true) : ∃ x y, s = x ++ 32 :: y := by
  unfold Settle.spaced at h
  split at h
  · exact ⟨[], _, rfl⟩
  · exact ⟨[_], _, rfl⟩
  · contradiction

/-- Before a span that settles every address has ended. -/
theorem span_guard {u m : Text} {o : Nat} {b : Option Nat} {q : Piece} {c : Token}
    (mask : veil unicode u = m ++ scan unicode false (u.drop o)) (here : pieceOf unicode u o b = q)
    (other : q.token.isWords = false) (ok : Accepts q.token c) (part : c.raw <+: u.drop (o + q.token.raw.length)) :
    Guard u o := by
  have rule := piece_rule (unicode := unicode) (nested := deep unicode) (state := {}) (s := u.drop o) (masked := veil unicode u)
      (mails := emails u.length 0 true u) (b := b)
  have here' : piece unicode (fun _ => none) (deep unicode) {} (u.drop o) (veil unicode u) (emails u.length 0 true u) b = q := here
  rw [here'] at rule
  have headed {a : UInt16} (isIn : a ∈ ([60, 91, 33, 42, 126, 96] : Text)) (h : (u.drop o).headD 0 = a) : Guard u o := by
    cases list : u.drop o with
    | nil =>
      rw [list] at h
      subst h
      exact absurd isIn (by decide)
    | cons v y =>
      rw [list] at h
      obtain rfl : v = a := h
      exact guard_head list isIn
  rcases rule with ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | h | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | ⟨raw, href, x, children, eq, h⟩
  · generalize list : u.drop o = s at h
    unfold escapePiece at h
    split at h
    · rename_i x rest
      obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h
      have settles := ok.settles rfl rfl
      by_cases address : (units "._+-").contains x = true
      · have address : Settle.address x = true := by
          have list : units "._+-" = [46, 95, 43, 45] := by decide
          rw [list] at address
          simp only [contains_iff_mem, mem_cons, not_mem_nil, or_false] at address
          rcases address with rfl | rfl | rfl | rfl <;> decide
        have part : c.raw <+: rest := by
          have part : c.raw <+: u.drop (o + 2) := part
          rw [← drop_drop, list] at part
          exact part
        exact guard_behind (a := 92) (x := [x]) list (by decide) (by decide) part settles (ok.ends (v := x) rfl address)
      · refine guard_of ⟨[], 92, x :: rest, list, ?_, 92, by simp, by decide⟩ ⟨92, by rw [list]; exact mem_cons_self, by decide⟩
        unfold barrier
        rw [head?_cons, Option.any_some, Bool.eq_false_iff.mpr address]
        decide
    · contradiction
  · refine headed (a := 60) (by decide) (Decidable.byContradiction fun no => ?_)
    rw [tag_none no] at h; contradiction
  · refine Decidable.byCases (headed (a := 91) (by decide)) fun one => Decidable.byCases (headed (a := 33) (by decide)) fun two => ?_
    rw [(brackets_none ⟨one, two⟩).1] at h; contradiction
  · rw [other] at h; contradiction
  · rw [mask] at h
    rcases emphasisPiece_some h with ⟨star | line, size, outer, found, eq⟩ | ⟨tilde, _⟩
    · exact headed (by decide) star
    · obtain ⟨k, x, pos, _, full, _, ⟨r, split⟩, rfl⟩ := emphasis_frame (.inr line) found (eq ▸ ok.whole)
      rw [line] at split
      have raw : q.token.raw = replicate k 95 ++ (x ++ replicate k 95) := by
        rw [eq]
        show (u.drop o).take (2 * k + x.length) = _
        rw [split]; exact (framed_take ..).1
      have settles : Settle.settles c.raw = true := by
        refine ok.settles ?_ ?_ <;> rw [eq] <;> cases outer == 1 <;> rfl
      obtain ⟨k, rfl⟩ : ∃ n, k = n + 1 := ⟨k - 1, by omega⟩
      have last : q.token.raw.getLast? = some 95 := by
        rw [raw, replicate_succ', ← append_assoc, ← append_assoc]; exact getLast?_concat
      refine guard_behind (a := 95) (x := replicate k 95 ++ (x ++ replicate (k + 1) 95)) (r := r) ?_ (by decide) (by decide) ?_
        settles (ok.ends last (by decide))
      · rw [split]; simp [replicate_succ]
      · rw [raw, ← drop_drop, split] at part
        rw [show replicate (k + 1) 95 ++ (x ++ (replicate (k + 1) (95 : UInt16) ++ r)) =
          (replicate (k + 1) 95 ++ (x ++ replicate (k + 1) 95)) ++ r by simp, drop_left] at part
        exact part
    · exact headed (by decide) tilde
  · refine headed (a := 96) (by decide) (Decidable.byContradiction fun no => ?_)
    rw [code_none no] at h; contradiction
  · obtain ⟨some, _⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨x, after, list, start, full⟩ := breakSize_some (by simpa using some)
    obtain ⟨v, isIn, no⟩ : ∃ v ∈ after, blankUnit v = false := by simpa using full
    refine guard_of ?_ ⟨v, by rw [list]; exact mem_append_right _ (mem_cons_of_mem _ isIn), no⟩
    rcases start with rfl | ⟨n, two, rfl⟩
    · refine ⟨[], 92, 10 :: after, list, ?_, 92, by simp, by decide⟩
      have units : (units "._+-").contains 10 = false := by decide
      unfold barrier
      rw [head?_cons, Option.any_some, units]; decide
    · obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩
      refine ⟨[], 32, replicate n 32 ++ 10 :: after, by rw [list]; rfl, ?_, 32, by simp, by decide⟩
      unfold barrier
      rw [show (!Settle.address 32) = true by decide, show ((32 : UInt16) != 92) = true by decide]; rfl
  · rcases h with ⟨_, angle⟩ | ⟨h, _⟩
    · exact headed (by decide) angle
    have spaced : Settle.spaced c.raw = true := by
      have next := ok.next
      rw [eq] at next
      exact next.resolve_left Bool.false_ne_true
    obtain ⟨y, t, split⟩ := spaced_split spaced
    obtain ⟨size, kind, found, ⟨r, list⟩, full, _⟩ := urlPiece_some h
    rw [← drop_drop, ← list, drop_left, split] at part
    obtain ⟨z, rfl⟩ := part
    refine guard_of ⟨q.token.raw ++ y, 32, t ++ z, by rw [← list]; simp, ?_, 32, by simp, by decide⟩ ?_
    · unfold barrier
      rw [show (!Settle.address 32) = true by decide, show ((32 : UInt16) != 92) = true by decide]; rfl
    · cases head : u.drop o with
      | nil => rw [head] at list; exact absurd (append_eq_nil_iff.mp list).1 full
      | cons v s =>
        rw [head] at found
        have first := urlSize_first (v := v) (s := s) (by rw [found]; simp)
        refine ⟨v, mem_cons_self, Bool.eq_false_iff.mpr fun blank => ?_⟩
        simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at blank
        rcases blank with (rfl | rfl) | rfl <;> exact absurd first (by decide)

/-- No text before a token of another kind ends with the `!` of an image. -/
theorem span_image {u : Text} {o p : Nat} {b b' : Option Nat} (other : (pieceOf unicode u o b).token.isWords = false)
    (next : p + 1 = o) (bang : (units "![").isPrefixOf (u.drop p) = true) :
    (pieceOf unicode u p b').token.isWords = false := by
  obtain ⟨s, list⟩ := isPrefixOf_iff_prefix.mp bang
  have marks : units "![" = [33, 91] := by decide
  have list : u.drop p = 33 :: 91 :: s := by rw [← list, marks]; rfl
  have behind : u.drop o = 91 :: s := by rw [← next, ← drop_drop, list]; rfl
  have link : ∃ q, linkPiece (deep unicode) {} (91 :: s) = some q := by
    have rule := piece_rule (unicode := unicode) (nested := deep unicode) (state := {}) (s := u.drop o) (masked := veil unicode u)
      (mails := emails u.length 0 true u) (b := b)
    have other : (piece unicode (fun _ => none) (deep unicode) {} (u.drop o) (veil unicode u) (emails u.length 0 true u)
      b).token.isWords = false := other
    generalize piece unicode (fun _ => none) (deep unicode) {} (u.drop o) (veil unicode u) (emails u.length 0 true u) b = q
      at rule other
    rw [behind] at rule
    rcases rule with ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ | h | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ |
      ⟨_, _, _, _, _, ⟨_, h⟩ | ⟨h, _⟩⟩
    · rw [escape_none (s := 91 :: s) (show (91 : UInt16) ≠ 92 by decide)] at h; contradiction
    · rw [tag_none (s := 91 :: s) (show (91 : UInt16) ≠ 60 by decide)] at h; contradiction
    · exact ⟨_, h⟩
    · rw [other] at h; contradiction
    · rw [(runs_none (s := 91 :: s) (mails := []) (show ¬runMark 91 by decide)).2] at h; contradiction
    · rw [code_none (s := 91 :: s) (show (91 : UInt16) ≠ 96 by decide)] at h; contradiction
    · unfold breakPiece at h
      rw [breakSize_first (by decide) (by decide)] at h; contradiction
    · exact absurd (show (91 : UInt16) = 60 from h) (by decide)
    · obtain ⟨_, _, found, _⟩ := urlPiece_some h
      exact absurd (urlSize_first (by rw [found]; simp)) (by decide)
  obtain ⟨_, link⟩ := link
  obtain ⟨q, image, words⟩ := linkPiece_bang link
  unfold pieceOf piece
  rw [list, escape_none (s := 33 :: 91 :: s) (show (33 : UInt16) ≠ 92 by decide),
    tag_none (s := 33 :: 91 :: s) (show (33 : UInt16) ≠ 60 by decide), image]
  exact words

end Incremental.Marked
