import Incremental.Marked.Halts
import Incremental.Settle

/-!
# Where every address ends

A space, a star and many other units are neither part of an address nor of a domain. If
the text has such a unit, the rules for addresses and for links without brackets do not
depend on what follows it.
-/
namespace Incremental.Marked
open List

/-- No address and no domain goes on at this unit with this text after it. -/
def barrier (u : UInt16) (y : Text) : Bool :=
  !Settle.address u && (u != 92 || y.head?.any fun v => !(units "._+-").contains v)

def Fenced (s : Text) : Prop := ∃ x u y, s = x ++ u :: y ∧ barrier u y = true

/-- The units of `mailto:`, `www.` and the start of a web address. -/
def webUnit (u : UInt16) : Bool := letter u || u == 58 || u == 47 || u == 46

/-- The fence is neither in `mailto:` nor in the start of a web address. -/
def Walled (s : Text) : Prop := ∃ x u y, s = x ++ u :: y ∧ barrier u y = true ∧ ∃ v ∈ x ++ [u], webUnit v = false

theorem address_units {u : UInt16} (h : Settle.address u = false) : alphanumeric u = false ∧
    (units "._+-").contains u = false ∧ u ≠ 64 ∧ u ≠ 46 ∧ u ≠ 45 ∧ u ≠ 95 ∧ domainUnit u = false := by
  have ranges : ¬((48 ≤ u.toNat ∧ u.toNat ≤ 57) ∨ (65 ≤ u.toNat ∧ u.toNat ≤ 90) ∨
      (97 ≤ u.toNat ∧ u.toNat ≤ 122)) := by
    intro all
    have : Settle.address u = true := by
      simp only [Settle.address, BlockCuts.digit, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
        UInt16.le_iff_toNat_le]
      simp; omega
    rw [h] at this; contradiction
  have marks : ∀ v ∈ ([46, 95, 43, 64, 45] : Text), u ≠ v := by
    rintro v isIn rfl
    have : Settle.address u = true := by
      rw [Settle.address, contains_iff_mem.mpr isIn, Bool.or_true]
    rw [h] at this; contradiction
  have one : alphanumeric u = false := by
    rw [Bool.eq_false_iff]; exact fun h => ranges (alphanumeric_iff.mp h)
  have dot := marks 46 (by decide)
  have line := marks 95 (by decide)
  have plus := marks 43 (by decide)
  have dash := marks 45 (by decide)
  refine ⟨one, ?_, marks 64 (by decide), dot, dash, line, ?_⟩
  · simp [units, HtmlOpener.units, dot, line, plus, dash]
  · rw [alphanumeric] at one
    simp [domainUnit, wordUnit, one, line, dash]

theorem barrier_units {u : UInt16} {y : Text} (h : barrier u y = true) : Settle.address u = false ∧
    (u = 92 → ∃ v t, y = v :: t ∧ (units "._+-").contains v = false) := by
  obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp h
  refine ⟨by simpa using one, fun eq => ?_⟩
  subst eq
  cases y with
  | nil => contradiction
  | cons v t => exact ⟨v, t, rfl, by simpa using two⟩

theorem barrier_more {u : UInt16} {y : Text} (h : barrier u y = true) (z : Text) : barrier u (y ++ z) = true := by
  obtain ⟨one, two⟩ := barrier_units h
  unfold barrier
  rw [one]
  by_cases slash : u = 92
  · obtain ⟨v, t, rfl, no⟩ := two slash
    rw [cons_append, head?_cons, Option.any_some, no]; simp
  · simp [slash]

theorem Fenced.more {s : Text} (h : Fenced s) (z : Text) : Fenced (s ++ z) := by
  obtain ⟨x, u, y, rfl, h⟩ := h
  exact ⟨x, u, y ++ z, by simp, barrier_more h z⟩

theorem Fenced.before {s : Text} (h : Fenced s) (x : Text) : Fenced (x ++ s) := by
  obtain ⟨w, u, y, rfl, h⟩ := h
  exact ⟨x ++ w, u, y, by simp, h⟩

