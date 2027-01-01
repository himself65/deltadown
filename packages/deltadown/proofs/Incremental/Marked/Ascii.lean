import Incremental.Marked.InlineRules

/-!
# What the tables of Unicode say

The tables of Unicode and the case mapping are parameters of the model. This is all that the
theorems assume about them, and nearly all of it is about ASCII.
[A test](../../../test/marked-model.ts) checks it.
-/
namespace Incremental.Marked
open List

/-- In ASCII the letters are the letters and the digits are the numbers, `punctuation` has all
punctuation and symbols, and only capital letters change their case. None of its characters is a
mark or a format character. No letter or number is punctuation, a symbol or white space. -/
structure Unicode.Sound (unicode : Unicode) : Prop where
  letter : ∀ c, c < 128 → (unicode.letter c = true ↔ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))
  number : ∀ c, c < 128 → (unicode.number c = true ↔ 48 ≤ c ∧ c ≤ 57)
  mark : ∀ c, c < 128 → unicode.mark c = false
  format : ∀ c, c < 128 → unicode.format c = false
  ascii : ∀ u : UInt16, u < 128 → unicode.isMark u.toNat = Marked.punctuation u
  word : ∀ c, unicode.letter c = true ∨ unicode.number c = true →
    unicode.isMark c = false ∧ whitePoint c = false
  fold : ∀ s, (∀ u ∈ s, u ≤ 127) → unicode.fold s = s.map lower

theorem Unicode.Sound.space {unicode : Unicode} (sound : unicode.Sound) {u : UInt16} (h : white u = true) :
    unicode.letter u.toNat = false := by
  rw [Bool.eq_false_iff]
  intro letter
  have := (sound.word _ (.inl letter)).2
  simp [whitePoint, h, u.toNat_lt] at this

/-! ## Labels -/

/-- White space of ASCII -/
abbrev Gap (u : UInt16) : Prop := (9 ≤ u ∧ u ≤ 13) ∨ u = 32

theorem fold_gap {u : UInt16} (gap : Gap u) (s : Text) : Affected.fold (u :: s) =
    if (Affected.fold s).head? = some 32 then Affected.fold s else 32 :: Affected.fold s := by
  rw [Affected.fold, ite_eq_left gap]

theorem fold_unit {u : UInt16} (gap : ¬ Gap u) (s : Text) : Affected.fold (u :: s) =
    (if 65 ≤ u ∧ u ≤ 90 then u + 32 else u) :: Affected.fold s := by
  rw [Affected.fold, ite_eq_right gap]

theorem fold_head {u : UInt16} (gap : ¬ Gap u) (s : Text) : (Affected.fold (u :: s)).head? ≠ some 32 := by
  rw [fold_unit gap, head?_cons]
  have : (if 65 ≤ u ∧ u ≤ 90 then u + 32 else u) ≠ 32 := by
    split
    · rename_i letter
      intro eq
      have := congrArg UInt16.toNat eq
      simp only [UInt16.le_iff_toNat_le, UInt16.toNat_add, UInt16.toNat_ofNat] at letter this
      omega
    · intro eq; exact gap (.inr eq)
  simpa using this

theorem fold_nonempty (u : UInt16) (s : Text) : Affected.fold (u :: s) ≠ [] := by
  by_cases gap : Gap u
  · rw [fold_gap gap]
    split
    · rename_i h; intro none; simp [none] at h
    · simp
  · rw [fold_unit gap]; simp

/-- Two texts can be folded apart if no white space reaches across. -/
theorem fold_append {a b : Text} (apart : (∀ u, b.head? = some u → ¬ Gap u) ∨ (∀ u, a.getLast? = some u → ¬ Gap u)) :
    Affected.fold (a ++ b) = Affected.fold a ++ Affected.fold b := by
  induction a with
  | nil => rfl
  | cons u a ih =>
    cases a with
    | nil =>
      by_cases gap : Gap u
      · have next : (Affected.fold b).head? ≠ some 32 := by
          cases b with
          | nil => simp [Affected.fold]
          | cons v b =>
            rcases apart with apart | apart
            · exact fold_head (apart v rfl) b
            · exact absurd gap (apart u rfl)
        rw [singleton_append, fold_gap gap, fold_gap gap, ite_eq_right next]
        simp [Affected.fold]
      · rw [singleton_append, fold_unit gap, fold_unit gap]; simp [Affected.fold]
    | cons v a =>
      have ih := ih (apart.imp_right fun h w last => h w (by rw [getLast?_cons_cons]; exact last))
      by_cases gap : Gap u
      · have same : (Affected.fold (v :: a) ++ Affected.fold b).head? = (Affected.fold (v :: a)).head? := by
          have := fold_nonempty v a
          cases h : Affected.fold (v :: a) with
          | nil => contradiction
          | cons => rfl
        rw [cons_append, fold_gap gap, ih, fold_gap gap, same]
        split <;> simp
      · rw [cons_append, fold_unit gap, ih, fold_unit gap, cons_append]

theorem lower_fold (u : UInt16) : lower u = if 65 ≤ u ∧ u ≤ 90 then u + 32 else u := by
  simp [lower, HtmlOpener.lower]

