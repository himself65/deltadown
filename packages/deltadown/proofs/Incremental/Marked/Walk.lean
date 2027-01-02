import Incremental.Marked.Settled

/-!
# The walk of `Settle.advance`

At each cut that `advance` finds in the tokens of a text, the tokens of a longer text are the
tokens before the cut and the tokens of the text behind it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- No later text changes anything before this cut. -/
structure Lawful (unicode : Unicode) (u : Text) (cut : Settle.Place) : Prop where
  index : cut.index ≤ (inline unicode [] u).length
  text : cut.head ≠ [] → ∃ t, (inline unicode [] u)[cut.index]? = some t ∧ t.isWords = true
  less : cut.cut ≤ u.length
  law : ∀ z, Quick.joins viewSpan cut.head (inline unicode [] ((u ++ z).drop cut.cut)) = true →
    inline unicode [] (u ++ z) =
      Quick.join viewSpan literalSpan cut (inline unicode [] u) (inline unicode [] ((u ++ z).drop cut.cut))

theorem inline_later (t : Text) : inline unicode [] t = later unicode t 0 none := by
  rw [inline_out]; rfl

theorem viewSpan_kind (a : Token) : ((viewSpan a).kind == .text) = a.isWords := by
  obtain ⟨raw, info, children⟩ := a
  cases info with
  | link isImage => cases isImage <;> rfl
  | _ => rfl

