import Incremental.Marked.Fixed

/-!
# Bare links that no later text changes

A space behind a bare link ends it. An address, a domain and a path hold no space.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- No space stands in the first `k` units, and there are as many. -/
def Solid (k : Nat) (s : Text) : Prop := k ≤ s.length ∧ 32 ∉ s.take k

theorem Solid.add {i k : Nat} {x s : Text} (size : x.length = i) (none : 32 ∉ x) (h : Solid k s) : Solid (k + i) (x ++ s) := by
  refine ⟨by rw [length_append]; have := h.1; omega, ?_⟩
  rw [Nat.add_comm, ← size, take_length_add_append]
  exact fun isIn => (mem_append.mp isIn).elim none h.2

theorem domainSize_units {n : Nat} {dots last start : Bool} {s : Text} {k : Nat}
    (h : domainSize n dots last start s = some k) : Solid k s := by
  induction n generalizing dots last start s k with
  | zero => exact absurd h (by simp [domainSize])
  | succ n ih =>
    have stop {c : Bool} {s : Text} (h : (if c = true then some 0 else none) = some k) : Solid k s := by
      obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h
      exact ⟨Nat.zero_le _, by simp⟩
    have go {i : Nat} {x s : Text} {dots last start : Bool} (size : x.length = i) (none : 32 ∉ x)
        (h : (domainSize n dots last start ((x ++ s).drop i)).map (· + i) = some k) : Solid k (x ++ s) := by
      obtain ⟨j, found, rfl⟩ := Option.map_eq_some_iff.mp h
      rw [drop_left' size] at found
      exact (ih found).add size none
    unfold domainSize at h
    dsimp only at h
    split at h
    · rename_i u rest
      split at h
      · exact go (x := [92, 46]) rfl (by decide) h
      · exact stop h
    · rename_i u rest
      split at h
      · exact go (x := [46]) rfl (by decide) h
      · exact stop h
    · rename_i u rest _
      split at h
      · rename_i mark
        refine go (x := [92, u]) rfl ?_ h
        rcases Bool.or_eq_true_iff.mp mark with eq | eq <;> (rw [beq_iff_eq.mp eq]; decide)
      · exact stop h
    · rename_i u rest _ _ _
      split at h
      · rename_i unit
        refine go (x := [u]) rfl (fun isIn => ?_) h
        rw [← mem_singleton.mp isIn] at unit
        exact absurd unit (by decide)
      · exact stop h
    · exact stop h

theorem localSize_units (s : Text) : Solid (localSize s) s := by
  have plain {u : UInt16} (h : (alphanumeric u || (units "._+-").contains u) = true) : 32 ∉ [u] := by
    intro isIn
    rw [← mem_singleton.mp isIn] at h
    exact absurd h (by decide)
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing s with
  | ind n ih =>
    match s with
    | [] => exact ⟨Nat.zero_le _, by simp [localSize]⟩
    | [u] =>
      rw [localSize]
      split
      · rename_i unit; exact ⟨Nat.le_refl _, plain unit⟩
      · exact ⟨Nat.zero_le _, by simp⟩
    | u :: v :: s =>
      simp only [length_cons] at size
      rw [localSize]
      split
      · rename_i unit
        rw [Nat.add_comm]
        exact (ih _ (by rw [length_cons]; omega) (v :: s) rfl).add (x := [u]) rfl (plain unit)
      · split
        · rename_i _ mark
          obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp mark
          rw [Nat.add_comm]
          refine (ih _ (by omega) s rfl).add (x := [u, v]) rfl fun isIn => ?_
          rw [beq_iff_eq.mp one] at isIn
          have : v = 32 := by simpa [eq_comm] using isIn
          rw [this] at two
          exact absurd two (by decide)
        · exact ⟨Nat.zero_le _, by simp⟩

theorem emailSize_units {s : Text} {n : Nat} (h : emailSize s = some n) : Solid n s ∧ 0 < n := by
  obtain ⟨le, units⟩ := localSize_units s
  unfold emailSize at h
  dsimp only at h
  split at h
  · rename_i domain eq
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨k, found, rfl⟩ := Option.map_eq_some_iff.mp h
    have whole : s = s.take (localSize s) ++ [64] ++ domain := by
      conv => lhs; rw [← take_append_drop (localSize s) s, eq]
      simp
    have := (domainSize_units found).add (i := localSize s + 1) (x := s.take (localSize s) ++ [64])
      (by rw [length_append, length_take]; simp; omega) (fun isIn => by
        rcases mem_append.mp isIn with h | h
        · exact units h
        · exact absurd (mem_singleton.mp h) (by decide))
    rw [← whole, ← Nat.add_assoc] at this
    exact ⟨this, Nat.succ_pos _⟩
  · contradiction

/-- The part of `urlSize` for an XMPP address, which can have a path -/
def xmppSize (s : Text) (n : Nat) : Nat :=
  let after := s.drop (n + 5)
  let path := (after.drop 1).takeWhile fun u => alphanumeric u || u == 64 || u == 46
  n + 5 + if after.head? == some 47 && !path.isEmpty then path.length + 1 else 0

/-- The part of `urlSize` for a web address -/
def webSize (s : Text) : Option (Nat × Bare) :=
  let domain := s.drop (webStart s)
  if webStart s != 0 && !invalidDomain 11 domain && domain.head?.any (fun u => alphanumeric u || u == 45)
    then some (webStart s + (domain.takeWhile fun u => !white u && u != 60).length,
      if (units "www.").isPrefixOf s then .www else .other)
    else none

theorem urlSize_parts (s : Text) : urlSize s =
    (((if (units "mailto:").isPrefixOf s then (emailSize (s.drop 7)).map (· + 7)
      else if (units "xmpp:").isPrefixOf s then (emailSize (s.drop 5)).map (xmppSize s) else none).map (·, Bare.other)).or
        ((webSize s).or ((emailSize s).map (·, .email)))) := by
  unfold urlSize webSize webStart xmppSize
  simp only [Option.orElse_eq_orElse, Option.orElse_eq_or]

theorem takeWhile_until {p : UInt16 → Bool} {s : Text} {v : UInt16} (isIn : v ∈ s) (no : p v = false) (z : Text) :
    (s ++ z).takeWhile p = s.takeWhile p :=
  takeWhile_append_not fun all => by rw [all v isIn] at no; contradiction

theorem space_behind {s : Text} {k : Nat} (stop : 32 ∈ s) (none : 32 ∉ s.take k) : 32 ∈ s.drop k := by
  rw [← take_append_drop k s] at stop
  exact (mem_append.mp stop).resolve_left none

theorem webStart_solid (s : Text) : 32 ∉ s.take (webStart s) := by
  have all : (s.take (webStart s)).all webUnit = true := by
    unfold webStart
    split
    · rename_i www
      have www := isPrefixOf_iff_prefix.mp www
      have : s.take 4 = units "www." := (prefix_iff_eq_take.mp www).symm
      rw [this]; decide
    · exact (protocolSize_units s).2
  exact fun isIn => absurd (all_eq_true.mp all 32 isIn) (by decide)

theorem xmppSize_more {s : Text} {n : Nat} (le : n + 5 ≤ s.length) (stop : 32 ∈ s.drop (n + 5)) (z : Text) :
    xmppSize (s ++ z) n = xmppSize s n := by
  unfold xmppSize
  dsimp only
  rw [drop_append_of_le_length le]
  generalize s.drop (n + 5) = t at stop ⊢
  cases t with
  | nil => exact absurd stop not_mem_nil
  | cons a t =>
    by_cases slash : a = 47
    · have inside : 32 ∈ t := (mem_cons.mp stop).resolve_left fun eq => by rw [← eq] at slash; exact absurd slash (by decide)
      have : (t ++ z).takeWhile (fun u => alphanumeric u || u == 64 || u == 46) =
          t.takeWhile fun u => alphanumeric u || u == 64 || u == 46 := takeWhile_until inside (by decide) z
      simp only [cons_append, head?_cons, drop_succ_cons, drop_zero, this]
    · have none : (some a == some 47) = false := by simpa using slash
      simp only [cons_append, head?_cons, none, Bool.false_and]
      rfl

/-- A space ends a bare link. Then more text changes nothing. -/
theorem urlSize_more {s : Text} (h : Walled s) (stop : 32 ∈ s) (z : Text) : urlSize (s ++ z) = urlSize s := by
  obtain ⟨v, isIn, no⟩ := h.mark
  obtain ⟨web, rest⟩ := webStart_fenced h z
  obtain ⟨a, t, more⟩ : ∃ a t, s.drop (webStart s) = a :: t := by
    obtain ⟨x, u, y, eq, _⟩ := web
    exact exists_cons_of_ne_nil (by rw [eq]; simp)
  have one : (units "mailto:").isPrefixOf (s ++ z) = (units "mailto:").isPrefixOf s :=
    isPrefixOf_keep isIn (mark_letters (by decide) no.1)
  have two : (units "xmpp:").isPrefixOf (s ++ z) = (units "xmpp:").isPrefixOf s :=
    isPrefixOf_keep isIn (mark_letters (by decide) no.1)
  have three : (units "www.").isPrefixOf (s ++ z) = (units "www.").isPrefixOf s := www_keep ⟨v, isIn, no⟩ z
  rw [urlSize_parts, urlSize_parts, one, two, emailSize_keep h.fenced]
  have webs : webSize (s ++ z) = webSize s := by
    have inside := space_behind stop (webStart_solid s)
    unfold webSize
    dsimp only
    rw [webStart_keep h, rest, invalidDomain_keep web, three, takeWhile_until inside (by decide), more]
    rfl
  rw [webs]
  congr 2
  split
  · rename_i mail
    have mail := isPrefixOf_iff_prefix.mp mail
    have left := drop_append_of_le_length (l₂ := z) mail.length_le
    have keep := emailSize_keep (h.drop mail (by decide)) z
    rw [← left] at keep
    exact congrArg (Option.map (· + 7)) keep
  · split
    · rename_i mail
      have mail := isPrefixOf_iff_prefix.mp mail
      have left := drop_append_of_le_length (l₂ := z) mail.length_le
      have keep := emailSize_keep (h.drop mail (by decide)) z
      rw [← left] at keep
      have keep : emailSize ((s ++ z).drop 5) = emailSize (s.drop 5) := keep
      rw [keep]
      have five : s.take 5 = units "xmpp:" := (prefix_iff_eq_take.mp mail).symm
      have after := space_behind (k := 5) stop (by rw [five]; decide)
      cases size : emailSize (s.drop 5) with
      | none => rfl
      | some n =>
        obtain ⟨⟨le, none⟩, _⟩ := emailSize_units size
        have behind := space_behind after none
        have le : n ≤ s.length - 5 := by rw [length_drop] at le; exact le
        have five : 5 ≤ s.length := mail.length_le
        rw [drop_drop, Nat.add_comm] at behind
        exact congrArg some (xmppSize_more (by omega) behind z)
    · rfl

/-! ## The token -/

/-- The first unit of a link, which is the last one here, is never cut off. -/
theorem trimLink_last {n : Nat} {t : Text} {v : UInt16} (last : t.getLast? = some v) (word : alphanumeric v = true) :
    (trimLink n t).getLast? = some v := by
  induction n generalizing t with
  | zero => exact last
  | succ n ih =>
    cases t with
    | nil => exact last
    | cons u after =>
      have next (strip : alphanumeric u = false) : (trimLink n after).getLast? = some v := by
        refine ih ?_
        cases after with
        | nil =>
          obtain rfl : u = v := by simpa using last
          rw [strip] at word; exact absurd word (by decide)
        | cons w after => rw [getLast?_cons_cons] at last; exact last
      unfold trimLink
      dsimp only
      split
      · rename_i eq
        split
        · exact last
        · exact next (by rw [beq_iff_eq.mp eq]; decide)
      · split
        · rename_i eq
          split
          · exact last
          · exact next (by rw [beq_iff_eq.mp eq]; decide)
        · split
          · rename_i eq
            split
            · rename_i found
              obtain ⟨_, amp⟩ := Bool.and_eq_true_iff.mp found
              refine ih ?_
              have parts := take_append_drop (after.takeWhile alphanumeric).length after
              generalize after.drop (after.takeWhile alphanumeric).length = before at amp parts ⊢
              cases before with
              | nil => exact absurd amp (by decide)
              | cons a before =>
                obtain rfl : a = 38 := by simpa using amp
                rw [← parts, ← cons_append, getLast?_right (cons_ne_nil _ _)] at last
                cases before with
                | nil => rw [← Option.some.inj last] at word; exact absurd word (by decide)
                | cons w before => rw [getLast?_cons_cons] at last; exact last
            · exact next (by rw [beq_iff_eq.mp eq]; decide)
          · split
            · rename_i isIn
              refine next ?_
              have list : units "?!.,:*_'\"~" = [63, 33, 46, 44, 58, 42, 95, 39, 34, 126] := by decide
              rw [list] at isIn
              have isIn := contains_iff_mem.mp isIn
              simp only [mem_cons, not_mem_nil, or_false] at isIn
              rcases isIn with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide
            · exact last

theorem urlSize_first {v : UInt16} {s : Text} (h : urlSize (v :: s) ≠ none) :
    alphanumeric v = true ∨ (units "._+-").contains v = true ∨ v = 92 := by
  refine Decidable.byContradiction fun no => h ?_
  have word : alphanumeric v = false := by rw [Bool.eq_false_iff]; exact fun h => no (.inl h)
  have start {mark : Text} {a : UInt16} {t : Text} (eq : mark = a :: t) (unit : alphanumeric a = true) :
      mark.isPrefixOf (v :: s) = false := by
    rw [Bool.eq_false_iff]
    intro all
    rw [eq] at all
    rw [(cons_prefix_cons.mp (isPrefixOf_iff_prefix.mp all)).1, word] at unit
    exact absurd unit (by decide)
  have web : webStart (v :: s) = 0 := by
    unfold webStart
    rw [start (show units "www." = 119 :: [119, 119, 46] by decide) (by decide)]
    have : protocolSize (v :: s) = 0 := by
      unfold protocolSize
      have : (v :: s).takeWhile letter = [] := takeWhile_cons_of_neg (by rw [letter_word word]; decide)
      rw [this]
      rfl
    rw [this]; rfl
  have mail : emailSize (v :: s) = none := by
    refine Option.not_isSome_iff_eq_none.mp fun some => ?_
    obtain ⟨a, t, eq, first⟩ := local_first (emailSize_some.mp some).1
    cases eq
    exact no first
  rw [urlSize_none, web, mail, start (show units "mailto:" = 109 :: [97, 105, 108, 116, 111, 58] by decide) (by decide),
    start (show units "xmpp:" = 120 :: [109, 112, 112, 58] by decide) (by decide)]
  exact ⟨rfl, rfl, rfl⟩

theorem urlSize_le {s : Text} {size : Nat} {kind : Bare} (h : urlSize s = some (size, kind)) :
    size ≤ s.length ∧ 0 < size ∧ (kind = .email ∨ s.head?.any alphanumeric = true) := by
  have begins {mark : Text} {a : UInt16} {t : Text} (eq : mark = a :: t) (unit : alphanumeric a = true)
      (h : mark.isPrefixOf s = true) : s.head?.any alphanumeric = true := by
    obtain ⟨w, rfl⟩ := isPrefixOf_iff_prefix.mp h
    rw [eq]; exact unit
  rw [urlSize_parts, Option.or_eq_some_iff, Option.or_eq_some_iff] at h
  rcases h with h | ⟨_, h | ⟨_, h⟩⟩
  · obtain ⟨n, some, eq⟩ := Option.map_eq_some_iff.mp h
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj eq
    split at some
    · rename_i mail
      obtain ⟨n, found, rfl⟩ := Option.map_eq_some_iff.mp some
      have le := (emailSize_units found).1.1
      have long := (isPrefixOf_iff_prefix.mp mail).length_le
      have long : 7 ≤ s.length := long
      rw [length_drop] at le
      exact ⟨by omega, by omega, .inr (begins (show units "mailto:" = 109 :: [97, 105, 108, 116, 111, 58] by decide)
        (by decide) mail)⟩
    · obtain ⟨mail, some⟩ := Option.ite_none_right_eq_some.mp some
      obtain ⟨n, found, rfl⟩ := Option.map_eq_some_iff.mp some
      have le := (emailSize_units found).1.1
      have long := (isPrefixOf_iff_prefix.mp mail).length_le
      have long : 5 ≤ s.length := long
      rw [length_drop] at le
      refine ⟨?_, ?_, .inr (begins (show units "xmpp:" = 120 :: [109, 112, 112, 58] by decide) (by decide) mail)⟩
      · unfold xmppSize
        dsimp only
        split
        · rename_i path
          have size : (s.drop (n + 5)).length = s.length - (n + 5) := length_drop
          cases after : s.drop (n + 5) with
          | nil => rw [after] at path; exact absurd path (by decide)
          | cons a t =>
            rw [after, length_cons] at size
            have := (takeWhile_sublist (l := t) fun u => alphanumeric u || u == 64 || u == 46).length_le
            rw [drop_succ_cons, drop_zero]
            omega
        · omega
      · unfold xmppSize; dsimp only; omega
  · obtain ⟨web, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h
    obtain ⟨web, first⟩ := Bool.and_eq_true_iff.mp web
    obtain ⟨web, _⟩ := Bool.and_eq_true_iff.mp web
    have some : webStart s ≠ 0 := by simpa using web
    have less : webStart s < s.length := by
      refine Nat.lt_of_not_le fun le => ?_
      rw [drop_eq_nil_of_le le] at first
      exact absurd first (by decide)
    have := (takeWhile_sublist (l := s.drop (webStart s)) fun u => !white u && u != 60).length_le
    rw [length_drop] at this
    refine ⟨by omega, by omega, .inr ?_⟩
    unfold webStart at some
    split at some
    · rename_i www; exact begins (show units "www." = 119 :: [119, 119, 46] by decide) (by decide) www
    · cases s with
      | nil => exact absurd rfl some
      | cons v s =>
        cases isLetter : letter v with
        | true => show (letter v || digit v) = true; rw [isLetter]; rfl
        | false =>
          refine absurd ?_ some
          unfold protocolSize
          have : (v :: s).takeWhile letter = [] := takeWhile_cons_of_neg (by rw [isLetter]; decide)
          rw [this]
          rfl
  · obtain ⟨n, found, eq⟩ := Option.map_eq_some_iff.mp h
    cases eq
    exact ⟨(emailSize_units found).1.1, (emailSize_units found).2, .inl rfl⟩

theorem urlPiece_some {s : Text} {q : Piece} (h : urlPiece {} s = some q) : ∃ size kind, urlSize s = some (size, kind) ∧
    q.token.raw <+: s ∧ q.token.raw ≠ [] ∧ q.token.isWords = false ∧ q.size = q.token.raw.length ∧ q.state = {} ∧
      q.before = none := by
  obtain ⟨⟨size, kind⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
  obtain ⟨le, pos, first⟩ := urlSize_le found
  refine ⟨size, kind, found, ?_, ?_, rfl, rfl, rfl, rfl⟩
  · show (if kind == .email then s.take size else (trimLink size (s.take size).reverse).reverse) <+: s
    split
    · exact take_prefix _ _
    · have := reverse_prefix.mpr (trimLink_suffix size (s.take size).reverse)
      rw [reverse_reverse] at this
      exact this.trans (take_prefix _ _)
  · show (if kind == .email then s.take size else (trimLink size (s.take size).reverse).reverse) ≠ []
    split
    · rw [← length_pos_iff, length_take]; omega
    · rename_i web
      have first := first.resolve_left (by simpa using web)
      cases s with
      | nil => exact absurd first (by decide)
      | cons v s =>
        obtain ⟨size, rfl⟩ : ∃ r, size = r + 1 := ⟨size - 1, by omega⟩
        have := trimLink_last (n := size + 1) (t := ((v :: s).take (size + 1)).reverse) (v := v)
          (by rw [take_succ_cons, reverse_cons, getLast?_concat]) first
        intro none
        rw [reverse_eq_nil_iff.mp none] at this
        exact absurd this (by simp)

theorem urlPiece_more {s : Text} (h : Walled s) (stop : 32 ∈ s) (z : Text) : urlPiece {} (s ++ z) = urlPiece {} s := by
  unfold urlPiece
  rw [urlSize_more h stop, protocolSize_keep h.mark]
  cases found : urlSize s with
  | none => rfl
  | some k =>
    obtain ⟨size, kind⟩ := k
    rw [Option.map_some, Option.map_some]
    dsimp only
    rw [take_append_of_le_length (urlSize_le found).1]

theorem breakSize_first {v : UInt16} {s : Text} (slash : v ≠ 92) (space : v ≠ 32) : breakSize (v :: s) = 0 := by
  refine Decidable.byContradiction fun some => ?_
  obtain ⟨x, after, eq, rfl | ⟨n, two, rfl⟩, _⟩ := breakSize_some some
  · exact slash (cons.inj eq).1
  · obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩
    exact space (cons.inj eq).1

/-- A bare link with a space somewhere behind it stays the same. -/
theorem url_lasts {u : Text} {o : Nat} {β : Text → Option Nat} {q : Piece} (guard : Guard u o) (stop : 32 ∈ u.drop o)
    (url : urlPiece {} (u.drop o) = some q) (here : pieceOf unicode u o (β []) = q)
    (free : Settle.free [92, 96, 91, 42, 95, 126, 60] q.token.raw = true) : Lasts unicode u o β q := by
  have less := guard.less
  have drop (z : Text) : (u ++ z).drop o = u.drop o ++ z := drop_append_of_le_length (by omega)
  obtain ⟨size, kind, found, ⟨rest, eq⟩, full, link, long, state, before⟩ := urlPiece_some url
  have units : ∀ a ∈ q.token.raw, Settle.opens a = false := by
    intro a isIn
    rw [Bool.eq_false_iff]
    intro opens
    have : q.token.raw.any ([92, 96, 91, 42, 95, 126, 60] : Text).contains = true := any_eq_true.mpr ⟨a, isIn, opens⟩
    unfold Settle.free at free
    rw [this] at free
    exact absurd free (by decide)
  obtain ⟨v, x, shape⟩ := exists_cons_of_ne_nil full
  have first : Settle.opens v = false := units v (by rw [shape]; exact mem_cons_self)
  have unit := urlSize_first (v := v) (s := x ++ rest) (by rw [← cons_append, ← shape, eq, found]; simp)
  have image : v ≠ 33 := by
    rintro rfl; exact absurd unit (by decide)
  have space : v ≠ 32 := by
    rintro rfl; exact absurd unit (by decide)
  have start (z : Text) : (u ++ z).drop o = v :: (x ++ rest ++ z) := by rw [drop, ← eq, shape]; simp
  have at' (z : Text) (b : Option Nat) : pieceOf unicode (u ++ z) o b =
      (if webAt (u ++ z) o then urlPiece {} ((u ++ z).drop o) else none).getD
        (wordsPiece {} (reach (ahead (emails (u ++ z).length 0 true (u ++ z)) o) ((u ++ z).drop o)) b) := by
    have dull : Dull ((u ++ z).drop o) := by rw [start]; exact dull_unit first fun eq => absurd eq image
    rw [dull.at (by rw [length_append]; omega)]
    have : breakPiece {} ((u ++ z).drop o) = none := by
      unfold breakPiece; rw [start, breakSize_first (opens_units first).1 space]; rfl
    rw [this]; rfl
  have web : webAt u o = true := by
    have := at' [] (β [])
    rw [append_nil, here] at this
    cases web : webAt u o with
    | true => rfl
    | false =>
      rw [web] at this
      rw [this] at link
      exact absurd (show true = false from link) (by decide)
  have same (z : Text) : webAt (u ++ z) o = true := by
    rw [← web]
    unfold webAt
    rw [drop, urlStart_keep guard.wall]
    congr 1
    · rw [Bool.eq_iff_iff, beq_iff_eq, beq_iff_eq]
      exact guard.ahead (Nat.le_refl _) z
    · rw [← eq, shape]; rfl
  refine ⟨fun z => ?_, long, by rw [state]; exact .same _, before, q.token.raw, long.symm, fun z => ?_⟩
  · rw [at', same, ite_eq_left rfl, drop, urlPiece_more guard.wall stop, url]; rfl
  · rw [← drop_drop, drop, long, ← eq, append_assoc, drop_left]
    refine scan_units (fun a isIn => ?_) _
    have := opens_units (units a isIn)
    exact ⟨this.1, this.2.1, this.2.2.1, this.2.2.2.2.2.2⟩

end Incremental.Marked
