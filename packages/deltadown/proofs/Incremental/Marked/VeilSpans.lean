import Incremental.Marked.VeilScan
import Incremental.Settle

/-!
# The mask of one span

Where the scan comes to a simple span it goes on after this span. The mask of the span
itself only depends on its size, or it is the text of the span.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## Escapes -/

theorem esc_unit {u : UInt16} (slash : u ≠ 92) (tick : u ≠ 96) (y : Text) :
    esc unicode (u :: y) = u :: esc unicode y := by
  unfold esc
  rw [length_cons, maskEscapes, ite_eq_right (by simpa using slash), ite_eq_right (by simpa using tick)]

theorem esc_units {x : Text} (free : ∀ u ∈ x, u ≠ 92 ∧ u ≠ 96) (y : Text) :
    esc unicode (x ++ y) = x ++ esc unicode y := by
  induction x with
  | nil => rfl
  | cons u x ih =>
    have := free u mem_cons_self
    rw [cons_append, esc_unit this.1 this.2, ih fun v h => free v (mem_cons_of_mem _ h), cons_append]

/-- The first unit stays, or a plus sign takes its place. -/
theorem esc_head (u : UInt16) (y : Text) :
    (esc unicode (u :: y)).head? = some u ∨ (esc unicode (u :: y)).head? = some 43 := by
  unfold esc
  rw [length_cons, maskEscapes]
  split
  · split
    · split
      · right; rfl
      · left; rfl
    · left; rfl
  · split
    · rename_i tick
      obtain rfl : u = 96 := by simpa using tick
      left
      split
      · rename_i run close eq
        obtain ⟨inner, after, whole, _, some, _⟩ := codeSpan_some eq
        cases run with
        | zero => contradiction
        | succ run => rfl
      · simp [runOf]
    · left; rfl

/-! ## One step of the scan -/

theorem maskBlocks_keep {n : Nat} {tick : Bool} {u : UInt16} {t original : Text} (free : skip tick (u :: t) = none) :
    maskBlocks (n + 1) tick (u :: t) original = u :: maskBlocks n (u == 96) t (original.drop 1) := by
  rw [maskBlocks, free]

theorem scan_keep {tick : Bool} {u : UInt16} {y : Text} (same : esc unicode (u :: y) = u :: esc unicode y)
    (free : skip tick (u :: esc unicode y) = none) : scan unicode tick (u :: y) = u :: scan unicode (u == 96) y := by
  unfold scan
  rw [same]
  exact maskBlocks_keep free

/-- The scan covers a span and goes on after it. -/
theorem scan_hide {tick : Bool} {s : Text} {size : Nat} (full : 1 ≤ size)
    (found : skip tick (esc unicode s) = some (.link size) ∨
      (∃ run, skip tick (esc unicode s) = some (.code run size) ∧ s[size - run - 1]? ≠ some 96) ∨
      ∃ n, skip tick (esc unicode s) = some (.angle n) ∧ (tagSize s <|> (autolinkSize s).map (·.1)) = some size)
    (rest : (esc unicode s).drop size = esc unicode (s.drop size)) :
    scan unicode tick s = cover size ++
      scan unicode (((esc unicode s).take size).getLast? == some 96) (s.drop size) := by
  have more : ∃ u y, s = u :: y := by
    cases s with
    | nil => rcases found with h | ⟨_, h, _⟩ | ⟨_, h, _⟩ <;> contradiction
    | cons u y => exact ⟨u, y, rfl⟩
  obtain ⟨u, y, rfl⟩ := more
  have step : scan unicode tick (u :: y) = cover size ++ maskBlocks y.length
      (((esc unicode (u :: y)).take size).getLast? == some 96) ((esc unicode (u :: y)).drop size)
      ((u :: y).drop size) := by
    obtain ⟨v, t, eq⟩ : ∃ v t, esc unicode (u :: y) = v :: t :=
      exists_cons_of_ne_nil (by rw [← length_pos_iff, esc_length]; simp)
    unfold scan
    rw [eq] at found ⊢
    rw [length_cons, maskBlocks]
    dsimp only
    rcases found with h | ⟨run, h, no⟩ | ⟨n, h, found⟩
    · rw [h]
    · rw [h]
      dsimp only
      rw [ite_eq_right (by simpa using no)]
    · rw [h]
      dsimp only
      rw [found]
  rw [step, rest, scan_rest (by rw [length_drop, length_cons]; omega)]

