import Incremental.Marked.Walk

/-!
# More text behind a cut

A cut that the stream found stays right when more text comes, and the next search starts from
it. So at each of them the tokens of the longer text are the old tokens before the cut and the
tokens of the text behind it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## Joined tokens -/

/-- What `Quick.join` puts behind the tokens before the cut, if the cut is in the text token `t`. -/
def fused (t : Token) (head : Text) : List Token → List Token
  | [] => [literalSpan t head head]
  | first :: rest =>
    if first.isWords then literalSpan t (head ++ first.raw) (head ++ (viewSpan first).text) :: rest
    else literalSpan t head head :: first :: rest

theorem fused_words {t first : Token} (h : first.isWords = true) (head : Text) (rest : List Token) : fused t head (first :: rest) =
    literalSpan t (head ++ first.raw) (head ++ (viewSpan first).text) :: rest := ite_eq_left h

theorem fused_other {t first : Token} (h : first.isWords = false) (head : Text) (rest : List Token) :
    fused t head (first :: rest) = literalSpan t head head :: first :: rest :=
  ite_eq_right (Bool.eq_false_iff.mp h)

theorem join_none {p : Settle.Place} {old : List Token} (none : p.head = []) (spans : List Token) :
    Quick.join viewSpan literalSpan p old spans = old.take p.index ++ spans := by
  unfold Quick.join; rw [none]; rfl

theorem join_some {p : Settle.Place} {old : List Token} {t : Token} (full : p.head ≠ []) (item : old[p.index]? = some t)
    (spans : List Token) : Quick.join viewSpan literalSpan p old spans = old.take p.index ++ fused t p.head spans := by
  unfold Quick.join
  rw [ite_eq_right full, item]
  cases spans with
  | nil => rfl
  | cons first rest =>
    dsimp only
    rw [viewSpan_kind, viewSpan_raw]; rfl

theorem literalSpan_words {t : Token} (words : t.isWords = true) (raw text : Text) :
    (literalSpan t raw text).isWords = true ∧ (literalSpan t raw text).raw = raw ∧ (viewSpan (literalSpan t raw text)).text = text ∧
      ∀ raw' text', literalSpan (literalSpan t raw text) raw' text' = literalSpan t raw' text' := by
  obtain ⟨_, info, _⟩ := t
  cases info <;> first | contradiction | exact ⟨rfl, rfl, rfl, fun _ _ => rfl⟩

theorem fused_literal {t : Token} (words : t.isWords = true) (raw text head : Text) (spans : List Token) :
    fused (literalSpan t raw text) head spans = fused t head spans := by
  have same := (literalSpan_words words raw text).2.2.2
  cases spans with
  | nil => exact congrArg (· :: []) (same _ _)
  | cons first rest =>
    cases kind : first.isWords with
    | true => rw [fused_words kind, fused_words kind, same]
    | false => rw [fused_other kind, fused_other kind, same]

theorem fused_fused {t d : Token} (words : d.isWords = true) (a b : Text) (spans : List Token) :
    fused t a (fused d b spans) = fused t (a ++ b) spans := by
  cases spans with
  | nil =>
    obtain ⟨isWords, raw, text, _⟩ := literalSpan_words words b b
    show fused t a [literalSpan d b b] = [literalSpan t (a ++ b) (a ++ b)]
    rw [fused_words isWords, raw, text]
  | cons first rest =>
    cases kind : first.isWords with
    | true =>
      obtain ⟨isWords, raw, text, _⟩ := literalSpan_words words (b ++ first.raw) (b ++ (viewSpan first).text)
      rw [fused_words kind, fused_words kind, fused_words isWords, raw, text, append_assoc, append_assoc]
    | false =>
      obtain ⟨isWords, raw, text, _⟩ := literalSpan_words words b b
      rw [fused_other kind, fused_other kind, fused_words isWords, raw, text]

theorem fused_apart {spans : List Token} (other : ∀ first ∈ spans.head?, first.isWords = false) (t : Token) (head : Text) :
    fused t head spans = literalSpan t head head :: spans := by
  cases spans with
  | nil => rfl
  | cons first rest => exact fused_other (other first rfl) ..