theorem Walled.before {s : Text} (h : Walled s) (x : Text) : Walled (x ++ s) := by
  obtain ⟨w, u, y, rfl, h, v, isIn, no⟩ := h
  exact ⟨x ++ w, u, y, by simp, h, v, by rw [append_assoc]; exact mem_append_right _ isIn, no⟩

theorem Walled.fenced {s : Text} (h : Walled s) : Fenced s := by
  obtain ⟨x, u, y, eq, h, _⟩ := h; exact ⟨x, u, y, eq, h⟩

/-- The start of a web address ends before the fence. -/
theorem Walled.drop {s m : Text} (h : Walled s) (start : m <+: s)
    (free : m.all webUnit = true) : Fenced (s.drop m.length) := by
  obtain ⟨x, u, y, rfl, h, v, isIn, no⟩ := h
  have short : m.length ≤ x.length := by
    refine Nat.le_of_not_lt fun long => ?_
    have part : x ++ [u] <+: m := prefix_of_prefix_length_le ⟨y, by simp⟩ start (by simp; omega)
    rw [all_eq_true.mp free v (part.subset isIn)] at no; contradiction
  exact ⟨x.drop m.length, u, y, by rw [drop_append_of_le_length short], h⟩

/-! ## Addresses -/

theorem localSize_barrier {u : UInt16} {y : Text} (h : barrier u y = true) : localSize (u :: y) = 0 := by
  obtain ⟨one, two⟩ := barrier_units h
  have := address_units one
  cases y with
  | nil => rw [localSize, this.1, this.2.1]; rfl
  | cons v t =>
    rw [localSize, this.1, this.2.1]
    by_cases slash : u = 92
    · obtain ⟨_, _, eq, no⟩ := two slash
      obtain ⟨rfl, rfl⟩ := cons.inj eq
      rw [no, Bool.and_false]; rfl
    · rw [beq_eq_false_iff_ne.mpr slash]; rfl

theorem localSize_keep {x : Text} {u : UInt16} {y : Text} (h : barrier u y = true) (z : Text) :
    localSize (x ++ u :: y ++ z) = localSize (x ++ u :: y) ∧ localSize (x ++ u :: y) ≤ x.length := by
  generalize size : x.length = k
  induction k using Nat.strongRecOn generalizing x with
  | ind k ih =>
    match x with
    | [] =>
      rw [nil_append, localSize_barrier h, cons_append, localSize_barrier (barrier_more h z)]
      exact ⟨rfl, Nat.zero_le _⟩
    | [a] =>
      have zero := localSize_barrier h
      have more := localSize_barrier (barrier_more h z)
      have no := (address_units (barrier_units h).1).2.1
      simp only [cons_append, nil_append, localSize, no, zero, more, length_singleton, Bool.and_false,
        Bool.false_eq_true, ↓reduceIte] at size ⊢
      split <;> simp; omega
    | a :: b :: x =>
      simp only [length_cons] at size
      have one := ih (x.length + 1) (by omega) (x := b :: x) rfl
      have two := ih x.length (by omega) (x := x) rfl
      simp only [cons_append, localSize] at one ⊢
      rw [one.1, two.1]
      refine ⟨rfl, ?_⟩
      split
      · omega
      · split <;> omega