/-! ## Single units -/

theorem scan_unit {u : UInt16} (slash : u ≠ 92) (tick : u ≠ 96) (bracket : u ≠ 91) (angle : u ≠ 60)
    (b : Bool) (y : Text) : scan unicode b (u :: y) = u :: scan unicode false y := by
  have : skip b (u :: esc unicode y) = none := by
    unfold skip
    split <;> first | rfl | (rename_i eq; cases eq; contradiction)
  rw [scan_keep (esc_unit slash tick y) this, beq_eq_false_iff_ne.mpr tick]

theorem scan_units {x : Text} (free : ∀ u ∈ x, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60) (y : Text) :
    scan unicode false (x ++ y) = x ++ scan unicode false y := by
  induction x with
  | nil => rfl
  | cons u x ih =>
    have := free u mem_cons_self
    rw [cons_append, scan_unit this.1 this.2.1 this.2.2.1 this.2.2.2,
      ih fun v h => free v (mem_cons_of_mem _ h), cons_append]

/-- A backslash that is no escape -/
theorem scan_slash {y : Text} (calm : ∀ c size, point y = some (c, size) → unicode.isMark c = false) (b : Bool) :
    scan unicode b (92 :: y) = 92 :: scan unicode false y := by
  refine scan_keep ?_ rfl
  unfold esc
  rw [length_cons, maskEscapes, ite_eq_left (beq_self_eq_true _)]
  split
  · rename_i c size eq
    rw [calm c size eq]; rfl
  · rename_i eq
    cases y with
    | nil => rfl
    | cons v y => cases y <;> simp [point] at eq

theorem scan_escape {u : UInt16} (small : Plain.high u = false) (mark : unicode.isMark u.toNat = true) (b : Bool)
    (y : Text) : scan unicode b (92 :: u :: y) = 43 :: 43 :: scan unicode false y := by
  have eq : esc unicode (92 :: u :: y) = 43 :: 43 :: esc unicode y := by
    have : point (u :: y) = some (u.toNat, 1) := by cases y <;> simp [point, small]
    unfold esc
    rw [length_cons, maskEscapes, ite_eq_left (beq_self_eq_true _), this]
    dsimp only
    rw [ite_eq_left mark]
    exact congrArg (fun t => 43 :: 43 :: t) (maskEscapes_more (by simp) (Nat.le_refl _))
  unfold scan
  rw [eq]
  exact (maskBlocks_keep rfl).trans (congrArg _ (maskBlocks_keep rfl))

theorem scan_angle (b : Bool) (y : Text) : scan unicode b (60 :: 32 :: y) = 60 :: scan unicode false (32 :: y) := by
  have first : esc unicode (32 :: y) = 32 :: esc unicode y := esc_unit (by decide) (by decide) y
  refine scan_keep (esc_unit (by decide) (by decide) _) ?_
  rw [first]
  rfl

/-! ## Code -/

