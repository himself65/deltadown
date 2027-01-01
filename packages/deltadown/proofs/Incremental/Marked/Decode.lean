import Incremental.Marked.Walls

/-!
# Numeric references

Decoding changes a text with a reference, whatever follows it. So a token whose text is
its raw has no reference, and a cut after a space or a mark does not go through one.
-/
namespace Incremental.Marked
open List

theorem reference_size {s : Text} {value size : Nat} (h : reference s = some (value, size)) :
    4 ≤ s.length ∧ ∃ after, s = 38 :: 35 :: after := by
  unfold reference at h
  split at h
  · rename_i after
    dsimp only at h
    obtain ⟨both, _⟩ := Option.ite_none_right_eq_some.mp h
    simp only [Bool.and_eq_true, Bool.not_eq_true', isEmpty_eq_false_iff] at both
    obtain ⟨⟨some, _⟩, stop⟩ := both
    refine ⟨?_, after, rfl⟩
    have less : (if (after.head?.any fun u => u == 120 || u == 88) = true then after.drop 1 else after).length ≤
        after.length := by split <;> simp
    generalize (if (after.head?.any fun u => u == 120 || u == 88) = true then after.drop 1 else after) = inner
      at some stop less
    have one := length_pos_iff.mpr some
    have two : inner.drop (inner.takeWhile (if (after.head?.any fun u => u == 120 || u == 88) = true
        then hexDigit else digit)).length ≠ [] := by
      intro none; rw [none] at stop; contradiction
    rw [← length_pos_iff, length_drop] at two
    simp only [length_cons]
    omega
  · contradiction

theorem decodeAll_plain {x : Text} (free : 38 ∉ x) (n : Nat) (y : Text) :
    decodeAll (x.length + n) (x ++ y) = x ++ decodeAll n y := by
  induction x with
  | nil => rw [length_nil, Nat.zero_add]; rfl
  | cons u x ih =>
    have other : u ≠ 38 := fun h => free (h ▸ mem_cons_self)
    rw [length_cons, Nat.add_right_comm, cons_append, decodeAll]
    dsimp only
    rw [ite_eq_left (by simpa using other), ih fun h => free (mem_cons_of_mem _ h)]
    rfl

theorem reference_other {u : UInt16} (other : u ≠ 38) (s : Text) : reference (u :: s) = none := by
  unfold reference
  split
  · rename_i eq; cases eq; contradiction
  · rfl

theorem hasReference_plain {x : Text} (free : 38 ∉ x) (y : Text) : hasReference (x ++ y) = hasReference y := by
  induction x with
  | nil => rfl
  | cons u x ih =>
    have other : u ≠ 38 := fun h => free (h ▸ mem_cons_self)
    rw [cons_append, hasReference, reference_other other, ih fun h => free (mem_cons_of_mem _ h)]
    rfl

theorem decode_front {x : Text} (free : 38 ∉ x) (y : Text) : decode (x ++ y) = x ++ decode y := by
  unfold decode
  rw [hasReference_plain free]
  split
  · rw [length_append, decodeAll_plain free]
  · rfl

/-- The decoded character is not the start of the reference. -/
theorem character_first (n : Nat) : ∃ u t, character n = u :: t ∧ (u = 38 → ∃ t', t = 97 :: t') := by
  unfold character
  split
  · exact ⟨_, _, rfl, fun h => absurd h (by decide)⟩
  · rename_i range
    split
    · exact ⟨_, _, rfl, fun _ => ⟨_, rfl⟩⟩
    · rename_i other
      unfold fromPoint
      split
      · rename_i small
        refine ⟨_, _, rfl, fun h => absurd ?_ (by simpa using other)⟩
        have := congrArg UInt16.toNat h
        rw [Nat.toUInt16_eq, UInt16.toNat_ofNat_of_lt' small] at this
        exact this
      · refine ⟨_, _, rfl, fun h => ?_⟩
        have := congrArg UInt16.toNat h
        simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, Nat.not_lt] at range
        have small : (n - 65536) / 1024 < 1024 := by omega
        have size : UInt16.size = 65536 := rfl
        rw [Nat.toUInt16_eq, UInt16.toNat_ofNat_of_lt' (by omega)] at this
        have eq : (38 : UInt16).toNat = 38 := rfl
        omega

theorem hasReference_size {s : Text} (h : hasReference s = true) : 4 ≤ s.length := by
  induction s with
  | nil => contradiction
  | cons v s ih =>
    rw [hasReference, Bool.or_eq_true] at h
    rcases h with h | h
    · obtain ⟨⟨_, _⟩, h⟩ := Option.isSome_iff_exists.mp h
      exact (reference_size h).1
    · have := ih h; rw [length_cons]; omega

/-- A text with a reference and its decoded text differ, whatever follows them. -/
theorem decodeAll_differs {x : Text} (h : hasReference x = true) {n : Nat} (enough : x.length ≤ n) (y z : Text) :
    decodeAll n x ++ y ≠ x ++ z := by
  induction n generalizing x with
  | zero => rw [length_eq_zero_iff.mp (Nat.le_zero.mp enough)] at h; contradiction
  | succ n ih =>
    cases x with
    | nil => contradiction
    | cons u after =>
      have short : after.length ≤ n := by simpa using enough
      rw [decodeAll]
      dsimp only
      split
      · rename_i other
        rw [hasReference, reference_other (by simpa using other)] at h
        intro eq
        exact ih h short (cons.inj eq).2
      · rename_i same
        obtain rfl : u = 38 := by simpa using same
        rw [hasReference] at h
        cases found : reference (38 :: after) with
        | some both =>
          obtain ⟨value, size⟩ := both
          dsimp only
          obtain ⟨_, after', eq⟩ := reference_size found
          obtain ⟨v, t, first, second⟩ := character_first value
          intro whole
          rw [first, eq] at whole
          obtain ⟨one, two⟩ := cons.inj whole
          obtain ⟨t', rfl⟩ := second one
          exact absurd (cons.inj two).1 (by decide)
        | none =>
          rw [found] at h
          have h : hasReference after = true := h
          dsimp only
          split
          · intro eq
            exact ih h short (cons.inj eq).2
          · rename_i name
            intro eq
            have eq : units "amp;" ++ (decodeAll n after ++ y) = after ++ z := (cons.inj eq).2
            have long := hasReference_size h
            have part : units "amp;" <+: after :=
              prefix_of_prefix_length_le ⟨_, eq⟩ (prefix_append after z) long
            obtain ⟨t, rfl⟩ := part
            exact name rfl

/-- If the two are equal with any text after them, they are equal. -/
def Faithful (d r : Text) : Prop := ∀ y z, d ++ y = r ++ z → d = r

theorem Faithful.same (r : Text) : Faithful r r := fun _ _ _ => rfl

theorem Faithful.append {d d' r r' : Text} (h : Faithful d r) (h' : Faithful d' r') : Faithful (d ++ d') (r ++ r') := by
  intro y z eq
  rw [append_assoc, append_assoc] at eq
  obtain rfl := h _ _ eq
  rw [h' _ _ (append_cancel_left eq)]

theorem decode_faithful (r : Text) : Faithful (decode r) r := by
  unfold decode
  split
  · rename_i h
    exact fun y z eq => absurd eq (decodeAll_differs h (Nat.le_refl _) y z)
  · exact .same r

theorem decode_same {r : Text} (h : decode r = r) : hasReference r = false := by
  cases h' : hasReference r with
  | false => rfl
  | true =>
    have := decodeAll_differs h' (Nat.le_refl _) [] []
    rw [append_nil, append_nil] at this
    rw [decode, ite_eq_left h'] at h
    exact absurd h this

/-! ## Cuts -/

/-- This unit is in no reference. -/
def neutral (u : UInt16) : Bool := !(hexDigit u || u == 59 || u == 120 || u == 88 || u == 35 || u == 38)

theorem reference_cut {t y : Text} {v : UInt16} (h : neutral v = true) :
    reference (t ++ v :: y) = reference (t ++ [v]) := by
  simp only [neutral, Bool.not_eq_true', Bool.or_eq_false_iff] at h
  obtain ⟨⟨⟨⟨⟨hex, stop⟩, x⟩, big⟩, sharp⟩, mark⟩ := h
  have dec : digit v = false := by rw [hexDigit, Bool.or_eq_false_iff] at hex; exact hex.1
  have sharp : v ≠ 35 := by simpa using sharp
  have mark : v ≠ 38 := by simpa using mark
  have semi : v ≠ 59 := by simpa using stop
  match t with
  | [] => rw [nil_append, nil_append, reference_other mark, reference_other mark]
  | [a] =>
    unfold reference
    split
    · rename_i eq; cases eq; contradiction
    · split
      · rename_i eq; cases eq; contradiction
      · rfl
  | a :: b :: t =>
    by_cases both : a = 38 ∧ b = 35
    · obtain ⟨rfl, rfl⟩ := both
      have head : (t ++ v :: y).head?.any (fun u => u == 120 || u == 88) =
          (t ++ [v]).head?.any (fun u => u == 120 || u == 88) := by cases t <;> rfl
      have key (p : UInt16 → Bool) (no : p v = false) (t : Text) :
          (t ++ v :: y).takeWhile p = (t ++ [v]).takeWhile p ∧
          (((t ++ v :: y).drop ((t ++ [v]).takeWhile p).length).head? == some 59) =
            (((t ++ [v]).drop ((t ++ [v]).takeWhile p).length).head? == some 59) := by
        have one := takeWhile_stop no t y
        have two := takeWhile_stop no t []
        rw [one.1, two.1, one.2.1, two.2.1]
        exact ⟨rfl, by cases t.dropWhile p <;> rfl⟩
      unfold reference
      simp only [cons_append]
      rw [head]
      cases isHex : (t ++ [v]).head?.any fun u => u == 120 || u == 88 with
      | false =>
        simp only [Bool.false_eq_true, ↓reduceIte]
        rw [(key digit dec t).1, (key digit dec t).2]
      | true =>
        cases t with
        | nil => rw [nil_append, head?_cons, Option.any_some, x, big] at isHex; contradiction
        | cons a t =>
          simp only [↓reduceIte, cons_append, drop_succ_cons, drop_zero]
          rw [(key hexDigit hex t).1, (key hexDigit hex t).2]
    · unfold reference
      split
      · rename_i eq; cases eq; exact absurd ⟨rfl, rfl⟩ both
      · split
        · rename_i eq; cases eq; exact absurd ⟨rfl, rfl⟩ both
        · rfl

theorem hasReference_cut {t y : Text} {v : UInt16} (h : neutral v = true) :
    hasReference (t ++ v :: y) = (hasReference (t ++ [v]) || hasReference y) := by
  induction t with
  | nil =>
    have mark : v ≠ 38 := by rintro rfl; exact absurd h (by decide)
    rw [nil_append, nil_append, hasReference, hasReference, reference_other mark, reference_other mark]
    simp [hasReference]
  | cons u t ih =>
    rw [cons_append, cons_append, hasReference, hasReference, ih, ← cons_append, ← cons_append, reference_cut h,
      Bool.or_assoc]

/-- No reference goes through the cut, and the text before it has none. -/
theorem decode_cut {t y : Text} {v : UInt16} (h : neutral v = true) (first : hasReference (t ++ [v]) = false)
    (free : 38 ∉ t ++ [v] ∨ hasReference y = false) : decode (t ++ v :: y) = t ++ [v] ++ decode y := by
  rcases free with free | free
  · rw [← decode_front free, append_assoc]; rfl
  · unfold decode
    rw [hasReference_cut h, first, free]
    simp

end Incremental.Marked