/-- One step of `domainSize` with more than one unit -/
theorem domainSize_two (n : Nat) (dots last start : Bool) (a b : UInt16) (w : Text) :
    domainSize (n + 1) dots last start (a :: b :: w) =
      let stop := if dots && last then some 0 else none
      if a = 92 ∧ b = 46 ∧ w ≠ [] then
        if alphanumeric (w.headD 0) && !start then (domainSize n true false true w).map (· + 2) else stop
      else if a = 46 then
        if alphanumeric b && !start then (domainSize n true false true (b :: w)).map (· + 1) else stop
      else if a = 92 then
        if b == 45 || b == 95 then (domainSize n dots false false w).map (· + 2) else stop
      else if domainUnit a then (domainSize n dots (alphanumeric a) false (b :: w)).map (· + 1)
      else stop := by
  dsimp only
  conv => lhs; unfold domainSize
  split
  · rename_i eq
    cases eq
    symm
    rw [ite_eq_left ⟨rfl, rfl, by simp⟩]; rfl
  · rename_i eq
    cases eq
    symm
    rw [ite_eq_right (fun h => absurd h.1 (by decide)), ite_eq_left rfl]; rfl
  · rename_i no eq
    cases eq
    have first : ¬((92 : UInt16) = 92 ∧ b = 46 ∧ w ≠ []) := by
      rintro ⟨_, rfl, more⟩
      obtain ⟨c, w, rfl⟩ := exists_cons_of_ne_nil more
      exact no _ _ rfl rfl
    symm
    rw [ite_eq_right first, ite_eq_right (by decide), ite_eq_left rfl]
    rfl
  · rename_i _ two three eq
    cases eq
    have dot : a ≠ 46 := fun h => two _ _ h rfl
    have slash : a ≠ 92 := fun h => three _ _ h rfl
    symm
    rw [ite_eq_right (fun h => slash h.1), ite_eq_right dot, ite_eq_right slash]
    rfl
  · rename_i eq; cases eq

theorem domainSize_barrier {u : UInt16} {y : Text} (h : barrier u y = true) (n : Nat) (dots last start : Bool) :
    domainSize (n + 1) dots last start (u :: y) = if dots && last then some 0 else none := by
  obtain ⟨one, two⟩ := barrier_units h
  have no := address_units one
  cases y with
  | nil =>
    unfold domainSize
    split
    · rename_i eq; cases eq
    · rename_i eq; cases eq
    · rename_i eq; cases eq
    · rename_i eq; cases eq; rw [no.2.2.2.2.2.2]; rfl
    · rename_i eq; cases eq
  | cons v t =>
    rw [domainSize_two]
    dsimp only
    by_cases slash : u = 92
    · obtain ⟨_, _, eq, marks⟩ := two slash
      obtain ⟨rfl, rfl⟩ := cons.inj eq
      have dot : v ≠ 46 := by rintro rfl; exact absurd marks (by decide)
      have line : v ≠ 95 := by rintro rfl; exact absurd marks (by decide)
      have dash : v ≠ 45 := by rintro rfl; exact absurd marks (by decide)
      rw [ite_eq_right fun h => dot h.2.1, ite_eq_right no.2.2.2.1, ite_eq_left slash,
        beq_eq_false_iff_ne.mpr line, beq_eq_false_iff_ne.mpr dash]
      rfl
    · rw [ite_eq_right fun h => slash h.1, ite_eq_right no.2.2.2.1, ite_eq_right slash, no.2.2.2.2.2.2]
      rfl

