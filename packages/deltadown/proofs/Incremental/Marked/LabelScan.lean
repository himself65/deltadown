import Incremental.Cut
import Incremental.Marked.Same

/-!
# Definitions before other text

A definition has a label, a destination and maybe a title, and all of them can go over
several lines. If it ends before a cut, each part ends there, and its scan stops at the
same unit before every other text. Only a title can be missing because of what follows.
-/
namespace Incremental.Marked
open List
open LabelEnd (Body)

section
variable {a b g label after X Z : Text}

theorem first_line {t : Text} (lf : 10 ∈ t) : ∃ l r, t = l ++ 10 :: r ∧ 10 ∉ l := by
  have single : 10 ∉ line t := fun inside => by
    simpa using all_eq_true.mp (all_takeWhile (p := (· != 10)) (l := t)) 10 inside
  have more : rest t ≠ [] := by
    intro none
    have whole := line_rest t
    rw [none, append_nil] at whole
    exact single (by rw [whole]; exact lf)
  exact ⟨line t, next t, by rw [← next_eq more, line_rest], single⟩

/-- The next line is blank, and it is not the last one. -/
def gapAhead (s : Text) : Bool := blank (line s) && !(rest s).isEmpty

theorem gapAhead_same {t : Text} (lf : 10 ∈ t) : gapAhead (t ++ X) = gapAhead (t ++ Z) := by
  obtain ⟨l, r, rfl, single⟩ := first_line lf
  simp only [gapAhead, append_assoc, cons_append, line_line single, rest_line single, isEmpty_cons]

/-! ## Labels -/

theorem labelEnd_cons (u : UInt16) {t : Text} (more : t ≠ []) : labelEnd (u :: t) =
    if u == 93 then some ([], t)
    else if u == 91 then none
    else if u == 92 then (labelEnd (t.drop 1)).map fun (label, after) => (u :: t.take 1 ++ label, after)
    else if u == 10 && gapAhead t then none
    else (labelEnd t).map fun (label, after) => (u :: label, after) := by
  cases t with
  | nil => contradiction
  | cons v s => rw [labelEnd]; simp only [gapAhead, drop_succ_cons, drop_zero, take_succ_cons,
      take_zero, cons_append, nil_append, Bool.and_assoc]; rfl

theorem labelEnd_body {s : Text} (h : labelEnd s = some (label, after)) : Body label := by
  fun_induction labelEnd s generalizing label after with
  | case1 => contradiction
  | case2 u hit => cases h; exact .empty
  | case3 => contradiction
  | case4 u v s hit => cases h; exact .empty
  | case5 => contradiction
  | case6 u v s _ _ slash ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    obtain rfl : u = 92 := by simpa using slash
    exact .escaped (ih found)
  | case7 => contradiction
  | case8 u v s no₁ no₂ no₃ _ ih =>
    simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨r, found, rfl, rfl⟩ := h
    exact .plain (by simpa using no₂) (by simpa using no₁) (by simpa using no₃) (ih found)

theorem labelEnd_same (body : Body label) (lf : 10 ∈ g)
    (h : labelEnd (label ++ 93 :: (g ++ X)) = some (label, g ++ X)) :
    labelEnd (label ++ 93 :: (g ++ Z)) = some (label, g ++ Z) := by
  have filled (Y : Text) : g ++ Y ≠ [] := by rintro none; simp_all
  induction body with
  | empty => rw [nil_append, labelEnd_cons _ (filled Z)]; rfl
  | @plain u rest no₁ no₂ no₃ _ ih =>
    have more (Y : Text) : rest ++ 93 :: (g ++ Y) ≠ [] := by simp
    have gap : gapAhead (rest ++ 93 :: (g ++ X)) = gapAhead (rest ++ 93 :: (g ++ Z)) := by
      have := gapAhead_same (X := X) (Z := Z) (t := rest ++ 93 :: g) (by simp [lf])
      simpa using this
    rw [cons_append, labelEnd_cons _ (more _)] at h ⊢
    rw [← gap]
    simp only [beq_eq_false_iff_ne.mpr no₁, beq_eq_false_iff_ne.mpr no₂, beq_eq_false_iff_ne.mpr no₃,
      Bool.false_eq_true, ↓reduceIte] at h ⊢
    split at h
    · contradiction
    · rename_i gap
      rw [ite_eq_right gap]
      simp only [Option.map_eq_some_iff, Prod.mk.injEq, cons.injEq, true_and] at h ⊢
      obtain ⟨r, found, rfl, same⟩ := h
      exact ⟨_, ih (by rw [found, ← same]), rfl, rfl⟩
  | @escaped u rest _ ih =>
    rw [cons_append, cons_append, labelEnd_cons _ (by simp)] at h ⊢
    simp only [show ((92 : UInt16) == 93) = false by decide, show ((92 : UInt16) == 91) = false by decide,
      beq_self_eq_true, Bool.false_eq_true, ↓reduceIte, drop_succ_cons, drop_zero, take_succ_cons,
      take_zero, cons_append, nil_append, Option.map_eq_some_iff, Prod.mk.injEq, cons.injEq,
      true_and] at h ⊢
    obtain ⟨r, found, rfl, same⟩ := h
    exact ⟨_, ih (by rw [found, ← same]), rfl, rfl⟩

/-- A label that is still open at the cut does not end with a colon. -/
theorem fits_body {p : Text} (body : Body p) (h : Cut.fits (p ++ 93 :: after) = true) :
    after.head? ≠ some 58 := by
  induction body with
  | empty =>
    cases after with
    | nil => simp
    | cons v s => simpa [Cut.fits] using h
  | @plain u rest no₁ no₂ no₃ _ ih =>
    refine ih ?_
    cases rest with
    | nil => simpa [Cut.fits, no₁, no₂, no₃] using h
    | cons v s => simpa [Cut.fits, no₁, no₂, no₃] using h
  | @escaped u rest _ ih =>
    refine ih ?_
    simpa [Cut.fits] using h

