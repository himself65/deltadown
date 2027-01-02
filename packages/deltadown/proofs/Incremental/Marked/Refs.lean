import Incremental.Marked.Single
import Incremental.Marked.LabelScan

/-!
# Brackets that stay text

A bracket without openers in it, and without a destination or another label after it, can
only name a definition. There is none, so its first unit becomes text. What comes after
the bracket does not matter.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

theorem labelEnds_free {x : Text} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96) {n : Nat} (enough : x.length < n)
    (most place : Nat) (w : Text) : labelEnds n most place (x ++ 93 :: w) = [place + x.length] := by
  induction x generalizing n place with
  | nil => obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by omega⟩; rfl
  | cons u x ih =>
    rw [length_cons] at enough
    obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by omega⟩
    have no := free u mem_cons_self
    rw [cons_append, labelEnds]
    dsimp only
    rw [ite_eq_right (by simpa using no.2.1), ite_eq_right (by simpa using no.1), ite_eq_right (by simpa using no.2.2.1),
      ite_eq_right (by simpa using no.2.2.2), ih (fun v h => free v (mem_cons_of_mem _ h)) (by omega), length_cons]
    congr 1; omega

theorem gapAhead_free {x : Text} (w w' : Text) : gapAhead (x ++ 93 :: w) = gapAhead (x ++ 93 :: w') := by
  by_cases lf : 10 ∈ x
  · exact gapAhead_same lf
  · have no (w : Text) : gapAhead (x ++ 93 :: w) = false := by
      have : blank (line (x ++ 93 :: w)) = false := by
        rw [Bool.eq_false_iff]
        intro all
        have isIn : 93 ∈ line (x ++ 93 :: w) := by
          unfold line
          rw [takeWhile_append_all fun u h => by
            have : u ≠ 10 := by rintro rfl; exact lf h
            simpa using this]
          simp
        exact absurd (all_eq_true.mp all 93 isIn) (by decide)
      rw [gapAhead, this]; rfl
    rw [no, no]

/-- Where a label ends does not depend on the text after it. -/
theorem labelEnd_free {x : Text} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96) :
    (∀ v w, labelEnd (x ++ 93 :: v :: w) = some (x, v :: w)) ∨ ∀ v w, labelEnd (x ++ 93 :: v :: w) = none := by
  induction x with
  | nil => exact .inl fun v w => by rw [nil_append, labelEnd_cons _ (by simp)]; rfl
  | cons u x ih =>
    have no := free u mem_cons_self
    have inner : ∀ v ∈ x, v ≠ 91 ∧ v ≠ 93 ∧ v ≠ 92 ∧ v ≠ 96 := fun v h => free v (mem_cons_of_mem _ h)
    have step (v : UInt16) (w : Text) : labelEnd (u :: x ++ 93 :: v :: w) =
        if (u == 10 && gapAhead (x ++ 93 :: [])) = true then none
        else (labelEnd (x ++ 93 :: v :: w)).map fun (label, after) => (u :: label, after) := by
      rw [cons_append, labelEnd_cons _ (by simp), ite_eq_right (by simpa using no.2.1), ite_eq_right (by simpa using no.1),
        ite_eq_right (by simpa using no.2.2.1), gapAhead_free (v :: w) []]
    cases gap : u == 10 && gapAhead (x ++ 93 :: []) with
    | true => exact .inr fun v w => by rw [step, gap]; rfl
    | false =>
      rcases ih inner with h | h
      · exact .inl fun v w => by rw [step, gap, h]; rfl
      · exact .inr fun v w => by rw [step, gap, h]; rfl

/-- There is no tag in the label. -/
theorem endsInTag_free {n left : Nat} {x : Text} (free : ∀ u ∈ x, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60) (le : left ≤ x.length)
    (w : Text) : endsInTag n left (x ++ w) = false := by
  induction n generalizing left x with
  | zero => rfl
  | succ n ih =>
    unfold endsInTag
    dsimp only
    split
    · rfl
    · rename_i some
      have some : left ≠ 0 := by simpa using some
      cases x with
      | nil => simp at le; omega
      | cons u x =>
        have no := free u mem_cons_self
        rw [length_cons] at le
        dsimp only [cons_append]
        rw [ite_eq_right (by simpa using no.1), ite_eq_right (by simpa using no.2.1), ite_eq_right (by simpa using no.2.2)]
        exact ih (x := x) (fun v h => free v (mem_cons_of_mem _ h)) (by omega)

