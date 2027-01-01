import Incremental.Marked.Veil

/-!
# The mask of one unit after the other

`scan` is the mask from one place on, with enough steps for all of the text. A unit that
starts neither an escape, code, a link nor an angle bracket stays, and the scan goes on
after it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## Enough steps -/

theorem point_some {s : Text} {c size : Nat} (h : point s = some (c, size)) : 1 ≤ size ∧ size ≤ s.length := by
  unfold point at h
  split at h
  · contradiction
  · cases h; simp
  · have h := Option.some.inj h
    split at h <;> obtain ⟨_, rfl⟩ := Prod.mk.inj h <;> simp

theorem maskEscapes_more {n m : Nat} {s : Text} (one : s.length ≤ n) (two : s.length ≤ m) :
    maskEscapes unicode n s = maskEscapes unicode m s := by
  generalize size : s.length = k
  induction k using Nat.strongRecOn generalizing n m s with
  | ind k ih =>
    cases s with
    | nil => cases n <;> cases m <;> rfl
    | cons u after =>
      simp only [length_cons] at one two size
      obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by omega⟩
      obtain ⟨m, rfl⟩ : ∃ i, m = i + 1 := ⟨m - 1, by omega⟩
      have later (t : Text) (short : t.length ≤ after.length) :
          maskEscapes unicode n t = maskEscapes unicode m t :=
        ih t.length (by omega) (by omega) (by omega) rfl
      have drop (i : Nat) (some : 0 < i) : ((u :: after).drop i).length ≤ after.length := by
        rw [length_drop, length_cons]; omega
      unfold maskEscapes
      dsimp only
      split
      · split
        · rw [later _ (by rw [length_drop]; omega), later after (Nat.le_refl _)]
        · rfl
      · split
        · rename_i tick
          obtain rfl : u = 96 := by simpa using tick
          split
          · rename_i run close eq
            obtain ⟨_, _, _, _, some, _⟩ := codeSpan_some eq
            rw [later _ (drop _ (by omega))]
          · rw [later _ (drop _ (by simp [runOf]))]
        · rw [later after (Nat.le_refl _)]

theorem skip_size {tick : Bool} {s : Text} {found : Skip} (h : skip tick s = some found) :
    1 ≤ found.size ∧ found.size ≤ s.length ∧
      (match found with | .link n => 2 ≤ n | .code run n => 2 * run < n ∧ 0 < run | .angle _ => True) := by
  unfold skip at h
  split at h
  · rename_i inner
    obtain ⟨after, both, rfl⟩ := Option.map_eq_some_iff.mp h
    obtain ⟨t, one, two⟩ := Option.bind_eq_some_iff.mp both
    have := skipText_length one
    have := skipTarget_length two
    simp only [Skip.size, length_cons]
    omega
  · obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨⟨run, size⟩, code, rfl⟩ := Option.map_eq_some_iff.mp h
    have := simpleCode_size code
    simp only [Skip.size]
    omega
  · rename_i inner
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨u, next, rfl⟩ := Option.map_eq_some_iff.mp h
    have some : (inner.drop (inner.takeWhile fun u => u != 60 && u != 62).length).length ≠ 0 := by
      intro none; rw [length_eq_zero_iff.mp none] at next; contradiction
    rw [length_drop] at some
    simp only [Skip.size, length_cons, and_true]
    split <;> omega
  · contradiction

/-- What the mask of a tag or an autolink needs. -/
theorem angle_bounds {s : Text} {size : Nat} (h : (tagSize s <|> (autolinkSize s).map (·.1)) = some size) :
    2 ≤ size ∧ size ≤ s.length := by
  rw [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.or_eq_some_iff] at h
  rcases h with h | ⟨_, h⟩
  · have := tagSize_bounds h; omega
  · obtain ⟨⟨_, _⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    exact autolinkSize_bounds found

theorem maskBlocks_more {n m : Nat} {tick : Bool} {s original : Text} (one : s.length ≤ n) (two : s.length ≤ m) :
    maskBlocks n tick s original = maskBlocks m tick s original := by
  generalize size : s.length = k
  induction k using Nat.strongRecOn generalizing n m tick s original with
  | ind k ih =>
    cases s with
    | nil => cases n <;> cases m <;> rfl
    | cons u after =>
      simp only [length_cons] at one two size
      obtain ⟨n, rfl⟩ : ∃ i, n = i + 1 := ⟨n - 1, by omega⟩
      obtain ⟨m, rfl⟩ : ∃ i, m = i + 1 := ⟨m - 1, by omega⟩
      have later (tick : Bool) (t original : Text) (short : t.length ≤ after.length) :
          maskBlocks n tick t original = maskBlocks m tick t original :=
        ih t.length (by omega) (by omega) (by omega) rfl
      have drop (i : Nat) (some : 1 ≤ i) : ((u :: after).drop i).length ≤ after.length := by
        rw [length_drop, length_cons]; omega
      unfold maskBlocks
      dsimp only
      split
      · rw [later _ _ _ (Nat.le_refl _)]
      · rename_i size eq
        have := (skip_size eq).1
        dsimp only [Skip.size] at this
        rw [later _ _ _ (drop size this)]
      · rename_i run size eq
        have := (skip_size eq).2.2
        dsimp only at this
        rw [later _ _ _ (drop size (by omega)), later _ _ _ (drop run (by omega))]
      · split
        · rename_i eq
          rw [later _ _ _ (drop _ (by have := angle_bounds eq; omega))]
        · rw [later _ _ _ (drop 1 (Nat.le_refl _))]