theorem body_split {p q : Text} (body : Body (p ++ q)) (last : p.getLast? = some 10) :
    Body p ∧ Body q := by
  generalize eq : p ++ q = s at body
  induction body generalizing p with
  | empty => simp at eq; simp [eq.1] at last
  | @plain u rest no₁ no₂ no₃ body ih =>
    cases p with
    | nil => simp at last
    | cons v p =>
      obtain ⟨rfl, rfl⟩ : v = u ∧ p ++ q = rest := by simpa using eq
      by_cases more : p = []
      · subst more; exact ⟨.plain no₁ no₂ no₃ .empty, body⟩
      · obtain ⟨one, two⟩ := ih (by rwa [getLast?_cons_of_ne_nil more] at last) rfl
        exact ⟨.plain no₁ no₂ no₃ one, two⟩
  | @escaped u rest body ih =>
    match p with
    | [] => simp at last
    | [v] => simp at eq last; rw [eq.1] at last; contradiction
    | v :: w :: p =>
      obtain ⟨rfl, rfl, rfl⟩ : v = 92 ∧ w = u ∧ p ++ q = rest := by simpa using eq
      by_cases more : p = []
      · subst more; exact ⟨.escaped .empty, body⟩
      · obtain ⟨one, two⟩ := ih (by
          rwa [getLast?_cons_of_ne_nil (by simp), getLast?_cons_of_ne_nil more] at last) rfl
        exact ⟨.escaped one, two⟩

/-- Every closing bracket in a label has a backslash before it. -/
theorem body_bracket {p q : Text} (body : Body (p ++ 93 :: q)) : p.getLast? = some 92 := by
  generalize eq : p ++ 93 :: q = s at body
  induction body generalizing p with
  | empty => simp at eq
  | @plain u rest no₁ no₂ no₃ _ ih =>
    cases p with
    | nil => simp at eq; exact (no₂ eq.1.symm).elim
    | cons v p =>
      obtain ⟨rfl, more⟩ : v = u ∧ p ++ 93 :: q = rest := by simpa using eq
      have := ih more
      rw [getLast?_cons, this]; rfl
  | @escaped u rest _ ih =>
    match p with
    | [] => simp at eq
    | [v] => simp at eq ⊢; exact eq.1
    | v :: w :: p =>
      obtain ⟨rfl, rfl, more⟩ : v = 92 ∧ w = u ∧ p ++ 93 :: q = rest := by simpa using eq
      have := ih more
      rw [getLast?_cons, getLast?_cons, this]; rfl

/-! ## Destinations -/

theorem dropWhile_known {f : UInt16 → Bool} {p r : Text} (h : (r ++ X).dropWhile f = p ++ X)
    (some : p ≠ []) : ∀ Y, (r ++ Y).dropWhile f = p ++ Y := by
  have pos := length_pos_iff.mpr some
  intro Y
  rw [dropWhile_append] at h ⊢
  split at h
  · have := congrArg length h
    have less := (dropWhile_suffix (l := X) f).length_le
    rw [length_append] at this
    omega
  · rename_i more
    rw [ite_eq_right more, append_cancel_right h]

theorem skipLine_same {p r : Text} (h : skipLine (r ++ X) = p ++ X) (filled : p ≠ []) :
    ∀ Y, skipLine (r ++ Y) = p ++ Y := by
  have pos := length_pos_iff.mpr filled
  intro Y
  cases first : r.dropWhile spaceTab with
  | nil =>
    exfalso
    have := congrArg length h
    have less := (skipLine_suffix X).length_le
    have same : skipLine (r ++ X) = skipLine X := by
      unfold skipLine; rw [dropWhile_append, first]; rfl
    rw [same, length_append] at this
    omega
  | cons v t =>
    have eq (W : Text) : (r ++ W).dropWhile spaceTab = v :: (t ++ W) := by
      rw [dropWhile_append, first]; rfl
    unfold skipLine at h ⊢
    rw [eq] at h ⊢
    by_cases lf : v = 10
    · subst lf; exact dropWhile_known h filled Y
    · have : v :: t = p := by
        refine append_cancel_right (bs := X) ?_
        rw [← h]
        split
        · rename_i same; cases same; contradiction
        · rfl
      rw [← this]
      split
      · rename_i same; cases same; contradiction
      · rfl

theorem angleEnd_cons (u : UInt16) {t : Text} (more : t ≠ []) : angleEnd (u :: t) =
    if u == 62 then some ([], t)
    else if u == 10 || u == 60 then none
    else if u == 92 then
      if t.head?.any terminator then none
      else (angleEnd (t.drop 1)).map fun (inner, after) => (u :: t.take 1 ++ inner, after)
    else (angleEnd t).map fun (inner, after) => (u :: inner, after) := by
  cases t with
  | nil => contradiction
  | cons v s => rw [angleEnd]; simp

