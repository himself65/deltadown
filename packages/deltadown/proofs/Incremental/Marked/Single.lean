import Incremental.Marked.Later

/-!
# Plain text at one place

At a unit that opens nothing only a hard break, a bare link or plain text can start. In
a text token it is plain text, and with more text it still is.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- No rule before the one for a hard break matches here. -/
structure Dull (s : Text) : Prop where
  escape : escapePiece {} s = none
  tag : tagSize s = none
  link : linkRule s = none
  ref : refRule s = none
  run : ¬runMark (s.headD 0)
  code : s.headD 0 ≠ 96
  auto : autolinkSize s = none

theorem Dull.piece {nested : Nested} {s masked : Text} {mails : List (Nat × Nat)} {b : Option Nat} (h : Dull s) :
    piece unicode (fun _ => none) nested {} s masked mails b =
      (breakPiece {} s).getD (plainPiece {} s masked.length mails b) := by
  have tag : tagPiece {} s = none := by unfold tagPiece; rw [h.tag]; rfl
  have link : linkPiece nested {} s = none := by unfold linkPiece; rw [h.link]; rfl
  have ref : refPiece (fun _ => none) nested {} s = none := by unfold refPiece; rw [h.ref]; rfl
  have run : s.headD 0 ≠ 42 ∧ s.headD 0 ≠ 95 ∧ s.headD 0 ≠ 126 := by simpa [runMark] using h.run
  have surplus : surplusPiece {} s masked mails b = none := by
    unfold surplusPiece; generalize s.headD 0 = v at run ⊢; exact ite_eq_left (by simp [run])
  have emphasis : emphasisPiece unicode nested {} s masked b = none := by
    unfold emphasisPiece; dsimp only; generalize s.headD 0 = v at run ⊢
    rw [ite_eq_right (by simp [run]), ite_eq_right (by simp [run])]
  have code : codePiece {} s = none := by
    have : runOf 96 s = 0 := by
      cases s with
      | nil => rfl
      | cons u s => have : u ≠ 96 := h.code; simp [runOf, this]
    unfold codePiece codeSpan
    dsimp only
    rw [this]; rfl
  have auto : autolinkPiece {} s = none := by unfold autolinkPiece; rw [h.auto]; rfl
  unfold Marked.piece
  rw [h.escape, tag, link, ref, surplus, emphasis, code, auto]
  simp only [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.none_or, Option.or_none]

/-! ## Quiet units -/

theorem no_bracket {s : Text} (one : s.head? ≠ some 91) (two : s.head? = some 33 → s[1]? ≠ some 91) :
    linkRule s = none ∧ refRule s = none := by
  have : bracketStart s = none := by
    unfold bracketStart
    split
    · exact absurd rfl (two rfl)
    · exact absurd rfl one
    · rfl
  unfold linkRule refRule
  rw [this]
  exact ⟨rfl, rfl⟩

theorem dull_unit {u : UInt16} {s : Text} (free : Settle.opens u = false) (image : u = 33 → s.head? ≠ some 91) :
    Dull (u :: s) := by
  have no := opens_units free
  have brackets := no_bracket (s := u :: s) (by simpa using no.2.2.1) fun eq => by
    have := image (by simpa using eq)
    cases s with
    | nil => simp
    | cons v s => simpa using this
  refine ⟨?_, ?_, brackets.1, brackets.2, by simp [runMark, no], no.2.1, ?_⟩
  · unfold escapePiece; split
    · rename_i eq; exact absurd (cons.inj eq).1 no.1
    · rfl
  · unfold tagSize; dsimp only; split
    all_goals first | rfl | (rename_i eq; exact absurd (cons.inj eq).1 no.2.2.2.2.2.2)
  · unfold autolinkSize; split
    · rename_i eq; exact absurd (cons.inj eq).1 no.2.2.2.2.2.2
    · rfl

