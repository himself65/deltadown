import Incremental.Marked.Words
import Incremental.Marked.Spans
import Incremental.Quick

/-!
# A cut in a text token, and a whole text token

At the start of a word the pass over a longer text is the first part of the token, and
then the pass over the rest. A token that is quiet up to its end is the same with every text
after it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- What the rule for the start of a word says about the units before and after it. -/
structure WordStart (w v : UInt16) : Prop where
  passes : Passes w v
  neutral : Marked.neutral w = true
  outside : Settle.address w = false ∧ w ≠ 92 ∧ webUnit w = false
  decides : letter w = false ∧ w ≠ 58 ∧ w ≠ 47
  soft : ¬(w = 91 ∨ w = 33 ∨ runMark w)
  low : Plain.low w = false
  full : blankUnit v = false
  calm : w = 32 ∨ w = 10 ∨ Settle.opens v = false

theorem word_apart {w v : UInt16} (h : Settle.word w v = true) : WordStart w v := by
  have full {v : UInt16} (h : BlockCuts.space v = false) : blankUnit v = false := by
    rw [Bool.eq_false_iff] at h ⊢
    intro blank
    refine h ?_
    simp only [blankUnit, Bool.or_eq_true, beq_iff_eq] at blank
    rcases blank with (rfl | rfl) | rfl <;> decide
  rcases Bool.or_eq_true_iff.mp h with h | h
  · obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp h
    have two : BlockCuts.space v = false := by simpa using two
    rcases Bool.or_eq_true_iff.mp one with h | h
    · obtain rfl : w = 32 := by simpa using h
      exact ⟨⟨by decide, by decide, .inl (by decide)⟩, by decide, by decide, by decide, by decide, by decide, full two, .inl rfl⟩
    · obtain rfl : w = 10 := by simpa using h
      exact ⟨⟨by decide, by decide, .inl (by decide)⟩, by decide, by decide, by decide, by decide, by decide, full two,
        .inr (.inl rfl)⟩
  · simp only [Bool.and_eq_true, Bool.not_eq_true'] at h
    obtain ⟨⟨⟨⟨⟨isMark, _⟩, www⟩, _⟩, space⟩, opens⟩ := h
    have www : v ≠ 119 := by simpa using www
    simp only [contains_eq_mem, decide_eq_true_eq, mem_cons, not_mem_nil, or_false] at isMark
    rcases isMark with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
      exact ⟨⟨by decide, by decide, .inr (.inr www)⟩, by decide, by decide, by decide, by decide, by decide, full space,
        .inr (.inr opens)⟩

/-- From a cut on the pass is the pass over the rest of the text. -/
theorem later_inline (sound : unicode.Sound) {t m : Text} {c : Nat} {b : Option Nat}
    (size : m.length = c) (le : c ≤ t.length) (masked : veil unicode t = m ++ scan unicode false (t.drop c))
    (border : Border m (t.drop c)) (parted : Parted (t.take c) (t.drop c)) (near : Near b none (t.drop c)) :
    later unicode t c b = inline unicode [] (t.drop c) := by
  unfold later
  rw [masked, inline_out, ← veil_scan]
  refine out_shift sound border (fun i => ?_) near (.same _)
  have := ahead_shift parted i
  rw [take_append_drop, length_take, Nat.min_eq_left le] at this
  rw [size]; exact this

theorem glue_head {raw text : Text} {e : Option Bool} {rest more : List Token} {a : Token}
    (h : glue (.node raw (.words text e) []) rest = a :: more) :
    ∃ raw' text', a = .node (raw ++ raw') (.words (text ++ text') e) [] := by
  have same : Token.node raw (.words text e) [] = .node (raw ++ []) (.words (text ++ []) e) [] := by
    rw [append_nil, append_nil]
  cases rest with
  | nil => cases h; exact ⟨[], [], same⟩
  | cons c rest =>
    rw [glue] at h
    cases join : (Token.node raw (.words text e) []).join c with
    | none => rw [join] at h; cases h; exact ⟨[], [], same⟩
    | some d =>
      rw [join] at h
      obtain ⟨raw', info', children'⟩ := c
      cases info' <;> first | contradiction | skip
      obtain ⟨_, join⟩ := Option.ite_none_right_eq_some.mp join
      cases join
      cases h
      exact ⟨_, _, rfl⟩

