import Incremental.BlockCuts
import Incremental.LabelEnd

/-!
# Labels across a cut

The label of a definition can start before a cut and end after it. Then the two parts
cannot be read alone. There are two reasons why this does not happen: `closed` is about the
text before the cut, and `fits` about the text after it. A stream does not read the old text
again to find out. `Labels` is what it remembers.
-/
namespace Incremental.Cut
open List

abbrev Text := List UInt16

/-- No label ends here, so there is no definition. -/
def Quiet (src : Text) : Prop := ¬ [93, 58] <:+: src

instance (src : Text) : Decidable (Quiet src) := by unfold Quiet; infer_instance

/-! ## A word behind the destination -/

/-- A destination with a word behind it is no definition. -/
def dead (after : Text) : Bool :=
  let text := (after.take 128).dropWhile (· == 32)
  let rest := text.dropWhile fun u => !BlockCuts.space u
  text.head?.any (fun u => u != 60 && !BlockCuts.space u) && rest.head? == some 32 &&
    (rest.dropWhile (· == 32)).head?.any fun u => (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)

/-- The parts of this text: a bare destination, and a word behind it in the same line. -/
structure Dead (s : Text) (pad word gap : Text) (u : UInt16) : Prop where
  starts : pad ++ word ++ gap ++ [u] <+: s
  short : (pad ++ word ++ gap ++ [u]).length ≤ 128
  pads : ∀ v ∈ pad, v = 32
  words : ∀ v ∈ word, BlockCuts.space v = false
  filled : word ≠ []
  bare : word.head? ≠ some 60
  gaps : ∀ v ∈ gap, v = 32
  apart : gap ≠ []
  letter : 65 ≤ u ∧ u ≤ 90 ∨ 97 ≤ u ∧ u ≤ 122

theorem Dead.range {s pad word gap : Text} {u : UInt16} (parts : Dead s pad word gap u) :
    65 ≤ u ∧ u ≤ 122 := by
  have letter := parts.letter
  simp only [UInt16.le_iff_toNat_le] at letter ⊢
  rcases letter with l | l <;>
  · have a := l.1; have b := l.2
    simp at a b ⊢
    omega