theorem dull_slash (sound : unicode.Sound) {s : Text} (after : Settle.afterSlash unicode.toUnicode s = true) : Dull (92 :: s) := by
  have brackets := no_bracket (s := 92 :: s) (by simp) (by simp)
  refine ⟨?_, rfl, brackets.1, brackets.2, by simp [runMark], by simp, rfl⟩
  cases s with
  | nil => rfl
  | cons u s =>
    refine ite_eq_right ?_
    intro mark
    have range : (33 ≤ u.toNat ∧ u.toNat ≤ 47) ∨ (58 ≤ u.toNat ∧ u.toNat ≤ 64) ∨ (91 ≤ u.toNat ∧ u.toNat ≤ 96) ∨
        (123 ≤ u.toNat ∧ u.toNat ≤ 126) := by
      simpa [punctuation, UInt16.le_iff_toNat_le, or_assoc] using mark
    have high : Plain.high u = false := by
      rw [Bool.eq_false_iff]
      intro h
      have : 55296 ≤ u.toNat := by simpa [UInt16.le_iff_toNat_le] using (Bool.and_eq_true_iff.mp h).1
      omega
    have word : Settle.wordUnit unicode.toUnicode (some u) = false := by
      refine wordUnit_ascii sound (by rw [UInt16.lt_iff_toNat_lt]; exact Nat.lt_of_le_of_lt (by omega) (by decide : 126 < 128)) ?_
      rw [Bool.eq_false_iff]
      intro h
      have := alphanumeric_iff.mp h
      omega
    have blank : u ≠ 32 := by rintro rfl; simp at range
    cases s with
    | nil =>
      have after : (u == 32 || Settle.wordUnit unicode.toUnicode (some u) || false) = true := after
      simp [blank, word] at after
    | cons v s =>
      have after : (u == 32 || Settle.wordUnit unicode.toUnicode (some u) || (Plain.high u && Plain.low v &&
        (unicode.letter (Plain.pair u v) || unicode.number (Plain.pair u v)))) = true := after
      simp [blank, word, high] at after

theorem dull_angle (s : Text) : Dull (60 :: 32 :: s) := by
  have brackets := no_bracket (s := 60 :: 32 :: s) (by simp) (by simp)
  exact ⟨rfl, rfl, brackets.1, brackets.2, by simp [runMark], by simp, rfl⟩

/-! ## Hard breaks and links -/

/-- A break needs text that is not blank. Then more text changes nothing. -/
theorem breakSize_keep {s : Text} (full : ∃ v ∈ s, blankUnit v = false) (slash : s.head? ≠ some 92) (z : Text) :
    breakSize (s ++ z) = breakSize s := by
  obtain ⟨v, isIn, no⟩ := full
  have all : ¬∀ u ∈ s, (u == 32) = true := fun all => by
    obtain rfl : v = 32 := by simpa using all v isIn
    contradiction
  have same : indent (s ++ z) = indent s := by unfold indent; rw [takeWhile_append_not all]
  have first : (s ++ z).head? = s.head? := by cases s <;> first | contradiction | rfl
  have le : indent s ≤ s.length := by unfold indent; exact (takeWhile_sublist _).length_le
  have blank : ∀ u ∈ s.take (indent s), u = 32 := by
    intro u h
    unfold indent at h
    rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)] at h
    simpa using all_eq_true.mp all_takeWhile u h
  have later : v ∈ s.drop (indent s) := by
    rw [← take_append_drop (indent s) s] at isIn
    refine (mem_append.mp isIn).resolve_left fun h => ?_
    rw [blank v h] at no; contradiction
  have slash : (s.head? == some 92) = false := by simpa using slash
  unfold breakSize
  rw [first, same, slash]
  dsimp only
  rw [ite_eq_right (by decide)]
  by_cases two : 2 ≤ indent s
  · rw [ite_eq_left two, drop_append_of_le_length le]
    obtain ⟨u, after, eq⟩ := exists_cons_of_ne_nil (ne_nil_of_mem later)
    rw [eq] at later ⊢
    by_cases line : u = 10
    · subst line
      have isIn : v ∈ after := by
        rcases mem_cons.mp later with rfl | h
        · contradiction
        · exact h
      have one : after.all blankUnit = false := by
        rw [Bool.eq_false_iff]; intro all; rw [all_eq_true.mp all v isIn] at no; contradiction
      have two : (after ++ z).all blankUnit = false := by rw [all_append, one]; rfl
      have this : ¬∀ u ∈ after, spaceTab u = true := fun all => by
        have := all v isIn
        simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
        rcases this with rfl | rfl <;> contradiction
      show (if (indent s == 0 || (after ++ z).all blankUnit) = true then 0
          else indent s + 1 + ((after ++ z).takeWhile spaceTab).length) =
        if (indent s == 0 || after.all blankUnit) = true then 0 else indent s + 1 + (after.takeWhile spaceTab).length
      rw [one, two, takeWhile_append_not this]
    · have other (w : Text) : (match u :: w with
          | 10 :: after => if (indent s == 0 || after.all blankUnit) = true then 0
            else indent s + 1 + (after.takeWhile spaceTab).length
          | _ => 0) = 0 := by
        split
        · rename_i eq; exact absurd (cons.inj eq).1 line
        · rfl
      exact (other (after ++ z)).trans (other after).symm
  · rw [ite_eq_right two]
    have none (w : Text) : (match w.drop 0 with
        | 10 :: after => if (0 == 0 || after.all blankUnit) = true then 0 else 0 + 1 + (after.takeWhile spaceTab).length
        | _ => 0) = 0 := by split <;> rfl
    exact (none _).trans (none _).symm

