import Incremental.Marked.Alone

/-!
# An input that is one HTML block

A block with raw text goes on until an end tag, and all others until a blank line. If the
input has neither, it is one block.
-/
namespace Incremental.Marked
open List

/-! ## The end of the text -/

theorem trimEnd_snoc (p : UInt16 → Bool) (s : Text) (u : UInt16) :
    trimEnd p (s ++ [u]) = if p u then trimEnd p s else s ++ [u] := by
  unfold trimEnd
  rw [reverse_append, reverse_singleton, singleton_append, dropWhile_cons]
  split <;> simp

theorem trimEnd_length (p : UInt16 → Bool) (s : Text) : (trimEnd p s).length ≤ s.length := by
  unfold trimEnd
  rw [length_reverse, ← length_reverse (as := s)]
  exact (dropWhile_sublist _).length_le

/-- The stream counts the blank lines at the end of raw HTML like the lexer does. -/
theorem blanks_tail (s : Text) :
    RawHtml.blanks s = min ((s.drop (trimEnd blankUnit s).length).count 10) 2 := by
  generalize size : s.length = n
  induction n generalizing s with
  | zero => rw [length_eq_zero_iff.mp size]; rfl
  | succ n ih =>
    obtain ⟨s, u, rfl⟩ := (eq_nil_or_concat s).resolve_left (by rintro rfl; simp at size)
    rw [concat_eq_append] at size ⊢
    have ih := ih s (by simpa using size)
    unfold RawHtml.blanks at ih ⊢
    rw [foldl_append, ih, foldl_cons, foldl_nil, trimEnd_snoc]
    unfold RawHtml.step
    by_cases blank : blankUnit u = true
    · rw [ite_eq_left blank, drop_append_of_le_length (trimEnd_length _ _), count_append]
      by_cases lf : u = 10
      · subst lf; simp; omega
      · have isPad : HtmlGap.horizontal u = true := by
          simpa [blankUnit, HtmlGap.horizontal, lf] using blank
        simp [lf, isPad]
    · have lf : u ≠ 10 := by rintro rfl; exact blank (by decide)
      have isPad : HtmlGap.horizontal u = false := by
        rw [Bool.eq_false_iff]
        intro h
        exact blank (by simp only [HtmlGap.horizontal, blankUnit, Bool.or_eq_true] at h ⊢; exact .inl h)
      simp [blank, lf, isPad]

theorem trimBlankLines_few {s : Text} (few : (s.drop (trimEnd blankUnit s).length).count 10 ≤ 1) :
    trimBlankLines s = s := by
  unfold trimBlankLines
  dsimp only
  rw [ite_eq_left few]

/-! ## The token -/

/-- The HTML token with this raw. Three of the names of raw blocks count as `pre`. -/
def htmlToken (body : Text) : Token :=
  .node body (.html body ((html body).any fun (_, name) =>
    [units "pre", units "script", units "style"].contains name)) []

theorem html_alone {context : Context} {unicode : Unicode} {links : Links} {n : Nat} {t name : Text} (near : n ≤ 3)
    (found : html (spaces n ++ 60 :: t) = some (spaces n ++ 60 :: t, name))
    (few : ((spaces n ++ 60 :: t).drop (trimEnd blankUnit (spaces n ++ 60 :: t)).length).count 10 ≤ 1) :
    parse context unicode links (spaces n ++ 60 :: t) = [htmlToken (spaces n ++ 60 :: t)] ∧
      definitions context unicode (spaces n ++ 60 :: t) = [] := by
  have seen : blankUnit 60 = false := by decide
  have made : step unicode (level unicode (spaces n ++ 60 :: t).length) context none (spaces n ++ 60 :: t) =
      some (single (spaces n ++ 60 :: t) (htmlToken (spaces n ++ 60 :: t)).info) := by
    rw [step_iff]
    refine .inr ⟨spaceStep_no seen, .inr ⟨codeStep_no seen near, .inr ⟨fenceStep_no seen near (by decide) (by decide),
      .inr ⟨headingStep_no seen near (by decide), .inr ⟨hrStep_no seen near (by decide) (by decide) (by decide),
      .inr ⟨quoteStep_no seen near (by decide), .inr ⟨listStep_no seen near (by decide) (by decide), .inl ?_⟩⟩⟩⟩⟩⟩⟩
    unfold htmlStep htmlToken
    rw [found]
    simp [trimBlankLines_few few, Token.info]
  have all := blocks_single (by simp) made rfl
  refine ⟨?_, by rw [definitions, all]; rfl⟩
  rw [parse, all]
  rfl

/-! ## Raw text -/

theorem rawNames_eq : HtmlOpener.rawNames = RawHtml.names := by decide

theorem htmlBody_open {closer : Text → Nat} {t : Text} (no : ∀ x, x <:+ t → closer x = 0) : htmlBody closer t = t := by
  induction t with
  | nil => rfl
  | cons u t ih =>
    unfold htmlBody
    dsimp only
    rw [no _ suffix_rfl, ih fun x sub => no x (sub.trans (suffix_cons _ _))]
    rfl

