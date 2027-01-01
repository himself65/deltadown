import Incremental.Marked.Cross
import Incremental.Marked.Decode

/-!
# Runs that open nothing

A run of `*`, `_` or `~` before a space is text, and so is `_` after a letter. The pass
takes such a run as one piece or as several, and the last piece can go on behind it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- `v` after the run `u`, or `m` and the last character `b` before it, show that it opens nothing. -/
def Stays (unicode : Unicode) (u v : UInt16) (m : Text) (b : Option Nat) : Prop :=
  BlockCuts.space v = true ∨
    u = 95 ∧ ∃ a, Settle.wordUnit unicode.toUnicode (some a) = true ∧ m.getLast? = some a ∧ b = some a.toNat

theorem space_point {v : UInt16} (h : BlockCuts.space v = true) (s : Text) :
    point (v :: s) = some (v.toNat, 1) ∧ whitePoint v.toNat = true ∧ Plain.high v = false := by
  have white : white v = true := h
  have high : Plain.high v = false := by
    rw [Bool.eq_false_iff]
    intro high
    have range : 55296 ≤ v.toNat ∧ v.toNat ≤ 56319 := by
      simpa [Plain.high, UInt16.le_iff_toNat_le] using high
    simp only [BlockCuts.space, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le,
      contains_eq_mem, mem_cons, not_mem_nil, or_false] at h
    rcases h with (h | h) | h
    · have : v.toNat ≤ 13 := h.2
      omega
    · have : v.toNat ≤ 8202 := h.2
      omega
    · rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> revert range <;> decide
  refine ⟨?_, ?_, high⟩
  · cases s with
    | nil => rfl
    | cons w s => show some (if Plain.high v && Plain.low w then _ else _) = _; rw [high]; rfl
  · unfold whitePoint
    have same : v.toNat.toUInt16 = v := UInt16.ofNat_toNat
    rw [same, white, Bool.and_true]
    exact decide_eq_true v.toNat_lt