theorem angleEnd_same {inner : Text} (filled : g ≠ [])
    (h : angleEnd (inner ++ 62 :: (g ++ X)) = some (inner, g ++ X)) :
    angleEnd (inner ++ 62 :: (g ++ Z)) = some (inner, g ++ Z) := by
  have some (Y : Text) : g ++ Y ≠ [] := by simp [filled]
  generalize size : inner.length = n
  induction n using Nat.strongRecOn generalizing inner with
  | ind n ih =>
    cases inner with
    | nil => rw [nil_append, angleEnd_cons _ (some Z)]; rfl
    | cons u inner =>
      rw [cons_append, angleEnd_cons _ (by simp)] at h ⊢
      split at h
      · simp at h
      · rename_i no₁
        rw [ite_eq_right no₁]
        split at h
        · contradiction
        · rename_i no₂
          rw [ite_eq_right no₂]
          split at h
          · rename_i slash
            rw [ite_eq_left slash]
            cases inner with
            | nil =>
              split at h
              · contradiction
              · simp at h
            | cons v inner =>
              simp only [cons_append, head?_cons, Option.any_some, drop_succ_cons, drop_zero,
                take_succ_cons, take_zero, nil_append] at h ⊢
              split at h
              · contradiction
              · rename_i no₃
                rw [ite_eq_right no₃]
                simp only [Option.map_eq_some_iff, Prod.mk.injEq, cons.injEq, true_and] at h ⊢
                obtain ⟨r, found, rfl, same⟩ := h
                exact ⟨_, ih _ (by simp at size; omega) (by rw [found, ← same]) rfl, rfl, rfl⟩
          · rename_i slash
            rw [ite_eq_right slash]
            simp only [Option.map_eq_some_iff, Prod.mk.injEq, cons.injEq, true_and] at h ⊢
            obtain ⟨r, found, rfl, same⟩ := h
            exact ⟨_, ih _ (by simp at size; omega) (by rw [found, ← same]) rfl, rfl, rfl⟩

theorem destination_same {p target : Text} (lf : 10 ∈ g)
    (h : destination (p ++ X) = some (target, g ++ X)) :
    destination (p ++ Z) = some (target, g ++ Z) := by
  have split : p = target ++ g := by
    refine append_cancel_right (bs := X) ?_
    rw [destination_suffix h, append_assoc]
  have has : 10 ∈ p := by rw [split]; exact mem_append_right _ lf
  have other (Y : Text) (no : p.head? ≠ some 60) : destination (p ++ Y) =
      if (p.takeWhile bareUnit).isEmpty then none
      else some (p.takeWhile bareUnit, p.drop (p.takeWhile bareUnit).length ++ Y) := by
    have take : (p ++ Y).takeWhile bareUnit = p.takeWhile bareUnit :=
      takeWhile_append_not fun all => absurd (all 10 has) (by decide)
    unfold destination
    split
    · rename_i inner eq
      cases p with
      | nil => simp at has
      | cons v p => cases eq; simp at no
    · dsimp only
      rw [take, drop_append_of_le_length (takeWhile_prefix _).length_le]
  by_cases angle : p.head? = some 60
  · obtain ⟨t, rfl⟩ : ∃ t, p = 60 :: t := by
      cases p with
      | nil => simp at angle
      | cons v t => exact ⟨t, by simpa using angle⟩
    simp only [destination, cons_append, Option.map_eq_some_iff, Prod.mk.injEq] at h ⊢
    obtain ⟨r, found, rfl, same⟩ := h
    have whole := angleEnd_suffix found
    have eq : t = r.1 ++ 62 :: g := by simpa using split
    refine ⟨(r.1, g ++ Z), ?_, rfl, rfl⟩
    rw [eq, append_assoc, cons_append]
    exact angleEnd_same (by rintro rfl; simp at lf) (by
      rw [eq, append_assoc, cons_append] at found
      rw [found, ← same])
  · rw [other _ angle] at h ⊢
    split at h
    · contradiction
    · rename_i more
      rw [ite_eq_right more]
      simp only [Option.some.injEq, Prod.mk.injEq] at h ⊢
      exact ⟨h.1, by rw [append_cancel_right h.2]⟩

/-! ## Titles -/

theorem titleEnd_cons (close u : UInt16) {t : Text} (more : t ≠ []) : titleEnd close (u :: t) =
    if u == close then some ([], t)
    else if close == 41 && u == 40 then none
    else if u == 92 && t.head? != some 10 then
      (titleEnd close (t.drop 1)).map fun (text, after) => (u :: t.take 1 ++ text, after)
    else if u == 10 && gapAhead t then none
    else (titleEnd close t).map fun (text, after) => (u :: text, after) := by
  cases t with
  | nil => contradiction
  | cons v s => rw [titleEnd]; simp [gapAhead, Bool.and_assoc]

theorem titleEnd_same {close : UInt16} {text : Text} (lf : 10 ∈ g)
    (h : titleEnd close (text ++ close :: (g ++ X)) = some (text, g ++ X)) :
    titleEnd close (text ++ close :: (g ++ Z)) = some (text, g ++ Z) := by
  have some (Y : Text) : g ++ Y ≠ [] := by rintro none; simp_all
  generalize size : text.length = n
  induction n using Nat.strongRecOn generalizing text with
  | ind n ih =>
    cases text with
    | nil => rw [nil_append, titleEnd_cons _ _ (some Z)]; simp
    | cons u text =>
      have gap : gapAhead (text ++ close :: (g ++ X)) = gapAhead (text ++ close :: (g ++ Z)) := by
        have := gapAhead_same (X := X) (Z := Z) (t := text ++ close :: g) (by simp [lf])
        simpa using this
      have next : (text ++ close :: (g ++ X)).head? = (text ++ close :: (g ++ Z)).head? := by
        cases text <;> rfl
      rw [cons_append, titleEnd_cons _ _ (by simp)] at h ⊢
      rw [← gap, ← next]
      split at h
      · simp at h
      · rename_i no₁
        rw [ite_eq_right no₁]
        split at h
        · contradiction
        · rename_i no₂
          rw [ite_eq_right no₂]
          split at h
          · rename_i slash
            rw [ite_eq_left slash]
            cases text with
            | nil => simp at h
            | cons v text =>
              simp only [cons_append, drop_succ_cons, drop_zero, take_succ_cons, take_zero, nil_append,
                Option.map_eq_some_iff, Prod.mk.injEq, cons.injEq, true_and] at h ⊢
              obtain ⟨r, found, rfl, same⟩ := h
              exact ⟨_, ih _ (by simp at size; omega) (by rw [found, ← same]) rfl, rfl, rfl⟩
          · rename_i slash
            rw [ite_eq_right slash]
            split at h
            · contradiction
            · rename_i no₃
              rw [ite_eq_right no₃]
              simp only [Option.map_eq_some_iff, Prod.mk.injEq, cons.injEq, true_and] at h ⊢
              obtain ⟨r, found, rfl, same⟩ := h
              exact ⟨_, ih _ (by simp at size; omega) (by rw [found, ← same]) rfl, rfl, rfl⟩