theorem glue_full (a : Token) (more : List Token) : glue a more ≠ [] := by
  cases more with
  | nil => simp [glue]
  | cons c more => rw [glue]; split <;> simp

theorem plainText_length {t : Text} {p : Nat} (less : p < t.length) : (plainText t p).length = plainAt t p := by
  have := (wordsPiece_any less none).2.2.1
  unfold plainText
  rw [length_take, length_drop]; omega

/-! ## A whole token -/

/-- A text token that is quiet up to its end is the same with every text after it. -/
theorem text_whole (sound : unicode.Sound) {u raw text m : Text} {e : Option Bool}
    {more : List Token} {o : Nat} {β : Text → Option Nat} (h : Stand unicode u o raw.length none m β)
    (steady : Steady u o none β) (full : raw ≠ [])
    (start : later unicode u o (β []) = .node raw (.words text e) [] :: more) (guard : Guard u (o + raw.length))
    (image : ∀ p b, p + 1 = o + raw.length → (units "![").isPrefixOf (u.drop p) = true →
      (pieceOf unicode u p b).token.isWords = false) (apart : ∀ t ∈ more.head?, t.isWords = false) :
    ∃ w m' β', Stand unicode u (o + raw.length) 0 w m' β' ∧ Steady u (o + raw.length) w β' ∧
      later unicode u (o + raw.length) (β' []) = more ∧
      ∀ z, later unicode (u ++ z) o (β z) =
        glue (.node raw (.words text e) []) (later unicode (u ++ z) (o + raw.length) (β' z)) := by
  have pos := length_pos_iff.mpr full
  have less := guard.less
  have same : u ++ [] = u := append_nil u
  obtain ⟨q, text', w, m', β', comes⟩ := h.walk sound guard (Nat.le_refl _) (by omega) less image rfl (Nat.le_refl _)
    steady (.inr ⟨pos, _, start, rfl, rfl⟩)
  have first := comes.first
  rcases comes.ends with ⟨here, _⟩ | ⟨before, far⟩
  · subst here
    have stand := comes.stand
    rw [Nat.sub_self] at stand
    refine ⟨w, m', β', stand, comes.steady, ?_, ?_⟩
    · rcases comes.rest with ⟨_, eq⟩ | ⟨some, _⟩
      · exact eq
      · omega
    · have rest : later unicode u (o + raw.length) (β' []) = more := by
        rcases comes.rest with ⟨_, eq⟩ | ⟨some, _⟩
        · exact eq
        · omega
      rcases comes.gives with ⟨none, _⟩ | ⟨_, e', _, step⟩
      · have := congrArg length none
        rw [length_take, length_drop, length_nil] at this
        omega
      · have one := step []
        dsimp only at one
        rw [same, rest, glue_cons (.inr apart), start] at one
        intro z
        have two := step z
        dsimp only at two
        rw [two]
        exact congrArg (glue · _) (cons.inj one).1.symm
  · exfalso
    obtain ⟨over, _, step⟩ := far []
    have rest := comes.rest
    rw [same] at step over
    rw [step] at rest
    have short := (rest.glue rfl (by omega)).1
    rw [show (wordsOn (plainText u q) (decode (plainText u q))).raw.length = (plainText u q).length from rfl,
      plainText_length (by omega)] at short
    omega

/-! ## A cut in a token -/

theorem word_guard {u s : Text} {p : Nat} {w v : UInt16} (here : u.drop p = w :: v :: s) (h : WordStart w v) : Guard u p := by
  refine ⟨?_, ?_, ?_⟩ <;> rw [here]
  · refine ⟨⟨w, mem_cons_self, h.decides⟩, v, by simp, ?_⟩
    rintro rfl
    exact absurd h.full (by decide)
  · refine ⟨[], w, v :: s, rfl, ?_, w, by simp, h.outside.2.2⟩
    unfold barrier
    rw [h.outside.1]
    simp [h.outside.2.1]
  · exact ⟨v, by simp, h.full⟩

/-- The pass over a longer text has the start of the token up to the word, and then the pass over the
rest. -/
theorem text_cut (sound : unicode.Sound) {u raw m s : Text} {e : Option Bool} {more : List Token}
    {o n : Nat} {β : Text → Option Nat} {w v : UInt16} (h : Stand unicode u o n none m β) (steady : Steady u o none β)
    (pos : 0 < n) (less : n < raw.length) (start : later unicode u o (β []) = .node raw (.words raw e) [] :: more)
    (here : u.drop (o + n - 1) = w :: v :: s) (word : Settle.word w v = true) {z : Text}
    (joins : Quick.joins viewSpan ((u.drop o).take n) (inline unicode [] ((u ++ z).drop (o + n))) = true) :
    later unicode (u ++ z) o (β z) = glue (.node ((u.drop o).take n) (.words ((u.drop o).take n) e) [])
      (inline unicode [] ((u ++ z).drop (o + n))) := by
  have units := word_apart word
  have guard := word_guard here units
  have same : u ++ [] = u := append_nil u
  have cut : u.drop (o + n) = v :: s := by
    have := congrArg (List.drop 1) here
    rw [drop_drop, show o + n - 1 + 1 = o + n by omega] at this
    exact this
  have short : o + n < u.length := by
    have := congrArg length cut
    rw [length_drop, length_cons] at this; omega
  have before : (u.take (o + n)).getLast? = some w := by
    have : u.take (o + n) = u.take (o + n - 1) ++ [w] := by
      rw [show o + n = o + n - 1 + 1 by omega, take_add, here]; rfl
    rw [this, getLast?_concat]
  obtain ⟨q, text, w', m', β', comes⟩ := h.walk sound guard (by omega) (by omega) short (fun p b at' image => by
      have at' : p = o + n - 1 := by omega
      rw [at', here] at image
      have := isPrefixOf_iff_prefix.mp image
      exact absurd (.inr (.inl (cons_prefix_cons.mp this).1.symm)) units.soft) rfl (Nat.le_of_lt less) steady
    (.inr ⟨by omega, _, start, rfl, rfl⟩)
  have first := comes.first
  rcases comes.ends with ⟨rfl, ends⟩ | ⟨behind, far⟩
  · exfalso
    rcases ends (by omega) with h | ⟨a, last, kind⟩
    · omega
    · rw [before] at last
      cases last
      exact units.soft kind
  -- The piece from `q` on goes over the cut.
  have parts : u.take (o + n) = u.take q ++ (u.drop q).take (o + n - q) := by rw [← take_add]; congr 1; omega
  have last : ((u.drop q).take (o + n - q)).getLast? = some w := by
    rw [parts, getLast?_right (by rw [← length_pos_iff, length_take, length_drop]; omega)] at before
    exact before
  have part (z : Text) : ((u ++ z).drop q).take (o + n - q) = (u.drop q).take (o + n - q) := by
    rw [drop_append_of_le_length (by omega), take_append_of_le_length (by rw [length_drop]; omega)]
  have next (z : Text) : (u ++ z).drop (o + n) = v :: (s ++ z) := by
    rw [drop_append_of_le_length (by omega), cut]; rfl
  have size (z : Text) : plainAt (u ++ z) q = o + n - q + goes (u ++ z) (o + n) w := by
    obtain ⟨over, ⟨mail, x, t, first, tick, tilde⟩, _⟩ := far z
    have whole := plainAt_goes first tick tilde mail
    have ends : lastOf x (((u ++ z).drop (q + 1)).take (o + n - q - 1)) = w := by
      have := part z
      rw [← this, first, show o + n - q = o + n - q - 1 + 1 by omega, take_succ_cons] at last
      rw [← lastOf_cons 0, ← drop_drop, first, drop_succ_cons, drop_zero, lastOf, last]; rfl
    rw [whole, goes_split (k := o + n - q - 1) (by omega), ends, show q + 1 + (o + n - q - 1) = o + n by omega]
    omega
  have text' (z : Text) : plainText (u ++ z) q =
      (u.drop q).take (o + n - q) ++ ((u ++ z).drop (o + n)).take (goes (u ++ z) (o + n) w) := by
    unfold plainText
    rw [size, take_add, part, drop_drop, show q + (o + n - q) = o + n by omega]
  -- No reference in the token is decoded.
  have clean : hasReference ((u.drop q).take (o + n - q)) = false ∧ ∀ z rest,
      later unicode (u ++ z) q (β' z) = glue (wordsOn ((u.drop q).take (o + n - q)) ((u.drop q).take (o + n - q))) rest →
        later unicode (u ++ z) o (β z) = glue (.node ((u.drop o).take (q - o) ++ (u.drop q).take (o + n - q))
          (.words ((u.drop o).take (q - o) ++ (u.drop q).take (o + n - q)) e) []) rest := by
    have step := (far []).2.2 (β' [])
    rw [same] at step
    have plain : ∃ r t, raw = (u.drop o).take (q - o) ++ (plainText u q ++ r) ∧
        raw = text ++ (decode (plainText u q) ++ t) ∧ (text = (u.drop o).take (q - o) → ∀ z rest,
      later unicode (u ++ z) q (β' z) = glue (wordsOn ((u.drop q).take (o + n - q)) ((u.drop q).take (o + n - q))) rest →
        later unicode (u ++ z) o (β z) = glue (.node ((u.drop o).take (q - o) ++ (u.drop q).take (o + n - q))
          (.words ((u.drop o).take (q - o) ++ (u.drop q).take (o + n - q)) e) []) rest) := by
      rcases comes.gives with ⟨none, empty, first⟩ | ⟨_, e', calm, first⟩
      · have begins := first []
        dsimp only at begins
        rw [same, start, step] at begins
        obtain ⟨r, t, eq⟩ := glue_head begins.symm
        injection eq with one two
        injection two with two three
        refine ⟨r, t, by rw [none]; exact one, by rw [empty]; exact two, fun _ z rest h => ?_⟩
        have here := first z
        dsimp only at here
        rw [here, h, none, three, nil_append]
      · have begins := first []
        dsimp only at begins
        rw [same, start, step, glue_words _ _ _ _ _ calm] at begins
        obtain ⟨r, t, eq⟩ := glue_head begins.symm
        injection eq with one two
        injection two with two three
        refine ⟨r, t, by rw [← append_assoc]; exact one, by rw [← append_assoc]; exact two, fun eq z rest h => ?_⟩
        have here := first z
        dsimp only at here
        rw [here, h, glue_words _ _ _ _ _ calm, three, eq]
    obtain ⟨r, t, one, two, three⟩ := plain
    have eq : text = (u.drop o).take (q - o) := comes.faithful _ _ (two.symm.trans one)
    have rest : decode (plainText u q) ++ t = plainText u q ++ r := by
      refine append_cancel_left (as := (u.drop o).take (q - o)) ?_
      rw [← one]; conv => lhs; rw [← eq]
      exact two.symm
    have none := decode_same (decode_faithful _ _ _ rest)
    have whole := text' []
    rw [same] at whole
    obtain ⟨x, shape⟩ := getLast?_eq_some_iff.mp last
    rw [whole, shape, append_assoc, singleton_append, hasReference_cut units.neutral, Bool.or_eq_false_iff] at none
    exact ⟨by rw [shape]; exact none.1, three eq⟩
  -- From the cut on the pass is the pass over the rest.
  have whole : (u.drop o).take n = (u.drop o).take (q - o) ++ (u.drop q).take (o + n - q) := by
    rw [show n = q - o + (o + n - q) by omega, take_add, drop_drop, show o + (q - o) = q by omega]
    congr 2; omega
  have ends : ((u.drop o).take n).getLast? = some w := by
    rw [whole, getLast?_right (fun none => by rw [none] at last; contradiction)]; exact last
  have moved := h.step sound (Nat.le_refl n) (β' := fun _ => some w.toNat) (by rw [Nat.sub_self]; exact .nil)
    fun a eq _ _ => by rw [ends] at eq; cases eq; rfl
  have single : lastPoint ((u.drop q).take (o + n - q)) = some w.toNat := lastPoint_single last units.low
  have calm : w = 32 ∨ w = 10 ∨ ¬runMark v := units.calm.imp id (.imp id fun opens => by
    have := opens_units opens
    simp [runMark, this])
  have shift : later unicode (u ++ z) (o + n) (some w.toNat) = inline unicode [] ((u ++ z).drop (o + n)) := by
    refine later_inline sound moved.size (by rw [length_append]; omega) (moved.masked z) ⟨fun a mark => ?_, ?_⟩ ?_ ?_
    · rw [next]
      rcases calm with rfl | rfl | no
      · exact .inr (.inl (moved.last _ ends))
      · exact .inr (.inr (.inl (moved.last _ ends)))
      · exact .inr (.inr (.inr fun eq => no ((Option.some.inj eq) ▸ mark)))
    · rw [moved.last _ ends]
      show (Plain.high w && _) = false
      rw [units.passes.high]; rfl
    · obtain ⟨x, eq⟩ := getLast?_eq_some_iff.mp before
      rw [take_append_of_le_length (by omega), eq]
      exact .unit units.outside.1 units.outside.2.1
    · rw [next]
      rcases calm with rfl | rfl | no
      · exact .inl (.inr ⟨rfl, .inl rfl⟩)
      · exact .inl (.inr ⟨rfl, .inr rfl⟩)
      · exact .inr no
  have free : 38 ∉ (u.drop q).take (o + n - q) ∨
      hasReference (((u ++ z).drop (o + n)).take (goes (u ++ z) (o + n) w)) = false := by
    rcases Bool.or_eq_true_iff.mp joins with none | plain
    · refine .inl fun isIn => ?_
      rw [whole] at none
      simp [isIn] at none
    · by_cases zero : goes (u ++ z) (o + n) w = 0
      · rw [zero]; exact .inr rfl
      · have step := goes_step (unicode := unicode) units.passes (next z) (by omega) (some w.toNat)
        rw [shift] at step
        cases first : inline unicode [] ((u ++ z).drop (o + n)) with
        | nil => rw [first] at step; exact absurd step.symm (glue_full _ _)
        | cons a rest =>
          rw [first] at step plain
          obtain ⟨r, t, rfl⟩ := glue_head step.symm
          have same := decode_faithful _ t r (by simpa [viewSpan, spanOf] using plain)
          exact .inr (decode_same same)
  rw [whole]
  refine clean.2 z _ ?_
  have step := (far z).2.2 (β' z)
  have goal := cross (unicode := unicode) (b := β' z) (b' := some w.toNat) units.passes (next z) behind
    (by rw [part]; exact last) (by
      rw [step, size]
      unfold plainText
      rw [size]
      congr 2
      split
      · rename_i zero; rw [zero, Nat.add_zero, part]; exact single
      · rfl) (by
      obtain ⟨x, shape⟩ := getLast?_eq_some_iff.mp last
      have := text' z
      unfold plainText at this
      rw [size] at this
      rw [this, part, shape, append_assoc, singleton_append]
      exact decode_cut units.neutral (by rw [← shape]; exact clean.1) (by rw [← shape]; exact free))
  rw [part, shift] at goal
  exact goal

end Incremental.Marked