theorem word_reads (sound : unicode.Sound) {a : UInt16} (h : Settle.wordUnit unicode.toUnicode (some a) = true) :
    (unicode.letter a.toNat || unicode.number a.toNat || unicode.mark a.toNat || unicode.format a.toNat) = true ∧
      (a.toNat == 42 || a.toNat == 95 || unicode.isBorder a.toNat) = false ∧ a ≠ 42 ∧ a ≠ 95 ∧ a ≠ 126 ∧
      Plain.high a = false ∧ Plain.low a = false := by
  simp only [Settle.wordUnit, Bool.and_eq_true, Bool.not_eq_true', Bool.or_eq_true] at h
  obtain ⟨⟨high, low⟩, word⟩ := h
  obtain ⟨mark, blank⟩ := sound.word _ word
  have other {u : UInt16} (small : u < 128) (isMark : punctuation u = true) : a ≠ u := by
    rintro rfl
    rw [sound.ascii a small, isMark] at mark; contradiction
  have one := other (u := 42) (by decide) (by decide)
  have two := other (u := 95) (by decide) (by decide)
  refine ⟨?_, ?_, one, two, other (by decide) (by decide), high, low⟩
  · rcases word with h | h <;> simp [h]
  · have one : a.toNat ≠ 42 := fun eq => one (UInt16.toNat_inj.mp eq)
    have two : a.toNat ≠ 95 := fun eq => two (UInt16.toNat_inj.mp eq)
    simp [Unicode.isBorder, one, two, mark, blank]

theorem emphasisAt_none (sound : unicode.Sound) {u : UInt16} {start last : Int} {length earlier : Nat}
    {runBefore before : Option Nat} {inRun : Bool} {window : Text} {c : Nat}
    (h : whitePoint c = true ∨ u = 95 ∧ ∃ a, Settle.wordUnit unicode.toUnicode (some a) = true ∧ before = some a.toNat) :
    emphasisAt unicode u start last length earlier runBefore before inRun window c = none := by
  unfold emphasisAt
  refine ite_eq_left ?_
  rcases h with h | ⟨rfl, a, word, rfl⟩
  · have : unicode.side true c = .space := by unfold Unicode.side; rw [ite_eq_left h]
    rw [this]; simp
  · obtain ⟨isWord, isMark, _⟩ := word_reads sound word
    simp only [Option.any_some, isWord, isMark]
    cases unicode.side true c <;> simp <;> decide

theorem deletedAt_none {start last : Int} {length : Nat} {before : Option Nat} {line : Bool} {window : Text} {c : Nat}
    (h : whitePoint c = true) : deletedAt unicode start last length before line window c = none := by
  unfold deletedAt
  refine ite_eq_left ?_
  have : unicode.side false c = .space := by unfold Unicode.side; rw [ite_eq_left h]
  rw [this]; simp

/-! ## A place in a run -/

/-- The run has `d + j` units. `m` is the mask before it. -/
structure Flowing (unicode : Unicode) (t m s : Text) (u v : UInt16) (d j : Nat) : Prop where
  here : t.drop m.length = replicate (d + j) u ++ v :: s
  masked : veil unicode t = m ++ scan unicode false (t.drop m.length)
  mark : runMark u
  other : v ≠ u
  more : 0 < j

section
variable {t m s : Text} {u v : UInt16} {d j : Nat} {b b' : Option Nat}

theorem runMark_units (mark : runMark u) :
    u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60 ∧ u ≠ 33 ∧ u ≠ 38 ∧ u ≠ 32 ∧ u ≠ 10 ∧ alphanumeric u = false ∧ Plain.high u = false ∧ Plain.low u = false ∧ special u = true ∧
      (units "*_~(").contains u = true := by
  rcases (by simpa [runMark] using mark : u = 42 ∨ u = 95 ∨ u = 126) with rfl | rfl | rfl <;> decide

theorem Flowing.place (h : Flowing unicode t m s u v d j) : t.drop (m.length + d) = replicate j u ++ v :: s ∧
    m.length + d + j < t.length ∧ runOf u (t.drop (m.length + d)) = j := by
  have eq : t.drop (m.length + d) = replicate j u ++ v :: s := by
    rw [← drop_drop, h.here, ← replicate_append_replicate, append_assoc]
    exact drop_left' length_replicate
  refine ⟨eq, ?_, ?_⟩
  · have := congrArg length h.here
    simp only [length_drop, length_append, length_replicate, length_cons] at this
    omega
  · rw [eq]; exact runOf_of (by simpa using h.other)

theorem Flowing.next (h : Flowing unicode t m s u v d j) {k : Nat} (less : k < j) :
    Flowing unicode t m s u v (d + k) (j - k) :=
  { h with here := by rw [h.here]; congr 2; omega, more := by omega }

/-- The mask before this place -/
theorem Flowing.prior (h : Flowing unicode t m s u v d j) :
    (veil unicode t).take (m.length + d) = m ++ replicate d u := by
  have no := runMark_units h.mark
  have run := scan_units (unicode := unicode) (x := replicate (d + j) u) (fun w isIn => by
    obtain rfl := eq_of_mem_replicate isIn
    exact ⟨no.1, no.2.1, no.2.2.1, no.2.2.2.1⟩) (v :: s)
  rw [h.masked, h.here, run, take_length_add_append, take_append_of_le_length (by simp), take_replicate,
    Nat.min_eq_left (by omega)]

/-- An address that covers a unit of the run covers its first one. -/
theorem Flowing.noMail (h : Flowing unicode t m s u v d j) (mail : ahead (emails t.length 0 true t) m.length ≠ some 0) :
    ahead (emails t.length 0 true t) (m.length + d) ≠ some 0 := by
  intro eq
  refine mail ?_
  rcases ahead_some.mp eq with ⟨_, i, le, covered⟩ | h
  · refine ahead_some.mpr (.inl ⟨rfl, ?_⟩)
    by_cases before : i ≤ m.length
    · exact ⟨i, before, covered.1, by have := covered.2; omega⟩
    · exfalso
      obtain ⟨e, rfl⟩ : ∃ e, i = m.length + (e + 1) := ⟨i - m.length - 1, by omega⟩
      have less : e + 1 < d + j := by have := h.more; omega
      have drops (k : Nat) (less : k < d + j) : ∃ w, t.drop (m.length + k) = u :: w := by
        obtain ⟨r, eq⟩ : ∃ r, d + j - k = r + 1 := ⟨d + j - k - 1, by omega⟩
        rw [← drop_drop, h.here, drop_append_of_le_length (by simp; omega), drop_replicate, eq, replicate_succ]
        exact ⟨_, rfl⟩
      obtain ⟨w, here⟩ := drops (e + 1) less
      obtain ⟨w', prior⟩ := drops e (by omega)
      obtain ⟨at', mail⟩ := Bool.and_eq_true_iff.mp covered.1
      obtain ⟨a, x, first, word⟩ := local_first (emailSize_local mail).1
      rw [here] at first
      obtain rfl := (cons.inj first).1
      have no := runMark_units h.mark
      have inside : (units "._+-").contains u = true := by
        rcases word with h | h | h
        · rw [no.2.2.2.2.2.2.2.2.1] at h; contradiction
        · exact h
        · exact absurd h no.1
      rw [show m.length + (e + 1) - 1 = m.length + e by omega, prior] at at'
      rcases Bool.or_eq_true_iff.mp at' with h | h
      · simp at h
      · rw [separates, inside] at h
        simp [no.1] at h
  · exact absurd h.1 (by decide)

theorem getLast?_reverse {m : Text} : m.reverse.head? = m.getLast? := head?_reverse

/-- Here starts no emphasis and no deleted text. -/
theorem Flowing.noSpan (sound : unicode.Sound) (h : Flowing unicode t m s u v d j) (stays : Stays unicode u v m b)
    (first : d = 0 → b' = b) {nested : Nested} :
    emphasisPiece unicode nested {} (t.drop (m.length + d)) (veil unicode t) b' = none := by
  obtain ⟨here, less, run⟩ := h.place
  have start : (veil unicode t).length - (t.drop (m.length + d)).length = m.length + d := by
    rw [length_veil, length_drop]; omega
  have rest : (t.drop (m.length + d)).drop j = v :: s := by rw [here]; exact drop_left' length_replicate
  have head : (t.drop (m.length + d)).headD 0 = u := by
    obtain ⟨r, eq⟩ : ∃ r, j = r + 1 := ⟨j - 1, by have := h.more; omega⟩
    rw [here, eq, replicate_succ]; rfl
  have one : emphasis unicode (veil unicode t) b' (t.drop (m.length + d)) = none := by
    rw [emphasis_at]
    dsimp only
    rw [start, head, run, rest, h.prior]
    cases at' : point (v :: s) with
    | none => rfl
    | some q =>
      obtain ⟨c, size⟩ := q
      rw [Option.bind_some]
      refine emphasisAt_none sound ?_
      rcases stays with space | ⟨rfl, a, word, last, rfl⟩
      · obtain ⟨point, white, _⟩ := space_point space s
        rw [point] at at'
        cases at'
        exact .inl white
      · obtain ⟨_, _, _, line, _, _, low⟩ := word_reads sound word
        refine .inr ⟨rfl, a, word, ?_⟩
        have earlier : runOf 95 (m ++ replicate d 95).reverse = d := by
          rw [reverse_append, reverse_replicate]
          exact runOf_of (by rw [head?_reverse, last]; simpa using line)
        rw [earlier]
        by_cases zero : d = 0
        · rw [first zero, zero]; rfl
        · rw [ite_eq_left (by simpa using zero), length_append, length_replicate, Nat.add_sub_cancel, take_left]
          exact lastPoint_single last low
  have two (tilde : u = 126) : deleted unicode (veil unicode t) b' (t.drop (m.length + d)) = none := by
    subst tilde
    rw [deleted_at]
    dsimp only
    rw [run, rest]
    have space : BlockCuts.space v = true := stays.resolve_right fun h => absurd h.1 (by decide)
    obtain ⟨point, white, _⟩ := space_point space s
    rw [point, Option.bind_some]
    exact deletedAt_none white
  unfold emphasisPiece
  dsimp only
  rw [head, one]
  split
  · rfl
  · split
    · rename_i eq; rw [two (by simpa using eq)]; rfl
    · rfl

theorem surplus_cases (mark : runMark (s.headD 0)) (masked : Text) (mails : List (Nat × Nat)) (b : Option Nat) :
    surplusPiece {} s masked mails b = none ∨ ∃ n b', 0 < n ∧ n ≤ runOf (s.headD 0) s ∧
      (b' = b ∨ b' = some (s.headD 0).toNat) ∧ surplusPiece {} s masked mails b = some (plainRun {} s n b') := by
  have pos : 0 < runOf (s.headD 0) s := by
    cases s with
    | nil => exact absurd mark (by decide)
    | cons u s => show 0 < runOf u (u :: s); rw [runOf_cons]; omega
  unfold surplusPiece
  dsimp only
  generalize runOf (s.headD 0) s = run at *
  generalize s.headD 0 = u at *
  have : (u != 42 && u != 95 && u != 126) = false := by
    rcases (by simpa [runMark] using mark : u = 42 ∨ u = 95 ∨ u = 126) with rfl | rfl | rfl <;> rfl
  rw [this, ite_eq_right (by decide)]
  split
  · exact .inl rfl
  · split
    · exact .inr ⟨run, _, pos, Nat.le_refl _, .inr rfl, rfl⟩
    · split
      · exact .inl rfl
      · rename_i no
        simp only [Bool.or_eq_true, decide_eq_true_eq, not_or] at no
        refine .inr ⟨_, _, by omega, by omega, ?_, rfl⟩
        split
        · exact .inl rfl
        · exact .inr rfl

/-! ## The pass over a run -/

theorem Flowing.pieceOf_eq (sound : unicode.Sound) (h : Flowing unicode t m s u v d j) (stays : Stays unicode u v m b)
    (first : d = 0 → b' = b) : pieceOf unicode t (m.length + d) b' =
      (surplusPiece {} (t.drop (m.length + d)) (veil unicode t) (emails t.length 0 true t) b').getD
        ((if ahead (emails t.length 0 true t) (m.length + d) == some 0 then urlPiece {} (t.drop (m.length + d)) else none).getD
          { token := wordsOn (plainText t (m.length + d)) (decode (plainText t (m.length + d)))
            size := plainAt t (m.length + d), state := {}
            before := if (plainText t (m.length + d)).getLast? == some 95 then b' else lastPoint (plainText t (m.length + d)) }) := by
  obtain ⟨here, less, run⟩ := h.place
  have no := runMark_units h.mark
  have words := (wordsPiece_any (t := t) (p := m.length + d) (by omega) b').1
  have start : (veil unicode t).length - (t.drop (m.length + d)).length = m.length + d := by
    rw [length_veil, length_drop]; omega
  have emphasis := h.noSpan sound stays first (nested := deep unicode)
  have plain : plainPiece {} (t.drop (m.length + d)) (veil unicode t).length (emails t.length 0 true t) b' =
      (if ahead (emails t.length 0 true t) (m.length + d) == some 0 then urlPiece {} (t.drop (m.length + d)) else none).getD
        (wordsPiece {} (reach (ahead (emails t.length 0 true t) (m.length + d)) (t.drop (m.length + d))) b') := by
    rw [plain_ahead, start]
    have web : (t.drop (m.length + d)).head?.any (units "hHfFwmx").contains = false := by
      obtain ⟨r, eq⟩ : ∃ r, j = r + 1 := ⟨j - 1, by have := h.more; omega⟩
      rw [here, eq, replicate_succ]
      show (units "hHfFwmx").contains u = false
      rcases (by simpa [runMark] using h.mark : u = 42 ∨ u = 95 ∨ u = 126) with rfl | rfl | rfl <;> decide
    show (if (ahead (emails t.length 0 true t) (m.length + d) == some 0 ||
        ((t.drop (m.length + d)).head?.any (units "hHfFwmx").contains && urlStart (t.drop (m.length + d)))) = true
      then urlPiece {} (t.drop (m.length + d)) else none).getD _ = _
    rw [web, Bool.false_and, Bool.or_false]
    rfl
  rw [words] at plain
  generalize hurl : (if ahead (emails t.length 0 true t) (m.length + d) == some 0 then
    urlPiece {} (t.drop (m.length + d)) else none) = url at *
  unfold pieceOf
  generalize emails t.length 0 true t = mails at *
  obtain ⟨r, eq⟩ : ∃ r, j = r + 1 := ⟨j - 1, by have := h.more; omega⟩
  generalize veil unicode t = masked at *
  generalize plainText t (m.length + d) = text at *
  generalize plainAt t (m.length + d) = size at *
  generalize t.drop (m.length + d) = s' at *
  rw [eq, replicate_succ, cons_append] at here
  have escape : escapePiece {} s' = none := by
    rw [here]; unfold escapePiece; split
    · rename_i eq; exact absurd (cons.inj eq).1 no.1
    · rfl
  have tag : tagPiece {} s' = none := by
    have : tagSize s' = none := by
      rw [here]; unfold tagSize; dsimp only; split
      all_goals first | rfl | (rename_i eq; exact absurd (cons.inj eq).1 no.2.2.2.1)
    unfold tagPiece; rw [this]; rfl
  have brackets := no_bracket (s := s') (by rw [here]; simpa using no.2.2.1) (by
    rw [here]; intro eq; exact absurd (Option.some.inj eq) no.2.2.2.2.1)
  have link : linkPiece (deep unicode) {} s' = none := by unfold linkPiece; rw [brackets.1]; rfl
  have ref : refPiece (fun _ => none) (deep unicode) {} s' = none := by unfold refPiece; rw [brackets.2]; rfl
  have code : codePiece {} s' = none := by
    have : runOf 96 s' = 0 := by rw [here]; simp [runOf, no.2.1]
    unfold codePiece codeSpan; dsimp only; rw [this]; rfl
  have line : breakPiece {} s' = none := by
    have : breakSize s' = 0 := by
      have slash : (s'.head? == some 92) = false := by rw [here]; simpa using no.1
      have pad : indent s' = 0 := by rw [here]; simp [indent, no.2.2.2.2.2.2.1]
      unfold breakSize
      rw [slash, pad, here]
      dsimp only
      split <;> rfl
    unfold breakPiece; rw [this]; rfl
  have auto : autolinkPiece {} s' = none := by
    have : autolinkSize s' = none := by
      rw [here]; unfold autolinkSize; split
      · rename_i eq; exact absurd (cons.inj eq).1 no.2.2.2.1
      · rfl
    unfold autolinkPiece; rw [this]; rfl
  unfold piece
  rw [escape, tag, link, ref, emphasis, code, line, auto, plain]
  simp only [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.none_or, Option.or_none]

/-- A run in an address is no text. -/
theorem Flowing.words (sound : unicode.Sound) (h : Flowing unicode t m s u v 0 j) (stays : Stays unicode u v m b)
    (words : (pieceOf unicode t m.length b).token.isWords = true) : ahead (emails t.length 0 true t) m.length ≠ some 0 := by
  intro eq
  obtain ⟨r, more⟩ : ∃ r, j = r + 1 := ⟨j - 1, by have := h.more; omega⟩
  have here : t.drop m.length = u :: (replicate r u ++ v :: s) := by
    rw [h.here, Nat.zero_add, more, replicate_succ]; rfl
  obtain ⟨i, le, covered⟩ : ∃ i, i ≤ m.length ∧ covers t m.length i := by
    rcases ahead_some.mp eq with h | h
    · exact h.2
    · exact absurd h.1 (by decide)
  have line : u = 95 := by
    have size := localSize_inside (s := t.drop i) (k := m.length - i) (by have := covered.2; omega)
    rw [drop_drop, show i + (m.length - i) = m.length by omega] at size
    obtain ⟨a, x, first, word⟩ := local_first (s := t.drop m.length) (by have := covered.2; omega)
    rw [here] at first
    obtain rfl := (cons.inj first).1
    rcases (by simpa [runMark] using h.mark : u = 42 ∨ u = 95 ∨ u = 126) with rfl | rfl | rfl
    · exact absurd word (by decide)
    · rfl
    · exact absurd word (by decide)
  have piece := h.pieceOf_eq sound stays (b' := b) fun _ => rfl
  have surplus : surplusPiece {} (t.drop m.length) (veil unicode t) (emails t.length 0 true t) b = none := by
    have start : (veil unicode t).length - (t.drop m.length).length = m.length := by
      have := h.place.2.1
      rw [length_veil, length_drop]; omega
    unfold surplusPiece
    dsimp only
    rw [start, ahead_zero, eq, here, line]
    rfl
  obtain ⟨size, url⟩ := Option.ne_none_iff_exists'.mp (url_inside eq)
  rw [Nat.add_zero, surplus, eq] at piece
  unfold urlPiece at piece
  rw [url] at piece
  rw [piece] at words
  contradiction

theorem goes_units {c : Nat} {w x : UInt16} (isIn : x ∈ (t.drop c).take (goes t c w)) : special x = false := by
  have le : goes t c w ≤ stretch w (t.drop c) := by unfold goes; split <;> omega
  exact stretch_units ((take_prefix_take_left le).subset isIn)

theorem goes_last {c : Nat} {w : UInt16} (some : 0 < goes t c w) (less : c < t.length) (x : Text) :
    (x ++ (t.drop c).take (goes t c w)).getLast? ≠ Option.some 95 := by
  have more : (t.drop c).take (goes t c w) ≠ [] := by
    rw [← length_pos_iff, length_take, length_drop]; omega
  rw [getLast?_right more]
  intro eq
  exact absurd (goes_units (mem_of_getLast? eq)) (by decide)

/-- The pass gives the run as text, whatever follows. -/
theorem Flowing.pass (sound : unicode.Sound) (stays : Stays unicode u v m b)
    (mail : ahead (emails t.length 0 true t) m.length ≠ some 0) :
    ∀ {j d : Nat} {b' : Option Nat}, Flowing unicode t m s u v d j → (d = 0 → b' = b) → (b' = b ∨ b' = some u.toNat) →
      ∃ o, (o = b ∨ o = some u.toNat) ∧ later unicode t (m.length + d) b' =
        glue (wordsOn (replicate j u) (replicate j u)) (later unicode t (m.length + d + j) o) := by
  intro j
  induction j using Nat.strongRecOn with
  | ind j ih =>
  intro d b' h first which
  obtain ⟨here, less, run⟩ := h.place
  have pos := h.more
  have no := runMark_units h.mark
  have head : (t.drop (m.length + d)).headD 0 = u := by
    obtain ⟨r, eq⟩ : ∃ r, j = r + 1 := ⟨j - 1, by omega⟩
    rw [here, eq, replicate_succ]; rfl
  have short {k : Nat} (le : k ≤ j) : (t.drop (m.length + d)).take k = replicate k u := by
    rw [here, take_append_of_le_length (by simpa using le), take_replicate, Nat.min_eq_left le]
  have piece := h.pieceOf_eq sound stays first
  -- The rest of the run
  have go {k : Nat} (some : 0 < k) (le : k ≤ j) {o : Option Nat} (which : o = b ∨ o = Option.some u.toNat)
      (step : later unicode t (m.length + d) b' =
        glue (wordsOn (replicate k u) (replicate k u)) (later unicode t (m.length + d + k) o)) :
      ∃ o, (o = b ∨ o = Option.some u.toNat) ∧ later unicode t (m.length + d) b' =
        glue (wordsOn (replicate j u) (replicate j u)) (later unicode t (m.length + d + j) o) := by
    rcases Nat.lt_or_eq_of_le le with more | rfl
    · obtain ⟨o', which', rest⟩ := ih (j - k) (by omega) (h.next more) (fun zero => by omega) which
      refine ⟨o', which', ?_⟩
      rw [step, show m.length + d + k = m.length + (d + k) by omega, rest, glue_words _ _ _ _ _ rfl,
        replicate_append_replicate, show k + (j - k) = j by omega, show m.length + (d + k) + (j - k) = m.length + d + j by omega]
    · exact ⟨o, which, step⟩
  rcases surplus_cases (s := t.drop (m.length + d)) (by rw [head]; exact h.mark) (veil unicode t)
    (emails t.length 0 true t) b' with none | ⟨n, o, some, le, which', eq⟩
  · have noMail : (ahead (emails t.length 0 true t) (m.length + d) == Option.some 0) = false := by
      simpa using h.noMail mail
    rw [none, noMail, Option.getD_none, ite_eq_right (by decide), Option.getD_none] at piece
    have units : 38 ∉ replicate j u := fun isIn => no.2.2.2.2.2.1 (eq_of_mem_replicate isIn).symm
    obtain ⟨k, some, le, tilde, size⟩ : ∃ k, 0 < k ∧ k ≤ j ∧ (k < j → u ≠ 126) ∧
        plainAt t (m.length + d) = k + goes t (m.length + d + k) u := by
      by_cases tilde : u = 126
      · subst tilde
        obtain ⟨r, rfl⟩ : ∃ r, j = r + 1 := ⟨j - 1, by omega⟩
        refine ⟨r + 1, by omega, Nat.le_refl _, fun h => by omega, ?_⟩
        refine plainAt_tildes here (by simpa using h.other) ?_ (h.noMail mail)
        have space : BlockCuts.space v = true := stays.resolve_right fun h => absurd h.1 (by decide)
        have one : v ≠ 109 := by rintro rfl; exact absurd space (by decide)
        have two : v ≠ 120 := by rintro rfl; exact absurd space (by decide)
        have list : Marked.units "mailto:" = 109 :: Marked.units "ailto:" ∧
            Marked.units "xmpp:" = 120 :: Marked.units "mpp:" := by decide
        unfold mailStart
        rw [list.1, list.2, isPrefixOf_cons_cons, isPrefixOf_cons_cons]
        simp [Ne.symm one, Ne.symm two]
      · obtain ⟨r, rfl⟩ : ∃ r, j = r + 1 := ⟨j - 1, by omega⟩
        rw [replicate_succ, cons_append] at here
        exact ⟨1, Nat.one_pos, by omega, fun _ => tilde, plainAt_goes here no.2.1 tilde (h.noMail mail)⟩
    have step := later_step (by omega) piece (show 0 < plainAt t (m.length + d) by omega) (.same _)
    dsimp only at step
    have text : plainText t (m.length + d) = (t.drop (m.length + d)).take (k + goes t (m.length + d + k) u) := by
      unfold plainText; rw [size]
    rw [text, size] at step
    have single : lastPoint (replicate k u) = Option.some u.toNat :=
      lastPoint_single (by rw [getLast?_replicate, ite_eq_right (by omega)]) no.2.2.2.2.2.2.2.2.2.2.1
    have plain : decode (replicate k u) = replicate k u := by
      have := decode_front (x := replicate k u) (fun isIn => no.2.2.2.2.2.1 (eq_of_mem_replicate isIn).symm) []
      rwa [append_nil, show decode [] = [] from rfl, append_nil] at this
    have last : (replicate k u).getLast? = Option.some u := by rw [getLast?_replicate, ite_eq_right (by omega)]
    have ends : (if u = 95 then b' else Option.some u.toNat) = b ∨
        (if u = 95 then b' else Option.some u.toNat) = Option.some u.toNat := by
      split
      · exact which
      · exact .inr rfl
    by_cases zero : goes t (m.length + d + k) u = 0
    · rw [zero, Nat.add_zero, short le, plain, last, single] at step
      refine go some le ends ?_
      rw [step]
      congr 2
      by_cases line : u = 95 <;> simp [line]
    · have whole : k = j := by
        refine Nat.le_antisymm le (Nat.le_of_not_lt fun more => zero ?_)
        have next := (h.next more).place.1
        obtain ⟨r, eq⟩ : ∃ r, j - k = r + 1 := ⟨j - k - 1, by omega⟩
        rw [eq, replicate_succ, cons_append, ← Nat.add_assoc] at next
        have halt : stretch u (t.drop (m.length + d + k)) = 0 := by
          rw [next]
          refine stretch_halts ?_
          rw [halts, no.2.2.2.2.2.2.2.2.2.2.2.1]; rfl
        unfold goes
        rw [halt]
        split <;> omega
      subst whole
      have next : t.drop (m.length + d + k) = v :: s := by
        rw [← drop_drop, here]; exact drop_left' length_replicate
      have size : m.length + d + k - (m.length + d) = k := by omega
      have rest : (t.drop (m.length + d)).take (k + goes t (m.length + d + k) u) =
          replicate k u ++ (t.drop (m.length + d + k)).take (goes t (m.length + d + k) u) := by
        rw [take_add, short (Nat.le_refl _), drop_drop]
      refine ⟨_, ends, ?_⟩
      have := cross (unicode := unicode) (q := m.length + d) (c := m.length + d + k) (w := u) (v := v) (b := b')
        (b' := if u = 95 then b' else Option.some u.toNat)
        ⟨no.2.2.2.2.2.2.2.2.1, no.2.2.2.2.2.2.2.2.2.1, .inr (.inl no.2.2.2.2.2.2.2.2.2.2.2.2)⟩ next (by omega)
        (by rw [size, short (Nat.le_refl _), last]) (by
          rw [size, ite_eq_right zero, step]
          congr 2
          exact ite_eq_right (by
            rw [rest]; simpa using goes_last (by omega) (by omega) _)) (by
          rw [size, rest, short (Nat.le_refl _)]
          exact decode_front units _)
      rw [size, short (Nat.le_refl _)] at this
      exact this
  · rw [eq, Option.getD_some] at piece
    rw [head, run] at le
    have step := later_step (by omega) piece some (.same _)
    dsimp only [plainRun] at step
    rw [short le] at step
    rw [head] at which'
    refine go some le ?_ step
    rcases which' with rfl | rfl
    · exact which
    · exact .inr rfl
end

end Incremental.Marked
