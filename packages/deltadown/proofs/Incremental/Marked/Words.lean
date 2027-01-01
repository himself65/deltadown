import Incremental.Marked.Runs

/-!
# From the start of a text token to a cut

Quiet text gives the same text tokens, whatever follows. The units from the cut on decide
whether the last one ends before it.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## Quiet text from a later place on -/

theorem Quiet.length {b : Option UInt16} {n : Nat} {s : Text} (h : Quiet unicode b n s) : n ≤ s.length := by
  induction h with
  | nil => exact Nat.zero_le _
  | unit _ _ ih => rw [length_cons]; omega
  | run _ _ _ _ _ ih => rw [length_append, length_replicate]; omega
  | slash _ _ ih => rw [length_cons]; omega
  | angle _ ih => rw [length_cons]; omega
  | label _ _ _ _ ih => rw [length_cons]; omega

/-- After a unit that starts no run -/
theorem Quiet.tail {b : Option UInt16} {n : Nat} {u : UInt16} {s : Text} (h : Quiet unicode b (n + 1) (u :: s))
    (no : ¬runMark u) : Quiet unicode (some u) n s := by
  generalize size : n + 1 = k at h
  generalize eq : u :: s = t at h
  cases h with
  | nil => omega
  | unit _ rest => cases eq; cases size; exact rest
  | run mark => rw [replicate_succ] at eq; exact absurd ((cons.inj eq).1 ▸ mark) no
  | slash _ rest => cases eq; cases size; exact rest
  | angle rest => cases eq; cases size; exact rest
  | label _ _ _ rest => cases eq; cases size; exact rest

theorem Quiet.units {b : Option UInt16} {n k : Nat} {s : Text} (h : Quiet unicode b n s) (le : k ≤ n)
    (plain : ∀ x ∈ s.take k, special x = false) :
    Quiet unicode ((s.take k).getLast?.or b) (n - k) (s.drop k) := by
  induction k generalizing b n s with
  | zero => exact h
  | succ k ih =>
    cases s with
    | nil => have := h.length; simp at this; omega
    | cons u s =>
      obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩
      have no : ¬runMark u := fun mark => by
        have := plain u (by simp)
        rcases (by simpa [runMark] using mark : u = 42 ∨ u = 95 ∨ u = 126) with rfl | rfl | rfl <;> contradiction
      have := ih (h.tail no) (by omega) fun x isIn => plain x (mem_cons_of_mem _ isIn)
      rw [take_succ_cons, drop_succ_cons, Nat.add_sub_add_right]
      cases rest : s.take k with
      | nil => rw [rest] at this; exact this
      | cons v y => rw [rest] at this; exact this

/-- A piece of plain text ends in quiet text. -/
theorem Quiet.skip {b : Option UInt16} {n k : Nat} {s : Text} (h : Quiet unicode b n s) (pos : 0 < k) (le : k ≤ n)
    (no : ¬runMark (s.headD 0)) (plain : ∀ x ∈ (s.drop 1).take (k - 1), special x = false) :
    Quiet unicode (s.take k).getLast? (n - k) (s.drop k) := by
  obtain ⟨k, rfl⟩ : ∃ r, k = r + 1 := ⟨k - 1, by omega⟩
  obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩
  cases s with
  | nil => have := h.length; simp at this
  | cons u s =>
    have := (h.tail no).units (k := k) (by omega) plain
    rw [take_succ_cons, drop_succ_cons, Nat.add_sub_add_right]
    cases rest : s.take k with
    | nil => rw [rest] at this; exact this
    | cons v y => rw [rest] at this; exact this

/-! ## Text for all longer texts -/

