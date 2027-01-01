import Incremental.Marked.AloneLine
import Incremental.Marked.Pause

/-!
# Lines of a paragraph

`Quick.prose` says which lines the stream takes for the text of one paragraph. No block
starts with such a line, so the lexer reads all of them as one paragraph.
-/
namespace Incremental.Marked
open List
open Quick (startsText)

/-! ## The start of a line of text -/

/-- A letter, a number or a unit that is not in ASCII. -/
def Far (u : UInt16) : Prop := 128 ≤ u.toNat ∨ alphanumeric u = true

/-- One or two of the units `u`, and then another one. -/
def Short (ticks : Bool) (u : UInt16) (t : Text) : Prop :=
  ∃ v r, t = v :: r ∧ (v ≠ u ∧ (ticks = true ∨ BlockCuts.space v = false) ∨
    v = u ∧ ∃ w r', r = w :: r' ∧ w ≠ u ∧ (ticks = true ∨ BlockCuts.space w = false))

theorem short_iff {ticks : Bool} {u : UInt16} {t : Text} (h : Quick.short ticks u t = true) : Short ticks u t := by
  unfold Quick.short at h
  split at h
  · rename_i v r
    refine ⟨v, r, rfl, ?_⟩
    split at h
    · rename_i same
      cases r with
      | nil => simp at h
      | cons w r => exact .inr ⟨by simpa using same, w, r, rfl, by simpa using h⟩
    · rename_i other
      exact .inl ⟨by simpa using other, by simpa using h⟩
  · contradiction

theorem word_first {unicode : Unicode} (sound : unicode.Sound) {t : Text}
    (h : Quick.word unicode.toUnicode t = true) : ∃ v r, t = v :: r ∧ Far v := by
  cases t with
  | nil => simp [Quick.word] at h
  | cons v r =>
    refine ⟨v, r, rfl, ?_⟩
    rcases Nat.lt_or_ge v.toNat 128 with small | far
    · right
      simp only [Quick.word, Bool.or_eq_true] at h
      rw [alphanumeric_iff]
      rcases h with (h | h) | h
      · exact .inr ((sound.letter _ small).mp h)
      · exact .inl ((sound.number _ small).mp h)
      · split at h
        · simp only [Bool.and_eq_true] at h
          have := surrogate_far (.inl h.1.1)
          omega
        · contradiction
    · exact .inl far

/-- How a line of text can start. -/
inductive Textual (u : UInt16) (t : Text) : Prop
  | mark (kind : u = 42 ∨ u = 95) (short : Short false u t)
  | tick (kind : u = 96 ∨ u = 126) (short : Short true u t)
  | sign (kind : u = 45 ∨ u = 43) (word : ∃ v r, t = v :: r ∧ Far v)
  | number (isDigit : digit u = true) (digits : Quick.digits (u :: t) = true)
  | other (free : u ∉ ([42, 95, 96, 126, 45, 43, 35, 58, 60, 61, 62, 124] : Text))
      (noDigit : digit u = false) (seen : BlockCuts.space u = false)