theorem dead_parts {s : Text} (h : dead s = true) : ∃ pad word gap u, Dead s pad word gap u := by
  unfold dead at h
  dsimp only at h
  have one := takeWhile_append_dropWhile (p := (· == (32 : UInt16))) (l := s.take 128)
  have pads := all_eq_true.mp (all_takeWhile (p := (· == (32 : UInt16))) (l := s.take 128))
  generalize (s.take 128).takeWhile (· == 32) = pad at one pads
  generalize (s.take 128).dropWhile (· == 32) = text at h one
  have two := takeWhile_append_dropWhile (p := fun u => !BlockCuts.space u) (l := text)
  have words := all_eq_true.mp (all_takeWhile (p := fun u => !BlockCuts.space u) (l := text))
  have has : text ≠ [] → (∀ u, text.head? = some u → BlockCuts.space u = false) →
      text.takeWhile (fun u => !BlockCuts.space u) ≠ [] ∧
        (text.takeWhile fun u => !BlockCuts.space u).head? = text.head? := by
    intro more visible
    cases text with
    | nil => contradiction
    | cons u t =>
      have := visible u rfl
      simp [this]
  generalize (text.takeWhile fun u => !BlockCuts.space u) = word at two words has
  generalize (text.dropWhile fun u => !BlockCuts.space u) = rest at h two
  have three := takeWhile_append_dropWhile (p := (· == (32 : UInt16))) (l := rest)
  have gaps := all_eq_true.mp (all_takeWhile (p := (· == (32 : UInt16))) (l := rest))
  generalize rest.takeWhile (· == 32) = gap at three gaps
  generalize rest.dropWhile (· == 32) = more at h three
  simp only [Bool.and_eq_true, Option.any_eq_true, bne_iff_ne, Bool.not_eq_true', beq_iff_eq,
    Bool.or_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨v, first, bare, visible⟩, space⟩, u, last, letter⟩ := h
  cases more with
  | nil => simp at last
  | cons w t =>
    obtain rfl : w = u := by simpa using last
    obtain ⟨filled, head⟩ := has (by rintro rfl; simp at first) fun u hit => by
      rw [first] at hit; cases hit; exact visible
    obtain ⟨starts, short⟩ := prefix_take_iff.mp (show pad ++ word ++ gap ++ [w] <+: s.take 128 from
      ⟨t, by rw [← one, ← two, ← three]; simp⟩)
    refine ⟨pad, word, gap, w, starts, short, fun v m => by simpa using pads v m,
      fun v m => by simpa using words v m, filled, ?_, fun v m => by simpa using gaps v m, ?_, letter⟩
    · rw [head, first]; simpa using bare
    · rintro rfl
      rw [← three] at space
      obtain rfl : w = 32 := by simpa using space
      rcases letter with l | l <;> exact absurd l.1 (by decide)

theorem Dead.dead {s pad word gap : Text} {u : UInt16} (parts : Dead s pad word gap u) :
    Cut.dead s = true := by
  obtain ⟨t, whole⟩ := prefix_take_iff.mpr ⟨parts.starts, parts.short⟩
  obtain ⟨v, word', rfl⟩ := exists_cons_of_ne_nil parts.filled
  obtain ⟨w, gap', rfl⟩ := exists_cons_of_ne_nil parts.apart
  obtain rfl : w = 32 := parts.gaps w mem_cons_self
  have visible := parts.words v mem_cons_self
  have pad' : (v == (32 : UInt16)) = false := by
    rw [beq_eq_false_iff_ne]; rintro rfl; revert visible; decide
  have bare : v ≠ 60 := by simpa using parts.bare
  have last : (u == (32 : UInt16)) = false := by
    rw [beq_eq_false_iff_ne]; rintro rfl
    rcases parts.letter with l | l <;> exact absurd l.1 (by decide)
  have one : (s.take 128).dropWhile (· == 32) = v :: word' ++ (32 :: gap' ++ u :: t) := by
    rw [← whole, append_assoc, append_assoc, append_assoc, dropWhile_append_of_pos (by simpa using parts.pads)]
    simp [pad']
  have two : (v :: word' ++ (32 :: gap' ++ u :: t)).dropWhile (fun u => !BlockCuts.space u) = 32 :: gap' ++ u :: t := by
    rw [dropWhile_append_of_pos (by simpa using parts.words)]
    simp [show BlockCuts.space 32 = true by decide]
  have three : (32 :: gap' ++ u :: t).dropWhile (· == 32) = u :: t := by
    rw [dropWhile_append_of_pos (by simpa using parts.gaps)]
    simp [last]
  unfold Cut.dead
  dsimp only
  rw [one, two, three]
  simpa [bare, visible] using parts.letter

theorem Dead.single {s pad word gap : Text} {u : UInt16} (parts : Dead s pad word gap u) :
    10 ∉ pad ++ word ++ gap ++ [u] := by
  intro inside
  simp only [append_assoc, mem_append, mem_singleton] at inside
  rcases inside with h | h | h | h
  · have := parts.pads 10 h; contradiction
  · have := parts.words 10 h; revert this; decide
  · have := parts.gaps 10 h; contradiction
  · have := parts.range.1; rw [← h] at this; revert this; decide

theorem dead_append {a b : Text} (h : dead a = true) : dead (a ++ b) = true := by
  obtain ⟨_, _, _, _, parts⟩ := dead_parts h
  exact Dead.dead { parts with starts := parts.starts.trans (prefix_append a b) }

/-- The whole line is in the first part. -/
theorem dead_prefix {a b : Text} (lf : a.getLast? = some 10 ∨ b.head? = some 10) (h : dead (a ++ b) = true) :
    dead a = true := by
  obtain ⟨_, _, _, _, parts⟩ := dead_parts h
  refine Dead.dead { parts with starts := ?_ }
  rcases lf with last | first
  · rcases prefix_or_prefix_of_prefix parts.starts (prefix_append a b) with inside | long
    · exact inside
    · exact (parts.single (long.subset (mem_of_getLast? last))).elim
  · obtain ⟨x, rfl⟩ := head?_eq_some_iff.mp first
    rcases prefix_or_prefix_of_prefix parts.starts (show a ++ [10] <+: a ++ 10 :: x from ⟨x, by simp⟩) with inside | long
    · rcases prefix_concat_iff.mp inside with whole | inside
      · exact (parts.single (by rw [whole]; simp)).elim
      · exact inside
    · exact (parts.single (long.subset (by simp))).elim

theorem dead_line {a : Text} (line : a.getLast? = some 10) (x y : Text) : dead (a ++ x) = dead (a ++ y) :=
  Bool.eq_iff_iff.mpr ⟨fun h => dead_append (dead_prefix (.inl line) h),
    fun h => dead_append (dead_prefix (.inl line) h)⟩

theorem dead_take (after : Text) : dead (after.take 128) = dead after := by
  unfold dead
  rw [take_take, Nat.min_self]

/-! ## The text after a cut -/

/-- No label from before this text ends here in a definition. The first bracket without a
backslash is an opening one, or no colon follows it, or there is a word behind the destination. -/
def fits : Text → Bool
  | [] => true
  | [_] => true
  | u :: v :: rest =>
    if u = 92 then fits rest
    else if u = 91 then true
    else if u = 93 then v != 58 || dead rest
    else fits (v :: rest)

theorem fits_close {v : UInt16} {rest : Text} : fits (93 :: v :: rest) = (v != 58 || dead rest) := by
  rw [fits, ite_eq_right (by decide), ite_eq_right (by decide), ite_eq_left rfl]

theorem quiet_fits (src : Text) (quiet : Quiet src) : fits src = true := by
  fun_induction fits src with
  | case1 | case2 | case4 => rfl
  | case3 v rest ih =>
    exact ih fun h => quiet (h.trans ((suffix_cons v rest).trans (suffix_cons 92 _)).isInfix)
  | case5 v rest =>
    rw [Bool.or_eq_true, bne_iff_ne]
    left
    rintro rfl
    exact quiet (prefix_append [93, 58] rest).isInfix
  | case6 u v rest _ _ _ ih => exact ih fun h => quiet (h.trans (suffix_cons u _).isInfix)

/-- Text without a colon ends no label of a definition. -/
theorem fits_append {a b : Text} (h : fits a = true) (plain : 58 ∉ b) : fits (a ++ b) = true := by
  have alone {b : Text} (plain : 58 ∉ b) : fits b = true :=
    quiet_fits b fun found => plain (found.subset (by simp))
  fun_induction fits a with
  | case1 => exact alone plain
  | case2 u =>
    cases b with
    | nil => rfl
    | cons v b =>
      have tail := alone (b := b) fun m => plain (mem_cons_of_mem _ m)
      have all := alone plain
      have colon : v ≠ 58 := fun h => plain (h ▸ mem_cons_self)
      simp only [singleton_append]
      unfold fits
      split
      · exact tail
      · split
        · rfl
        · split
          · simp [colon]
          · exact all
  | case3 v rest ih => simpa [fits] using ih h
  | case4 => simp [fits]
  | case5 v rest =>
    rw [cons_append, cons_append, fits_close, Bool.or_eq_true]
    exact (Bool.or_eq_true_iff.mp h).imp_right dead_append
  | case6 u v rest no₁ no₂ no₃ ih => simpa [fits, no₁, no₂, no₃] using ih h

/-- The last line is complete, so the text behind it does not matter. -/
theorem fits_prefix {a b : Text} (lf : a = [] ∨ a.getLast? = some 10 ∨ b.head? = some 10)
    (h : fits (a ++ b) = true) : fits a = true := by
  have less {u v : UInt16} {rest : Text} (lf : u :: v :: rest = [] ∨ (u :: v :: rest).getLast? = some 10 ∨ b.head? = some 10) :
      rest = [] ∨ rest.getLast? = some 10 ∨ b.head? = some 10 := by
    cases rest with
    | nil => exact .inl rfl
    | cons w rest => exact .inr (by simpa using lf)
  fun_induction fits a with
  | case1 | case2 | case4 => rfl
  | case3 v rest ih => exact ih (less lf) (by simpa [fits] using h)
  | case5 v rest =>
    rw [cons_append, cons_append, fits_close, Bool.or_eq_true] at h
    rw [Bool.or_eq_true]
    by_cases colon : v = 58
    · refine h.imp_right (dead_prefix ?_)
      subst colon
      cases rest with
      | nil => exact lf.resolve_left (by simp) |>.imp_left (by simp)
      | cons w rest => simpa using lf
    · exact .inl (by simpa using colon)
  | case6 u v rest no₁ no₂ no₃ ih => exact ih (by simpa using lf) (by simpa [fits, no₁, no₂, no₃] using h)

/-- A label that is open before this text does not end in a definition. -/
theorem fits_body {p after : Text} (body : LabelEnd.Body p) (h : fits (p ++ 93 :: 58 :: after) = true) :
    dead after = true := by
  induction body with
  | empty => simpa [fits] using h
  | @plain u rest no₁ no₂ no₃ _ ih =>
    refine ih ?_
    cases rest with
    | nil => simpa [fits, no₁, no₂, no₃] using h
    | cons v s => simpa [fits, no₁, no₂, no₃] using h
  | @escaped u rest _ ih => exact ih (by simpa [fits] using h)

/-- A bracket without a backslash decides, together with its line. -/
private theorem fits_early {w : UInt16} (bracket : w = 91 ∨ w = 93) (a b : Text) (last : a.getLast? ≠ some 92)
    (line : b.getLast? = some 10) (x y : Text) : fits (a ++ w :: b ++ x) = fits (a ++ w :: b ++ y) := by
  have whole (a : Text) : dead (a ++ w :: b ++ x) = dead (a ++ w :: b ++ y) :=
    dead_line (by rw [getLast?_append, getLast?_cons, line]; rfl) x y
  match a with
  | [] =>
    obtain ⟨c, b, rfl⟩ := exists_cons_of_ne_nil (l := b) (by rintro rfl; simp at line)
    rcases bracket with rfl | rfl
    · simp [fits]
    · simp only [nil_append, cons_append, fits_close]
      by_cases colon : c = 58
      · subst colon
        cases b with
        | nil => simp at line
        | cons v b => rw [dead_line (by simpa using line) x y]
      · rw [bne_iff_ne.mpr colon, Bool.true_or, Bool.true_or]
  | [u] =>
    have h : u ≠ 92 := by simpa using last
    have one := fits_early bracket [] b (by simp) line x y
    have colon : (w != 58) = true := by rcases bracket with rfl | rfl <;> decide
    simp only [cons_append, nil_append] at one ⊢
    unfold fits
    rw [ite_eq_right h, ite_eq_right h, colon, Bool.true_or, Bool.true_or, one]
  | u :: v :: a =>
    have one := fits_early bracket (v :: a) b (by simpa using last) line x y
    have two := fits_early bracket a b (by
      cases a with
      | nil => simp
      | cons => simpa using last) line x y
    have three := whole a
    simp only [cons_append, append_assoc] at one two three ⊢
    unfold fits
    rw [one, two, three]

private theorem fits_join (first tail other : Text) (line : first = [] ∨ first.getLast? = some 10)
    (old : fits (first ++ tail) = true) (new : fits other = true) :
    fits (first ++ other) = true := by
  match first with
  | [] => exact new
  | [u] =>
    have h : u = 10 := by simpa using line
    subst h
    cases other <;> simp [fits, new]
  | u :: v :: first =>
    have next : (v :: first).getLast? = some 10 := by simpa using line
    have less : first = [] ∨ first.getLast? = some 10 := by
      cases first with
      | nil => exact .inl rfl
      | cons => exact .inr (by simpa using line)
    have one := fits_join (v :: first) tail other (.inr next)
    have two := fits_join first tail other less
    simp only [cons_append] at old one ⊢
    unfold fits at old ⊢
    split
    · rename_i h; simp only [h, ↓reduceIte] at old; exact two old new
    · rename_i h
      simp only [h, ↓reduceIte] at old
      split
      · rfl
      · rename_i h
        simp only [h, ↓reduceIte] at old
        split
        · rename_i h
          simp only [h, ↓reduceIte] at old
          rcases less with rfl | lf
          · obtain rfl : v = 10 := by simpa using next
            rfl
          · rwa [dead_line lf other tail]
        · rename_i h; simp only [h, ↓reduceIte] at old; exact one old new

/-! ## The text before a cut -/

/-- What the last bracket without a backslash says, in a text that is in reverse: no label is open
behind a `]`, and no definition starts at a `[` behind other text on its line. -/
def shutsRev : Text → Option Bool
  | [] => none
  | u :: rest =>
    if (u = 91 ∨ u = 93) ∧ rest.head? ≠ some 92 then some (u == 93 || !LabelEnd.margin rest)
    else shutsRev rest

def shuts (before : Text) : Option Bool := shutsRev before.reverse

/-- No label of this text is open at its end. -/
def closed (before : Text) : Bool := shuts before != some false

/-- Whether no label is open after `first`, if this was `isSealed` before it. -/
def sealing (isSealed : Bool) (first : Text) : Bool := (shuts first).getD isSealed

/-- Why no label reaches across the cut. -/
def Local (isSealed : Bool) (tail : Text) : Prop := isSealed = true ∨ fits tail = true

instance (isSealed : Bool) (tail : Text) : Decidable (Local isSealed tail) := by
  unfold Local; infer_instance

private theorem shuts_split {r : Text} {isShut : Bool} (h : shutsRev r = some isShut) :
    ∃ b u a, r = b ++ u :: a ∧ (u = 91 ∨ u = 93) ∧ a.head? ≠ some 92 := by
  fun_induction shutsRev r with
  | case1 => contradiction
  | case2 u rest hit => exact ⟨[], u, rest, rfl, hit⟩
  | case3 u rest _ ih =>
    obtain ⟨b, v, a, rfl, hit⟩ := ih h
    exact ⟨u :: b, v, a, rfl, hit⟩

/-- No label from before `first` reaches across the later cut either. -/
theorem local_join {isSealed : Bool} {first tail other : Text} (line : first.getLast? = some 10)
    (old : Local isSealed (first ++ tail)) (new : Local (sealing isSealed first) other) :
    Local isSealed (first ++ other) := by
  rcases old with old | old
  · exact .inl old
  rcases new with new | new
  · unfold sealing at new
    cases last : shuts first with
    | none => rw [last] at new; exact .inl new
    | some isShut =>
      obtain ⟨b, u, a, same, bracket, slash⟩ := shuts_split last
      obtain rfl : first = a.reverse ++ u :: b.reverse := by simpa using congrArg reverse same
      have more : b.reverse.getLast? = some 10 := by
        cases h : b.reverse with
        | nil => rw [h] at line; rcases bracket with rfl | rfl <;> simp at line
        | cons v b => rw [h] at line; simpa [getLast?_append] using line
      exact .inr (fits_early bracket a.reverse b.reverse (by simpa using slash) more other tail ▸ old)
  · exact .inr (fits_join first tail other (.inr line) old new)

theorem local_closed {isSealed : Bool} {first other : Text} (new : Local (sealing isSealed first) other) :
    closed first = true ∨ fits other = true := by
  refine new.imp_left fun h => ?_
  unfold sealing at h
  unfold closed
  cases last : shuts first with
  | none => rfl
  | some isShut => rw [last] at h; obtain rfl : isShut = true := h; rfl

/-- A label that starts at the start of a line stays open. -/
theorem shuts_body {above label : Text} (start : LabelEnd.margin above.reverse = true)
    (body : LabelEnd.Body label) : shuts (above ++ 91 :: label) = some false := by
  have first : shuts (above ++ [91]) = some false := by
    have slash : above.getLast? ≠ some 92 := by
      rw [← head?_reverse]
      intro h
      obtain ⟨rest, eq⟩ := head?_eq_some_iff.mp h
      rw [eq] at start
      revert start
      simp [LabelEnd.margin, LabelEnd.allowed]
    rw [shuts, reverse_append]
    simp [shutsRev, slash, start]
  rw [show above ++ 91 :: label = above ++ [91] ++ label by simp]
  generalize above ++ [91] = before at first
  induction body generalizing before with
  | empty => simpa using first
  | @plain u rest no₁ no₂ _ _ ih =>
    rw [show before ++ u :: rest = before ++ [u] ++ rest by simp]
    exact ih _ (by simpa [shuts, shutsRev, no₁, no₂] using first)
  | @escaped u rest _ ih =>
    rw [show before ++ 92 :: u :: rest = before ++ [92, u] ++ rest by simp]
    exact ih _ (by simpa [shuts, shutsRev] using first)

/-! ## What a stream remembers -/

/-- What the text after the cut says about a label that is open before it. -/
inductive Label where
  /-- It has no bracket. -/
  | silent
  /-- It has none, and ends with a backslash. -/
  | escaped
  /-- Its first bracket is the last unit, and it is a closing one. A colon can follow. -/
  | closing
  /-- Its first bracket is an opening one, or no colon follows it. -/
  | free
  /-- Its first bracket ends the label, and this is the start of the text behind the colon. -/
  | taken (target : Text)
  deriving DecidableEq

def Label.read : Label → UInt16 → Label
  | .silent, u => if u = 92 then .escaped else if u = 91 then .free else if u = 93 then .closing else .silent
  | .escaped, _ => .silent
  | .closing, u => if u = 58 then .taken [] else .free
  | .free, _ => .free
  | .taken target, u => .taken (if target.length < 128 then target ++ [u] else target)

/-- No definition ends here. -/
def Label.clear : Label → Bool
  | .taken target => dead target
  | _ => true

private theorem read_taken (text target : Text) (short : target.length ≤ 128) :
    text.foldl Label.read (.taken target) = .taken ((target ++ text).take 128) := by
  induction text generalizing target with
  | nil => rw [append_nil, take_of_length_le short]; rfl
  | cons u text ih =>
    rw [foldl_cons, Label.read]
    split
    · rename_i less
      rw [ih _ (by rw [length_append, length_singleton]; exact less)]
      simp
    · rename_i full
      have size : 128 ≤ target.length := Nat.le_of_not_lt full
      rw [ih _ short, take_append_of_le_length size, take_append_of_le_length size]

/-- So a stream does not read the old text again. -/
theorem fits_read (tail : Text) : fits tail = (tail.foldl Label.read .silent).clear := by
  have free (text : Text) : text.foldl Label.read .free = .free := by
    induction text with
    | nil => rfl
    | cons u text ih => exact ih
  fun_induction fits tail with
  | case1 => rfl
  | case2 u =>
    simp only [foldl_cons, foldl_nil, Label.read]
    split
    · rfl
    · split
      · rfl
      · split <;> rfl
  | case3 v rest ih => exact ih
  | case4 v rest =>
    change true = (rest.foldl Label.read .free).clear
    rw [free]; rfl
  | case5 v rest no₁ no₂ =>
    change _ = (rest.foldl Label.read (if v = 58 then .taken [] else .free)).clear
    by_cases colon : v = 58
    · rw [ite_eq_left colon, read_taken rest [] (by simp), nil_append, Label.clear, dead_take]
      simp [colon]
    · rw [ite_eq_right colon, free]; simp [colon, Label.clear]
  | case6 u v rest no₁ no₂ no₃ ih =>
    rw [foldl_cons, Label.read, ite_eq_right no₁, ite_eq_right no₂, ite_eq_right no₃]
    exact ih

structure Labels where
  label : Label
  isSealed : Bool

def Labels.next (s : Labels) (chunk : Text) : Labels := ⟨chunk.foldl Label.read s.label, s.isSealed⟩

def Labels.first (isSealed : Bool) (tail : Text) : Labels := ⟨tail.foldl Label.read .silent, isSealed⟩

/-- One of the two reasons why no label reaches across the cut. -/
def Labels.clear (s : Labels) : Bool := s.label.clear || s.isSealed

def Labels.Valid (s : Labels) (tail : Text) : Prop := s.label = tail.foldl Label.read .silent

theorem Labels.first_valid (isSealed : Bool) (tail : Text) : (Labels.first isSealed tail).Valid tail := rfl

theorem Labels.next_valid {s : Labels} {tail : Text} (valid : s.Valid tail) (chunk : Text) :
    (s.next chunk).Valid (tail ++ chunk) := by
  simp only [Labels.Valid, Labels.next, foldl_append]
  rw [valid]

theorem Labels.free {s : Labels} {tail : Text} (valid : s.Valid tail) (clear : s.clear = true) :
    Local s.isSealed tail := by
  simp only [Labels.clear, Bool.or_eq_true] at clear
  rw [Labels.Valid] at valid
  rw [Local, fits_read, ← valid]
  exact clear.symm

end Incremental.Cut
