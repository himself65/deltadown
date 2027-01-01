import Incremental.Marked.Ascii

/-!
# Classes of characters from lists

The JavaScript engine knows the classes of Unicode. A program gets them as lists of
characters. Here the classes of ASCII are fixed, and a letter or a number in the lists is no
mark of any kind and no white space. So `Unicode.Sound` holds for all lists.
-/
namespace Incremental.Marked
open List

structure Tables where
  letter : List Nat
  number : List Nat
  /-- `\p{M}` -/
  mark : List Nat
  /-- `\p{Cf}` -/
  format : List Nat
  /-- `\p{P}` -/
  punctuation : List Nat
  /-- `\p{S}` -/
  symbol : List Nat
  /-- The units that change in `Unicode.fold`, and what they become -/
  fold : List (Nat × List Nat)

/-- The ASCII characters in `\p{S}` -/
def asciiSymbol (c : Nat) : Bool := [36, 43, 60, 61, 62, 94, 96, 124, 126].contains c

def Tables.unicode (t : Tables) : Unicode where
  letter c := if c < 128 then (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122) else t.letter.contains c && !whitePoint c
  number c := if c < 128 then 48 ≤ c && c ≤ 57 else t.number.contains c && !whitePoint c
  mark c := !decide (c < 128) && t.mark.contains c
  format c := !decide (c < 128) && t.format.contains c
  punctuation c := if c < 128 then Marked.punctuation c.toUInt16 && !asciiSymbol c
    else t.punctuation.contains c && !(t.letter.contains c || t.number.contains c)
  symbol c := if c < 128 then asciiSymbol c
    else t.symbol.contains c && !(t.letter.contains c || t.number.contains c)
  fold s := s.flatMap fun u => if u ≤ 127 then [lower u] else
    match t.fold.lookup u.toNat with
    | some units => units.map Nat.toUInt16
    | none => [u]

theorem Tables.sound (t : Tables) : t.unicode.Sound where
  letter c small := by simp [unicode, small]
  number c small := by simp [unicode, small]
  mark c small := by simp [unicode, small]
  format c small := by simp [unicode, small]
  ascii u small := by
    have small' : u.toNat < 128 := UInt16.lt_iff_toNat_lt.mp small
    have all : ∀ c < 128, (Marked.punctuation c.toUInt16 && !asciiSymbol c || asciiSymbol c) =
        Marked.punctuation c.toUInt16 := by decide
    have := all _ small'
    simp only [Unicode.isMark, unicode, small', ↓reduceIte]
    rw [this, show u.toNat.toUInt16 = u from UInt16.ofNat_toNat]
  word c word := by
    by_cases small : c < 128
    · have all : ∀ c < 128, ((65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122)) = true ∨ (48 ≤ c && c ≤ 57) = true →
          (Marked.punctuation c.toUInt16 && !asciiSymbol c || asciiSymbol c) = false ∧ whitePoint c = false := by
        decide
      simp only [unicode, small, ↓reduceIte] at word
      simpa only [Unicode.isMark, unicode, small, ↓reduceIte] using all c small word
    · simp only [unicode, small, ↓reduceIte] at word
      simp only [Unicode.isMark, unicode, small, ↓reduceIte]
      rcases word with word | word <;> simp_all
  fold s small := by
    simp only [unicode]
    rw [map_eq_flatMap]
    refine congrArg flatten (map_congr_left fun u h => ?_)
    rw [ite_eq_left (small u h)]

end Incremental.Marked