/-- All passes `from'` give this text first, and then `to`. -/
def Gives (raw text : Text) (from' to : Text → List Token) : Prop :=
  (raw = [] ∧ text = [] ∧ ∀ z, from' z = to z) ∨
    raw ≠ [] ∧ ∃ e : Option Bool, e.getD false = false ∧ ∀ z, from' z = glue (.node raw (.words text e) []) (to z)

theorem Gives.trans {r t r' t' : Text} {a b c : Text → List Token} (h : Gives r t a b) (h' : Gives r' t' b c) :
    Gives (r ++ r') (t ++ t') a c := by
  rcases h with ⟨rfl, rfl, same⟩ | ⟨full, e, calm, same⟩
  · rcases h' with ⟨rfl, rfl, same'⟩ | ⟨full, e, calm, same'⟩
    · exact .inl ⟨rfl, rfl, fun z => (same z).trans (same' z)⟩
    · exact .inr ⟨full, e, calm, fun z => (same z).trans (same' z)⟩
  · refine .inr ⟨by simp [full], e, calm, fun z => ?_⟩
    rcases h' with ⟨rfl, rfl, same'⟩ | ⟨_, e', calm', same'⟩
    · rw [same, same', append_nil, append_nil]
    · rw [same, same', glue_texts _ _ _ _ _ _ calm calm']

/-- A place `p` in the text `u`, with `n` quiet units from it on, for all longer texts. `w` is the
unit before it in the token, `m` the mask before it and `β` the last character for the pass. -/
structure Stand (unicode : Unicode) (u : Text) (p n : Nat) (w : Option UInt16) (m : Text) (β : Text → Option Nat) :
    Prop where
  quiet : Quiet unicode w n (u.drop p)
  less : p ≤ u.length
  size : m.length = p
  masked : ∀ z, veil unicode (u ++ z) = m ++ scan unicode false ((u ++ z).drop p)
  last : ∀ a, w = some a → m.getLast? = some a
  word : ∀ a, w = some a → Settle.wordUnit unicode.toUnicode (some a) = true → ∀ z, β z = some a.toNat

/-- The character before the place is the same for all longer texts, or nobody reads it. -/
def Steady (u : Text) (p : Nat) (w : Option UInt16) (β : Text → Option Nat) : Prop :=
  (∀ z, β z = β []) ∨ ¬runMark ((u.drop p).headD 0) ∨ w = some 95 ∧ (u.drop p).head? = some 126

theorem Stand.step (sound : unicode.Sound) {u : Text} {p n k : Nat} {w : Option UInt16} {m : Text}
    {β β' : Text → Option Nat} (h : Stand unicode u p n w m β) (le : k ≤ n)
    (quiet : Quiet unicode ((u.drop p).take k).getLast? (n - k) (u.drop (p + k)))
    (word : ∀ a, ((u.drop p).take k).getLast? = some a → Settle.wordUnit unicode.toUnicode (some a) = true →
      ∀ z, β' z = some a.toNat) :
    Stand unicode u (p + k) (n - k) ((u.drop p).take k).getLast? (m ++ (u.drop p).take k) β' := by
  have less := h.less
  have long := h.quiet.length
  rw [length_drop] at long
  have size : ((u.drop p).take k).length = k := by rw [length_take, length_drop]; omega
  refine ⟨quiet, by omega, by rw [length_append, h.size, size], fun z => ?_, fun a eq => ?_, word⟩
  · have one : (u ++ z).drop p = u.drop p ++ z := drop_append_of_le_length (by omega)
    have two : (u ++ z).drop (p + k) = u.drop (p + k) ++ z := drop_append_of_le_length (by omega)
    have first := (h.quiet.more z).masked sound
    have second := (quiet.more z).masked sound
    rw [h.masked z, one, two, first, second, append_assoc]
    congr 1
    rw [← append_assoc]
    have whole : (u.drop p ++ z).drop k = u.drop (p + k) ++ z := by
      rw [drop_append_of_le_length (by rw [length_drop]; omega), drop_drop]
    congr 1
    · conv => lhs; rw [show n = k + (n - k) by omega, take_add, whole]
      rw [take_append_of_le_length (by rw [length_drop]; omega)]
    · rw [← whole, drop_drop]; congr 2; omega
  · rw [getLast?_right (fun none => by rw [none] at eq; contradiction)]; exact eq

/-- A place where a piece of text can end that is no plain text. -/
def Hard (u : Text) (q : Nat) : Prop := ∃ a, (u.take q).getLast? = some a ∧ (a = 91 ∨ a = 33 ∨ runMark a)

/-- The pass comes from `p` to `q`. This is the cut `c`, or plain text goes on from `q` behind `e`. -/
structure Comes (unicode : Unicode) (u : Text) (more : List Token) (e c p n : Nat) (β : Text → Option Nat)
    (q : Nat) (text : Text) (w : Option UInt16) (m : Text) (β' : Text → Option Nat) : Prop where
  first : p ≤ q
  last : q ≤ c
  faithful : Faithful text ((u.drop p).take (q - p))
  gives : Gives ((u.drop p).take (q - p)) text (fun z => later unicode (u ++ z) p (β z))
    fun z => later unicode (u ++ z) q (β' z)
  stand : Stand unicode u q (c - q) w m β'
  steady : Steady u q w β'
  rest : Spelled (n - (q - p)) more (later unicode u q (β' []))
  ends : q = c ∧ (p < q → q ≤ e ∨ Hard u q) ∨ q < c ∧ ∀ z, e < q + plainAt (u ++ z) q ∧ Going (u ++ z) q ∧
    ∀ b, later unicode (u ++ z) q b =
    glue (wordsOn (plainText (u ++ z) q) (decode (plainText (u ++ z) q)))
      (later unicode (u ++ z) (q + plainAt (u ++ z) q) (lastPoint (plainText (u ++ z) q)))

theorem Comes.before {u : Text} {more : List Token} {e c p k n q : Nat} {β β₁ β' : Text → Option Nat} {t text m : Text}
    {w : Option UInt16} (pos : 0 < k) (short : p + k ≤ u.length) (hard : p + k ≤ e ∨ Hard u (p + k))
    (faithful : Faithful t ((u.drop p).take k)) {e' : Option Bool} (calm : e'.getD false = false)
    (step : ∀ z, later unicode (u ++ z) p (β z) =
      glue (.node ((u.drop p).take k) (.words t e') []) (later unicode (u ++ z) (p + k) (β₁ z)))
    (h : Comes unicode u more e c (p + k) (n - k) β₁ q text w m β') :
    Comes unicode u more e c p n β q (t ++ text) w m β' := by
  have first := h.first
  have parts : (u.drop p).take (q - p) = (u.drop p).take k ++ (u.drop (p + k)).take (q - (p + k)) := by
    rw [show q - p = k + (q - (p + k)) by omega, take_add, drop_drop]
  have full : (u.drop p).take k ≠ [] := by rw [← length_pos_iff, length_take, length_drop]; omega
  refine ⟨by omega, h.last, by rw [parts]; exact faithful.append h.faithful, ?_, h.stand, h.steady, ?_,
    h.ends.imp (fun ⟨here, ends⟩ => ⟨here, fun _ => ?_⟩) id⟩
  · rw [parts]
    exact Gives.trans (.inr ⟨full, e', calm, step⟩) h.gives
  · rw [show n - (q - p) = n - k - (q - (p + k)) by omega]; exact h.rest
  · rcases Nat.lt_or_eq_of_le first with more | rfl
    · exact ends more
    · exact hard

theorem slash_line (sound : unicode.Sound) {s : Text} (after : Settle.afterSlash unicode.toUnicode s = true) (z : Text) :
    breakSize (92 :: (s ++ z)) = 0 := by
  cases s with
  | nil => exact absurd (show false = true from after) (by decide)
  | cons u s =>
    have line : u ≠ 10 := by
      rintro rfl
      have word := wordUnit_ascii sound (u := 10) (by decide) (by decide)
      cases s with
      | nil =>
        have after : (10 == 32 || Settle.wordUnit unicode.toUnicode (some 10) || false) = true := after
        rw [word] at after; contradiction
      | cons v s =>
        have after : (10 == 32 || Settle.wordUnit unicode.toUnicode (some 10) || (Plain.high 10 && Plain.low v &&
          (unicode.letter (Plain.pair 10 v) || unicode.number (Plain.pair 10 v)))) = true := after
        rw [word] at after; contradiction
    show (match u :: (s ++ z) with
      | 10 :: after => if (1 == 0 || after.all blankUnit) = true then 0 else 1 + 1 + (after.takeWhile spaceTab).length
      | _ => 0) = 0
    split
    · rename_i eq; exact absurd (cons.inj eq).1 line
    · rfl

/-- The walk from a place in quiet text to the cut `c`. The units from `e` on decide where plain text ends. -/
theorem Stand.walk (sound : unicode.Sound) {u : Text} {more : List Token} {e c : Nat}
    (guard : Guard u e) (low : e ≤ c) (high : c ≤ e + 1) (after : c < u.length)
    (image : ∀ p b, p + 1 = c → (units "![").isPrefixOf (u.drop p) = true →
      (pieceOf unicode u p b).token.isWords = false) :
    ∀ {n p N : Nat} {w : Option UInt16} {m : Text} {β : Text → Option Nat}, p + n = c → n ≤ N → Stand unicode u p n w m β →
      Steady u p w β → Spelled N more (later unicode u p (β [])) →
        ∃ q text w' m' β', Comes unicode u more e c p N β q text w' m' β' := by
  intro n
  induction n using Nat.strongRecOn with
  | ind n ih =>
  intro p N w m β whole enough h steady spelled
  by_cases zero : n = 0
  · subst zero
    have here : p = c := by omega
    subst here
    refine ⟨p, [], w, m, β, Nat.le_refl _, Nat.le_refl _, ?_, ?_, by rw [Nat.sub_self]; exact h, steady, ?_,
      .inl ⟨rfl, fun less => absurd less (Nat.lt_irrefl _)⟩⟩
    · rw [Nat.sub_self, take_zero]; exact .same _
    · rw [Nat.sub_self, take_zero]; exact .inl ⟨rfl, rfl, fun _ => rfl⟩
    · rw [Nat.sub_self]; exact spelled
  have words := (spelled.step (by omega)).2.1
  have same : u ++ [] = u := append_nil u
  have rests (z : Text) : (u ++ z).drop p = u.drop p ++ z := drop_append_of_le_length h.less
  -- One step, and the walk from there
  have go {k : Nat} (pos : 0 < k) (le : k ≤ n)
      (hard : p + k ≤ e ∨ ∃ a, ((u.drop p).take k).getLast? = some a ∧ (a = 91 ∨ a = 33 ∨ runMark a))
      {t : Text} (faithful : Faithful t ((u.drop p).take k)) {e' : Option Bool} (calm : e'.getD false = false)
      {β₁ : Text → Option Nat}
      (step : ∀ z, later unicode (u ++ z) p (β z) =
        glue (.node ((u.drop p).take k) (.words t e') []) (later unicode (u ++ z) (p + k) (β₁ z)))
      (quiet : Quiet unicode ((u.drop p).take k).getLast? (n - k) (u.drop (p + k)))
      (word : ∀ a, ((u.drop p).take k).getLast? = some a → Settle.wordUnit unicode.toUnicode (some a) = true →
        ∀ z, β₁ z = some a.toNat) (steady : Steady u (p + k) ((u.drop p).take k).getLast? β₁) :
      ∃ q text w' m' β', Comes unicode u more e c p N β q text w' m' β' := by
    have first := step []
    rw [same] at first
    rw [first] at spelled
    have size : ((u.drop p).take k).length = k := by rw [length_take, length_drop]; omega
    obtain ⟨_, rest⟩ := spelled.glue rfl (by omega)
    have rest : Spelled (N - k) more (later unicode u (p + k) (β₁ [])) := by
      rw [show (Token.node ((u.drop p).take k) (.words t e') []).raw.length = k from size] at rest; exact rest
    obtain ⟨q, text, w', m', β', comes⟩ := ih (n - k) (by omega) (by omega) (by omega)
      (h.step sound le quiet word) steady rest
    refine ⟨q, _, w', m', β', comes.before pos (by omega)
      (hard.imp id fun ⟨a, last, kind⟩ => ⟨a, ?_, kind⟩) faithful calm step⟩
    rw [take_add, getLast?_right (by rw [← length_pos_iff, size]; exact pos)]; exact last
  have dullCase (dull : ∀ z, Dull ((u ++ z).drop p))
      (slash : (u.drop p).head? = some 92 → ∀ z, breakSize ((u ++ z).drop p) = 0) :
      ∃ q text w' m' β', Comes unicode u more e c p N β q text w' m' β' := by
    have no : ¬runMark ((u.drop p).headD 0) := by have := (dull []).run; rwa [same] at this
    rcases plain_steps guard (by omega) dull slash words with ⟨k, pos, short, units, step⟩ | far
    · refine go pos (by omega) (.inl short) (decode_faithful _) rfl (fun z => step z (β z)) ?_ ?_ (.inl fun _ => rfl)
      · rw [← drop_drop]; exact h.quiet.skip pos (by omega) no units
      · intro a last word z
        have := (word_reads sound word).2.2.2.2.2.2
        exact lastPoint_single last this
    · refine ⟨p, [], w, m, β, Nat.le_refl _, by omega, ?_, ?_, ?_, steady, ?_, .inr ⟨by omega, far⟩⟩
      · rw [Nat.sub_self, take_zero]; exact .same _
      · rw [Nat.sub_self, take_zero]; exact .inl ⟨rfl, rfl, fun _ => rfl⟩
      · rw [show c - p = n by omega]; exact h
      · rw [Nat.sub_self]; exact spelled
  -- A bracket, maybe with `!` before it
  have labelCase {front x y : Text} {v : UInt16} (free : ∀ u ∈ x, u ≠ 91 ∧ u ≠ 93 ∧ u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60)
      (start : front = [91] ∨ front = [33, 91]) (one : v ≠ 40) (two : v ≠ 91) (here : u.drop p = front ++ x ++ 93 :: v :: y) :
      ∃ q text w' m' β', Comes unicode u more e c p N β q text w' m' β' := by
    have shape (z : Text) : (u ++ z).drop p = front ++ x ++ 93 :: v :: (y ++ z) := by rw [rests, here]; simp
    rcases label_rules (unicode := unicode) free start with text | dull
    · have single : (u.drop p).take 1 = front.take 1 := by rw [here]; rcases start with rfl | rfl <;> rfl
      have unit : ((u.drop p).take 1).getLast? = some (front.headD 0) := by
        rw [single]; rcases start with rfl | rfl <;> rfl
      refine go (t := front.take 1) Nat.one_pos (by omega)
        (.inr ⟨_, unit, by rcases start with rfl | rfl <;> simp⟩) (by rw [single]; exact .same _)
        (e' := none) rfl (β₁ := fun _ => none) (fun z => ?_) ?_ ?_ (.inl fun _ => rfl)
      · rw [single]
        have piece : pieceOf unicode (u ++ z) p (β z) =
            { token := .node (front.take 1) (.words (front.take 1) none) [], size := 1, state := {} } := by
          unfold pieceOf; rw [shape]; exact text v _ one two _ _ _ _
        exact later_step (by rw [length_append]; omega) piece Nat.one_pos (.same _)
      · rw [← drop_drop]
        refine h.quiet.skip Nat.one_pos (by omega) ?_ (by simp)
        rw [here]; rcases start with rfl | rfl <;> simp [runMark]
      · intro a last word
        rw [unit] at last
        cases last
        rcases start with rfl | rfl
        · rw [show ([91] : Text).headD 0 = 91 from rfl, wordUnit_ascii sound (by decide) (by decide)] at word; contradiction
        · rw [show ([33, 91] : Text).headD 0 = 33 from rfl, wordUnit_ascii sound (by decide) (by decide)] at word; contradiction
    · refine dullCase (fun z => by rw [shape]; exact dull v _ one two) fun slash => ?_
      rw [here] at slash
      rcases start with rfl | rfl <;> simp at slash
  have quiet := h.quiet
  generalize here : u.drop p = s at quiet
  cases quiet with
  | nil => omega
  | slash afterSlash _ =>
    rename_i s _
    refine dullCase (fun z => ?_) fun _ z => ?_
    · rw [rests, here]; exact dull_slash sound (afterSlash_more afterSlash z)
    · rw [rests, here]; exact slash_line sound afterSlash z
  | angle _ =>
    rename_i s
    refine dullCase (fun z => ?_) fun slash => ?_
    · rw [rests, here]; exact dull_angle _
    · rw [here] at slash; exact absurd (Option.some.inj slash) (by decide)
  | label free one two _ => exact labelCase (front := [91]) free (.inl rfl) one two (by rw [here]; rfl)
  | unit opens rest =>
    rename_i a k s
    by_cases bang : a = 33 ∧ s.head? = some 91
    · obtain ⟨rfl, next⟩ := bang
      obtain ⟨s', rfl⟩ : ∃ s', s = 91 :: s' := by
        cases s with
        | nil => contradiction
        | cons b s' => cases next; exact ⟨s', rfl⟩
      by_cases last : k = 0
      · have := image p (β []) (by omega) (by rw [here]; exact isPrefixOf_iff_prefix.mpr ⟨s', rfl⟩)
        rw [this] at words; contradiction
      · generalize eq : 91 :: s' = r at rest
        cases rest with
        | nil => contradiction
        | unit opens => cases eq; contradiction
        | run mark => rw [replicate_succ] at eq; rw [← (cons.inj eq).1] at mark; exact absurd mark (by decide)
        | slash => cases eq
        | angle => cases eq
        | label free one two _ =>
          cases eq
          exact labelCase (front := [33, 91]) free (.inr rfl) one two (by rw [here]; rfl)
    · refine dullCase (fun z => ?_) fun slash => ?_
      · rw [rests, here]
        refine dull_unit opens fun line next => bang ⟨line, ?_⟩
        have some : s ≠ [] := by
          have := congrArg List.length here
          rw [length_drop, length_cons] at this
          rw [← length_pos_iff]; omega
        cases s with
        | nil => contradiction
        | cons b s => exact next
      · rw [here] at slash
        exact absurd (Option.some.inj slash) (opens_units opens).1
  | run mark other apart calm rest =>
    rename_i a v k n s
    have run (z : Text) : Flowing unicode (u ++ z) m (s ++ z) a v 0 (k + 1) :=
      { here := by rw [h.size, rests, here, Nat.zero_add]; simp
        masked := by rw [h.size]; exact h.masked z
        mark, other, more := by omega }
    have stays (z : Text) : Stays unicode a v m (β z) := by
      rcases calm with space | ⟨rfl, word, _⟩
      · exact .inl space
      · cases w with
        | none => contradiction
        | some a => exact .inr ⟨rfl, a, word, h.last a rfl, h.word a rfl word z⟩
    have mail (z : Text) : ahead (emails (u ++ z).length 0 true (u ++ z)) m.length ≠ some 0 := by
      rw [h.size]
      intro eq
      have first := (run []).words sound (stays []) (by rw [same, h.size]; exact words)
      rw [same, h.size] at first
      exact first ((guard.ahead (p := p) (d := 0) (by omega) z).mp eq)
    have pass (z : Text) := (run z).pass sound (stays z) (mail z) (b' := β z) (fun _ => rfl) (.inl rfl)
    simp only [Nat.add_zero, h.size] at pass
    obtain ⟨β₁, spec⟩ := Classical.skolem.mp pass
    have text : (u.drop p).take (k + 1) = replicate (k + 1) a := by rw [here]; exact take_left' length_replicate
    have last : ((u.drop p).take (k + 1)).getLast? = some a := by rw [text, getLast?_replicate, ite_eq_right (by omega)]
    have next : u.drop (p + (k + 1)) = v :: s := by rw [← drop_drop, here]; exact drop_left' length_replicate
    refine go (k := k + 1) (by omega) (by omega) (.inr ⟨a, last, .inr (.inr mark)⟩)
      (t := replicate (k + 1) a) (by rw [text]; exact .same _) (e' := some false) rfl (β₁ := β₁) (fun z => by rw [text]; exact (spec z).2) ?_ ?_ ?_
    · rw [last, next, show k + 1 + n - (k + 1) = n by omega]; exact rest
    · intro b eq word
      rw [last] at eq
      cases eq
      obtain ⟨_, _, one, two, three, _⟩ := word_reads sound word
      exact absurd mark (by simp [runMark, one, two, three])
    · rw [Steady, last, next]
      rcases calm with space | ⟨rfl, _, star⟩
      · refine .inr (.inl fun mark => ?_)
        rcases (by simpa [runMark] using mark : v = 42 ∨ v = 95 ∨ v = 126) with rfl | rfl | rfl <;>
          exact absurd space (by decide)
      · by_cases tilde : v = 126
        · exact .inr (.inr ⟨rfl, by rw [tilde]; rfl⟩)
        · exact .inr (.inl (by simp [runMark, star, other, tilde]))

end Incremental.Marked