/-- A title that ends before the cut. -/
theorem title_same {p r text : Text} (h : title (p ++ X) = some (text, 10 :: r ++ X)) :
    title (p ++ Z) = some (text, 10 :: r ++ Z) := by
  unfold title at h ⊢
  dsimp only at h ⊢
  split at h
  · contradiction
  · rename_i moved
    cases first : skipLine (p ++ X) with
    | nil => rw [first] at h; contradiction
    | cons u inner =>
      rw [first] at h moved
      simp only [Option.bind_eq_some_iff] at h
      obtain ⟨close, quote, ⟨t, after⟩, found, last⟩ := h
      dsimp only at last
      split at last
      · rename_i isBlank
        simp only [Option.some.injEq, Prod.mk.injEq] at last
        obtain ⟨rfl, left⟩ := last
        have whole : after = line after ++ (10 :: r ++ X) := by rw [← left, line_rest]
        have inside := titleEnd_suffix found
        generalize line after = b at whole isBlank
        subst whole
        have eq : skipLine (p ++ X) = (u :: t ++ close :: (b ++ 10 :: r)) ++ X := by
          rw [first, inside]; simp
        have all := skipLine_same eq (by simp) Z
        rw [all, ite_eq_right (by
          have := congrArg length inside
          simp at moved this ⊢
          omega)]
        simp only [cons_append, append_assoc, Option.bind_eq_some_iff]
        refine ⟨close, quote, (t, b ++ 10 :: (r ++ Z)), ?_, ?_⟩
        · have := titleEnd_same (X := X) (Z := Z) (g := b ++ 10 :: r) (close := close) (text := t)
            (by simp) (by rw [inside] at found; simpa using found)
          simpa using this
        · have single : 10 ∉ b := fun inside => by
            simpa [spaceTab, HtmlGap.horizontal] using all_eq_true.mp isBlank 10 inside
          rw [line_line single, rest_line single, isBlank]; rfl
      · contradiction

theorem title_head {r : Text} (no : Checkpoint.title r = false) :
    ∀ u inner, r.dropWhile spaceTab = u :: inner → u ≠ 34 ∧ u ≠ 39 ∧ u ≠ 40 := by
  fun_induction Checkpoint.title r with
  | case1 xs ih => simpa [spaceTab, HtmlGap.horizontal] using ih no
  | case2 xs ih => simpa [spaceTab, HtmlGap.horizontal] using ih no
  | case3 => contradiction
  | case4 => contradiction
  | case5 => contradiction
  | case6 s no₁ no₂ no₃ no₄ no₅ =>
    intro u inner eq
    cases s with
    | nil => simp at eq
    | cons v s =>
      have visible : spaceTab v = false := by
        simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
        exact ⟨fun e => no₁ s (by rw [e]), fun e => no₂ s (by rw [e])⟩
      rw [dropWhile_cons_of_neg (by simp [visible])] at eq
      cases eq
      exact ⟨fun e => no₃ _ (by rw [e]), fun e => no₄ _ (by rw [e]), fun e => no₅ _ (by rw [e])⟩

/-- The next line does not start a title. -/
theorem title_none {b r : Text} (isBlank : blank b = true) (no : Checkpoint.title r = false) :
    title (b ++ 10 :: r) = none := by
  have skip : skipLine (b ++ 10 :: r) = r.dropWhile spaceTab := by
    unfold skipLine
    rw [dropWhile_append_of_pos (fun u member => all_eq_true.mp isBlank u member)]
    rfl
  unfold title
  dsimp only
  rw [skip]
  split
  · rfl
  · split
    · rename_i u inner eq
      obtain ⟨no₁, no₂, no₃⟩ := title_head no u inner eq
      simp [no₁, no₂, no₃]
    · rfl

/-! ## The whole definition -/

