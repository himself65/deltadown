import Std

/-!
The URL guard in src/literals.ts tests /www\./i in the last three units
followed by the new chunk. Likewise src/index.ts only needs one old unit
to catch a new ]:. Here the alphabet is arbitrary. For the URL test use
UTF-16 units with ASCII W folded to w before matching.
-/
namespace Incremental.Lookback
open List
variable {α : Type}

def keep (n : Nat) (xs : List α) := xs.drop (xs.length - n)

/-- Updating the bounded suffix does not require access to the rest of the document. -/
theorem update (n : Nat) (xs ys : List α) :
    keep n (keep n xs ++ ys) = keep n (xs ++ ys) := by
  unfold keep
  rw [← drop_append_of_le_length (Nat.sub_le xs.length n), drop_drop]
  simp only [length_append, length_drop]
  congr 1
  omega

/-- For an absent pattern, all new occurrences are within the small search window. -/
theorem detect {needle xs : List α} (ys : List α) (clean : ¬ needle <:+: xs)
    (n : Nat) (bound : needle.length ≤ n + 1) :
    needle <:+: (xs ++ ys) ↔ needle <:+: (keep n xs ++ ys) := by
  constructor
  · intro found
    rcases infix_append_iff_ne_nil.mp found with old | fresh | ⟨a,b,_,hb,rfl,⟨pre,rfl⟩,right⟩
    · exact (clean old).elim
    · exact infix_append_of_infix_right fresh
    · have pos := length_pos_iff.mpr hb
      simp only [length_append] at bound
      have short : (pre ++ a).length - n ≤ pre.length := by
        rw [length_append]
        omega
      exact infix_append_iff.mpr <| Or.inr <| Or.inr
        ⟨a,b,rfl,⟨_,(drop_append_of_le_length short).symm⟩,right⟩
  · intro found
    apply found.trans
    unfold keep
    rw [← drop_append_of_le_length (Nat.sub_le xs.length n)]
    exact IsSuffix.isInfix ⟨_,take_append_drop _ _⟩

theorem www {old : List UInt16} (chunk : List UInt16)
    (clean : ¬ [119,119,119,46] <:+: old) :
    [119,119,119,46] <:+: (old ++ chunk) ↔
    [119,119,119,46] <:+: (keep 3 old ++ chunk) :=
  detect chunk clean 3 (by decide)

/-- An occurrence ending in the new text either lies in that text or crosses
the join. Earlier completed definitions do not participate in this query. -/
def fresh (pattern old chunk : List UInt16) : Prop :=
  pattern <:+: chunk ∨ ∃ a b, a ≠ [] ∧ b ≠ [] ∧ pattern = a ++ b ∧
    a <:+ old ∧ b <+: chunk

/-- The exact marker guard, even after resuming from an older definition. -/
theorem reference (old chunk : List UInt16) :
    fresh [93,58] old chunk ↔ [93,58] <:+: chunk ∨
      (old.getLast? = some 93 ∧ chunk.head? = some 58) := by
  unfold fresh
  apply or_congr_right
  constructor
  · rintro ⟨a,b,ha,hb,h,hs,hp⟩
    have len := congrArg List.length h
    have pos := length_pos_iff.mpr hb
    simp only [length_cons, length_nil, length_append] at len
    match a with
    | [] => contradiction
    | [x] =>
      simp at h
      obtain ⟨rfl, rfl⟩ := h
      obtain ⟨l, rfl⟩ := hs
      obtain ⟨r, rfl⟩ := hp
      simp
    | _ :: _ :: _ => simp only [length_cons] at len; omega
  · rintro ⟨hl,hr⟩
    obtain ⟨l,rfl⟩ := getLast?_eq_some_iff.mp hl
    obtain ⟨r,rfl⟩ := head?_eq_some_iff.mp hr
    exact ⟨[93],[58],by decide,by decide,rfl,⟨l,rfl⟩,⟨r,rfl⟩⟩

/-- An absent closer cannot arise, even across the join, if its final
unit never appears in the new chunk. The input starts after the opener.
This concerns raw substrings only, independent of delimiter flanking. -/
theorem unclosed {closer body chunk : List α} {last : α}
    (ends : closer.getLast? = some last) (absent : ¬ closer <:+: body)
    (literal : last ∉ chunk) : ¬ closer <:+: (body ++ chunk) := by
  intro found
  rcases infix_append_iff_ne_nil.mp found with old | new | ⟨a,b,_,hb,rfl,_,right⟩
  · exact absent old
  · exact literal (new.subset (mem_of_getLast? ends))
  · have tail : b.getLast? = some last := by
      rw [getLast?_append, getLast?_eq_some_getLast hb] at ends
      rw [getLast?_eq_some_getLast hb]
      exact ends
    exact literal (right.subset (mem_of_getLast? tail))

end Incremental.Lookback