/-! ## The length -/

theorem cover_length {size : Nat} (h : 2 ≤ size) : (cover size).length = size := by
  simp [cover]; omega

theorem maskEscapes_length (n : Nat) (s : Text) : (maskEscapes unicode n s).length = s.length := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    unfold maskEscapes
    split
    · rfl
    · rename_i u after
      split
      · split
        · rename_i eq
          have := point_some eq
          split
          · simp [ih]; omega
          · simp [ih]
        · rename_i eq
          cases after with
          | nil => rfl
          | cons v after => cases after <;> simp [point] at eq
      · split
        · split
          · rename_i run close eq
            obtain ⟨inner, after, whole, size, _⟩ := codeSpan_some eq
            have := congrArg length whole
            simp only [length_append, length_replicate] at this
            simp only [length_append, length_map, length_take, length_drop, ih]
            omega
          · have := runOf_le 96 (u :: after)
            simp only [length_append, length_take, length_drop, ih]
            omega
        · simp [ih]

theorem maskBlocks_length (n : Nat) (tick : Bool) (s original : Text) (same : original.length = s.length) :
    (maskBlocks n tick s original).length = s.length := by
  induction n generalizing tick s original with
  | zero => rfl
  | succ n ih =>
    unfold maskBlocks
    split
    · rfl
    · rename_i u after
      have drop (tick : Bool) (i : Nat) : (maskBlocks n tick ((u :: after).drop i) (original.drop i)).length =
          ((u :: after).drop i).length := ih _ _ _ (by rw [length_drop, length_drop, same])
      dsimp only
      split
      · rw [length_cons, ih _ _ _ (by rw [length_drop, same]; rfl), length_cons]
      · rename_i size eq
        have := skip_size eq
        simp only [Skip.size] at this
        rw [length_append, drop, cover_length (by omega), length_drop]; omega
      · rename_i run size eq
        have := skip_size eq
        simp only [Skip.size] at this
        split
        · rw [length_append, drop, length_take, length_drop]; omega
        · rw [length_append, drop, cover_length (by omega), length_drop]; omega
      · split
        · rename_i eq
          have := angle_bounds eq
          rw [length_append, drop, cover_length (by omega), length_drop]; omega
        · rw [length_append, drop, length_take, length_drop]; omega

/-! ## The scan -/

/-- `maskEscapes` with enough steps -/
def esc (unicode : Unicode) (s : Text) : Text := maskEscapes unicode s.length s

/-- The mask from one place on. `tick` tells whether a backtick stands before it. -/
def scan (unicode : Unicode) (tick : Bool) (s : Text) : Text := maskBlocks s.length tick (esc unicode s) s

theorem maskRefs_none {linked : Text → Bool} {inside : Text → Text} (n : Nat) (slashes : Bool) (s : Text) :
    maskRefs (fun _ => false) linked inside n slashes s = s := by
  induction n generalizing slashes s with
  | zero => rfl
  | succ n ih =>
    unfold maskRefs
    split
    · rfl
    · dsimp only
      split
      · split
        · rw [ih]
        · rw [ih]
          simp only [Bool.not_false, ↓reduceIte, take_append_drop]
      · rw [ih]

theorem veil_scan (s : Text) : veil unicode s = scan unicode false s := by
  have same : maskReflinks (fun _ => false) s.length s = s := by
    cases h : s.length with
    | zero => rfl
    | succ n => unfold maskReflinks; exact maskRefs_none _ _ _
  unfold veil mask scan esc
  simp only [same, ite_self]

theorem esc_length (s : Text) : (esc unicode s).length = s.length := maskEscapes_length _ _

theorem scan_length (tick : Bool) (s : Text) : (scan unicode tick s).length = s.length := by
  unfold scan
  rw [maskBlocks_length _ _ _ _ (esc_length s).symm, esc_length]

theorem scan_nil (tick : Bool) : scan unicode tick [] = [] := rfl

/-- The scan goes on with the rest of both texts. -/
theorem scan_rest {n : Nat} {tick : Bool} {s : Text} (enough : s.length ≤ n) :
    maskBlocks n tick (esc unicode s) s = scan unicode tick s :=
  maskBlocks_more (by rw [esc_length]; exact enough) (by rw [esc_length]; exact Nat.le_refl _)

/-- Only a backtick asks whether another one stands before it. -/
theorem scan_tick {s : Text} (h : s.head? ≠ some 96) (tick : Bool) : scan unicode tick s = scan unicode false s := by
  cases s with
  | nil => rfl
  | cons u s =>
    have other : u ≠ 96 := by simpa using h
    have first : ∀ t, (esc unicode (u :: s)) ≠ 96 :: t := by
      intro t eq
      unfold esc at eq
      rw [length_cons, maskEscapes] at eq
      rw [ite_eq_right (by simpa using other) (c := (u == 96) = true)] at eq
      split at eq
      · split at eq
        · split at eq
          · simp [replicate_succ] at eq
          · cases eq; contradiction
        · cases eq; contradiction
      · cases eq; contradiction
    unfold scan
    rw [length_cons]
    unfold maskBlocks
    have same : skip tick (esc unicode (u :: s)) = skip false (esc unicode (u :: s)) := by
      unfold skip
      split
      · rfl
      · rename_i eq; exact absurd eq (first _)
      · rfl
      · rfl
    rw [same]

end Incremental.Marked