theorem fused_first (t : Token) (head : Text) (spans : List Token) :
    ∃ raw text rest, fused t head spans = literalSpan t raw text :: rest := by
  cases spans with
  | nil => exact ⟨_, _, _, rfl⟩
  | cons first rest =>
    cases kind : first.isWords with
    | true => exact ⟨_, _, _, fused_words kind ..⟩
    | false => exact ⟨_, _, _, fused_other kind ..⟩

/-! ## The next cut -/

/-- The cut stays right when more text comes. -/
theorem Lawful.more {u z : Text} {p : Settle.Place} (h : Lawful unicode u p)
    (joins : Quick.joins viewSpan p.head (inline unicode [] ((u ++ z).drop p.cut)) = true) : Lawful unicode (u ++ z) p := by
  have list := h.law z joins
  have width : ((inline unicode [] u).take p.index).length = p.index := by
    rw [length_take]; have := h.index; omega
  have less : p.cut ≤ (u ++ z).length := by rw [length_append]; have := h.less; omega
  by_cases none : p.head = []
  · rw [join_none none] at list
    refine ⟨by rw [list, length_append, width]; omega, fun no => absurd none no, less, fun z' joins' => ?_⟩
    rw [append_assoc] at joins' ⊢
    rw [h.law _ joins', join_none none, join_none none, list, take_left' width]
  · obtain ⟨t, item, words⟩ := h.text none
    rw [join_some none item] at list
    obtain ⟨raw, text, rest, eq⟩ := fused_first t p.head (inline unicode [] ((u ++ z).drop p.cut))
    rw [eq] at list
    have item' : (inline unicode [] (u ++ z))[p.index]? = some (literalSpan t raw text) := by
      rw [list, getElem?_append_right (by omega), width, Nat.sub_self]; rfl
    refine ⟨by rw [list, length_append, width]; omega, fun _ => ⟨_, item', (literalSpan_words words ..).1⟩, less,
      fun z' joins' => ?_⟩
    rw [append_assoc] at joins' ⊢
    rw [h.law _ joins', join_some none item, join_some none item', fused_literal words]
    conv => rhs; rw [list, take_left' width]

theorem advance_known {i o : Nat} {known : Text} {found : Settle.Place} {s : Settle.Span} (kind : (s.kind == .text) = true)
    (rest : List Settle.Span) : Settle.advance unicode.toUnicode {} i o known found (s :: rest) =
      (let raw := s.raw.drop known.length
      let limit := Settle.firstOpener unicode.toUnicode {} raw.length none raw
      let word := if s.text == s.raw then Settle.lastWord raw (min limit (raw.length - 1)) else 0
      let found := if word = 0 then found else ⟨i, known ++ raw.take word, o + word⟩
      if limit < raw.length then found
      else Settle.advance unicode.toUnicode {} (i + 1) (o + raw.length) [] found rest) := by
  rw [Settle.advance.eq_def]; dsimp only; rw [ite_eq_left kind]; rfl

theorem advance_other {i o : Nat} {known : Text} {found : Settle.Place} {s : Settle.Span} (kind : (s.kind == .text) = false)
    (rest : List Settle.Span) : Settle.advance unicode.toUnicode {} i o known found (s :: rest) =
      match rest with
      | [] => found
      | next :: _ =>
        if !Settle.selfContained s || (s.raw.getLast?.any Settle.address && next.raw.head?.any Settle.address) then found
        else if if s.kind == .link && s.autolink then
            Settle.spaced next.raw || Settle.urlEnds {} s.raw next.kind next.raw else Settle.settles next.raw then
          Settle.advance unicode.toUnicode {} (i + 1) (o + s.raw.length) [] ⟨i + 1, [], o + s.raw.length⟩ rest
        else if s.kind == .html then Settle.advance unicode.toUnicode {} (i + 1) (o + s.raw.length) [] found rest
        else found := by
  rw [Settle.advance.eq_def]; dsimp only; rw [kind, ite_eq_right Bool.false_ne_true]; cases rest <;> rfl

theorem word_full {raw text : Text} {limit : Nat}
    (some : (if text == raw then Settle.lastWord raw (min limit (raw.length - 1)) else 0) ≠ 0) :
    raw.take (if text == raw then Settle.lastWord raw (min limit (raw.length - 1)) else 0) ≠ [] := by
  rw [← length_pos_iff, length_take]
  by_cases same : text == raw
  · rw [ite_eq_left same] at some ⊢
    obtain ⟨_, _, _, _, here, _⟩ := lastWord_some some
    have := congrArg length here
    rw [length_drop, length_cons] at this; omega
  · rw [ite_eq_right same] at some; exact absurd rfl some

/-- The search finds the same cuts behind other tokens and another text. -/
theorem advance_shift {i o j c : Nat} {found found' : Settle.Place} (spans : List Settle.Span) :
    (Settle.advance unicode.toUnicode {} i o [] found spans = found ∧
      Settle.advance unicode.toUnicode {} (j + i) (c + o) [] found' spans = found') ∨
    ∃ q, i ≤ q.index ∧ (q.index = i → q.head ≠ []) ∧ Settle.advance unicode.toUnicode {} i o [] found spans = q ∧
      Settle.advance unicode.toUnicode {} (j + i) (c + o) [] found' spans = ⟨j + q.index, q.head, c + q.cut⟩ := by
  induction spans generalizing i o found found' with
  | nil => exact .inl ⟨rfl, rfl⟩
  | cons s rest ih =>
    cases kind : s.kind == .text with
    | true =>
      rw [advance_known kind, advance_known kind]
      dsimp only
      rw [length_nil, drop_zero]
      generalize Settle.firstOpener unicode.toUnicode {} s.raw.length none s.raw = limit
      have full := word_full (raw := s.raw) (text := s.text) (limit := limit)
      generalize (if s.text == s.raw then Settle.lastWord s.raw (min limit (s.raw.length - 1)) else 0) = word at full ⊢
      rw [Nat.add_assoc c o word, Nat.add_assoc c o s.raw.length]
      by_cases short : limit < s.raw.length
      · rw [ite_eq_left short, ite_eq_left short]
        by_cases zero : word = 0
        · rw [ite_eq_left zero, ite_eq_left zero]; exact .inl ⟨rfl, rfl⟩
        · rw [ite_eq_right zero, ite_eq_right zero]
          exact .inr ⟨_, Nat.le_refl _, fun _ => full zero, rfl, rfl⟩
      · rw [ite_eq_right short, ite_eq_right short]
        by_cases zero : word = 0
        · rw [ite_eq_left zero, ite_eq_left zero]
          rcases ih (i := i + 1) (o := o + s.raw.length) (found := found) (found' := found') with same | ⟨q, le, _, same⟩
          · exact .inl same
          · exact .inr ⟨q, Nat.le_of_succ_le le, fun eq => by omega, same⟩
        · rw [ite_eq_right zero, ite_eq_right zero]
          rcases ih (i := i + 1) (o := o + s.raw.length) (found := ⟨i, [] ++ s.raw.take word, o + word⟩)
            (found' := ⟨j + i, [] ++ s.raw.take word, c + (o + word)⟩) with same | ⟨q, le, _, same⟩
          · exact .inr ⟨_, Nat.le_refl _, fun _ => full zero, same⟩
          · exact .inr ⟨q, Nat.le_of_succ_le le, fun eq => by omega, same⟩
    | false =>
      rw [advance_other kind, advance_other kind, Nat.add_assoc c o s.raw.length]
      cases rest with
      | nil => exact .inl ⟨rfl, rfl⟩
      | cons next more =>
        dsimp only
        generalize (!Settle.selfContained s || (s.raw.getLast?.any Settle.address && next.raw.head?.any Settle.address)) = bad
        generalize (if s.kind == .link && s.autolink then
          Settle.spaced next.raw || Settle.urlEnds {} s.raw next.kind next.raw else Settle.settles next.raw) = ends
        generalize (s.kind == .html) = html
        cases bad with
        | true => exact .inl ⟨rfl, rfl⟩
        | false =>
          cases ends with
          | true =>
            rcases ih (i := i + 1) (o := o + s.raw.length) (found := ⟨i + 1, [], o + s.raw.length⟩)
              (found' := ⟨j + i + 1, [], c + (o + s.raw.length)⟩) with same | ⟨q, le, _, same⟩
            · exact .inr ⟨_, Nat.le_succ i, fun eq => absurd eq (by simp), same⟩
            · exact .inr ⟨q, Nat.le_of_succ_le le, fun eq => by omega, same⟩
          | false =>
            cases html with
            | true =>
              rcases ih (i := i + 1) (o := o + s.raw.length) (found := found) (found' := found') with same | ⟨q, le, _, same⟩
              · exact .inl same
              · exact .inr ⟨q, Nat.le_of_succ_le le, fun eq => by omega, same⟩
            | false => exact .inl ⟨rfl, rfl⟩

theorem joins_iff {head : Text} {spans : List Token} : Quick.joins viewSpan head spans = true ↔
    (38 ∈ head → ∀ first ∈ spans.head?, first.isWords = true → (viewSpan first).text = first.raw) := by
  unfold Quick.joins
  simp only [Bool.or_eq_true, Bool.not_eq_true', contains_eq_mem, decide_eq_false_iff_not, Option.all_eq_true]
  refine ⟨fun h isIn first eq words => ?_, fun h => ?_⟩
  · have := h.resolve_left (fun no => no isIn) first eq
    rw [bne, viewSpan_kind, words, viewSpan_raw] at this
    exact beq_iff_eq.mp (this.resolve_left Bool.false_ne_true)
  · by_cases isIn : 38 ∈ head
    · refine .inr fun first eq => ?_
      rw [bne, viewSpan_kind, viewSpan_raw]
      cases words : first.isWords with
      | true => rw [h isIn first eq words]; exact .inr (beq_self_eq_true _)
      | false => exact .inl rfl
    · exact .inl isIn

/-- The search from the end of a text token -/
theorem advance_apart {t : Token} {a : Text} {p found : Settle.Place} {spans : List Token} (words : t.isWords = true)
    (other : ∀ first ∈ spans.head?, first.isWords = false) :
    Settle.advance unicode.toUnicode {} p.index p.cut a found ((fused t a spans).map viewSpan) =
      Settle.advance unicode.toUnicode {} (p.index + 1) p.cut [] found (spans.map viewSpan) := by
  obtain ⟨isWords, raw, _⟩ := literalSpan_words words a a
  rw [fused_apart other, map_cons, advance_known (by rw [viewSpan_kind]; exact isWords)]
  dsimp only
  rw [viewSpan_raw, raw, drop_length]
  have zero (b : Bool) : (if b then Settle.lastWord [] (min (Settle.firstOpener unicode.toUnicode {} ([] : Text).length none [])
      (([] : Text).length - 1)) else 0) = 0 := by cases b <;> rfl
  rw [zero]; rfl

/-- The search from a place in a text token -/
theorem advance_inside {t first : Token} {a : Text} {p : Settle.Place} {tail : List Token} (words : t.isWords = true)
    (text : first.isWords = true) :
    ∃ q, Settle.advance unicode.toUnicode {} 0 0 [] .zero ((first :: tail).map viewSpan) = q ∧
      (Settle.advance unicode.toUnicode {} p.index p.cut a p ((fused t a (first :: tail)).map viewSpan) = p ∨
      q.index = 0 ∧ q.head ≠ [] ∧ Settle.advance unicode.toUnicode {} p.index p.cut a p
        ((fused t a (first :: tail)).map viewSpan) = ⟨p.index, a ++ q.head, p.cut + q.cut⟩ ∨
      1 ≤ q.index ∧ Settle.advance unicode.toUnicode {} p.index p.cut a p
        ((fused t a (first :: tail)).map viewSpan) = ⟨p.index + q.index, q.head, p.cut + q.cut⟩) := by
  obtain ⟨isWords, raw, text', _⟩ := literalSpan_words words (a ++ first.raw) (a ++ (viewSpan first).text)
  have same : (a ++ (viewSpan first).text == a ++ first.raw) = ((viewSpan first).text == first.raw) :=
    Bool.eq_iff_iff.mpr (by simp)
  rw [fused_words text, map_cons, map_cons, advance_known (by rw [viewSpan_kind]; exact text),
    advance_known (by rw [viewSpan_kind]; exact isWords)]
  dsimp only
  rw [viewSpan_raw, viewSpan_raw, raw, text', same, drop_left, length_nil, drop_zero, Nat.zero_add, Nat.zero_add]
  generalize Settle.firstOpener unicode.toUnicode {} first.raw.length none first.raw = limit
  have full := word_full (raw := first.raw) (text := (viewSpan first).text) (limit := limit)
  generalize (if (viewSpan first).text == first.raw then Settle.lastWord first.raw (min limit (first.raw.length - 1)) else 0) = word
    at full ⊢
  generalize F : (if word = 0 then Settle.Place.zero else ⟨0, [] ++ first.raw.take word, word⟩) = f
  generalize G : (if word = 0 then p else ⟨p.index, a ++ first.raw.take word, p.cut + word⟩) = g
  have pair : g = p ∨ f.index = 0 ∧ f.head ≠ [] ∧ g = ⟨p.index, a ++ f.head, p.cut + f.cut⟩ := by
    by_cases zero : word = 0
    · rw [ite_eq_left zero] at G; exact .inl G.symm
    · rw [ite_eq_right zero] at F G
      subst F G
      exact .inr ⟨rfl, full zero, rfl⟩
  by_cases short : limit < first.raw.length
  · rw [ite_eq_left short, ite_eq_left short]
    exact ⟨_, rfl, pair.imp_right .inl⟩
  · rw [ite_eq_right short, ite_eq_right short, Nat.zero_add]
    rcases advance_shift (unicode := unicode) (i := 1) (o := first.raw.length) (j := p.index) (c := p.cut) (found := f)
      (found' := g) (tail.map viewSpan) with ⟨one, two⟩ | ⟨q, le, _, one, two⟩
    · exact ⟨f, one, by rw [two]; exact pair.imp_right .inl⟩
    · exact ⟨q, one, .inr (.inr ⟨le, two⟩)⟩

theorem join_add (i k c c' : Nat) (head : Text) (old spans : List Token) :
    Quick.join viewSpan literalSpan ⟨i + k, head, c⟩ old spans =
      old.take i ++ Quick.join viewSpan literalSpan ⟨k, head, c'⟩ (old.drop i) spans := by
  unfold Quick.join
  dsimp only
  rw [take_add, append_assoc, getElem?_drop]

/-- The cut `q` of the tokens `spans` is `k` and `head` after `f` joined the old head `a` with them. -/
structure Carried (q : Settle.Place) (a : Text) (f : List Token → List Token) (spans : List Token) (k : Nat) (head : Text) :
    Prop where
  index : k ≤ (f spans).length
  text : head ≠ [] → ∃ t, (f spans)[k]? = some t ∧ t.isWords = true
  same : ∀ more, f (Quick.join viewSpan literalSpan q spans more) =
    Quick.join viewSpan literalSpan ⟨k, head, 0⟩ (f spans) more
  joins : ∀ more, Quick.joins viewSpan head more = true → Quick.joins viewSpan q.head more = true ∧
    Quick.joins viewSpan a (Quick.join viewSpan literalSpan q spans more) = true

/-- The cut behind the old one is lawful. -/
theorem Lawful.carry {u : Text} {p q : Settle.Place} {f : List Token → List Token} {k : Nat} {head : Text}
    (h : Lawful unicode u p) (rest : Lawful unicode (u.drop p.cut) q)
    (carried : Carried q p.head f (inline unicode [] (u.drop p.cut)) k head)
    (shape : ∀ spans, Quick.join viewSpan literalSpan p (inline unicode [] u) spans =
      (inline unicode [] u).take p.index ++ f spans)
    (behind : (inline unicode [] u).drop p.index = f (inline unicode [] (u.drop p.cut))) :
    Lawful unicode u ⟨p.index + k, head, p.cut + q.cut⟩ := by
  have index := carried.index
  have less := rest.less
  have less' := h.less
  have index' := h.index
  rw [length_drop] at less
  rw [← behind, length_drop] at index
  refine ⟨by show p.index + k ≤ _; omega, fun full => ?_, by show p.cut + q.cut ≤ _; omega, fun z joins => ?_⟩
  · have text := carried.text full
    rw [← behind, getElem?_drop] at text
    exact text
  · have place : (u ++ z).drop (p.cut + q.cut) = (u.drop p.cut ++ z).drop q.cut := by
      rw [← drop_drop, drop_append_of_le_length less']
    dsimp only at joins ⊢
    rw [place] at joins ⊢
    obtain ⟨one, two⟩ := carried.joins _ joins
    rw [← rest.law z one, ← drop_append_of_le_length less'] at two
    rw [h.law z two, shape, drop_append_of_le_length less', rest.law z one, carried.same, join_add _ _ _ 0, behind]

theorem carried_none {u : Text} {q : Settle.Place} (h : Lawful unicode u q) :
    Carried q [] id (inline unicode [] u) q.index q.head :=
  ⟨h.index, h.text, fun _ => rfl, fun _ joins => ⟨joins, rfl⟩⟩

/-- The new cut is in the text token that the old one is in. -/
theorem carried_word {t first : Token} {rest : List Token} {q : Settle.Place} {a : Text} (words : t.isWords = true)
    (text : first.isWords = true) (zero : q.index = 0) (full : q.head ≠ []) :
    Carried q a (fused t a) (first :: rest) 0 (a ++ q.head) := by
  have inside (more : List Token) : Quick.join viewSpan literalSpan q (first :: rest) more = fused first q.head more := by
    rw [join_some full (by rw [zero]; rfl), zero]; rfl
  have item : (fused t a (first :: rest))[0]? = some (literalSpan t (a ++ first.raw) (a ++ (viewSpan first).text)) := by
    rw [fused_words text]; rfl
  refine ⟨Nat.zero_le _, fun _ => ⟨_, item, (literalSpan_words words ..).1⟩, fun more => ?_, fun more joins => ?_⟩
  · rw [inside, fused_fused text, join_some (by simp [full]) item, fused_literal words]; rfl
  · rw [inside]
    rw [joins_iff] at joins
    rw [joins_iff, joins_iff]
    refine ⟨fun isIn => joins (mem_append_right _ isIn), fun isIn d first' _ => ?_⟩
    cases more with
    | nil =>
      obtain rfl := Option.some.inj first'
      obtain ⟨_, raw, text, _⟩ := literalSpan_words text q.head q.head
      rw [raw, text]
    | cons y more =>
      cases kind : y.isWords with
      | true =>
        rw [fused_words kind] at first'
        obtain rfl := Option.some.inj first'
        obtain ⟨_, raw, text, _⟩ := literalSpan_words text (q.head ++ y.raw) (q.head ++ (viewSpan y).text)
        rw [raw, text, joins (mem_append_left _ isIn) y rfl kind]
      | false =>
        rw [fused_other kind] at first'
        obtain rfl := Option.some.inj first'
        obtain ⟨_, raw, text, _⟩ := literalSpan_words text q.head q.head
        rw [raw, text]

/-- The new cut is behind the text token that the old one is in. -/
theorem carried_later {t first : Token} {rest : List Token} {q : Settle.Place} {a : Text}
    (text : first.isWords = true) (pos : 1 ≤ q.index) (index : q.index ≤ (first :: rest).length)
    (item : q.head ≠ [] → ∃ t, (first :: rest)[q.index]? = some t ∧ t.isWords = true)
    (joins : Quick.joins viewSpan a (first :: rest) = true) : Carried q a (fused t a) (first :: rest) q.index q.head := by
  obtain ⟨⟨k, head, c⟩, rfl⟩ : ∃ q' : Settle.Place, q = ⟨1 + q'.index, q'.head, q'.cut⟩ :=
    ⟨⟨q.index - 1, q.head, q.cut⟩, by rw [show 1 + (q.index - 1) = q.index by omega]⟩
  have step (d : Token) (c' : Nat) (more : List Token) : Quick.join viewSpan literalSpan ⟨1 + k, head, c'⟩ (d :: rest) more =
      d :: Quick.join viewSpan literalSpan ⟨k, head, 0⟩ rest more := by rw [join_add _ _ _ 0]; rfl
  have shift (d : Token) : (d :: rest)[1 + k]? = rest[k]? := by rw [Nat.add_comm]; rfl
  dsimp only at index item ⊢
  refine ⟨by rw [fused_words text]; exact index, fun full => ?_, fun more => ?_, fun more joins' => ⟨joins', ?_⟩⟩
  · rw [fused_words text, shift, ← shift first]; exact item full
  · rw [step, fused_words text, fused_words text, step]
  · rw [step]
    rw [joins_iff] at joins ⊢
    exact joins

/-- The old cut is at the end of a text token. -/
theorem carried_other {t : Token} {spans : List Token} {q : Settle.Place} {a : Text}
    (other : ∀ first ∈ spans.head?, first.isWords = false) (pos : 1 ≤ q.index) (index : q.index ≤ spans.length)
    (item : q.head ≠ [] → ∃ t, spans[q.index]? = some t ∧ t.isWords = true)
    (joins : Quick.joins viewSpan a spans = true) : Carried q a (fused t a) spans (1 + q.index) q.head := by
  cases spans with
  | nil => simp only [length_nil] at index; omega
  | cons first rest =>
    have kind : first.isWords = false := other first rfl
    have step (d : Token) (more : List Token) : Quick.join viewSpan literalSpan ⟨1 + q.index, q.head, 0⟩ (d :: first :: rest) more =
        d :: Quick.join viewSpan literalSpan q (first :: rest) more := by rw [join_add _ _ _ q.cut]; rfl
    have shift (d : Token) : (d :: first :: rest)[1 + q.index]? = (first :: rest)[q.index]? := by rw [Nat.add_comm]; rfl
    obtain ⟨more', start⟩ : ∃ f : List Token → List Token, ∀ more,
        Quick.join viewSpan literalSpan q (first :: rest) more = first :: f more := by
      obtain ⟨k, size⟩ : ∃ k, q.index = 1 + k := ⟨q.index - 1, by omega⟩
      refine ⟨fun more => Quick.join viewSpan literalSpan ⟨k, q.head, 0⟩ rest more, fun more => ?_⟩
      have := join_add 1 k q.cut 0 q.head (first :: rest) more
      rw [← size] at this
      exact this
    refine ⟨by rw [fused_other kind, length_cons]; omega, fun full => ?_, fun more => ?_, fun more joins' => ⟨joins', ?_⟩⟩
    · rw [fused_other kind, shift]; exact item full
    · rw [start, fused_other kind, fused_other kind, step, start]
    · rw [start]
      rw [joins_iff] at joins ⊢
      exact joins

/-- The next cut that the stream finds from a lawful one is lawful. -/
theorem next_lawful (sound : unicode.Sound) {u : Text} {p : Settle.Place} (h : Lawful unicode u p)
    (joins : Quick.joins viewSpan p.head (inline unicode [] (u.drop p.cut)) = true) :
    Lawful unicode u (p.next unicode.toUnicode {} ((inline unicode [] u).map viewSpan)) := by
  have list := h.law [] (by rw [append_nil]; exact joins)
  rw [append_nil] at list
  have width : ((inline unicode [] u).take p.index).length = p.index := by
    rw [length_take]; have := h.index; omega
  have rest := first_lawful sound (u.drop p.cut)
  unfold Settle.Place.next at rest ⊢
  rw [← map_drop] at rest ⊢
  change Lawful _ _ (Settle.advance unicode.toUnicode {} 0 0 [] .zero ((inline unicode [] (u.drop p.cut)).map viewSpan)) at rest
  by_cases none : p.head = []
  · have behind : (inline unicode [] u).drop p.index = inline unicode [] (u.drop p.cut) := by
      have := congrArg (List.drop p.index) list
      rw [join_none none, drop_left' width] at this
      exact this
    rw [behind, none]
    rcases advance_shift (unicode := unicode) (i := 0) (o := 0) (j := p.index) (c := p.cut) (found := .zero) (found' := p)
      ((inline unicode [] (u.drop p.cut)).map viewSpan) with ⟨_, same⟩ | ⟨q, _, _, eq, same⟩
    · rw [Nat.add_zero, Nat.add_zero] at same
      rw [same]; exact h
    · rw [Nat.add_zero, Nat.add_zero] at same
      rw [eq] at rest
      rw [same]; exact h.carry rest (none ▸ carried_none rest) (join_none none) behind
  · obtain ⟨t, item, words⟩ := h.text none
    have behind : (inline unicode [] u).drop p.index = fused t p.head (inline unicode [] (u.drop p.cut)) := by
      have := congrArg (List.drop p.index) list
      rw [join_some none item, drop_left' width] at this
      exact this
    have carry {q : Settle.Place} {k : Nat} {head : Text} (rest : Lawful unicode (u.drop p.cut) q)
        (carried : Carried q p.head (fused t p.head) (inline unicode [] (u.drop p.cut)) k head) :=
      h.carry rest carried (join_some none item) behind
    rw [behind]
    by_cases other : ∀ first ∈ (inline unicode [] (u.drop p.cut)).head?, first.isWords = false
    · rw [advance_apart words other]
      rcases advance_shift (unicode := unicode) (i := 0) (o := 0) (j := p.index + 1) (c := p.cut) (found := .zero) (found' := p)
        ((inline unicode [] (u.drop p.cut)).map viewSpan) with ⟨_, same⟩ | ⟨q, _, full, eq, same⟩
      · rw [Nat.add_zero (p.index + 1), Nat.add_zero p.cut] at same
        rw [same]; exact h
      · rw [Nat.add_zero (p.index + 1), Nat.add_zero p.cut] at same
        rw [eq] at rest
        have pos : 1 ≤ q.index := by
          refine Nat.pos_of_ne_zero fun zero => ?_
          obtain ⟨d, here, isWords⟩ := rest.text (full zero)
          rw [zero, ← head?_eq_getElem?] at here
          rw [other d here] at isWords
          contradiction
        rw [same, Nat.add_assoc]
        exact carry rest (carried_other other pos rest.index rest.text joins)
    · obtain ⟨first, tail, list', text⟩ : ∃ first tail, inline unicode [] (u.drop p.cut) = first :: tail ∧
          first.isWords = true := by
        cases list' : inline unicode [] (u.drop p.cut) with
        | nil => rw [list'] at other; exact absurd (fun _ h => by contradiction) other
        | cons first tail =>
          refine ⟨first, tail, rfl, ?_⟩
          rw [list'] at other
          refine Decidable.byContradiction fun no => other fun d h => ?_
          obtain rfl := Option.some.inj h
          exact Bool.eq_false_iff.mpr no
      obtain ⟨q, eq, place⟩ := advance_inside (unicode := unicode) (a := p.head) (p := p) (tail := tail) words text
      rw [list', eq] at rest
      rw [list'] at carry joins ⊢
      rcases place with same | ⟨zero, full, same⟩ | ⟨pos, same⟩
      · rw [same]; exact h
      · rw [same]; exact carry rest (carried_word words text zero full)
      · rw [same]
        refine carry rest (carried_later text pos ?_ ?_ joins)
        · rw [← list']; exact rest.index
        · rw [← list']; exact rest.text

/-! ## The stream -/

/-- Each cut that the stream reaches is lawful for the text in which it was found. -/
theorem reached_lawful (sound : unicode.Sound) {old : Text} {cut : Settle.Place}
    (h : Quick.Reached unicode.toUnicode viewSpan {} (inline unicode []) old cut) : Lawful unicode (Quick.text old) cut := by
  induction h with
  | zero raw => exact zero_lawful _
  | next _ continues ih =>
    obtain ⟨more, joins⟩ := Bool.and_eq_true_iff.mp continues
    obtain ⟨z, eq⟩ := (of_decide_eq_true (Bool.and_eq_true_iff.mp more).2).2
    rw [← eq] at joins ⊢
    exact next_lawful sound (ih.more joins) joins

/-- More text in a paragraph changes nothing before a cut that the stream finds. -/
theorem resume_law (sound : unicode.Sound) : ∀ old more cut,
    Quick.Reached unicode.toUnicode viewSpan {} (inline unicode []) old cut →
    Quick.continues unicode.toUnicode viewSpan (inline unicode []) cut old more = true →
    inline unicode [] (Quick.text more) = Quick.join viewSpan literalSpan cut (inline unicode [] (Quick.text old))
      (inline unicode [] ((Quick.text more).drop cut.cut)) := by
  intro old more cut reached continues
  obtain ⟨more, joins⟩ := Bool.and_eq_true_iff.mp continues
  obtain ⟨z, eq⟩ := (of_decide_eq_true (Bool.and_eq_true_iff.mp more).2).2
  rw [← eq] at joins ⊢
  exact (reached_lawful sound reached).law z joins

end Incremental.Marked