theorem scan_code {s : Text} {run close : Nat} (h : codeSpan s = some (run, close)) :
    scan unicode false s = cover (close + run) ++ scan unicode true (s.drop (close + run)) := by
  obtain ⟨inner, after, eq, size, full, more, first, last, next⟩ := codeSpan_some h
  subst size
  have left : s.take run = replicate run 96 := by
    rw [eq, append_assoc, append_assoc]; exact take_left' (by simp)
  have middle : (s.take (run + inner.length)).drop run = inner := by
    rw [eq, append_assoc, take_left' (by simp)]; exact drop_left' (by simp)
  have right : (s.drop (run + inner.length)).take run = replicate run 96 := by
    rw [eq, append_assoc, drop_left' (by simp)]; exact take_left' (by simp)
  have rest : s.drop (run + inner.length + run) = after := by
    rw [eq]; exact drop_left' (by simp; omega)
  let hidden := inner.map fun u => if u == 96 then (43 : UInt16) else u
  have whole : esc unicode s = replicate run 96 ++ hidden ++ replicate run 96 ++ esc unicode after := by
    have cons : ∃ y, s = 96 :: y := by
      cases run with
      | zero => contradiction
      | succ run => exact ⟨_, eq⟩
    obtain ⟨y, rfl⟩ := cons
    conv => lhs; unfold esc
    rw [length_cons, maskEscapes, ite_eq_right (by decide), ite_eq_left (beq_self_eq_true _), h]
    dsimp only
    rw [left, middle, right, rest]
    refine congrArg _ (maskEscapes_more ?_ (Nat.le_refl _))
    have := congrArg length eq
    simp only [length_append, length_cons, length_replicate] at this
    omega
  have noTick : ∀ u ∈ hidden, (u != 96) = true := by
    intro u h
    obtain ⟨v, _, rfl⟩ := mem_map.mp h
    split
    · rfl
    · rename_i no; simpa using no
  have hiddenSize : hidden.length = inner.length := length_map _
  have afterHead : (esc unicode after).head? ≠ some 96 := by
    cases after with
    | nil => simp [esc, maskEscapes]
    | cons u after =>
      rcases esc_head (unicode := unicode) u after with h | h
      · rw [h]; simpa using next
      · rw [h]; decide
  have code : simpleCode (esc unicode s) = some (run, run + inner.length + run) := by
    have one : runOf 96 (esc unicode s) = run := by
      rw [whole, append_assoc, append_assoc]
      refine runOf_of ?_
      cases h : hidden with
      | nil => rw [h] at hiddenSize; exact absurd (length_eq_zero_iff.mp hiddenSize.symm) more
      | cons u t => have := noTick u (by rw [h]; exact mem_cons_self); simpa using this
    have two : (esc unicode s).drop run = hidden ++ (replicate run 96 ++ esc unicode after) := by
      rw [whole, append_assoc, append_assoc]
      exact drop_left' (by simp)
    have three : (((esc unicode s).drop run).takeWhile (· != 96)) = hidden := by
      rw [two, takeWhile_append_of_pos noTick]
      cases run with
      | zero => contradiction
      | succ run => simp [replicate_succ]
    have four : runOf 96 ((esc unicode s).drop (run + hidden.length)) = run := by
      rw [← drop_drop, two, drop_left]
      exact runOf_of afterHead
    unfold simpleCode
    rw [hiddenSize] at four
    simp only [one, three, four, hiddenSize, beq_self_eq_true, Bool.and_true]
    rw [ite_eq_left]
    · congr 2; omega
    · have := length_pos_iff.mpr more
      simp only [Bool.and_eq_true, bne_iff_ne, ne_eq]; omega
  have found : skip false (esc unicode s) = some (.code run (run + inner.length + run)) := by
    have cons : ∃ y, esc unicode s = 96 :: y := by
      rw [whole]
      cases run with
      | zero => contradiction
      | succ run => exact ⟨_, rfl⟩
    obtain ⟨y, cons⟩ := cons
    rw [cons] at code ⊢
    unfold skip
    simp only [Bool.false_eq_true, ↓reduceIte, code, Option.map_some]
  have before : s[run + inner.length + run - run - 1]? ≠ some 96 := by
    have pos := length_pos_iff.mpr more
    have : s[run + inner.length + run - run - 1]? = inner.getLast? := by
      rw [eq, append_assoc, append_assoc, getElem?_append_right (by simp; omega), getLast?_eq_getElem?,
        getElem?_append_left (by simp; omega)]
      congr 1; simp; omega
    rw [this]; exact last
  have tail : (esc unicode s).drop (run + inner.length + run) = esc unicode after := by
    rw [whole]; exact drop_left' (by simp [hiddenSize]; omega)
  rw [scan_hide (by omega) (.inr (.inl ⟨run, found, before⟩)) (by rw [tail, rest])]
  have ends : ((esc unicode s).take (run + inner.length + run)).getLast? = some 96 := by
    rw [whole, take_left' (by simp [hiddenSize]; omega)]
    cases run with
    | zero => contradiction
    | succ run => rw [replicate_succ' (n := run), ← append_assoc, getLast?_concat]
  rw [ends]
  rfl

/-! ## Links -/

theorem skipText_free {x : Text} (free : ∀ u ∈ x, u ≠ 93 ∧ u ≠ 91 ∧ u ≠ 96) (n : Nat) (y : Text) :
    skipText (x.length + n) (x ++ y) = skipText n y := by
  induction x with
  | nil => rw [length_nil, Nat.zero_add]; rfl
  | cons u x ih =>
    have := free u mem_cons_self
    rw [length_cons, Nat.add_right_comm, cons_append, skipText, ite_eq_right (by simpa using this.1),
      ite_eq_right (by simpa using this.2.1), ite_eq_right (by simpa using this.2.2),
      ih fun v h => free v (mem_cons_of_mem _ h)]

/-- One step in a destination with more text after it -/
theorem skipTarget_cons (inner : Bool) (u : UInt16) {z : Text} (more : z ≠ []) (slash : u ≠ 92) :
    skipTarget inner (u :: z) = if u == 40 then if inner then none else skipTarget true z
      else if u == 41 then if inner then skipTarget false z else some z else skipTarget inner z := by
  obtain ⟨v, z, rfl⟩ := exists_cons_of_ne_nil more
  rw [skipTarget, ite_eq_right (by simpa using slash)]

theorem skipTarget_paired {x z : Text} {b : Bool} (slash : 92 ∉ x) (pair : Settle.paired b x = true) (more : z ≠ []) :
    skipTarget b (x ++ z) = skipTarget false z := by
  induction x generalizing b with
  | nil =>
    rw [Settle.paired] at pair
    obtain rfl : b = false := by simpa using pair
    rfl
  | cons u x ih =>
    have no : u ≠ 92 := fun h => slash (h ▸ mem_cons_self)
    have slash := fun h => slash (mem_cons_of_mem u h)
    rw [cons_append, skipTarget_cons b u (by simp [more]) no]
    unfold Settle.paired at pair
    split
    · rename_i eq
      rw [ite_eq_left eq] at pair
      obtain ⟨out, pair⟩ := Bool.and_eq_true_iff.mp pair
      obtain rfl : b = false := by simpa using out
      exact ih slash pair
    · rename_i eq
      rw [ite_eq_right eq] at pair
      split
      · rename_i eq
        rw [ite_eq_left eq] at pair
        obtain ⟨rfl, pair⟩ := Bool.and_eq_true_iff.mp pair
        exact ih slash pair
      · rename_i eq
        rw [ite_eq_right eq] at pair
        exact ih slash (Bool.and_eq_true_iff.mp pair).2

theorem skipTarget_free {x z : Text} {b : Bool} (free : ∀ u ∈ x, u ≠ 92 ∧ u ≠ 40 ∧ u ≠ 41) (more : z ≠ []) :
    skipTarget b (x ++ z) = skipTarget b z := by
  induction x with
  | nil => rfl
  | cons u x ih =>
    have := free u mem_cons_self
    rw [cons_append, skipTarget_cons b u (by simp [more]) this.1, ite_eq_right (by simpa using this.2.1),
      ite_eq_right (by simpa using this.2.2), ih fun v h => free v (mem_cons_of_mem _ h)]

theorem skip_bracket (b : Bool) (t : Text) : skip b (91 :: t) =
    ((skipText (t.length + 1) t).bind (skipTarget false)).map fun after => .link (t.length + 1 - after.length) := rfl

/-- The source of a simple link without its `!`. `title` is empty or has its space and its quotes. -/
def linkRaw (label href title : Text) : Text := 91 :: label ++ 93 :: 40 :: href ++ title ++ [41]

theorem scan_link {label href title : Text} (text : ∀ u ∈ label, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96)
    (dest : ∀ u ∈ href, u ≠ 92 ∧ u ≠ 96) (pair : Settle.paired false href = true)
    (name : ∀ u ∈ title, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 40 ∧ u ≠ 41) (b : Bool) (y : Text) :
    scan unicode b (linkRaw label href title ++ y) =
      cover (linkRaw label href title).length ++ scan unicode false y := by
  have free : ∀ u ∈ linkRaw label href title, u ≠ 92 ∧ u ≠ 96 := by
    intro u h
    simp only [linkRaw, cons_append, append_assoc, mem_cons, mem_append, not_mem_nil, or_false] at h
    rcases h with rfl | h | rfl | rfl | h | h | rfl
    · decide
    · exact (text u h).2.2
    · decide
    · decide
    · exact dest u h
    · exact ⟨(name u h).1, (name u h).2.1⟩
    · decide
  have whole := esc_units (unicode := unicode) free y
  have rest : (esc unicode (linkRaw label href title ++ y)).drop (linkRaw label href title).length = esc unicode y := by
    rw [whole, drop_left]
  have found : skip b (esc unicode (linkRaw label href title ++ y)) =
      some (.link (linkRaw label href title).length) := by
    have one : skipText (linkRaw label href title ++ esc unicode y).length
        (label ++ 93 :: 40 :: href ++ title ++ [41] ++ esc unicode y) =
        some (href ++ (title ++ 41 :: esc unicode y)) := by
      have size : (linkRaw label href title ++ esc unicode y).length =
          label.length + ((href ++ (title ++ 41 :: esc unicode y)).length + 2 + 1) := by
        simp [linkRaw]; omega
      have shape : label ++ 93 :: 40 :: href ++ title ++ [41] ++ esc unicode y =
          label ++ (93 :: 40 :: (href ++ (title ++ 41 :: esc unicode y))) := by simp
      rw [size, shape, skipText_free fun u h => ⟨(text u h).2.1, (text u h).1, (text u h).2.2.2⟩]
      rfl
    have two : skipTarget false (href ++ (title ++ 41 :: esc unicode y)) = some (esc unicode y) := by
      rw [skipTarget_paired (fun h => (dest _ h).1 rfl) pair (by simp),
        skipTarget_free (fun u h => ⟨(name u h).1, (name u h).2.2⟩) (by simp)]
      cases esc unicode y <;> rfl
    rw [whole]
    have shape : linkRaw label href title ++ esc unicode y =
        91 :: (label ++ 93 :: 40 :: href ++ title ++ [41] ++ esc unicode y) := rfl
    have step : skip b (linkRaw label href title ++ esc unicode y) =
        ((skipText (linkRaw label href title ++ esc unicode y).length
          (label ++ 93 :: 40 :: href ++ title ++ [41] ++ esc unicode y)).bind (skipTarget false)).map fun after =>
            .link ((linkRaw label href title ++ esc unicode y).length - after.length) := by
      rw [shape]; rfl
    rw [step, one, Option.bind_some, two, Option.map_some, length_append, Nat.add_sub_cancel]
  rw [scan_hide (by simp [linkRaw]) (.inl found) (by rw [rest, drop_left]), drop_left]
  have last : ((esc unicode (linkRaw label href title ++ y)).take (linkRaw label href title).length).getLast? =
      some 41 := by
    rw [whole, take_left]; exact getLast?_concat
  rw [last]
  rfl

/-- A bracket stays if its label ends without a destination. -/
theorem scan_label {x y : Text} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96) (next : y.head? ≠ some 40)
    (b : Bool) : scan unicode b (91 :: (x ++ 93 :: y)) = 91 :: scan unicode false (x ++ 93 :: y) := by
  have whole : esc unicode (x ++ 93 :: y) = x ++ 93 :: esc unicode y := by
    rw [esc_units fun u h => (free u h).2.2, esc_unit (by decide) (by decide)]
  refine scan_keep (esc_unit (by decide) (by decide) _) ?_
  have after : (esc unicode y).head? ≠ some 40 := by
    cases y with
    | nil => simp [esc, maskEscapes]
    | cons v y =>
      rcases esc_head (unicode := unicode) v y with h | h
      · rw [h]; exact next
      · rw [h]; decide
  rw [whole]
  have size : (x ++ 93 :: esc unicode y).length + 1 = x.length + ((esc unicode y).length + 1 + 1) := by
    simp; omega
  rw [skip_bracket, size, skipText_free fun u h => ⟨(free u h).2.1, (free u h).1, (free u h).2.2.2⟩, skipText,
    ite_eq_left (beq_self_eq_true _), ite_eq_right (by simpa using after)]
  rfl

/-- A bracket stays if another one comes first. -/
theorem scan_open {x y : Text} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96)
    (b : Bool) : scan unicode b (91 :: (x ++ 91 :: y)) = 91 :: scan unicode false (x ++ 91 :: y) := by
  have whole : esc unicode (x ++ 91 :: y) = x ++ 91 :: esc unicode y := by
    rw [esc_units fun u h => (free u h).2.2, esc_unit (by decide) (by decide)]
  refine scan_keep (esc_unit (by decide) (by decide) _) ?_
  rw [whole]
  have size : (x ++ 91 :: esc unicode y).length + 1 = x.length + ((esc unicode y).length + 1 + 1) := by
    simp; omega
  rw [skip_bracket, size, skipText_free fun u h => ⟨(free u h).2.1, (free u h).1, (free u h).2.2.2⟩]
  rfl

/-! ## HTML -/

theorem scan_tag {name y : Text} (free : ∀ u ∈ name, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60 ∧ u ≠ 62) (first : name.head? ≠ some 32)
    (tag : tagSize (60 :: name ++ 62 :: y) = some (name.length + 2)) (b : Bool) :
    scan unicode b (60 :: name ++ 62 :: y) = cover (name.length + 2) ++ scan unicode false y := by
  have whole : esc unicode (60 :: name ++ 62 :: y) = 60 :: name ++ 62 :: esc unicode y := by
    rw [cons_append, esc_unit (by decide) (by decide), esc_units fun u h => ⟨(free u h).1, (free u h).2.1⟩,
      esc_unit (by decide) (by decide)]
    rfl
  have size : (60 :: name ++ [62]).length = name.length + 2 := by simp
  have tail (t : Text) : (60 :: name ++ 62 :: t).drop (name.length + 2) = t := by
    rw [show 60 :: name ++ 62 :: t = (60 :: name ++ [62]) ++ t by simp]; exact drop_left' size
  have front (t : Text) : (60 :: name ++ 62 :: t).take (name.length + 2) = 60 :: name ++ [62] := by
    rw [show 60 :: name ++ 62 :: t = (60 :: name ++ [62]) ++ t by simp]; exact take_left' size
  have found : skip b (esc unicode (60 :: name ++ 62 :: y)) = some (.angle (name.length + 2)) := by
    have head : (name ++ 62 :: esc unicode y).head? ≠ some 32 := by
      cases name with
      | nil => simp
      | cons => exact first
    have text : (name ++ 62 :: esc unicode y).takeWhile (fun u => u != 60 && u != 62) = name := by
      rw [takeWhile_append_of_pos fun u h => by simpa using (free u h).2.2]; simp
    have step : skip b (60 :: (name ++ 62 :: esc unicode y)) =
        if (name ++ 62 :: esc unicode y).head? == some 32 then none
        else
          let text := (name ++ 62 :: esc unicode y).takeWhile fun u => u != 60 && u != 62
          ((name ++ 62 :: esc unicode y).drop text.length).head?.map fun u =>
            .angle (if u == 62 then text.length + 2 else 1) := rfl
    rw [whole, cons_append, step, ite_eq_right (by simpa using head), text]
    dsimp only
    rw [drop_left]
    rfl
  rw [scan_hide (Nat.le_add_left 1 (name.length + 1)) (.inr (.inr ⟨_, found, by rw [tag]; rfl⟩))
    (by rw [whole, tail, tail]), tail, whole, front]
  have last : (60 :: name ++ [62]).getLast? = some 62 := getLast?_concat
  rw [last]
  rfl

end Incremental.Marked