/-- A quiet bracket is text: its first unit alone, or as much as there is at this place. -/
theorem label_rules {x front : Text} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60)
    (start : front = [91] ∨ front = [33, 91]) :
    (∀ v y, v ≠ 40 → v ≠ 91 → ∀ (nested : Nested) masked mails b,
      piece unicode (fun _ => none) nested {} (front ++ x ++ 93 :: v :: y) masked mails b =
        { token := .node (front.take 1) (.words (front.take 1) none) [], size := 1, state := {} }) ∨
      ∀ v y, v ≠ 40 → v ≠ 91 → Dull (front ++ x ++ 93 :: v :: y) := by
  have brackets : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 := fun u h => by have := free u h; simp [this]
  have begins (w : Text) : ∃ isImage, bracketStart (front ++ x ++ w) = some (isImage, x ++ w) ∧
      (front ++ x ++ w).drop (if isImage then 2 else 1) = x ++ w := by
    rcases start with rfl | rfl
    · exact ⟨false, rfl, rfl⟩
    · exact ⟨true, rfl, rfl⟩
  have ends (v : UInt16) (y : Text) : labelEnds (x ++ 93 :: v :: y).length (x ++ 93 :: v :: y).length 0 (x ++ 93 :: v :: y) =
      [x.length] := by rw [labelEnds_free brackets (by simp), Nat.zero_add]
  have after (v : UInt16) (y : Text) : (x ++ 93 :: v :: y).drop (x.length + 1) = v :: y := by
    rw [show x ++ 93 :: v :: y = (x ++ [93]) ++ v :: y by simp, drop_left' (by simp)]
  have link (v : UInt16) (y : Text) (no : v ≠ 40) : linkRule (front ++ x ++ 93 :: v :: y) = none := by
    obtain ⟨isImage, start, _⟩ := begins (93 :: v :: y)
    unfold linkRule
    rw [start, Option.bind_some]
    dsimp only
    rw [ends]
    refine findSome?_eq_none_iff.mpr fun k h => ?_
    rw [mem_singleton.mp h, after]
    split
    · rename_i eq; exact absurd (cons.inj eq).1 no
    · rfl
  have ref (v : UInt16) (y : Text) (no : v ≠ 91) : ∃ isImage, (front ++ x ++ 93 :: v :: y).drop (if isImage then 2 else 1) =
      x ++ 93 :: v :: y ∧ refRule (front ++ x ++ 93 :: v :: y) = (blockLabel (x ++ 93 :: v :: y)).map fun (label, after) =>
        { isImage, label, ref := label
          size := (front ++ x ++ 93 :: v :: y).length - after.length + if (units "[]").isPrefixOf after then 2 else 0 } := by
    obtain ⟨isImage, start, rest⟩ := begins (93 :: v :: y)
    refine ⟨isImage, rest, ?_⟩
    unfold refRule
    rw [start, Option.bind_some]
    dsimp only
    rw [ends, Option.orElse_eq_orElse, Option.orElse_eq_or, findSome?_eq_none_iff.mpr, Option.none_or]
    intro k h
    rw [mem_singleton.mp h, after]
    split
    · rename_i eq; exact absurd (cons.inj eq).1 no
    · rfl
  have escape (w : Text) : escapePiece {} (front ++ x ++ w) = none := by rcases start with rfl | rfl <;> rfl
  have tag (w : Text) : tagSize (front ++ x ++ w) = none := by rcases start with rfl | rfl <;> rfl
  have auto (w : Text) : autolinkSize (front ++ x ++ w) = none := by rcases start with rfl | rfl <;> rfl
  by_cases found : (∃ v w, labelEnd (x ++ 93 :: v :: w) ≠ none) ∧ x.all white = false
  · obtain ⟨⟨v, w, some⟩, full⟩ := found
    have label := (labelEnd_free brackets).resolve_right fun h => some (h v w)
    refine .inl fun v y one two nested masked mails b => ?_
    obtain ⟨isImage, rest, rule⟩ := ref v y two
    have block : blockLabel (x ++ 93 :: v :: y) = Option.some (x, v :: y) := by
      unfold blockLabel
      rw [label, Option.bind_some]
      dsimp only
      rw [full]; rfl
    rw [block] at rule
    have tagNone : tagPiece {} (front ++ x ++ 93 :: v :: y) = none := by unfold tagPiece; rw [tag]; rfl
    have linkNone : linkPiece nested {} (front ++ x ++ 93 :: v :: y) = none := by unfold linkPiece; rw [link v y one]; rfl
    have refSome : refPiece (fun _ => none) nested {} (front ++ x ++ 93 :: v :: y) = Option.some
        { token := .node (front.take 1) (.words (front.take 1) none) [], size := 1, state := {} } := by
      unfold refPiece
      rw [rule, Option.map_some, Option.bind_some]
      dsimp only
      unfold Bracket.isCut
      dsimp only
      rw [rest, endsInTag_free (x := x) (fun u h => by have := free u h; simp [this]) (Nat.le_refl _)]
      rcases start with rfl | rfl <;> rfl
    unfold piece
    rw [escape, tagNone, linkNone, refSome]
    simp only [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.none_or, Option.some_or, Option.getD_some]
  · refine .inr fun v y one two => ?_
    obtain ⟨isImage, rest, rule⟩ := ref v y two
    have block : blockLabel (x ++ 93 :: v :: y) = none := by
      unfold blockLabel
      cases eq : labelEnd (x ++ 93 :: v :: y) with
      | none => rfl
      | some found' =>
        have all : x.all white = true := by
          cases all : x.all white with
          | true => rfl
          | false => exact absurd ⟨⟨v, y, by rw [eq]; simp⟩, all⟩ found
        have := (labelEnd_free brackets).resolve_right fun h => by rw [h] at eq; contradiction
        rw [this] at eq
        cases eq
        rw [Option.bind_some]
        dsimp only
        rw [all]; rfl
    rw [block] at rule
    refine ⟨escape _, tag _, link v y one, rule, ?_, ?_, auto _⟩ <;>
      rcases start with rfl | rfl <;> simp [runMark]

end Incremental.Marked