/-- What `definition` reads, in order. `left` starts with the line end after it. -/
theorem definition_parts {s : Text} {d : Definition} (h : definition s = some d) :
    ∃ n after after' left, n ≤ 3 ∧ s = spaces n ++ 91 :: (d.label ++ 93 :: 58 :: after) ∧
      labelEnd (d.label ++ 93 :: 58 :: after) = some (d.label, 58 :: after) ∧
      d.label.all white = false ∧ destination (skipLine after) = some (d.destination, after') ∧
      left <:+ after' ∧ AtLF left ∧ d.raw = s.take (s.length - left.length) ∧
      (d.title = none ∧ title after' = none ∧ blank (line after') = true ∧ left = rest after' ∨
        ∃ text, d.title = some text ∧ title after' = some (text, left)) := by
  unfold definition at h
  dsimp only at h
  split at h
  · rename_i inner opening
    split at h
    · contradiction
    · rename_i near
      have whole : s = spaces (indent s) ++ 91 :: inner := by
        rw [← opening]
        have pad : s.takeWhile (· == 32) = spaces (indent s) := by
          refine eq_replicate_iff.mpr ⟨rfl, fun u member => ?_⟩
          simpa using all_eq_true.mp (all_takeWhile (p := (· == 32)) (l := s)) u member
        have := drop_prefix (takeWhile_prefix (l := s) (· == 32))
        rw [pad] at this
        exact (by simpa [spaces] using this.symm)
      simp only [Option.bind_eq_some_iff] at h
      obtain ⟨⟨label, after⟩, found, h⟩ := h
      have one := labelEnd_suffix found
      split at h
      · contradiction
      · rename_i full
        split at h
        · rename_i after eq
          dsimp only at eq
          subst eq
          simp only [Option.bind_eq_some_iff] at h
          obtain ⟨⟨target, more⟩, hit, h⟩ := h
          dsimp only at h
          have full : label.all white = false := by simpa using full
          split at h
          · rename_i text left eq
            cases h
            obtain ⟨sub, lf⟩ := title_suffix eq
            exact ⟨indent s, after, more, left, by omega, by rw [← one]; exact whole,
              by rw [← one]; exact found, full, hit, sub, lf, rfl, .inr ⟨text, rfl, eq⟩⟩
          · rename_i eq
            split at h
            · rename_i isBlank
              cases h
              exact ⟨indent s, after, more, rest more, by omega, by rw [← one]; exact whole,
                by rw [← one]; exact found, full, hit, rest_suffix more, atLF_rest _, rfl,
                .inl ⟨rfl, eq, isBlank, rfl⟩⟩
            · contradiction
        · contradiction
  · contradiction

theorem indent_spaces {n : Nat} {u : UInt16} {t : Text} (visible : (u == 32) = false) :
    indent (spaces n ++ u :: t) = n ∧ (spaces n ++ u :: t).drop n = u :: t := by
  have size : (spaces n).length = n := length_replicate
  constructor
  · unfold indent
    rw [takeWhile_append_of_pos (fun v member => by rw [eq_of_mem_replicate member]; rfl),
      takeWhile_cons_of_neg (by simp [visible]), append_nil, size]
  · rw [drop_append_of_le_length (Nat.le_of_eq size.symm), drop_eq_nil_of_le (Nat.le_of_eq size)]
    rfl

/-- The parts of a definition determine it. -/
theorem definition_of {n : Nat} {after after' left target : Text} (near : n ≤ 3)
    (found : labelEnd (label ++ 93 :: 58 :: after) = some (label, 58 :: after))
    (full : label.all white = false) (hit : destination (skipLine after) = some (target, after')) :
    (title after' = none → blank (line after') = true → left = rest after' →
      definition (spaces n ++ 91 :: (label ++ 93 :: 58 :: after)) =
        let s := spaces n ++ 91 :: (label ++ 93 :: 58 :: after)
        some ⟨s.take (s.length - left.length), label, target, none⟩) ∧
    ∀ text, title after' = some (text, left) →
      definition (spaces n ++ 91 :: (label ++ 93 :: 58 :: after)) =
        let s := spaces n ++ 91 :: (label ++ 93 :: 58 :: after)
        some ⟨s.take (s.length - left.length), label, target, some text⟩ := by
  obtain ⟨count, inner⟩ := indent_spaces (n := n) (t := label ++ 93 :: 58 :: after)
    (show ((91 : UInt16) == 32) = false by decide)
  constructor
  · rintro none isBlank rfl
    unfold definition
    dsimp only
    simp only [count, inner, show ¬ 3 < n by omega, ↓reduceIte, found, Option.bind_some, full,
      Bool.false_eq_true, hit, none, isBlank]
  · intro text has
    unfold definition
    dsimp only
    simp only [count, inner, show ¬ 3 < n by omega, ↓reduceIte, found, Option.bind_some, full,
      Bool.false_eq_true, hit, has]

/-- A definition that ends before the cut stays the same, if the next line cannot start a title. -/
theorem definition_same {d : Definition} (x : Start X) (full : X ≠ [])
    (h : definition (b ++ X) = some d) (short : d.raw.length ≤ b.length)
    (later : d.title = none → ∀ r, b = d.raw ++ 10 :: r → Checkpoint.title (r ++ Z) = false) :
    definition (b ++ Z) = some d := by
  obtain ⟨n, after, after', left, near, whole, found, visible, hit, sub, lf, raw, last⟩ :=
    definition_parts h
  have afterLe : after' <:+ after := by
    have := skipLine_suffix after
    rw [destination_suffix hit] at this
    exact (suffix_append _ _).trans this
  have inner : after <:+ b ++ X := by
    rw [whole]
    exact ⟨spaces n ++ 91 :: (d.label ++ [93, 58]), by simp⟩
  have size : d.raw.length = (b ++ X).length - left.length := by
    rw [raw, length_take]; omega
  have fits := ((sub.trans afterLe).trans inner).length_le
  have long : X.length ≤ left.length := by rw [length_append] at size fits; omega
  obtain ⟨g, rfl⟩ : X <:+ left :=
    suffix_of_suffix_length_le (suffix_append b X) ((sub.trans afterLe).trans inner) long
  obtain ⟨r, rfl⟩ : ∃ r, g = 10 :: r := by
    cases g with
    | nil =>
      exfalso
      rcases lf with none | head
      · exact full none
      · have := x.visible full
        cases X with
        | nil => exact full rfl
        | cons u t => simp at head; subst head; simp [line, blank] at this
    | cons u r =>
      rcases lf with none | head
      · simp at none
      · exact ⟨r, by simpa using head⟩
  obtain ⟨e, rfl⟩ := sub
  obtain ⟨p, rfl⟩ : X <:+ after :=
    suffix_of_suffix_length_le (suffix_append b X) inner (by
      have := afterLe.length_le; simp only [length_append] at this; omega)
  have split : b = spaces n ++ 91 :: (d.label ++ 93 :: 58 :: p) :=
    append_cancel_right (bs := X) (by rw [whole]; simp)
  have cut : b = d.raw ++ 10 :: r := by
    obtain ⟨c, eq⟩ := (suffix_append e (10 :: r ++ X)).trans (afterLe.trans inner)
    have : d.raw = c := by
      rw [raw, ← eq, length_append, Nat.add_sub_cancel, take_left]
    rw [this]
    exact append_cancel_right (bs := X) (by rw [← eq]; simp)
  have has : 10 ∈ p := by
    obtain ⟨c, eq⟩ := afterLe
    have : c ++ (e ++ 10 :: r) = p := append_cancel_right (bs := X) (by rw [← eq]; simp)
    rw [← this]; simp
  have found' : labelEnd (d.label ++ 93 :: 58 :: (p ++ Z)) = some (d.label, 58 :: (p ++ Z)) :=
    labelEnd_same (g := 58 :: p) (labelEnd_body found) (mem_cons_of_mem _ has) found
  have hit' : destination (skipLine (p ++ Z)) = some (d.destination, e ++ 10 :: (r ++ Z)) := by
    have eq : skipLine (p ++ X) = (d.destination ++ (e ++ 10 :: r)) ++ X := by
      rw [destination_suffix hit]; simp
    rw [skipLine_same eq (by simp) Z]
    have := destination_same (X := X) (Z := Z) (p := d.destination ++ (e ++ 10 :: r))
      (g := e ++ 10 :: r) (target := d.destination) (by simp) (by rw [← eq, hit]; simp)
    simpa using this
  have taken : (b ++ Z).take ((b ++ Z).length - (10 :: (r ++ Z)).length) = d.raw := by
    rw [cut, append_assoc, cons_append, length_append, Nat.add_sub_cancel, take_left]
  have shape : b ++ Z = spaces n ++ 91 :: (d.label ++ 93 :: 58 :: (p ++ Z)) := by rw [split]; simp
  have target := definition_of (left := 10 :: (r ++ Z)) near found' visible hit'
  rw [← shape] at target
  dsimp only at target
  rw [taken] at target
  rcases last with ⟨missing, _, isBlank, same⟩ | ⟨text, some, has⟩
  · have e' : e = line (e ++ (10 :: r ++ X)) := by
      have all := line_rest (e ++ (10 :: r ++ X))
      rw [← same] at all
      exact (append_cancel_right all).symm
    rw [← e'] at isBlank
    have single : 10 ∉ e := fun inside => by
      simpa [spaceTab, HtmlGap.horizontal] using all_eq_true.mp isBlank 10 inside
    rw [target.1 (title_none isBlank (later missing r cut)) (by rw [line_line single]; exact isBlank)
      (by rw [rest_line single])]
    rw [← missing]
  · have has' : title (e ++ 10 :: (r ++ Z)) = Option.some (text, 10 :: (r ++ Z)) := by
      have := title_same (X := X) (Z := Z) (p := e ++ 10 :: r) (r := r) (text := text)
        (by rw [← has, append_assoc])
      rwa [append_assoc] at this
    rw [target.2 text has', ← some]

/-! ## Labels that define nothing -/

/-- A bare destination, and a word behind it in the same line. -/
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

theorem Dead.range {s pad word gap : Text} {u : UInt16} (dead : Dead s pad word gap u) : 65 ≤ u ∧ u ≤ 122 := by
  have letter := dead.letter
  simp only [UInt16.le_iff_toNat_le] at letter ⊢
  rcases letter with l | l <;>
  · have a := l.1; have b := l.2
    simp at a b ⊢
    omega

theorem dead_parts {s : Text} (h : Cut.dead s = true) : ∃ pad word gap u, Dead s pad word gap u := by
  unfold Cut.dead at h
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

theorem Dead.dead {s pad word gap : Text} {u : UInt16} (dead : Dead s pad word gap u) : Cut.dead s = true := by
  obtain ⟨t, whole⟩ := prefix_take_iff.mpr ⟨dead.starts, dead.short⟩
  obtain ⟨v, word', rfl⟩ := exists_cons_of_ne_nil dead.filled
  obtain ⟨w, gap', rfl⟩ := exists_cons_of_ne_nil dead.apart
  obtain rfl : w = 32 := dead.gaps w mem_cons_self
  have visible := dead.words v mem_cons_self
  have pad' : (v == (32 : UInt16)) = false := by
    rw [beq_eq_false_iff_ne]; rintro rfl; revert visible; decide
  have bare : v ≠ 60 := by simpa using dead.bare
  have last : (u == (32 : UInt16)) = false := by
    rw [beq_eq_false_iff_ne]; rintro rfl
    rcases dead.letter with l | l <;> exact absurd l.1 (by decide)
  have one : (s.take 128).dropWhile (· == 32) = v :: word' ++ (32 :: gap' ++ u :: t) := by
    rw [← whole, append_assoc, append_assoc, append_assoc, dropWhile_append_of_pos (by simpa using dead.pads)]
    simp [pad']
  have two : (v :: word' ++ (32 :: gap' ++ u :: t)).dropWhile (fun u => !BlockCuts.space u) = 32 :: gap' ++ u :: t := by
    rw [dropWhile_append_of_pos (by simpa using dead.words)]
    simp [show BlockCuts.space 32 = true by decide]
  have three : (32 :: gap' ++ u :: t).dropWhile (· == 32) = u :: t := by
    rw [dropWhile_append_of_pos (by simpa using dead.gaps)]
    simp [last]
  unfold Cut.dead
  dsimp only
  rw [one, two, three]
  simpa [bare, visible] using dead.letter

theorem Dead.single {s pad word gap : Text} {u : UInt16} (dead : Dead s pad word gap u) :
    10 ∉ pad ++ word ++ gap ++ [u] := by
  intro inside
  simp only [append_assoc, mem_append, mem_singleton] at inside
  rcases inside with h | h | h | h
  · have := dead.pads 10 h; contradiction
  · have := dead.words 10 h; revert this; decide
  · have := dead.gaps 10 h; contradiction
  · have := dead.range.1; rw [← h] at this; revert this; decide

/-- It stands in the first line, so nothing behind that line matters. -/
theorem Dead.swap {r pad word gap : Text} {u : UInt16} (lf : 10 ∈ r)
    (dead : Dead (r ++ X) pad word gap u) : Dead (r ++ Z) pad word gap u := by
  refine { dead with starts := ?_ }
  rcases prefix_or_prefix_of_prefix dead.starts (prefix_append r X) with inside | long
  · exact inside.trans (prefix_append r Z)
  · exact (dead.single (long.subset lf)).elim

theorem dead_append {a b : Text} (h : Cut.dead a = true) : Cut.dead (a ++ b) = true := by
  obtain ⟨_, _, _, _, dead⟩ := dead_parts h
  exact Dead.dead { dead with starts := dead.starts.trans (prefix_append a b) }

/-- The whole line is in the first part. -/
theorem dead_prefix {a b : Text} (lf : a.getLast? = some 10 ∨ b.head? = some 10) (h : Cut.dead (a ++ b) = true) :
    Cut.dead a = true := by
  obtain ⟨_, _, _, _, dead⟩ := dead_parts h
  refine Dead.dead { dead with starts := ?_ }
  rcases lf with last | first
  · rcases prefix_or_prefix_of_prefix dead.starts (prefix_append a b) with inside | long
    · exact inside
    · exact (dead.single (long.subset (mem_of_getLast? last))).elim
  · obtain ⟨x, rfl⟩ := head?_eq_some_iff.mp first
    rcases prefix_or_prefix_of_prefix dead.starts (show a ++ [10] <+: a ++ 10 :: x from ⟨x, by simp⟩) with inside | long
    · rcases prefix_concat_iff.mp inside with whole | inside
      · exact (dead.single (by rw [whole]; simp)).elim
      · exact inside
    · exact (dead.single (long.subset (by simp))).elim

theorem visible_unit {v : UInt16} (h : BlockCuts.space v = false) : spaceTab v = false ∧ v ≠ 10 := by
  constructor
  · cases tab : spaceTab v with
    | false => rfl
    | true =>
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at tab
      rcases tab with rfl | rfl <;> revert h <;> decide
  · rintro rfl; revert h; decide

theorem Dead.visible {s pad word gap : Text} {u : UInt16} (dead : Dead s pad word gap u) :
    (spaceTab u = false ∧ u ≠ 10) ∧ u ≠ 34 ∧ u ≠ 39 ∧ u ≠ 40 := by
  have low : 65 ≤ u.toNat := UInt16.le_iff_toNat_le.mp dead.range.1
  have other (v : UInt16) (h : v.toNat < 65) : u ≠ v := by rintro rfl; omega
  refine ⟨⟨?_, other 10 (by decide)⟩, other 34 (by decide), other 39 (by decide), other 40 (by decide)⟩
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
  exact ⟨other 32 (by decide), other 9 (by decide)⟩

/-- Text that starts with a visible unit has no title and is not blank. -/
theorem visible_text {v : UInt16} (r : Text) (h : spaceTab v = false ∧ v ≠ 10) :
    title (v :: r) = none ∧ blank (line (v :: r)) = false ∧ skipLine (v :: r) = v :: r := by
  have skip : skipLine (v :: r) = v :: r := by
    unfold skipLine
    rw [dropWhile_cons_of_neg (by simp [h.1])]
    split
    · rename_i same; exact (h.2 (cons.inj same).1).elim
    · rfl
  refine ⟨by unfold title; simp [skip], ?_, skip⟩
  unfold line
  rw [takeWhile_cons_of_pos (by simpa using h.2)]
  simp [blank, h.1]

theorem Dead.fails {s pad word gap target after : Text} {u : UInt16} (dead : Dead s pad word gap u)
    (hit : destination (skipLine s) = some (target, after)) :
    title after = none ∧ blank (line after) = false := by
  obtain ⟨t, eq⟩ := dead.starts
  have letter := dead.visible
  obtain ⟨v, word', rfl⟩ := exists_cons_of_ne_nil dead.filled
  have first := visible_unit (dead.words v mem_cons_self)
  have skip : skipLine s = v :: word' ++ (gap ++ u :: t) := by
    have : s = pad ++ (v :: word' ++ (gap ++ u :: t)) := by rw [← eq]; simp
    rw [this]
    have := (visible_text (word' ++ (gap ++ u :: t)) first).2.2
    unfold skipLine at this ⊢
    rw [dropWhile_append_of_pos (fun w m => by rw [dead.pads w m]; rfl)]
    exact this
  rw [skip] at hit
  have bare : v ≠ 60 := by have := dead.bare; simpa using this
  unfold destination at hit
  split at hit
  · rename_i same
    simp only [cons_append, cons.injEq] at same
    exact (bare same.1).elim
  · dsimp only at hit
    split at hit
    · contradiction
    · cases hit
      obtain ⟨w, gap', rfl⟩ := exists_cons_of_ne_nil dead.apart
      obtain rfl := dead.gaps w mem_cons_self
      by_cases all : ∀ w ∈ v :: word', bareUnit w = true
      · have stop : (32 :: gap' ++ u :: t).takeWhile bareUnit = [] := by
          rw [cons_append]; exact takeWhile_cons_of_neg (by decide)
        rw [takeWhile_append_of_pos all, stop, append_nil, drop_left]
        have skip : skipLine (32 :: gap' ++ u :: t) = u :: t := by
          unfold skipLine
          rw [dropWhile_append_of_pos (fun w m => by rw [dead.gaps w m]; rfl),
            dropWhile_cons_of_neg (by simp [letter.1.1])]
          split
          · rename_i same; exact (letter.1.2 (cons.inj same).1).elim
          · rfl
        constructor
        · unfold title
          dsimp only
          rw [skip]
          simp [letter.2.1, letter.2.2.1, letter.2.2.2]
        · refine all_eq_false.mpr ⟨u, ?_, by simp [letter.1.1]⟩
          unfold line
          rw [takeWhile_append_of_pos (fun w m => by rw [dead.gaps w m]; rfl),
            takeWhile_cons_of_pos (by simpa using letter.1.2)]
          exact mem_append_right _ mem_cons_self
      · rw [takeWhile_append_not all, drop_append_of_le_length (takeWhile_prefix _).length_le]
        have rest := drop_prefix (takeWhile_prefix (l := v :: word') bareUnit)
        cases left : (v :: word').drop ((v :: word').takeWhile bareUnit).length with
        | nil =>
          exfalso
          rw [left, append_nil] at rest
          refine all fun w m => ?_
          rw [← rest] at m
          exact all_eq_true.mp all_takeWhile w m
        | cons w more =>
          have inside : w ∈ v :: word' := by rw [← rest, left]; simp
          have ⟨one, two, _⟩ := visible_text (more ++ (32 :: gap' ++ u :: t)) (visible_unit (dead.words w inside))
          exact ⟨one, two⟩

/-- The labels that start at the start of `b` define nothing, whatever stands after `b`. -/
structure Undefined (X b : Text) : Prop where
  dead : ∀ n label r, n ≤ 3 → b = spaces n ++ 91 :: (label ++ 93 :: 58 :: r) → Body label →
    Cut.dead (r ++ X) = true

/-- If a label is open at the end of `b`, then `Z` does not close it. -/
def Shut (b Z : Text) : Prop := ∀ p q, b = p ++ 91 :: q → Body q → Cut.fits Z = true

theorem Undefined.none (rows : Rows b) (more : b ≠ []) (labels : Undefined X b) (shut : Shut b Z) :
    definition (b ++ Z) = none := by
  have last := rows_last rows more
  cases h : definition (b ++ Z) with
  | none => rfl
  | some d =>
    exfalso
    obtain ⟨n, after, after', left, near, whole, found, _, hit, _, _, _, rest⟩ := definition_parts h
    have body := labelEnd_body found
    -- The opening bracket stands in `b`.
    obtain ⟨p, rfl⟩ : ∃ p, b = spaces n ++ 91 :: p := by
      rcases prefix_or_prefix_of_prefix (prefix_append b Z) (show spaces n ++ [91] <+: b ++ Z by
        rw [whole]; exact ⟨d.label ++ 93 :: 58 :: after, by simp⟩) with short | ⟨p, eq⟩
      · have := short.subset (mem_of_getLast? last)
        simp only [mem_append, mem_singleton] at this
        rcases this with h | h
        · have := eq_of_mem_replicate h; contradiction
        · contradiction
      · exact ⟨p, by rw [← eq]; simp⟩
    have inner : p ++ Z = d.label ++ 93 :: 58 :: after := by
      simpa using whole
    have last : p.getLast? = some 10 := by
      cases p with
      | nil => simp at last
      | cons v t => simpa [getLast?_append] using last
    rcases append_eq_append_iff.mp inner with ⟨q, label, tail⟩ | ⟨q, own, tail⟩
    · rw [label] at body
      obtain ⟨one, two⟩ := body_split body last
      have := fits_body two (by rw [← tail]; exact shut (spaces n) p rfl one)
      simp at this
    · match q with
      | [] =>
        have := fits_body .empty (by rw [nil_append, tail]; exact shut (spaces n) p rfl (by simpa [own] using body))
        simp at this
      | [v] =>
        obtain ⟨rfl, _⟩ : 93 = v ∧ 58 :: after = Z := by simpa using tail
        rw [own] at last; simp at last
      | v :: w :: r =>
        obtain ⟨rfl, rfl, rfl⟩ : 93 = v ∧ 58 = w ∧ after = r ++ Z := by simpa using tail
        have lf : 10 ∈ r := by
          cases r with
          | nil => rw [own] at last; simp at last
          | cons v t => rw [own] at last; exact mem_of_getLast? (by simpa [getLast?_append] using last)
        obtain ⟨pad, word, gap, u, dead⟩ := dead_parts (labels.dead n d.label r near (by rw [own]) body)
        obtain ⟨one, two⟩ := (dead.swap (Z := Z) lf).fails hit
        rcases rest with ⟨_, _, isBlank, _⟩ | ⟨_, _, has⟩
        · rw [isBlank] at two; contradiction
        · rw [has] at one; contradiction

/-- No definition ends before the cut either. -/
theorem Undefined.inside {d : Definition} (labels : Undefined X b) (h : definition (b ++ X) = some d)
    (short : d.raw.length ≤ b.length) : False := by
  obtain ⟨n, after, after', left, near, whole, found, _, hit, sub, _, raw, rest⟩ := definition_parts h
  have less : left.length ≤ after.length := by
    have := (skipLine_suffix after).length_le
    rw [destination_suffix hit, length_append] at this
    have := sub.length_le
    omega
  have size := congrArg length whole
  rw [raw, length_take, size] at short
  simp only [length_append, length_cons, length_replicate, spaces] at size short
  have split : b ++ X = (spaces n ++ 91 :: (d.label ++ [93, 58])) ++ after := by rw [whole]; simp
  obtain ⟨r, own⟩ : spaces n ++ 91 :: (d.label ++ [93, 58]) <+: b := by
    refine prefix_of_prefix_length_le ⟨after, split.symm⟩ (prefix_append b X) ?_
    simp only [length_append, length_cons, length_nil, length_replicate, spaces]
    omega
  have tail : after = r ++ X := by
    rw [← own, append_assoc] at split
    exact (append_cancel_left split).symm
  subst tail
  obtain ⟨pad, word, gap, u, dead⟩ := dead_parts
    (labels.dead n d.label r near (by rw [← own]; simp) (labelEnd_body found))
  obtain ⟨one, two⟩ := dead.fails hit
  rcases rest with ⟨_, _, isBlank, _⟩ | ⟨_, _, has⟩
  · rw [isBlank] at two; contradiction
  · rw [has] at one; contradiction

end

end Incremental.Marked