theorem textual {unicode : Unicode} (sound : unicode.Sound) {u : UInt16} {t : Text}
    (h : startsText unicode.toUnicode (u :: t) = true) : Textual u t := by
  rw [startsText] at h
  split at h
  · rename_i kind
    simp only [Bool.or_eq_true, beq_iff_eq] at kind
    rcases kind with ((rfl | rfl) | rfl) | rfl
    · exact .mark (.inl rfl) (short_iff h)
    · exact .mark (.inr rfl) (short_iff h)
    · exact .tick (.inl rfl) (short_iff h)
    · exact .tick (.inr rfl) (short_iff h)
  · rename_i noMark
    split at h
    · rename_i kind
      exact .sign (by simpa using kind) (word_first sound h)
    · rename_i noSign
      split at h
      · rename_i isDigit; exact .number isDigit h
      · rename_i noDigit
        simp only [Bool.not_eq_true', Bool.or_eq_false_iff, contains_eq_mem, decide_eq_false_iff_not] at h
        refine .other ?_ (by simpa using noDigit) h.1
        simp only [Bool.or_eq_true, beq_iff_eq, not_or] at noMark noSign
        have := h.2
        simp only [mem_cons, not_mem_nil, or_false, not_or] at this ⊢
        exact ⟨noMark.1.1.1, noMark.1.1.2, noMark.1.2, noMark.2, noSign.1, noSign.2, this⟩

/-- A longer text starts like this one. -/
theorem startsText_more {unicode : Plain.Unicode} {s : Text} (x : Text) (h : startsText unicode s = true) :
    startsText unicode (s ++ x) = true := by
  cases s with
  | nil => simp [startsText] at h
  | cons u t =>
    have short {ticks : Bool} (h : Quick.short ticks u t = true) : Quick.short ticks u (t ++ x) = true := by
      match t with
      | [] => simp [Quick.short] at h
      | [v] => simp only [Quick.short, cons_append, nil_append] at h ⊢; split <;> simp_all
      | v :: w :: t => simpa [Quick.short] using h
    have word (h : Quick.word unicode t = true) : Quick.word unicode (t ++ x) = true := by
      match t with
      | [] => simp [Quick.word] at h
      | [v] =>
        simp only [Quick.word, cons_append, nil_append, Bool.or_false] at h ⊢
        rw [h]; rfl
      | v :: w :: t => simpa [Quick.word] using h
    have digits (s : Text) (h : Quick.digits s = true) : Quick.digits (s ++ x) = true := by
      induction s with
      | nil => simp [Quick.digits] at h
      | cons u t ih =>
        unfold Quick.digits at h
        rw [cons_append, Quick.digits]
        split at h
        · rename_i isDigit; rw [ite_eq_left isDigit]; exact ih h
        · rename_i noDigit
          rw [ite_eq_right noDigit]
          split at h
          · rename_i stop
            rw [ite_eq_left stop]
            cases t with
            | nil => simp at h
            | cons v t => simpa using h
          · rename_i stop; rw [ite_eq_right stop]
    rw [startsText] at h
    rw [cons_append, startsText]
    split at h
    · rename_i c; rw [ite_eq_left c]; exact short h
    · rename_i c; rw [ite_eq_right c]
      split at h
      · rename_i c; rw [ite_eq_left c]; exact word h
      · rename_i c; rw [ite_eq_right c]
        split at h
        · rename_i c; rw [ite_eq_left c]; exact digits (u :: t) h
        · rename_i c; rw [ite_eq_right c]; exact h

/-! ## No block starts with it -/

theorem space_blank {u : UInt16} (h : BlockCuts.space u = false) : blankUnit u = false := by
  rw [Bool.eq_false_iff]
  intro blank
  simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at blank
  rcases blank with (rfl | rfl) | rfl <;> revert h <;> decide

theorem Far.not {u v : UInt16} (far : Far u) (h : (v.toNat < 128 && !alphanumeric v) = true) : u ≠ v := by
  rintro rfl
  simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true'] at h
  rcases far with far | word
  · omega
  · rw [h.2] at word; contradiction

section
variable {most n : Nat} {pad : Text} {u : UInt16} {t : Text}

theorem line_pad {s : Text} (blanks : ∀ v ∈ pad, spaceTab v = true) : line (pad ++ s) = pad ++ line s := by
  unfold line
  rw [takeWhile_append_of_pos fun v m => ?_]
  have := blanks v m
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
  rcases this with rfl | rfl <;> decide

/-- A rule looks behind the spaces at the start of the line, and no rule starts with a tab. -/
theorem within_pad {test : Text → Bool} (blanks : ∀ v ∈ pad, spaceTab v = true) (seen : u ≠ 32)
    (tab : ∀ s, test (9 :: s) = false) (no : test (u :: t) = false) :
    within most test (pad ++ u :: t) = false := by
  have inside : test ((pad ++ u :: t).drop (indent (pad ++ u :: t))) = false := by
    induction pad with
    | nil => simpa [indent, seen] using no
    | cons v pad ih =>
      have first := blanks v mem_cons_self
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at first
      rcases first with rfl | rfl
      · simpa [indent] using ih fun v m => blanks v (mem_cons_of_mem _ m)
      · simpa [indent] using tab _
  rw [within, inside, Bool.and_false]

theorem Textual.seen (h : Textual u t) : BlockCuts.space u = false := by
  cases h with
  | mark kind => rcases kind with rfl | rfl <;> decide
  | tick kind => rcases kind with rfl | rfl <;> decide
  | sign kind => rcases kind with rfl | rfl <;> decide
  | number isDigit =>
    have := digit_iff.mp isDigit
    simp only [BlockCuts.space, Bool.or_eq_false_iff, Bool.and_eq_false_iff, decide_eq_false_iff_not,
      contains_eq_mem, UInt16.le_iff_toNat_le, mem_cons, not_mem_nil, or_false, not_or, ← UInt16.toNat_inj]
    simp
    omega
  | other _ _ seen => exact seen

theorem Textual.solid (h : Textual u t) : blankUnit u = false := space_blank h.seen

theorem Textual.not32 (h : Textual u t) : u ≠ 32 := by
  rintro rfl
  exact absurd h.seen (by decide)

/-- None of these units starts a line of text. -/
theorem Textual.not (h : Textual u t) {v : UInt16} (known : v ∈ ([35, 60, 61, 62, 58, 124] : Text)) : u ≠ v := by
  rintro rfl
  have no : digit u = false ∧ u ≠ 42 ∧ u ≠ 95 ∧ u ≠ 96 ∧ u ≠ 126 ∧ u ≠ 45 ∧ u ≠ 43 := by
    simp only [mem_cons, not_mem_nil, or_false] at known
    rcases known with rfl | rfl | rfl | rfl | rfl | rfl <;> decide
  cases h with
  | mark kind => rcases kind with h | h <;> simp [h] at no
  | tick kind => rcases kind with h | h <;> simp [h] at no
  | sign kind => rcases kind with h | h <;> simp [h] at no
  | number isDigit => rw [no.1] at isDigit; contradiction
  | other free =>
    simp only [mem_cons, not_mem_nil, or_false, not_or] at free known
    simp [free] at known

theorem digits_breaks {s : Text} (h : Quick.digits s = true)
    (stop : (s.drop (s.takeWhile digit).length).head?.any BlockCuts.stop = true) :
    breaks (s.drop ((s.takeWhile digit).length + 1)) = false := by
  induction s with
  | nil => simp [Quick.digits] at h
  | cons u t ih =>
    rw [Quick.digits] at h
    cases isDigit : digit u with
    | true =>
      rw [takeWhile_cons, isDigit] at stop ⊢
      rw [ite_eq_left (by exact isDigit)] at h
      exact ih h stop
    | false =>
      rw [takeWhile_cons, isDigit] at stop ⊢
      rw [ite_eq_right (by simpa using isDigit)] at h
      have isStop : (u == 46 || u == 41) = true := by simpa [BlockCuts.stop] using stop
      rw [ite_eq_left isStop] at h
      cases t with
      | nil => simp at h
      | cons v t =>
        have := space_blank (u := v) (by simpa using h)
        simpa [breaks] using this

/-- A marker of a list needs white space behind it. -/
theorem Textual.bullet (h : Textual u t) :
    Marked.bullet (u :: t) = 0 ∨ breaks ((u :: t).drop (Marked.bullet (u :: t))) = false := by
  have noDigits (no : digit u = false) (two : BlockCuts.bullet u = false) : Marked.bullet (u :: t) = 0 := by
    simp [Marked.bullet, no, two]
  have one (is : BlockCuts.bullet u = true) : Marked.bullet (u :: t) = 1 := by simp [Marked.bullet, is]
  cases h with
  | mark kind short =>
    rcases kind with rfl | rfl
    · right
      rw [one (by decide)]
      obtain ⟨v, r, rfl, ⟨_, h⟩ | ⟨rfl, _⟩⟩ := short
      · simpa [breaks] using space_blank (h.resolve_left (by simp))
      · rfl
    · exact .inl (noDigits (by decide) (by decide))
  | tick kind => left; rcases kind with rfl | rfl <;> exact noDigits (by decide) (by decide)
  | sign kind word =>
    right
    obtain ⟨v, r, rfl, far⟩ := word
    have solid : blankUnit v = false := by
      simp only [blankUnit, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
      exact ⟨⟨far.not (by decide), far.not (by decide)⟩, far.not (by decide)⟩
    rcases kind with rfl | rfl <;> · rw [one (by decide)]; simpa [breaks] using solid
  | number isDigit digits =>
    have noBullet : BlockCuts.bullet u = false := by
      have := digit_iff.mp isDigit
      simp only [BlockCuts.bullet, Bool.or_eq_false_iff, beq_eq_false_iff_ne, ne_eq, ← UInt16.toNat_inj]
      simp
      omega
    unfold Marked.bullet
    dsimp only
    rw [ite_eq_right (by simp [noBullet])]
    split
    · rename_i ok
      simp only [Bool.and_eq_true] at ok
      exact .inr (digits_breaks digits ok.2)
    · exact .inl rfl
  | other free noDigit =>
    refine .inl (noDigits noDigit ?_)
    simp only [mem_cons, not_mem_nil, or_false, not_or] at free
    simp [BlockCuts.bullet, free]

section
variable (blanks : ∀ v ∈ pad, spaceTab v = true) (h : Textual u t)
include blanks h

theorem Textual.list : listStart most (pad ++ u :: t) = false := by
  refine within_pad blanks h.not32 (fun s => rfl) ?_
  rcases h.bullet with none | no
  · simp [none]
  · simp [no]

theorem Textual.interrupts : listInterrupts (pad ++ u :: t) = false := by
  refine within_pad blanks h.not32 (fun s => rfl) ?_
  rcases h.bullet with none | no
  · simp [none]
  · dsimp only
    have : ((u :: t).drop (Marked.bullet (u :: t))).head?.any spaceTab = false := by
      unfold breaks at no
      cases first : ((u :: t).drop (Marked.bullet (u :: t))).head? with
      | none => rfl
      | some v =>
        rw [first] at no
        simp only [Option.all_some, blankUnit, Bool.or_eq_false_iff] at no
        simpa [HtmlGap.horizontal] using no.1
    rw [this, Bool.and_false, Bool.false_and]

theorem Textual.heading : headingStart most (pad ++ u :: t) = false :=
  within_pad blanks h.not32 (fun s => rfl) (by simp [h.not (v := 35) (by decide)])

theorem Textual.quote : quoteStart most (pad ++ u :: t) = false :=
  within_pad blanks h.not32 (fun s => rfl) (by simp [h.not (v := 62) (by decide)])

theorem Textual.html {fold atEnd : Bool} : htmlStart most fold atEnd (pad ++ u :: t) = false := by
  refine within_pad blanks h.not32 (fun s => rfl) ?_
  split
  · rename_i eq; exact absurd (cons.inj eq).1 (h.not (by decide))
  · rfl

theorem Textual.fence : fenceStart most (pad ++ u :: t) = false := by
  refine within_pad blanks h.not32 (fun s => rfl) ?_
  have three {v : UInt16} (known : v = 96 ∨ v = 126) : ([v, v, v] : Text).isPrefixOf (u :: t) = false := by
    rw [Bool.eq_false_iff, ne_eq, isPrefixOf_iff_prefix]
    rintro ⟨x, eq⟩
    obtain ⟨rfl, rfl⟩ := cons.inj eq
    cases h with
    | mark kind => rcases kind with rfl | rfl <;> simp at known
    | tick _ short =>
      obtain ⟨a, r, eq, ⟨other, _⟩ | ⟨_, w, r', rest, other, _⟩⟩ := short
      · exact other (cons.inj eq).1.symm
      · obtain ⟨_, rfl⟩ := cons.inj eq
        exact other (cons.inj rest).1.symm
    | sign kind => rcases kind with rfl | rfl <;> simp at known
    | number isDigit => rcases known with rfl | rfl <;> simp [digit, HtmlOpener.digit] at isDigit
    | other free => rcases known with rfl | rfl <;> simp at free
  rw [show units "~~~" = [126, 126, 126] from rfl, show units "```" = [96, 96, 96] from rfl,
    three (.inr rfl), three (.inl rfl)]
  rfl

omit blanks in
/-- The line has a unit that is no delimiter. -/
theorem Textual.mixed (kind : u = 45 ∨ u = 95 ∨ u = 42) :
    (line (u :: t)).all (fun v => v == u || spaceTab v) = false := by
  have cons {v : UInt16} {r : Text} (h : v ≠ 10) : line (v :: r) = v :: line r := by simp [line, h]
  have lf : u ≠ 10 := by rcases kind with rfl | rfl | rfl <;> decide
  have hit {v : UInt16} (other : v ≠ u) (solid : blankUnit v = false) : (v == u || spaceTab v) = false := by
    simp only [blankUnit, Bool.or_eq_false_iff, beq_eq_false_iff_ne] at solid
    simp [other, solid, HtmlGap.horizontal]
  have near {v : UInt16} (solid : blankUnit v = false) : v ≠ 10 := by rintro rfl; revert solid; decide
  cases h with
  | mark _ short =>
    obtain ⟨v, r, rfl, ⟨other, h⟩ | ⟨rfl, w, r', rfl, other, h⟩⟩ := short
    · have solid := space_blank (h.resolve_left (by simp))
      rw [cons lf, cons (near solid), all_cons, all_cons, hit other solid]
      simp
    · have solid := space_blank (h.resolve_left (by simp))
      rw [cons lf, cons lf, cons (near solid), all_cons, all_cons, all_cons, hit other solid]
      simp
  | sign _ word =>
    obtain ⟨v, r, rfl, far⟩ := word
    have solid : blankUnit v = false := by
      simp only [blankUnit, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
      exact ⟨⟨far.not (by decide), far.not (by decide)⟩, far.not (by decide)⟩
    have other : v ≠ u := by rcases kind with rfl | rfl | rfl <;> exact far.not (by decide)
    rw [cons lf, cons (near solid), all_cons, all_cons, hit other solid]
    simp
  | tick other => rcases kind with rfl | rfl | rfl <;> simp at other
  | number isDigit => rcases kind with rfl | rfl | rfl <;> simp [digit, HtmlOpener.digit] at isDigit
  | other free => rcases kind with rfl | rfl | rfl <;> simp at free

theorem Textual.hr : hr most (pad ++ u :: t) = false := by
  refine within_pad blanks h.not32 (fun s => rfl) ?_
  simp only [head?_cons, Option.any_some]
  by_cases kind : u = 45 ∨ u = 95 ∨ u = 42
  · rw [h.mixed kind, Bool.and_false, Bool.false_and]
  · simp only [not_or] at kind
    simp [kind]

theorem Textual.underline : underline (line (pad ++ u :: t)) = false := by
  have lf : u ≠ 10 := by rintro rfl; exact absurd h.solid (by decide)
  rw [line_pad blanks, show line (u :: t) = u :: line t by simp [line, lf]]
  refine within_pad blanks h.not32 (fun s => rfl) ?_
  simp only [head?_cons, Option.any_some]
  by_cases kind : u = 45
  · have mixed := h.mixed (.inl kind)
    have whole : line (u :: t) = u :: line t := by simp [line, lf]
    rw [whole] at mixed
    have no : blank ((u :: line t).dropWhile (· == u)) = false := by
      rw [Bool.eq_false_iff]
      intro all
      rw [Bool.eq_false_iff] at mixed
      refine mixed ?_
      rw [← takeWhile_append_dropWhile (p := (· == u)) (l := u :: line t), all_append, Bool.and_eq_true]
      refine ⟨all_eq_true.mpr fun v m => ?_, all_eq_true.mpr fun v m => ?_⟩
      · have := all_eq_true.mp (all_takeWhile (p := (· == u)) (l := u :: line t)) v m
        rw [this]; rfl
      · have := all_eq_true.mp all v m
        rw [this, Bool.or_true]
    rw [no, Bool.and_false]
  · have : u ≠ 61 := h.not (by decide)
    simp [kind, this]

theorem Textual.delimiter : within 3 delimiter (line (pad ++ u :: t)) = false := by
  have lf : u ≠ 10 := by rintro rfl; exact absurd h.solid (by decide)
  rw [line_pad blanks, show line (u :: t) = u :: line t by simp [line, lf]]
  refine within_pad blanks h.not32 (fun s => ?_) ?_
  · simp [Marked.delimiter, delimiterCell]
  have one : u ≠ 124 := h.not (by decide)
  have two : u ≠ 58 := h.not (by decide)
  by_cases kind : u = 45
  · cases h with
    | sign _ word =>
      obtain ⟨v, r, rfl, far⟩ := word
      have a : v ≠ 10 := far.not (by decide)
      have b : v ≠ 45 := far.not (by decide)
      have c : v ≠ 58 := far.not (by decide)
      have d : v ≠ 124 := far.not (by decide)
      have e : spaceTab v = false := by
        simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
        exact ⟨far.not (by decide), far.not (by decide)⟩
      subst kind
      have rest : line (v :: r) = v :: line r := by simp [line, a]
      have cell : delimiterCell (45 :: v :: line r) = some (v :: line r) := by
        simp [delimiterCell, b, c, e]
      simp [Marked.delimiter, rest, cell, delimiterCells, d]
    | mark other => rcases other with h | h <;> simp [h] at kind
    | tick other => rcases other with h | h <;> simp [h] at kind
    | number isDigit => subst kind; simp [digit, HtmlOpener.digit] at isDigit
    | other free => subst kind; simp at free
  · simp [Marked.delimiter, delimiterCell, one, two, kind]

end

end

/-! ## Lines after the first one -/

/-- Up to two delimiters can be text until more follows. -/
def partials : List Text := [[42], [42, 42], [95], [95, 95], [96], [96, 96]]

/-- The text from the start of a line on goes on with the paragraph above it. -/
inductive Running : Text → Prop
  | text {pad : Text} {u : UInt16} {t : Text} (blanks : ∀ v ∈ pad, spaceTab v = true) (h : Textual u t) :
      Running (pad ++ u :: t)
  | marks {pad d y : Text} (blanks : ∀ v ∈ pad, spaceTab v = true) (known : d ∈ partials)
      (last : y = [] ∨ ∃ x, y = 10 :: x) : Running (pad ++ (d ++ y))
  | white {pad : Text} (blanks : ∀ v ∈ pad, spaceTab v = true) (more : pad ≠ []) : Running pad

theorem within_blank {most : Nat} {test : Text → Bool} {pad : Text} (blanks : ∀ v ∈ pad, spaceTab v = true)
    (tab : ∀ s, test (9 :: s) = false) (empty : test [] = false) : within most test pad = false := by
  have inside : test (pad.drop (indent pad)) = false := by
    induction pad with
    | nil => exact empty
    | cons v pad ih =>
      have first := blanks v mem_cons_self
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at first
      rcases first with rfl | rfl
      · simpa [indent] using ih fun v m => blanks v (mem_cons_of_mem _ m)
      · simpa [indent] using tab _
  rw [within, inside, Bool.and_false]

theorem tildes : units "~~~" = [126, 126, 126] := rfl
theorem ticks : units "```" = [96, 96, 96] := rfl

theorem within_marks {most : Nat} {test : Text → Bool} {pad d y : Text}
    (blanks : ∀ v ∈ pad, spaceTab v = true) (known : d ∈ partials)
    (tab : ∀ s, test (9 :: s) = false) (no : test (d ++ y) = false) : within most test (pad ++ (d ++ y)) = false := by
  obtain ⟨u, t, eq, seen⟩ : ∃ u t, d ++ y = u :: t ∧ u ≠ 32 := by
    simp only [partials, mem_cons, not_mem_nil, or_false] at known
    rcases known with rfl | rfl | rfl | rfl | rfl | rfl <;> exact ⟨_, _, rfl, by decide⟩
  rw [eq] at no ⊢
  exact within_pad blanks seen tab no

theorem Running.more {s : Text} (run : Running s) : line s ≠ [] := by
  cases run with
  | text blanks h =>
    rename_i pad u t
    have lf : u ≠ 10 := by rintro rfl; exact absurd h.solid (by decide)
    rw [line_pad blanks]
    simp [line, lf]
  | marks blanks known =>
    rw [line_pad blanks]
    simp only [partials, mem_cons, not_mem_nil, or_false] at known
    rcases known with rfl | rfl | rfl | rfl | rfl | rfl <;> simp [line]
  | white blanks more =>
    have := line_pad (s := []) blanks
    rw [append_nil] at this
    rw [this]
    simp [more]

/-- The line is not blank, and no block starts here. A list needs a paragraph or a text above it. -/
theorem Running.starts {s : Text} (run : Running s) : (blank (line s) && !(rest s).isEmpty) = false ∧
    hr 3 s = false ∧ headingStart 3 s = false ∧ quoteStart 3 s = false ∧ fenceStart 3 s = false ∧
    listInterrupts s = false ∧ htmlStart 3 false false s = false := by
  cases run with
  | text blanks h =>
    refine ⟨?_, h.hr blanks, h.heading blanks, h.quote blanks, h.fence blanks, h.interrupts blanks, h.html blanks⟩
    rename_i pad u t
    have lf : u ≠ 10 := by rintro rfl; exact absurd h.solid (by decide)
    have solid := h.solid
    simp only [blankUnit, Bool.or_eq_false_iff] at solid
    rw [line_pad blanks]
    simp [line, lf, blank, HtmlGap.horizontal, solid]
  | marks blanks known last =>
    rename_i pad d y
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
    · rw [line_pad blanks]
      simp only [partials, mem_cons, not_mem_nil, or_false] at known
      rcases known with rfl | rfl | rfl | rfl | rfl | rfl <;> simp [line, blank, HtmlGap.horizontal]
    all_goals
      refine within_marks blanks known (fun s => rfl) ?_
      simp only [partials, mem_cons, not_mem_nil, or_false] at known
      rcases last with rfl | ⟨x, rfl⟩ <;> rcases known with rfl | rfl | rfl | rfl | rfl | rfl <;>
        simp [line, bullet, BlockCuts.bullet, digit, HtmlOpener.digit, BlockCuts.stop, HtmlGap.horizontal, isPrefixOf,
          tildes, ticks]
  | white blanks more =>
    have last : rest s = [] := by
      have := line_rest s
      have whole := line_pad (s := []) blanks
      simp only [append_nil, line, takeWhile_nil] at whole
      rw [line, whole] at this
      simpa using this
    refine ⟨by simp [last], ?_, ?_, ?_, ?_, ?_, ?_⟩ <;>
      exact within_blank blanks (fun s => rfl) rfl

/-- Nothing ends the paragraph here but a table. -/
theorem Running.goes {s : Text} (run : Running s) {table : Bool} :
    paragraphEnds false table s = (table && (tableHeader s).isSome) := by
  have noEmpty : (line s).isEmpty = false := by rw [Bool.eq_false_iff, ne_eq, isEmpty_iff]; exact run.more
  obtain ⟨a, b, c, d, e, f, g⟩ := run.starts
  simp [paragraphEnds, noEmpty, a, b, c, d, e, f, g]

theorem Running.underline {s : Text} (run : Running s) : underline (line s) = false := by
  cases run with
  | text blanks h => exact h.underline blanks
  | marks blanks known =>
    rw [line_pad blanks]
    simp only [partials, mem_cons, not_mem_nil, or_false] at known
    rcases known with rfl | rfl | rfl | rfl | rfl | rfl <;>
      exact within_pad blanks (by decide) (fun s => rfl) rfl
  | white blanks =>
    have := line_pad (s := []) blanks
    rw [append_nil] at this
    rw [this, show line [] = [] from rfl, append_nil]
    exact within_blank blanks (fun s => rfl) rfl

theorem Running.delimiter {s : Text} (run : Running s) : within 3 delimiter (line s) = false := by
  have tab (s : Text) : Marked.delimiter (9 :: s) = false := by simp [Marked.delimiter, delimiterCell]
  cases run with
  | text blanks h => exact h.delimiter blanks
  | marks blanks known =>
    rw [line_pad blanks]
    simp only [partials, mem_cons, not_mem_nil, or_false] at known
    rcases known with rfl | rfl | rfl | rfl | rfl | rfl <;>
      exact within_pad blanks (by decide) tab (by simp [Marked.delimiter, delimiterCell])
  | white blanks =>
    have := line_pad (s := []) blanks
    rw [append_nil] at this
    rw [this]
    simpa [line] using within_blank blanks tab (by simp [Marked.delimiter, delimiterCell])

/-! ## All lines -/

/-- These lines, each below an LF, and the text after them. -/
def under (more : List Text) (after : Text) : Text := (more.map (10 :: ·)).flatten ++ after

/-- Each line goes on with the paragraph. -/
def Runs (after : Text) : List Text → Prop
  | [] => True
  | l :: more => 10 ∉ l ∧ Running (l ++ under more after) ∧ Runs after more

theorem Runs.single {after : Text} {more : List Text} (runs : Runs after more) : ∀ l ∈ more, 10 ∉ l := by
  induction more with
  | nil => simp
  | cons l more ih => exact forall_mem_cons.mpr ⟨runs.1, ih runs.2.2⟩

/-- The end of the text, or a blank line. -/
def Stops (after : Text) : Prop := after = [] ∨ after = [10] ∨ ∃ rest, after = 10 :: 10 :: rest

theorem under_cons (l : Text) (more : List Text) (after : Text) :
    under (l :: more) after = 10 :: (l ++ under more after) := by simp [under]

theorem under_append (more : List Text) (after : Text) : under more [] ++ after = under more after := by simp [under]

section
variable {l after : Text} {more : List Text}

/-- The lines below the first one start with an LF. -/
theorem under_start (stops : Stops after) : under more after = [] ∨ ∃ x, under more after = 10 :: x := by
  cases more with
  | nil =>
    rcases stops with rfl | rfl | ⟨rest, rfl⟩
    · exact .inl rfl
    · exact .inr ⟨_, rfl⟩
    · exact .inr ⟨_, rfl⟩
  | cons l more => exact .inr ⟨_, under_cons ..⟩

theorem line_whole_under (single : 10 ∉ l) (stops : Stops after) :
    line (l ++ under more after) = l ∧ rest (l ++ under more after) = under more after := by
  rcases under_start (more := more) stops with none | ⟨x, eq⟩
  · rw [none, append_nil]
    exact line_whole single
  · rw [eq]
    exact ⟨line_line single, rest_line single⟩

theorem runs_header (runs : Runs after more) (stops : Stops after) (single : 10 ∉ l) :
    tableHeader (l ++ under more after) = none := by
  have empty : delimited [] = false := by simp [delimited, line, within, indent, delimiter, delimiterCell]
  cases more with
  | nil =>
    rcases stops with rfl | rfl | ⟨rest, rfl⟩
    · have none : rest l = [] := (line_whole single).2
      simp [under, tableHeader, none]
    · exact tableHeader_none single empty
    · exact tableHeader_none single (by simpa [delimited, line] using empty)
  | cons m more =>
    rw [under_cons]
    exact tableHeader_none single runs.2.1.delimiter

theorem runs_more (runs : Runs after more) (stops : Stops after) {table : Bool} :
    moreLines (paragraphEnds false table) (under more after) = under more [] := by
  induction more with
  | nil =>
    rcases stops with rfl | rfl | ⟨rest, rfl⟩
    · simp [under, moreLines]
    · simp [under, moreLines, paragraphEnds, line]
    · simp [under, moreLines, paragraphEnds, line]
  | cons l more ih =>
    obtain ⟨single, run, later⟩ := runs
    obtain ⟨first, left⟩ := line_whole_under (more := more) single stops
    rw [under_cons, moreLines_cons, run.goes, runs_header later stops single, first, left, ih later]
    simp [under]

theorem runs_setext (runs : Runs after more) (stops : Stops after) : setextLines (under more after) = none := by
  induction more with
  | nil =>
    have none : underline [] = false := rfl
    rcases stops with rfl | rfl | ⟨rest, rfl⟩
    · simp [under, setextLines]
    · rw [show under [] [10] = 10 :: [] from rfl, setextLines_cons]
      simp [line, none, rest, setextLines]
    · rw [show under [] (10 :: 10 :: rest) = 10 :: 10 :: rest from rfl, setextLines_cons]
      simp [line, none, setextEnds, blank, Marked.rest]
  | cons l more ih =>
    obtain ⟨single, run, later⟩ := runs
    obtain ⟨_, left⟩ := line_whole_under (more := more) single stops
    rw [under_cons, setextLines_cons, run.underline, left, ih later]
    simp

end

/-! ## The first step -/

theorem undefined_fits {s : Text} (h : Cut.fits s = true) : Quick.undefined s = true := by
  fun_induction Quick.undefined s with
  | case1 | case2 | case4 => rfl
  | case3 v rest ih => exact ih (by simpa [Cut.fits] using h)
  | case5 v rest => rw [show (v != 58) = true by simpa [Cut.fits] using h, Bool.true_or]
  | case6 u v rest no₁ no₂ no₃ ih => exact ih (by simpa [Cut.fits, no₁, no₂, no₃] using h)

theorem undefined_close {v : UInt16} {rest : Text} :
    Quick.undefined (93 :: v :: rest) = (v != 58 || Cut.dead rest) := by
  rw [Quick.undefined, ite_eq_right (by decide), ite_eq_right (by decide), ite_eq_left rfl]

/-- The label ends with a colon, so there is a word behind its destination. -/
theorem undefined_body {p after : Text} (body : LabelEnd.Body p) (h : Quick.undefined (p ++ 93 :: 58 :: after) = true) :
    Cut.dead after = true := by
  induction body with
  | empty => simpa [Quick.undefined] using h
  | @plain u rest no₁ no₂ no₃ _ ih =>
    refine ih ?_
    cases rest with
    | nil => simpa [Quick.undefined, no₁, no₂, no₃] using h
    | cons v s => simpa [Quick.undefined, no₁, no₂, no₃] using h
  | @escaped u rest _ ih => exact ih (by simpa [Quick.undefined] using h)

theorem undefined_prefix {a b : Text} (lf : a = [] ∨ a.getLast? = some 10 ∨ b.head? = some 10)
    (h : Quick.undefined (a ++ b) = true) : Quick.undefined a = true := by
  have less {u v : UInt16} {rest : Text} (lf : u :: v :: rest = [] ∨ (u :: v :: rest).getLast? = some 10 ∨ b.head? = some 10) :
      rest = [] ∨ rest.getLast? = some 10 ∨ b.head? = some 10 := by
    cases rest with
    | nil => exact .inl rfl
    | cons w rest => exact .inr (by simpa using lf)
  fun_induction Quick.undefined a with
  | case1 | case2 | case4 => rfl
  | case3 v rest ih => exact ih (less lf) (by simpa [Quick.undefined] using h)
  | case5 v rest =>
    rw [cons_append, cons_append, undefined_close, Bool.or_eq_true] at h
    rw [Bool.or_eq_true]
    by_cases colon : v = 58
    · refine h.imp_right (dead_prefix ?_)
      subst colon
      cases rest with
      | nil => exact lf.resolve_left (by simp) |>.imp_left (by simp)
      | cons w rest => simpa using lf
    · exact .inl (by simpa using colon)
  | case6 u v rest no₁ no₂ no₃ ih => exact ih (by simpa using lf) (by simpa [Quick.undefined, no₁, no₂, no₃] using h)

theorem undefined_append {a b : Text} (h : Quick.undefined a = true) (colon : 58 ∉ b) : Quick.undefined (a ++ b) = true := by
  fun_induction Quick.undefined a with
  | case1 | case2 => exact undefined_fits (Cut.fits_append rfl colon)
  | case3 v rest ih => simpa [Quick.undefined] using ih h
  | case4 => simp [Quick.undefined]
  | case5 v rest =>
    rw [cons_append, cons_append, undefined_close, Bool.or_eq_true]
    exact (Bool.or_eq_true_iff.mp h).imp_right dead_append
  | case6 u v rest no₁ no₂ no₃ ih => simpa [Quick.undefined, no₁, no₂, no₃] using ih h

theorem unlabelled_first {rest : Text} {n : Nat} : Quick.unlabelled (spaces n ++ 91 :: rest) = Quick.undefined rest := by
  rw [Quick.unlabelled, dropWhile_append_of_pos (by simp [spaces, Quick.blank])]
  rfl

theorem definition_unlabelled {src : Text} (h : Quick.unlabelled src = true) : definition src = none := by
  cases found : definition src with
  | none => rfl
  | some d =>
    obtain ⟨n, after, _, _, _, whole, label, _, hit, _, _, _, rest⟩ := definition_parts found
    rw [whole, unlabelled_first] at h
    obtain ⟨_, _, _, _, dead⟩ := dead_parts (undefined_body (labelEnd_body label) h)
    obtain ⟨one, two⟩ := dead.fails hit
    rcases rest with ⟨_, _, isBlank, _⟩ | ⟨_, _, has⟩
    · rw [isBlank] at two; contradiction
    · rw [has] at one; contradiction

/-- The condition is about the first label and its line, so it holds for less lines. -/
theorem unlabelled_prefix {a b : Text} (lf : a.getLast? = some 10 ∨ b.head? = some 10)
    (h : Quick.unlabelled (a ++ b) = true) : Quick.unlabelled a = true := by
  unfold Quick.unlabelled at h ⊢
  rw [dropWhile_append] at h
  cases first : a.dropWhile Quick.blank with
  | nil => rfl
  | cons u t =>
    simp only [first, isEmpty_cons, Bool.false_eq_true, ↓reduceIte, cons_append, head?_cons, tail_cons, Bool.or_eq_true] at h ⊢
    refine h.imp_right (undefined_prefix ?_)
    obtain ⟨p, whole⟩ := first ▸ dropWhile_suffix (l := a) Quick.blank
    cases t with
    | nil => exact .inl rfl
    | cons v t => exact .inr (lf.imp_left fun last => by rw [← whole] at last; simpa [getLast?_append] using last)

theorem unlabelled_append {a b : Text} (h : Quick.unlabelled a = true) (colon : 58 ∉ b) (bracket : 91 ∉ b) :
    Quick.unlabelled (a ++ b) = true := by
  unfold Quick.unlabelled at h ⊢
  rw [dropWhile_append]
  cases first : a.dropWhile Quick.blank with
  | nil =>
    have : (b.dropWhile Quick.blank).head? ≠ some 91 := fun h =>
      bracket ((dropWhile_sublist _).subset (mem_of_mem_head? h))
    simp [this]
  | cons u t =>
    simp only [first, isEmpty_cons, Bool.false_eq_true, ↓reduceIte, cons_append, head?_cons, tail_cons, Bool.or_eq_true] at h ⊢
    exact h.imp_right (undefined_append · colon)

/-- The text of a paragraph. -/
def proseText (raw : Text) : Text :=
  if !raw.contains 10 && raw.head?.any (32 < ·) then raw else stripLines true raw

/-- No rule takes a line of prose before the last two. -/
theorem prose_rules {unicode : Unicode} {lexer : Lexer} {context : Context} {n : Nat} {u : UInt16} {t after : Text}
    {more : List Text} (plain : context.column = none) (near : n ≤ 3)
    (single : 10 ∉ spaces n ++ u :: t) (h : Textual u (t ++ under more after)) (runs : Runs after more)
    (stops : Stops after) (free : Quick.unlabelled (spaces n ++ u :: t ++ under more after) = true) {s : Step}
    (made : paragraphStep context none (spaces n ++ u :: t ++ under more after) = some s ∨
      paragraphStep context none (spaces n ++ u :: t ++ under more after) = none ∧
        textStep context none (spaces n ++ u :: t ++ under more after) = some s) :
    step unicode lexer context none (spaces n ++ u :: t ++ under more after) = some s := by
  have blanks : ∀ v ∈ spaces n, spaceTab v = true := by simp [spaces, HtmlGap.horizontal]
  have header := runs_header runs stops single
  obtain ⟨first, left⟩ := line_whole_under (more := more) single stops
  have lists := h.list (most := 3) blanks
  have quotes := h.quote (most := 3) blanks
  have fences := h.fence (most := 3) blanks
  have headings := h.heading (most := 3) blanks
  have rules := h.hr (most := 3) blanks
  have other : u ≠ 60 := h.not (by decide)
  have solid := h.solid
  have whole : spaces n ++ u :: t ++ under more after = spaces n ++ u :: (t ++ under more after) := by simp
  have noSetext : setextStep context none (spaces n ++ u :: t ++ under more after) = none := by
    unfold setextStep setext
    rw [left, runs_setext runs stops]
    simp
  have noTable : tableStep context (spaces n ++ u :: t ++ under more after) = none := by
    unfold tableStep
    rw [tableAt_eq plain, header]
    rfl
  have noDefinition : definitionStep unicode none (spaces n ++ u :: t ++ under more after) = none :=
    definitionStep_none (definition_unlabelled free)
  rw [step_iff]
  rw [whole] at made noSetext noTable noDefinition ⊢
  rw [spaceStep_no solid, codeStep_no solid near, htmlStep_no solid other, noSetext, noTable, noDefinition,
    quoteStep_none.mpr quotes, (listStep_none (by simp)).mpr (.inl lists)]
  simpa [fenceStep, fence, fences, headingStep, heading, headings, hrStep, rules] using made

theorem prose_step {unicode : Unicode} {lexer : Lexer} {context : Context} {n : Nat} {u : UInt16} {t after : Text}
    {more : List Text} (top : context.top = true) (plain : context.column = none) (near : n ≤ 3)
    (single : 10 ∉ spaces n ++ u :: t) (h : Textual u (t ++ under more after)) (runs : Runs after more)
    (stops : Stops after) (free : Quick.unlabelled (spaces n ++ u :: t ++ under more after) = true) :
    step unicode lexer context none (spaces n ++ u :: t ++ under more after) =
      some (Marked.single (spaces n ++ u :: t ++ under more [])
        (.paragraph (proseText (spaces n ++ u :: t ++ under more [])) (proseText (spaces n ++ u :: t ++ under more [])))) := by
  refine prose_rules plain near single h runs stops free (.inl ?_)
  have header := runs_header runs stops single
  obtain ⟨first, left⟩ := line_whole_under (more := more) single stops
  have body : paragraph false (tableHeader (spaces n ++ u :: t ++ under more after)).isNone
      (spaces n ++ u :: t ++ under more after) = spaces n ++ u :: t ++ under more [] := by
    rw [paragraph, first, left, runs_more runs stops]
  unfold paragraphStep
  dsimp only
  rw [top, body]
  simp [proseText]

end Incremental.Marked