theorem rawCloser_ended {x s : Text} (sub : x <:+: s) (h : rawCloser x ≠ 0) : RawHtml.ended s = true := by
  unfold rawCloser at h
  split at h
  · rename_i inner
    dsimp only at h
    split at h
    · rename_i hit
      simp only [Bool.and_eq_true, contains_iff_mem, beq_iff_eq] at hit
      obtain ⟨known, stop⟩ := hit
      unfold RawHtml.ended
      refine any_eq_true.mpr ⟨[60, 47] ++ (inner.takeWhile letter).map lower ++ [62], ?_, ?_⟩
      · refine mem_map_of_mem (f := fun name => [60, 47] ++ name ++ [62]) ?_
        rw [← rawNames_eq]; exact known
      · rw [decide_eq_true_eq]
        have first : [60, 47] ++ inner.takeWhile letter ++ [62] <+: 60 :: 47 :: inner := by
          obtain ⟨more, rest⟩ := head?_eq_some_iff.mp stop
          refine ⟨more, ?_⟩
          conv => rhs; rw [← drop_prefix (takeWhile_prefix (p := letter) (l := inner)), rest]
          simp
        have mapped := (first.isInfix.trans sub).map RawHtml.lower
        rw [map_append, map_append] at mapped
        exact mapped
    · contradiction
  · contradiction

theorem html_shown {n : Nat} {t : Text} (near : n ≤ 3) : html (spaces n ++ 60 :: t) =
    (htmlAfter t).map fun (body, name) => (spaces n ++ 60 :: body, name) := by
  have one : (spaces n ++ 60 :: t).drop (n + 1) = t := by rw [← drop_drop, drop_shown]; rfl
  have two : (spaces n ++ 60 :: t).take (n + 1) = spaces n ++ [60] := by
    have : n + 1 = (spaces n).length + 1 := by simp [spaces]
    rw [this, take_length_add_append]; rfl
  unfold html
  rw [indent_shown (by decide)]
  dsimp only
  rw [drop_shown, one, two]
  simp [near]

theorem htmlAfter_raw {name rest : Text} {u : UInt16} (known : name.map lower ∈ HtmlOpener.rawNames)
    (stop : u = 62 ∨ u = 32 ∨ u = 9 ∨ u = 10) (clean : ∀ x, x <:+ rest → rawCloser x = 0) :
    htmlAfter (name ++ u :: rest) = some (name ++ u :: rest, name) := by
  have letters : ∀ v ∈ name, letter v = true := by
    intro v member
    have all : (RawHtml.names.all fun word => word.all fun v => 97 ≤ v && v ≤ 122) = true := by decide
    rw [rawNames_eq] at known
    exact all_eq_true.mp (all_eq_true.mp all _ known) _ (mem_map_of_mem member)
  have parts := takeWhile_name (after := u :: rest) letters fun v first => by
    obtain rfl : u = v := by simpa using first
    rcases stop with rfl | rfl | rfl | rfl <;> decide
  have ends : (white u || u == 62) = true := by rcases stop with rfl | rfl | rfl | rfl <;> decide
  have raw : rawTag true (name ++ u :: rest) = true := by
    unfold rawTag
    rw [parts.1]
    dsimp only
    rw [drop_left]
    simpa [ends] using known
  unfold htmlAfter
  rw [raw, parts.1]
  have split : name ++ u :: rest = (name ++ [u]) ++ rest := by simp
  have size : name.length + 1 = (name ++ [u]).length := by simp
  simp only [↓reduceIte]
  rw [split, size, take_left, drop_left, htmlBody_open clean]

theorem rawHtml_alone {context : Context} {unicode : Unicode} {links : Links} {body : Text} (opener : RawHtml.Opener body)
    (still : RawHtml.isOpen body = true) :
    parse context unicode links body = [htmlToken body] ∧ definitions context unicode body = [] := by
  obtain ⟨n, name, u, rest, near, known, stop, rfl⟩ := opener
  simp only [RawHtml.isOpen, Bool.and_eq_true, Bool.not_eq_true', bne_iff_ne, ne_eq] at still
  obtain ⟨clean, few⟩ := still
  have whole : replicate n 32 ++ [60] ++ name ++ u :: rest = spaces n ++ 60 :: (name ++ u :: rest) := by
    simp [spaces]
  rw [whole] at clean few ⊢
  refine html_alone (name := name) (by omega) ?_ (by rw [blanks_tail] at few; omega)
  rw [html_shown (by omega), htmlAfter_raw (by rw [rawNames_eq]; exact known) stop]
  · rfl
  · intro x sub
    apply Classical.byContradiction
    intro hit
    have inside : x <:+: spaces n ++ 60 :: (name ++ u :: rest) :=
      (sub.trans ⟨spaces n ++ 60 :: (name ++ [u]), by simp⟩).isInfix
    rw [rawCloser_ended inside hit] at clean
    contradiction

end Incremental.Marked
