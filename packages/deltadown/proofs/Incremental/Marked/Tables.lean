import Incremental.Marked.Ascii

/-!
# Classes of characters from lists

The JavaScript engine knows the classes of Unicode. A program gets them as lists of
characters. Here the classes of ASCII are fixed, and a letter or a number in the lists is no
mark of any kind and no white space. So `Unicode.Sound` holds for all lists.

The engine also says what one character becomes in lower and in upper case. How this changes a
whole label is written down here.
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
  /-- `toLowerCase` of each character that it changes -/
  small : List (Nat × List Nat)
  /-- `toUpperCase` of each character that it changes -/
  capital : List (Nat × List Nat)
  /-- `\p{Cased}` -/
  cased : List Nat
  /-- `\p{Case_Ignorable}` -/
  ignorable : List Nat

/-! ## The case of a label -/

/-- The characters of a text. Half of a surrogate pair counts as one. -/
def codePoints : Text → List Nat
  | [] => []
  | [u] => [u.toNat]
  | u :: v :: more =>
    if Plain.high u && Plain.low v then Plain.pair u v :: codePoints more else u.toNat :: codePoints (v :: more)

/-- What one character becomes. For ASCII this is fixed. -/
def change (ascii : UInt16 → UInt16) (table : List (Nat × List Nat)) (c : Nat) : Text :=
  if c < 128 then [ascii c.toUInt16] else match table.lookup c with
    | some units => units.map Nat.toUInt16
    | none => fromPoint c

/-- `toLowerCase`. A sigma at the end of a word has a form of its own. `inWord` says that the last
character before this text that does not count as `ignorable` has a case. -/
def Tables.toLower (t : Tables) : (inWord : Bool) → List Nat → Text
  | _, [] => []
  | inWord, c :: rest =>
    let goesOn := (rest.find? fun c => !t.ignorable.contains c).any t.cased.contains
    (if c == 931 && inWord && !goesOn then [962] else change lower t.small c) ++
      t.toLower (if t.ignorable.contains c then inWord else t.cased.contains c) rest

/-- An ASCII letter as a capital -/
def upper (u : UInt16) : UInt16 := if 97 ≤ u && u ≤ 122 then u - 32 else u

/-- `toUpperCase` -/
def Tables.toUpper (t : Tables) (s : List Nat) : Text := s.flatMap (change upper t.capital)

/-- `normalizeLabel` without the white space. The dotless i, U+0131, stays as it is. -/
def Tables.fold (t : Tables) (s : Text) : Text :=
  [305].intercalate (((t.toLower false (codePoints s)).splitOn 305).map fun part =>
    t.toLower false (codePoints (t.toUpper (codePoints part))))

/-! ## The classes -/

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
  fold := t.fold

section
variable {s : Text} (small : ∀ u ∈ s, u ≤ 127)
include small

theorem codePoints_ascii : codePoints s = s.map UInt16.toNat := by
  fun_induction codePoints s with
  | case1 => rfl
  | case2 u => rfl
  | case3 u v more pair =>
    have := small u (by simp)
    simp only [Plain.high, Bool.and_eq_true, decide_eq_true_eq] at pair
    exact absurd (UInt16.le_trans pair.1.1 this) (by decide)
  | case4 u v more _ ih => rw [ih fun w h => small w (mem_cons_of_mem _ h)]; rfl

theorem change_ascii (ascii : UInt16 → UInt16) (table : List (Nat × List Nat)) {u : UInt16} (h : u ∈ s) :
    change ascii table u.toNat = [ascii u] := by
  have := UInt16.le_iff_toNat_le.mp (small u h)
  unfold change
  rw [ite_eq_left (show u.toNat < 128 by simpa using Nat.lt_succ_of_le this),
    show u.toNat.toUInt16 = u from UInt16.ofNat_toNat]

theorem Tables.toLower_ascii (t : Tables) (inWord : Bool) : t.toLower inWord (s.map UInt16.toNat) = s.map lower := by
  induction s generalizing inWord with
  | nil => rfl
  | cons u s ih =>
    have := UInt16.le_iff_toNat_le.mp (small u (by simp))
    have other : (u.toNat == 931) = false := by simpa using by intro eq; rw [eq] at this; contradiction
    rw [map_cons, toLower, ih fun w h => small w (mem_cons_of_mem _ h), other]
    dsimp only [Bool.false_and]
    rw [change_ascii small lower t.small (mem_cons_self ..)]
    rfl

theorem Tables.toUpper_ascii (t : Tables) : t.toUpper (s.map UInt16.toNat) = s.map upper := by
  rw [toUpper, flatMap_map, map_eq_flatMap]
  exact congrArg flatten (map_congr_left fun u h => change_ascii small upper t.capital h)
end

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
    have all : ∀ c < 128, lower c.toUInt16 ≤ 127 ∧ upper (lower c.toUInt16) ≤ 127 ∧
        lower (upper (lower c.toUInt16)) = lower c.toUInt16 := by decide
    have same (u : UInt16) (h : u ∈ s) := all u.toNat (Nat.lt_succ_of_le (UInt16.le_iff_toNat_le.mp (small u h)))
    have back (u : UInt16) : u.toNat.toUInt16 = u := UInt16.ofNat_toNat
    simp only [back] at same
    have lowered : ∀ u ∈ s.map lower, u ≤ 127 := forall_mem_map.mpr fun u h => (same u h).1
    have raised : ∀ u ∈ (s.map lower).map upper, u ≤ 127 :=
      forall_mem_map.mpr (forall_mem_map.mpr fun u h => (same u h).2.1)
    have one : (s.map lower).splitOn 305 = [s.map lower] := splitOn_eq_singleton_of_beq_eq_false fun u h =>
      beq_false_of_ne (by rintro rfl; exact absurd (lowered _ h) (by decide))
    change t.fold s = _
    unfold fold
    rw [codePoints_ascii small, t.toLower_ascii small, one, map_cons, map_nil, intercalate_singleton,
      codePoints_ascii lowered, t.toUpper_ascii lowered, codePoints_ascii raised, t.toLower_ascii raised,
      map_map, map_map]
    exact map_congr_left fun u h => (same u h).2.2

end Incremental.Marked