theorem collapse_fold {s : Text} (clean : ∀ u ∈ s, u ≠ 11 ∧ u ≠ 12) :
    (collapse s).map lower = Affected.fold s := by
  have gap {u : UInt16} (h : u ≠ 11 ∧ u ≠ 12) : (blankUnit u || u == 13) = true ↔ Gap u := by
    unfold blankUnit
    simp only [Bool.or_eq_true, beq_iff_eq, Gap, UInt16.le_iff_toNat_le, ← UInt16.toNat_inj,
      UInt16.toNat_ofNat, ne_eq] at h ⊢
    omega
  induction s with
  | nil => rfl
  | cons u s ih =>
    have ih := ih fun v h => clean v (mem_cons_of_mem _ h)
    have own := gap (clean u mem_cons_self)
    unfold collapse
    split
    · rename_i isGap
      rw [fold_gap (own.mp isGap)]
      cases s with
      | nil => rfl
      | cons v s =>
        have next := gap (clean v (by simp))
        dsimp only
        split
        · rename_i more
          rw [ih, ite_eq_left]
          rw [fold_gap (next.mp more)]
          split
          · assumption
          · rfl
        · rename_i more
          rw [map_cons, ih, ite_eq_right (fold_head (mt next.mpr more) s)]; rfl
    · rename_i isGap
      rw [fold_unit (mt own.mpr isGap), map_cons, ih, lower_fold]

theorem trim_infix (s : Text) : trim s <:+: s := by
  unfold trim trimEnd trimStart
  have inner := dropWhile_suffix (l := s) (p := white)
  have outer := reverse_prefix.mpr (dropWhile_suffix (l := (s.dropWhile white).reverse) (p := white))
  rw [reverse_reverse] at outer
  exact outer.isInfix.trans inner.isInfix

theorem trim_ends {s : Text} : (∀ u, (trim s).head? = some u → white u = false) ∧
    (∀ u, (trim s).getLast? = some u → white u = false) := by
  have first (p : UInt16 → Bool) (s : Text) (u : UInt16) (h : (s.dropWhile p).head? = some u) : p u = false := by
    have := head?_dropWhile_not p s
    rw [h] at this
    simpa using this
  have last : ∀ u, (trim s).getLast? = some u → white u = false := by
    intro u h
    unfold trim trimEnd at h
    rw [getLast?_reverse] at h
    exact first _ _ u h
  refine ⟨fun u h => ?_, last⟩
  unfold trim trimEnd trimStart at h
  have pre := reverse_prefix.mpr (dropWhile_suffix (l := (s.dropWhile white).reverse) (p := white))
  rw [reverse_reverse] at pre
  obtain ⟨more, whole⟩ := pre
  refine first white s u ?_
  rw [← whole, head?_append, h]; rfl

/-- The key of a label stands in the folded text, for the filter of changed labels. -/
theorem normalize_infix {unicode : Unicode} (sound : unicode.Sound) {label text : Text} (sub : label <:+: text)
    (clean : Affected.hazard text = false) : normalizeLabel unicode label <:+: Affected.fold text := by
  have units : ∀ u ∈ text, u ≤ 127 ∧ u ≠ 11 ∧ u ≠ 12 := by
    intro u member
    have := any_eq_false.mp clean u member
    simp only [Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq, not_or] at this
    exact ⟨UInt16.not_lt.mp this.2, this.1.1.2, this.1.2⟩
  have inside := (trim_infix label).trans sub
  have gap {u : UInt16} (h : white u = false) : ¬ Gap u := by
    intro gap
    have : white u = true := by
      simp only [white, HtmlOpener.space, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq]
      exact gap.elim (fun h => .inl (.inl h)) fun h => .inr (by rw [h]; decide)
    rw [this] at h; contradiction
  obtain ⟨first, last⟩ := trim_ends (s := label)
  unfold normalizeLabel
  generalize trim label = t at inside first last
  have small : ∀ u ∈ collapse t, u ≤ 127 := by
    have member : ∀ s : Text, ∀ u ∈ collapse s, u ∈ s ∨ u = 32 := by
      intro s
      induction s with
      | nil => simp [collapse]
      | cons v s ih =>
        intro u h
        unfold collapse at h
        split at h
        · split at h
          · split at h
            · rcases ih u h with h | h
              · exact .inl (mem_cons_of_mem _ h)
              · exact .inr h
            · rcases mem_cons.mp h with h | h
              · exact .inr h
              · rcases ih u h with h | h
                · exact .inl (mem_cons_of_mem _ h)
                · exact .inr h
          · exact .inr (mem_singleton.mp h)
        · rcases mem_cons.mp h with h | h
          · exact .inl (h ▸ mem_cons_self)
          · rcases ih u h with h | h
            · exact .inl (mem_cons_of_mem _ h)
            · exact .inr h
    intro u h
    rcases member t u h with h | rfl
    · exact (units u (inside.subset h)).1
    · decide
  rw [sound.fold _ small, collapse_fold fun u h => (units u (inside.subset h)).2]
  obtain ⟨p, q, rfl⟩ := inside
  cases t with
  | nil => exact nil_infix
  | cons v t =>
    refine ⟨Affected.fold p, Affected.fold q, ?_⟩
    rw [append_assoc, append_assoc, fold_append (.inl fun u h => gap (first u (by simpa using h))),
      fold_append (.inr fun u h => gap (last u h))]

end Incremental.Marked