theorem domainSize_keep {x : Text} {u : UInt16} {y : Text} (h : barrier u y = true) (z : Text) {n i : Nat}
    (one : x.length < n) (two : x.length < i) (dots last start : Bool) :
    domainSize n dots last start (x ++ u :: y ++ z) = domainSize i dots last start (x ++ u :: y) := by
  have no := address_units (barrier_units h).1
  generalize size : x.length = k
  induction k using Nat.strongRecOn generalizing x n i dots last start with
  | ind k ih =>
    obtain ⟨n, rfl⟩ : ∃ j, n = j + 1 := ⟨n - 1, by omega⟩
    obtain ⟨i, rfl⟩ : ∃ j, i = j + 1 := ⟨i - 1, by omega⟩
    match x with
    | [] => rw [nil_append, cons_append, domainSize_barrier h, domainSize_barrier (barrier_more h z)]
    | [a] =>
      have next := ih 0 (by rw [← size]; exact Nat.zero_lt_one) (x := []) (n := n) (i := i) (by simp at one ⊢; omega)
        (by simp at two ⊢; omega) dots (alphanumeric a) false rfl
      have dot (w : Text) : ¬(a = 92 ∧ u = 46 ∧ w ≠ []) := fun h => no.2.2.2.1 h.2.1
      simp only [cons_append, nil_append] at next ⊢
      rw [domainSize_two, domainSize_two]
      simp only [next, no.1, beq_eq_false_iff_ne.mpr no.2.2.2.2.1, beq_eq_false_iff_ne.mpr no.2.2.2.2.2.1, dot,
        Bool.false_and, Bool.or_false, Bool.false_eq_true, ↓reduceIte]
    | a :: b :: x =>
      simp only [length_cons] at one two size
      have next (dots last start : Bool) := ih (x.length + 1) (by omega) (x := b :: x) (n := n) (i := i)
        (by simp; omega) (by simp; omega) dots last start rfl
      have after (dots last start : Bool) := ih x.length (by omega) (x := x) (n := n) (i := i)
        (by omega) (by omega) dots last start rfl
      have head : (x ++ u :: y ++ z).headD 0 = (x ++ u :: y).headD 0 := by cases x <;> rfl
      have more : x ++ u :: y ++ z ≠ [] := by simp
      have more' : x ++ u :: y ≠ [] := by simp
      simp only [cons_append] at next ⊢
      rw [domainSize_two, domainSize_two]
      simp only [cons_append, append_assoc] at next after head more more' ⊢
      simp only [next, after, head, more, more', ne_eq, not_false_eq_true]

theorem emailSize_keep {s : Text} (h : Fenced s) (z : Text) : emailSize (s ++ z) = emailSize s := by
  obtain ⟨x, u, y, rfl, h⟩ := h
  obtain ⟨same, short⟩ := localSize_keep h (x := x) z
  have no := address_units (barrier_units h).1
  unfold emailSize
  rw [same]
  generalize localSize (x ++ u :: y) = n at short
  dsimp only
  have left : (x ++ u :: y).drop n = x.drop n ++ u :: y := drop_append_of_le_length short
  have right : (x ++ u :: y ++ z).drop n = x.drop n ++ u :: y ++ z := by
    rw [append_assoc, drop_append_of_le_length short, ← append_assoc]
  rw [left, right]
  match x.drop n with
  | [] =>
    simp only [nil_append, cons_append]
    split
    · rename_i eq; cases eq; exact absurd rfl no.2.2.1
    · split
      · rename_i eq; cases eq; exact absurd rfl no.2.2.1
      · rfl
  | a :: x =>
    by_cases at' : a = 64
    · subst at'
      have := domainSize_keep h (x := x) z (n := (x ++ u :: y ++ z).length + 1) (i := (x ++ u :: y).length + 1)
        (by simp; omega) (by simp; omega) false false true
      simp only [cons_append] at this ⊢
      rw [this]
    · simp only [cons_append]
      split
      · rename_i eq; cases eq; contradiction
      · split
        · rename_i eq; cases eq; contradiction
        · rfl

/-! ## Domains -/

theorem takeWhile_stop {p : UInt16 → Bool} {u : UInt16} (no : p u = false) (x w : Text) :
    (x ++ u :: w).takeWhile p = x.takeWhile p ∧
      (x ++ u :: w).drop (x.takeWhile p).length = x.dropWhile p ++ u :: w ∧
      (x ++ u :: w).dropWhile p = x.dropWhile p ++ u :: w := by
  induction x with
  | nil => simp [no]
  | cons a x ih =>
    rw [cons_append, takeWhile_cons, takeWhile_cons, dropWhile_cons, dropWhile_cons]
    split
    · rw [ih.1, length_cons, drop_succ_cons, ih.2.1, ih.2.2]; exact ⟨rfl, rfl, rfl⟩
    · exact ⟨rfl, rfl, rfl⟩

theorem invalidDomain_keep {s : Text} (h : Fenced s) (n : Nat) (z : Text) :
    invalidDomain n (s ++ z) = invalidDomain n s := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    obtain ⟨x, u, y, rfl, h⟩ := h
    have no := address_units (barrier_units h).1
    have dot : (some u == some (46 : UInt16)) = false := by simpa using no.2.2.2.1
    have goes (r w : Text) : ((r ++ u :: w).head? == some 46 && ((r ++ u :: w).drop 1).head?.any domainUnit) =
        ((r ++ u :: y).head? == some 46 && ((r ++ u :: y).drop 1).head?.any domainUnit) := by
      match r with
      | [] => rw [nil_append, nil_append, head?_cons, head?_cons, dot]; rfl
      | [a] => rfl
      | a :: b :: r => rfl
    have cut (w : Text) := takeWhile_stop no.2.2.2.2.2.2 x w
    rw [append_assoc, cons_append]
    unfold invalidDomain
    simp only [(cut _).1, (cut _).2.1, goes]
    match x.dropWhile domainUnit with
    | [] => simp only [nil_append, head?_cons, dot, Bool.false_and, Bool.and_false, Bool.false_eq_true, ↓reduceIte]
    | a :: r =>
      have next := ih (s := r ++ u :: y) ⟨r, u, y, rfl, h⟩
      have skip (w : Text) := (takeWhile_stop no.2.2.2.2.2.2 r w).2.2
      simp only [cons_append, append_assoc] at next
      simp only [cons_append, drop_succ_cons, drop_zero, skip, goes, next, head?_cons]

/-! ## Links without brackets -/

theorem protocolSize_units (s : Text) : protocolSize s ≤ s.length ∧
    (s.take (protocolSize s)).all webUnit = true := by
  unfold protocolSize
  dsimp only
  split
  · rename_i both
    obtain ⟨t, eq⟩ := isPrefixOf_iff_prefix.mp (Bool.and_eq_true_iff.mp both).2
    rw [length_map] at eq ⊢
    have whole : s.takeWhile letter ++ (units "://" ++ t) = s := by
      rw [eq]
      conv => lhs; lhs; rw [prefix_iff_eq_take.mp (takeWhile_prefix (l := s) letter)]
      exact take_append_drop _ _
    have size : (s.takeWhile letter ++ units "://").length = (s.takeWhile letter).length + 3 := by
      rw [length_append]; rfl
    have front : s.take ((s.takeWhile letter).length + 3) = s.takeWhile letter ++ units "://" := by
      have := congrArg (List.take ((s.takeWhile letter).length + 3)) whole
      rw [← append_assoc, take_left' size] at this
      exact this.symm
    refine ⟨?_, ?_⟩
    · have := congrArg length whole
      rw [← append_assoc, length_append, size] at this; omega
    · rw [front, all_append, Bool.and_eq_true]
      refine ⟨all_eq_true.mpr fun v h => ?_, by decide⟩
      rw [webUnit, all_eq_true.mp all_takeWhile v h]; rfl
  · exact ⟨Nat.zero_le _, rfl⟩

/-- Where the domain of a web address would start, or zero -/
def webStart (s : Text) : Nat := if (units "www.").isPrefixOf s then 4 else protocolSize s

theorem Walled.mark {s : Text} (h : Walled s) : ∃ v ∈ s, letter v = false ∧ v ≠ 58 ∧ v ≠ 47 := by
  obtain ⟨x, u, y, rfl, _, v, isIn, no⟩ := h
  refine ⟨v, ?_, ?_⟩
  · simp only [mem_append, mem_cons, not_mem_nil, or_false] at isIn ⊢
    rcases isIn with h | h <;> simp [h]
  · have : letter v = false ∧ v ≠ 58 ∧ v ≠ 47 ∧ v ≠ 46 := by simpa [webUnit, and_assoc] using no
    exact ⟨this.1, this.2.1, this.2.2.1⟩

theorem webStart_keep {s : Text} (h : Walled s) (z : Text) : webStart (s ++ z) = webStart s := by
  obtain ⟨v, isIn, no⟩ := h.mark
  unfold webStart
  rw [www_keep ⟨v, isIn, no⟩, protocolSize_keep ⟨v, isIn, no⟩]

theorem webStart_fenced {s : Text} (h : Walled s) (z : Text) : Fenced (s.drop (webStart s)) ∧
    (s ++ z).drop (webStart s) = s.drop (webStart s) ++ z := by
  unfold webStart
  split
  · rename_i www
    have www := isPrefixOf_iff_prefix.mp www
    exact ⟨h.drop www (by decide), drop_append_of_le_length www.length_le⟩
  · obtain ⟨short, free⟩ := protocolSize_units s
    have := h.drop (take_prefix (protocolSize s) s) free
    rw [length_take, Nat.min_eq_left short] at this
    exact ⟨this, drop_append_of_le_length short⟩

theorem urlSize_none (s : Text) : urlSize s = none ↔
    (if (units "mailto:").isPrefixOf s then (emailSize (s.drop 7)).isNone
      else !(units "xmpp:").isPrefixOf s || (emailSize (s.drop 5)).isNone) = true ∧
    (webStart s != 0 && !invalidDomain 11 (s.drop (webStart s)) &&
      (s.drop (webStart s)).head?.any (fun u => alphanumeric u || u == 45)) = false ∧ emailSize s = none := by
  unfold urlSize webStart
  simp only [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.or_eq_none_iff, Option.map_eq_none_iff]
  refine and_congr ?_ (and_congr ?_ Iff.rfl)
  · split
    · simp
    · cases (units "xmpp:").isPrefixOf s <;> simp
  · split <;> simp_all

theorem urlSize_keep {s : Text} (h : Walled s) (z : Text) : urlSize (s ++ z) = none ↔ urlSize s = none := by
  obtain ⟨v, isIn, no⟩ := h.mark
  obtain ⟨web, rest⟩ := webStart_fenced h z
  obtain ⟨a, t, more⟩ : ∃ a t, s.drop (webStart s) = a :: t := by
    obtain ⟨x, u, y, eq, _⟩ := web
    exact exists_cons_of_ne_nil (by rw [eq]; simp)
  have one : (units "mailto:").isPrefixOf (s ++ z) = (units "mailto:").isPrefixOf s :=
    isPrefixOf_keep isIn (mark_letters (by decide) no.1)
  have two : (units "xmpp:").isPrefixOf (s ++ z) = (units "xmpp:").isPrefixOf s :=
    isPrefixOf_keep isIn (mark_letters (by decide) no.1)
  rw [urlSize_none, urlSize_none, webStart_keep h, rest, invalidDomain_keep web, emailSize_keep h.fenced, one, two]
  refine and_congr (Bool.eq_iff_iff.mp ?_) (and_congr ?_ Iff.rfl)
  · split
    · rename_i mail
      have mail := isPrefixOf_iff_prefix.mp mail
      have left := drop_append_of_le_length (l₂ := z) mail.length_le
      have keep := emailSize_keep (h.drop mail (by decide)) z
      rw [← left] at keep
      exact congrArg Option.isNone keep
    · cases mail : (units "xmpp:").isPrefixOf s with
      | false => rfl
      | true =>
        have mail := isPrefixOf_iff_prefix.mp mail
        have left := drop_append_of_le_length (l₂ := z) mail.length_le
        have keep := emailSize_keep (h.drop mail (by decide)) z
        rw [← left] at keep
        exact congrArg Option.isNone keep
  · rw [more]; rfl

theorem urlStart_keep {s : Text} (h : Walled s) (z : Text) : urlStart (s ++ z) = urlStart s := by
  obtain ⟨v, isIn, no⟩ := h.mark
  have mark : ∃ u ∈ s, letter u = false ∧ u ≠ 58 ∧ u ≠ 47 := ⟨v, isIn, no⟩
  unfold urlStart
  rw [protocolSize_keep mark, mailStart_keep mark, www_keep mark]
  congr 1
  cases www : (units "www.").isPrefixOf s with
  | false => rfl
  | true =>
    have www := isPrefixOf_iff_prefix.mp www
    have left := drop_append_of_le_length (l₂ := z) www.length_le
    obtain ⟨x, u, y, eq, _⟩ := h.drop www (by decide)
    change (s ++ z).drop 4 = s.drop 4 ++ z at left
    change s.drop 4 = x ++ u :: y at eq
    rw [left, eq]
    cases x <;> rfl

end Incremental.Marked