/-- `Quick.join` joins a text with the rest as the pass does. -/
theorem glue_join {t head raw text : Text} {e : Option Bool} (calm : e.getD false = false) :
    glue (.node head (.words head e) []) (inline unicode [] t) =
      match some (Token.node raw (.words text e) []), inline unicode [] t with
      | none, _ => inline unicode [] t
      | some span, [] => [literalSpan span head head]
      | some span, first :: rest =>
        if (viewSpan first).kind == .text then
          literalSpan span (head ++ (viewSpan first).raw) (head ++ (viewSpan first).text) :: rest
        else literalSpan span head head :: inline unicode [] t := by
  cases list : inline unicode [] t with
  | nil => rfl
  | cons first rest =>
    dsimp only
    rw [viewSpan_kind]
    cases words : first.isWords with
    | true =>
      obtain ⟨r, info, children⟩ := first
      cases info <;> first | contradiction | skip
      rw [inline_later] at list
      obtain ⟨rfl, calm'⟩ := later_calm list
      rw [glue, Token.join, ite_eq_left (by rw [calm, calm']; rfl)]
      rfl
    | false => exact glue_cons (.inr fun d h => by obtain rfl := Option.some.inj h; exact words)

theorem lastWord_some {raw : Text} {k : Nat} (some : Settle.lastWord raw k ≠ 0) : Settle.lastWord raw k ≤ k ∧
    ∃ w v s, raw.drop (Settle.lastWord raw k - 1) = w :: v :: s ∧ Settle.word w v = true := by
  induction k with
  | zero => exact absurd rfl some
  | succ k ih =>
    have further (eq : Settle.lastWord raw (k + 1) = Settle.lastWord raw k) : Settle.lastWord raw (k + 1) ≤ k + 1 ∧
        ∃ w v s, raw.drop (Settle.lastWord raw (k + 1) - 1) = w :: v :: s ∧ Settle.word w v = true := by
      rw [eq] at some ⊢
      obtain ⟨le, rest⟩ := ih some
      exact ⟨Nat.le_succ_of_le le, rest⟩
    cases here : raw.drop k with
    | nil => exact further (by rw [Settle.lastWord, here])
    | cons w t =>
      cases t with
      | nil => exact further (by rw [Settle.lastWord, here])
      | cons v s =>
        by_cases word : Settle.word w v = true
        · have eq : Settle.lastWord raw (k + 1) = k + 1 := by rw [Settle.lastWord, here]; exact ite_eq_left word
          rw [eq]
          exact ⟨Nat.le_refl _, w, v, s, here, word⟩
        · exact further (by rw [Settle.lastWord, here]; exact ite_eq_right word)

/-! ## The walk -/

/-- The walk is at the token `i`, which starts at the place `o`. `m` is the mask before it. -/
structure Walked (unicode : Unicode) (u m : Text) (i o : Nat) : Prop where
  size : m.length = o
  less : o ≤ u.length
  masked : ∀ z, veil unicode (u ++ z) = m ++ scan unicode false ((u ++ z).drop o)
  index : i ≤ (inline unicode [] u).length
  rest : later unicode u o none = (inline unicode [] u).drop i
  same : ∀ z, inline unicode [] (u ++ z) = (inline unicode [] u).take i ++ later unicode (u ++ z) o none

theorem Walked.stand {u m : Text} {i o n : Nat} (h : Walked unicode u m i o) (quiet : Quiet unicode none n (u.drop o)) :
    Stand unicode u o n none m fun _ => none :=
  ⟨quiet, h.less, h.size, h.masked, fun _ h => by contradiction, fun _ h => by contradiction⟩

/-- The cut at the start of a word in a text token -/
theorem text_lawful (sound : unicode.Sound) {u m raw text : Text} {e : Option Bool}
    {children more : List Token} {i o n : Nat} (h : Walked unicode u m i o)
    (here : (inline unicode [] u).drop i = .node raw (.words text e) children :: more) (quiet : Quiet unicode none n raw)
    (some : Settle.lastWord raw (min n (raw.length - 1)) ≠ 0) (same : text = raw) :
    Lawful unicode u ⟨i, raw.take (Settle.lastWord raw (min n (raw.length - 1))),
      o + Settle.lastWord raw (min n (raw.length - 1))⟩ := by
  obtain ⟨le, w, v, s, word, start⟩ := lastWord_some some
  generalize Settle.lastWord raw (min n (raw.length - 1)) = k at some le word
  subst same
  have list := h.rest.trans here
  obtain ⟨rfl, calm⟩ := later_calm list
  have less : o < u.length := by
    refine Nat.lt_of_not_le fun le => ?_
    rw [later_end le] at list; contradiction
  have part : text <+: u.drop o := by
    obtain ⟨_, _, eq, part, _⟩ := later_raw (unicode := unicode) less none
    rw [list] at eq
    cases eq
    exact part
  obtain ⟨y, split⟩ := part
  have width := congrArg length split
  rw [length_append, length_drop] at width
  have units := word_apart start
  have place : u.drop (o + k - 1) = w :: v :: (s ++ y) := by
    rw [show o + k - 1 = o + (k - 1) by omega, ← drop_drop, ← split, drop_append_of_le_length (by omega), word]; rfl
  have front : (u.drop o).take k = text.take k := by rw [← split]; exact take_append_of_le_length (by omega)
  have quiet : Quiet unicode none k (u.drop o) := by
    rw [← split]
    refine (quiet.more y).part (by omega) (.inr fun x eq mark => units.soft (.inr (.inr ?_)))
    have : (text ++ y)[k - 1]? = Option.some w := by
      rw [← head?_drop, drop_append_of_le_length (by omega), word]; rfl
    rw [this] at eq
    exact Option.some.inj eq ▸ mark
  have item : (inline unicode [] u)[i]? = Option.some (.node text (.words text e) []) := by rw [← head?_drop, here]; rfl
  refine ⟨h.index, fun _ => ⟨_, item, rfl⟩, by show o + k ≤ u.length; omega, fun z joins => ?_⟩
  have full : text.take k ≠ [] := by rw [← length_pos_iff, length_take]; omega
  have cut := text_cut sound (h.stand quiet) (.inl fun _ => rfl) (by omega) (by omega) list place start (z := z)
    (by rw [front]; exact joins)
  rw [h.same, cut, front, glue_join (raw := text) (text := text) calm]
  unfold Quick.join
  dsimp only
  rw [ite_eq_right full, item]
  cases inline unicode [] ((u ++ z).drop (o + k)) <;> rfl

/-- One step of `Settle.advance` over a token that is no text -/
theorem advance_span {i o : Nat} {found : Settle.Place} {a : Token} (other : a.isWords = false) (rest : List Token) :
    Settle.advance unicode.toUnicode {} i o [] found ((a :: rest).map viewSpan) = found ∨
      ∃ c more found', rest = c :: more ∧ Accepts a c ∧
        Settle.advance unicode.toUnicode {} i o [] found ((a :: rest).map viewSpan) =
          Settle.advance unicode.toUnicode {} (i + 1) (o + a.raw.length) [] found' (rest.map viewSpan) ∧
        (found' = found ∨ Settle.settles c.raw = true ∧ found' = ⟨i + 1, [], o + a.raw.length⟩) := by
  rw [map_cons, Settle.advance.eq_def]
  dsimp only
  rw [viewSpan_kind, other, ite_eq_right Bool.false_ne_true]
  cases rest with
  | nil => exact .inl rfl
  | cons c more =>
    rw [map_cons]
    dsimp only
    rw [viewSpan_raw, viewSpan_raw]
    split
    · exact .inl rfl
    · rename_i fits
      obtain ⟨whole, apart⟩ := Bool.or_eq_false_iff.mp (Bool.eq_false_iff.mpr fits)
      have whole : Settle.selfContained (viewSpan a) = true := by simpa using whole
      have bare (kind : Settle.Kind) : Settle.urlEnds {} a.raw kind c.raw = false := rfl
      rw [bare, Bool.or_false]
      by_cases ends : (if (viewSpan a).kind == .link && (viewSpan a).autolink then Settle.spaced c.raw
        else Settle.settles c.raw) = true
      · have settles : Settle.settles c.raw = true := by
          cases auto : (viewSpan a).kind == .link && (viewSpan a).autolink with
          | true =>
            rw [auto, ite_eq_left rfl] at ends
            unfold Settle.settles; rw [ends]; rfl
          | false => rw [auto] at ends; exact ends
        rw [ite_eq_left ends]
        exact .inr ⟨c, more, _, rfl, ⟨whole, apart, .inr ends⟩, rfl, .inr ⟨settles, rfl⟩⟩
      · rw [ite_eq_right ends]
        split
        · rename_i html
          exact .inr ⟨c, more, _, rfl, ⟨whole, apart, .inl html⟩, rfl, .inl rfl⟩
        · exact .inl rfl

theorem advance_words {i o : Nat} {found : Settle.Place} {raw text : Text} {e : Option Bool} {children : List Token}
    (rest : List Token) :
    Settle.advance unicode.toUnicode {} i o [] found ((.node raw (.words text e) children :: rest).map viewSpan) =
      (let limit := Settle.firstOpener unicode.toUnicode {} raw.length none raw
      let word := if text == raw then Settle.lastWord raw (min limit (raw.length - 1)) else 0
      let found := if word = 0 then found else ⟨i, raw.take word, o + word⟩
      if limit < raw.length then found
      else Settle.advance unicode.toUnicode {} (i + 1) (o + raw.length) [] found (rest.map viewSpan)) := by
  rw [map_cons, Settle.advance.eq_def]; rfl

/-- One step of `Settle.advance` over a text -/
theorem advance_text (sound : unicode.Sound) {i o : Nat} {found : Settle.Place} {raw text : Text}
    {e : Option Bool} {children : List Token} (rest : List Token) :
    ∃ n found', Quiet unicode none n raw ∧
      (found' = found ∨ text = raw ∧ Settle.lastWord raw (min n (raw.length - 1)) ≠ 0 ∧
        found' = ⟨i, raw.take (Settle.lastWord raw (min n (raw.length - 1))),
          o + Settle.lastWord raw (min n (raw.length - 1))⟩) ∧
      (Settle.advance unicode.toUnicode {} i o [] found ((.node raw (.words text e) children :: rest).map viewSpan) = found' ∨
        n = raw.length ∧ Settle.advance unicode.toUnicode {} i o [] found
          ((.node raw (.words text e) children :: rest).map viewSpan) =
            Settle.advance unicode.toUnicode {} (i + 1) (o + raw.length) [] found' (rest.map viewSpan)) := by
  have quiet := quiet_opener sound (fuel := raw.length) (b := none) (s := raw) (fun _ _ h => by contradiction)
  have le := quiet.length
  rw [advance_words]
  dsimp only
  generalize Settle.firstOpener unicode.toUnicode {} raw.length none raw = n at quiet le
  refine ⟨n, if (if text == raw then Settle.lastWord raw (min n (raw.length - 1)) else 0) = 0 then found
    else ⟨i, raw.take (if text == raw then Settle.lastWord raw (min n (raw.length - 1)) else 0),
      o + if text == raw then Settle.lastWord raw (min n (raw.length - 1)) else 0⟩, quiet, ?_, ?_⟩
  · by_cases same : text == raw
    · rw [ite_eq_left same]
      by_cases zero : Settle.lastWord raw (min n (raw.length - 1)) = 0
      · exact .inl (ite_eq_left zero)
      · exact .inr ⟨beq_iff_eq.mp same, zero, ite_eq_right zero⟩
    · rw [ite_eq_right same]
      exact .inl rfl
  · by_cases short : n < raw.length
    · rw [ite_eq_left short]; exact .inl rfl
    · rw [ite_eq_right short]; exact .inr ⟨by omega, rfl⟩

/-- The walk goes over a span that settles. `same` says what comes before the span. -/
theorem span_walk (sound : unicode.Sound) {u m : Text} {i o n : Nat} {w : Option UInt16}
    {β : Text → Option Nat} {a c : Token} {more : List Token} (stand : Stand unicode u o n w m β) (steady : Steady u o w β)
    (start : later unicode u o (β []) = a :: c :: more) (other : a.isWords = false) (ok : Accepts a c)
    (here : (inline unicode [] u).drop i = a :: c :: more)
    (same : ∀ z rest, later unicode (u ++ z) o (β z) = a :: rest →
      inline unicode [] (u ++ z) = (inline unicode [] u).take i ++ a :: rest) :
    (∃ m', Walked unicode u m' (i + 1) (o + a.raw.length)) ∧
      (Settle.settles c.raw = true → Lawful unicode u ⟨i + 1, [], o + a.raw.length⟩) := by
  obtain ⟨m', crossed⟩ := span_step sound stand steady start other ok
  have front : (inline unicode [] u).take (i + 1) = (inline unicode [] u).take i ++ [a] := by
    rw [take_add_one, ← head?_drop, here]; rfl
  have behind : (inline unicode [] u).drop (i + 1) = c :: more := by rw [← drop_drop, here]; rfl
  have index : i + 1 ≤ (inline unicode [] u).length := by
    have := congrArg length here
    rw [length_drop, length_cons, length_cons] at this; omega
  have whole (z : Text) : inline unicode [] (u ++ z) = (inline unicode [] u).take (i + 1) ++
      later unicode (u ++ z) (o + a.raw.length) none := by
    rw [same z _ (crossed.same z), front, append_assoc]; rfl
  refine ⟨⟨m', crossed.size, Nat.le_of_lt crossed.less, crossed.masked, index, crossed.rest.trans behind.symm, whole⟩,
    fun settles => ⟨index, fun no => absurd rfl no, Nat.le_of_lt crossed.less, fun z _ => ?_⟩⟩
  rw [whole z, crossed.inline sound ok settles]
  rfl

/-- Each cut that `Settle.advance` finds is lawful. -/
theorem advance_lawful (sound : unicode.Sound) {u m : Text} {i o : Nat} {found : Settle.Place}
    (walked : Walked unicode u m i o) (lawful : Lawful unicode u found) :
    Lawful unicode u (Settle.advance unicode.toUnicode {} i o [] found (((inline unicode [] u).drop i).map viewSpan)) := by
  generalize size : (inline unicode [] u).length - i = k
  induction k using Nat.strongRecOn generalizing m i o found with
  | ind k ih =>
    cases here : (inline unicode [] u).drop i with
    | nil => exact lawful
    | cons a rest =>
      have shorter := congrArg length here
      rw [length_drop, length_cons] at shorter
      cases words : a.isWords with
      | false =>
        rcases advance_span (unicode := unicode) (i := i) (o := o) (found := found) words rest with eq |
          ⟨c, more, found', rfl, ok, eq, new⟩
        · rw [eq]; exact lawful
        · rw [eq]
          obtain ⟨⟨m', walked'⟩, settled⟩ := span_walk sound (walked.stand .nil) (.inl fun _ => rfl)
            (walked.rest.trans here) words ok here fun z rest eq => by rw [walked.same, eq]
          have behind : (inline unicode [] u).drop (i + 1) = c :: more := by rw [← drop_drop, here]; rfl
          rw [← behind]
          refine ih _ (by omega) walked' ?_ rfl
          rcases new with rfl | ⟨settles, rfl⟩
          · exact lawful
          · exact settled settles
      | true =>
        obtain ⟨raw, info, children⟩ := a
        cases info <;> first | contradiction | skip
        rename_i text e
        have list := walked.rest.trans here
        obtain ⟨n, found', quiet, new, eq⟩ := advance_text sound (i := i) (o := o) (found := found) (raw := raw) (text := text)
          (e := e) (children := children) rest
        have lawful' : Lawful unicode u found' := by
          rcases new with rfl | ⟨same, some, rfl⟩
          · exact lawful
          · exact text_lawful sound walked here quiet some same
        rcases eq with eq | ⟨rfl, eq⟩
        · rw [eq]; exact lawful'
        rw [eq]
        cases rest with
        | nil => exact lawful'
        | cons c more =>
          obtain ⟨apart, b', next⟩ : (∀ t ∈ (c :: more).head?, t.isWords = false) ∧
            ∃ b', later unicode u (o + raw.length) b' = c :: more := later_after list words
          have other : c.isWords = false := apart c rfl
          rcases advance_span (unicode := unicode) (i := i + 1) (o := o + raw.length) (found := found') other more with eq |
            ⟨d, more, found'', rfl, ok, eq, new⟩
          · rw [eq]; exact lawful'
          rw [eq]
          obtain ⟨rfl, calm⟩ := later_calm list
          have less : o < u.length := by
            refine Nat.lt_of_not_le fun le => ?_
            rw [later_end le] at list; contradiction
          obtain ⟨part, full⟩ : raw <+: u.drop o ∧ raw ≠ [] := by
            obtain ⟨_, _, eq, part, full, _⟩ := later_raw (unicode := unicode) less none
            rw [list] at eq
            cases eq
            exact ⟨part, full rfl⟩
          have stand := walked.stand (n := raw.length) (by obtain ⟨y, split⟩ := part; rw [← split]; exact quiet.more y)
          have mask := stand.masked []
          rw [append_nil, stand.quiet.masked sound, ← append_assoc, drop_drop] at mask
          obtain ⟨_, token, _⟩ := later_other next other
          obtain ⟨_, _, part'⟩ := span_next mask next other ok.whole
          have other' : (pieceOf unicode u (o + raw.length) b').token.isWords = false := by rw [token]; exact other
          have guard : Guard u (o + raw.length) :=
            span_guard mask rfl other' (by rw [token]; exact ok) (by rw [token]; exact part')
          obtain ⟨w, m', β', stand', steady', next', same'⟩ := text_whole sound stand (.inl fun _ => rfl) full list guard
            (fun p b next bang => span_image other' next bang) apart
          have behind : (inline unicode [] u).drop (i + 1) = c :: d :: more := by rw [← drop_drop, here]; rfl
          have front : (inline unicode [] u).take (i + 1) = (inline unicode [] u).take i ++ [.node raw (.words text e) []] := by
            rw [take_add_one, ← head?_drop, here]; rfl
          obtain ⟨⟨m'', walked'⟩, settled⟩ := span_walk sound stand' steady' next' other ok behind fun z rest eq => by
            rw [walked.same, same', eq, glue_cons (.inr fun t h => by obtain rfl := Option.some.inj h; exact other), front,
              append_assoc]; rfl
          have behind' : (inline unicode [] u).drop (i + 1 + 1) = d :: more := by rw [← drop_drop, behind]; rfl
          rw [← behind']
          refine ih _ (by omega) walked' ?_ rfl
          rcases new with rfl | ⟨settles, rfl⟩
          · exact lawful'
          · exact settled settles

theorem zero_lawful (u : Text) : Lawful unicode u .zero :=
  ⟨Nat.zero_le _, fun no => absurd rfl no, Nat.zero_le _, fun _ _ => rfl⟩

/-- The cut that `Settle.advance` finds in a new text is lawful. -/
theorem first_lawful (sound : unicode.Sound) (u : Text) :
    Lawful unicode u (Settle.Place.next unicode.toUnicode .zero {} ((inline unicode [] u).map viewSpan)) := by
  refine advance_lawful sound (m := []) (i := 0) (o := 0) ⟨rfl, Nat.zero_le _, fun z => ?_, Nat.zero_le _, ?_,
    fun z => ?_⟩ (zero_lawful u)
  · exact veil_scan ..
  · exact (inline_later u).symm
  · exact inline_later _

end Incremental.Marked