/-- A bare link starts here, or there is an address. -/
def webAt (t : Text) (p : Nat) : Bool := ahead (emails t.length 0 true t) p == some 0 ||
  ((t.drop p).head?.any (units "hHfFwmx").contains && urlStart (t.drop p))

theorem length_veil (t : Text) : (veil unicode t).length = t.length := by rw [veil_scan, scan_length]

theorem Dull.at {t : Text} {p : Nat} (less : p < t.length) (dull : Dull (t.drop p)) (b : Option Nat) :
    pieceOf unicode t p b = (breakPiece {} (t.drop p)).getD
      ((if webAt t p then urlPiece {} (t.drop p) else none).getD
        (wordsPiece {} (reach (ahead (emails t.length 0 true t) p) (t.drop p)) b)) := by
  have place : t.length - (t.length - p) = p := by omega
  unfold pieceOf webAt
  rw [dull.piece, plain_ahead, length_veil, length_drop, place]
  rfl

/-- The words at a place -/
def plainText (t : Text) (p : Nat) : Text := (t.drop p).take (plainAt t p)

theorem wordsPiece_any {t : Text} {p : Nat} (less : p < t.length) (b : Option Nat) :
    wordsPiece {} (reach (ahead (emails t.length 0 true t) p) (t.drop p)) b =
      { token := .node (plainText t p) (.words (decode (plainText t p)) (some false)) [], size := plainAt t p, state := {},
        before := if (plainText t p).getLast? == some 95 then b else lastPoint (plainText t p) } ∧
      0 < plainAt t p ∧ plainAt t p ≤ t.length - p ∧
      ((t.drop p).headD 0 ≠ 95 → (plainText t p).getLast? ≠ some 95) := by
  have more : t.drop p ≠ [] := by rw [← length_pos_iff, length_drop]; omega
  have size : (t.drop p).length = t.length - p := length_drop
  unfold plainText plainAt
  generalize ahead (emails t.length 0 true t) p = next
  generalize t.drop p = s at *
  have part : reach next s <+: s := by
    unfold reach; split
    · exact take_prefix _ _
    · exact prefix_refl _
  have some : reach next s ≠ [] := by
    have := length_pos_iff.mpr more
    unfold reach; split
    · rw [← length_pos_iff, length_take]; omega
    · exact more
  obtain ⟨pos, le⟩ := wordsSize_bounds some
  have same : (reach next s).take (wordsSize (reach next s)) = s.take (wordsSize (reach next s)) := by
    obtain ⟨w, eq⟩ := part
    exact (take_append_of_le_length le).symm.trans (congrArg _ eq)
  refine ⟨?_, pos, by have := part.length_le; omega, fun first => ?_⟩
  · unfold wordsPiece
    dsimp only
    rw [ite_eq_right (by decide), same]
  · rw [← same]
    refine words_last ?_
    obtain ⟨w, eq⟩ := part
    obtain ⟨u, x, eq'⟩ := exists_cons_of_ne_nil some
    rw [← eq, eq'] at first
    rw [eq']
    exact first

/-- Here the pass gives plain text. -/
theorem plain_step {t : Text} {p : Nat} (less : p < t.length) (dull : Dull (t.drop p)) (line : breakSize (t.drop p) = 0)
    (web : webAt t p = true → urlSize (t.drop p) = none) (b : Option Nat) : later unicode t p b =
      glue (.node (plainText t p) (.words (decode (plainText t p)) (some false)) [])
        (later unicode t (p + plainAt t p) (lastPoint (plainText t p))) := by
  have first : (t.drop p).headD 0 ≠ 95 := fun eq => dull.run (by rw [eq]; decide)
  obtain ⟨words, pos, _, last⟩ := wordsPiece_any less b
  rw [ite_eq_right (by simpa using last first)] at words
  have lineNone : breakPiece {} (t.drop p) = none := by unfold breakPiece; rw [line]; rfl
  have webNone : (if webAt t p then urlPiece {} (t.drop p) else none) = none := by
    split
    · rename_i h; unfold urlPiece; rw [web h]; rfl
    · rfl
  have piece := dull.at (unicode := unicode) less b
  rw [lineNone, webNone, Option.getD_none, Option.getD_none, words] at piece
  exact later_step less piece pos (.same _)

/-- If the pass gives text, no other rule matches. -/
theorem plain_rules {t : Text} {p : Nat} {b : Option Nat} (less : p < t.length) (dull : Dull (t.drop p))
    (words : (pieceOf unicode t p b).token.isWords = true) :
    breakSize (t.drop p) = 0 ∧ (webAt t p = true → urlSize (t.drop p) = none) := by
  rw [dull.at less b] at words
  cases line : breakPiece {} (t.drop p) with
  | some q =>
    rw [line] at words
    obtain ⟨_, eq⟩ := Option.ite_none_left_eq_some.mp line
    cases eq
    contradiction
  | none =>
    rw [line] at words
    refine ⟨?_, fun web => ?_⟩
    · by_cases zero : breakSize (t.drop p) = 0
      · exact zero
      · unfold breakPiece at line
        rw [ite_eq_right (by simpa using zero)] at line
        contradiction
    · rw [web] at words
      cases size : urlSize (t.drop p) with
      | none => rfl
      | some m =>
        unfold urlPiece at words
        rw [size] at words
        contradiction

/-! ## With more text -/

/-- With more text the rules do not match either. -/
theorem plain_rules_keep {u : Text} {e p : Nat} (guard : Guard u e) (le : p ≤ e)
    (slash : (u.drop p).head? = some 92 → ∀ z, breakSize ((u ++ z).drop p) = 0)
    (line : breakSize (u.drop p) = 0) (web : webAt u p = true → urlSize (u.drop p) = none) (z : Text) :
    breakSize ((u ++ z).drop p) = 0 ∧ (webAt (u ++ z) p = true → urlSize ((u ++ z).drop p) = none) := by
  have here := guard.before le
  have less := here.less
  have rest : (u ++ z).drop p = u.drop p ++ z := drop_append_of_le_length (by omega)
  constructor
  · by_cases head : (u.drop p).head? = some 92
    · exact slash head z
    · rw [rest, breakSize_keep here.full head, line]
  · intro web'
    rw [rest]
    refine (urlSize_keep here.wall z).mpr (web ?_)
    unfold webAt at web' ⊢
    have first : (u.drop p ++ z).head? = (u.drop p).head? := by
      obtain ⟨v, isIn, _⟩ := here.full
      obtain ⟨a, x, eq⟩ := exists_cons_of_ne_nil (ne_nil_of_mem isIn)
      rw [eq]; rfl
    rw [rest, urlStart_keep here.wall, first] at web'
    have mail := guard.ahead (p := p) (d := 0) (by omega) z
    have same : (ahead (emails (u ++ z).length 0 true (u ++ z)) p == some 0) = (ahead (emails u.length 0 true u) p == some 0) := by
      rw [Bool.eq_iff_iff, beq_iff_eq, beq_iff_eq]; exact mail
    rwa [same] at web'

/-- Plain text starts here, and not with a run or in an address. -/
def Going (t : Text) (p : Nat) : Prop := ahead (emails t.length 0 true t) p ≠ some 0 ∧
  ∃ x s, t.drop p = x :: s ∧ x ≠ 96 ∧ x ≠ 126

/-- At a quiet unit of a text token each longer text has plain text, and it ends at the same
place or behind the units that decide. -/
theorem plain_steps {u : Text} {e p : Nat} (guard : Guard u e) (le : p ≤ e) (dull : ∀ z, Dull ((u ++ z).drop p))
    (slash : (u.drop p).head? = some 92 → ∀ z, breakSize ((u ++ z).drop p) = 0) {b : Option Nat}
    (words : (pieceOf unicode u p b).token.isWords = true) :
    (∃ k, 0 < k ∧ p + k ≤ e ∧ (∀ x ∈ ((u.drop p).drop 1).take (k - 1), special x = false) ∧
        ∀ z b, later unicode (u ++ z) p b =
        glue (.node ((u.drop p).take k) (.words (decode ((u.drop p).take k)) (some false)) [])
          (later unicode (u ++ z) (p + k) (lastPoint ((u.drop p).take k)))) ∨
      ∀ z, e < p + plainAt (u ++ z) p ∧ Going (u ++ z) p ∧ ∀ b, later unicode (u ++ z) p b =
        glue (.node (plainText (u ++ z) p) (.words (decode (plainText (u ++ z) p)) (some false)) [])
          (later unicode (u ++ z) (p + plainAt (u ++ z) p) (lastPoint (plainText (u ++ z) p))) := by
  have less := guard.less
  have dull₀ := dull []
  rw [append_nil] at dull₀
  obtain ⟨line, web⟩ := plain_rules (by omega) dull₀ words
  have step (z : Text) (b : Option Nat) := by
    obtain ⟨line, web⟩ := plain_rules_keep guard le slash line web z
    exact plain_step (unicode := unicode) (by rw [length_append]; omega) (dull z) line web b
  obtain ⟨v, s, here⟩ := exists_cons_of_ne_nil (by rw [← length_pos_iff, length_drop]; omega : u.drop p ≠ [])
  have tick : v ≠ 96 := by have := dull₀.code; rwa [here] at this
  have tilde : v ≠ 126 := by rintro rfl; refine dull₀.run ?_; rw [here]; exact (by decide : runMark 126)
  rcases plain_keep guard le here tick tilde with ⟨k, pos, short, same⟩ | far
  · refine .inl ⟨k, pos, short, fun x isIn => ?_, fun z b => ?_⟩
    · have size := same []
      rw [append_nil, plainAt_unit here tick tilde] at size
      have le : k - 1 ≤ stretch v s := by
        unfold cap at size; split at size <;> omega
      rw [here] at isIn
      exact stretch_units ((take_prefix_take_left le).subset isIn)
    have text : plainText (u ++ z) p = (u.drop p).take k := by
      unfold plainText
      rw [same z, drop_append_of_le_length (by omega), take_append_of_le_length (by rw [length_drop]; omega)]
    rw [step z b, text, same z]
  · refine .inr fun z => ⟨far z, ⟨fun eq => ?_, v, s ++ z, ?_, tick, tilde⟩, step z⟩
    · refine url_inside eq ((plain_rules_keep guard le slash line web z).2 ?_)
      unfold webAt; rw [eq]; rfl
    · rw [drop_append_of_le_length (by omega), here]; rfl

end Incremental.Marked
