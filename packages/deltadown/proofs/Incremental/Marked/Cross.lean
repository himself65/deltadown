import Incremental.Marked.Refs

/-!
# A place in plain text

Plain text that goes over a place is two texts. The second one is what the pass finds at
this place, if the unit before it is no letter.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## How far plain text goes -/

theorem ahead_later {t : Text} {p c : Nat} (le : p ≤ c)
    (far : ∀ d, ahead (emails t.length 0 true t) p = some d → 0 < d ∧ c ≤ p + d) :
    ahead (emails t.length 0 true t) c = (ahead (emails t.length 0 true t) p).map (· - (c - p)) := by
  have back {j : Nat} (h : covers t c j) : covers t p j := ⟨h.1, by have := h.2; omega⟩
  cases eq : ahead (emails t.length 0 true t) p with
  | none =>
    have none : ∀ j, ¬covers t p j := by
      have h := next_ahead t p
      rw [eq] at h
      cases h with | none h => exact h
    cases eq' : ahead (emails t.length 0 true t) c with
    | none => rfl
    | some d =>
      rcases ahead_some.mp eq' with ⟨_, i, _, h⟩ | ⟨_, h, _⟩ <;> exact absurd (back h) (none _)
  | some d =>
    obtain ⟨pos, reach⟩ := far d eq
    rcases ahead_some.mp eq with h | ⟨_, covered, first⟩
    · omega
    rw [Option.map_some]
    refine ahead_some.mpr ?_
    by_cases here : c = p + d
    · refine .inl ⟨by omega, c, Nat.le_refl _, here ▸ covered.1, ?_⟩
      have := (emailSize_local (Bool.and_eq_true_iff.mp covered.1).2).1
      rw [here]; omega
    · refine .inr ⟨by omega, ?_, fun j less h => first j (by omega) (back h)⟩
      rw [show c + (d - (c - p)) = p + d by omega]
      exact ⟨covered.1, by omega⟩

/-- How far plain text goes on from a place after the unit `before`. -/
def goes (t : Text) (c : Nat) (before : UInt16) : Nat :=
  match ahead (emails t.length 0 true t) c with
  | some d => min (stretch before (t.drop c)) d
  | none => stretch before (t.drop c)

theorem goes_split {t : Text} {c k : Nat} {w : UInt16} (le : k ≤ goes t c w) :
    goes t c w = k + goes t (c + k) (lastOf w ((t.drop c).take k)) := by
  by_cases zero : k = 0
  · subst zero; rw [take_zero, Nat.zero_add]; rfl
  have short : k ≤ stretch w (t.drop c) := by
    unfold goes at le; split at le <;> omega
  have rest : (t.drop c).take k ++ t.drop (c + k) = t.drop c := by rw [← drop_drop, take_append_drop]
  have size : ((t.drop c).take k).length = k := by
    have := stretch_le w (t.drop c)
    rw [length_take]; omega
  have split := stretch_split (b := w) (x := (t.drop c).take k) (y := t.drop (c + k)) (by rw [rest, size]; exact short)
  rw [rest, size] at split
  have next := ahead_later (t := t) (p := c) (c := c + k) (by omega) fun d eq => by
    unfold goes at le; rw [eq] at le; dsimp only at le; omega
  unfold goes at le ⊢
  rw [next]
  cases eq : ahead (emails t.length 0 true t) c with
  | none => exact split
  | some d =>
    rw [eq] at le
    dsimp only [Option.map_some] at le ⊢
    omega

theorem plainAt_goes {t s : Text} {p : Nat} {u : UInt16} (here : t.drop p = u :: s) (tick : u ≠ 96) (tilde : u ≠ 126)
    (mail : ahead (emails t.length 0 true t) p ≠ some 0) : plainAt t p = 1 + goes t (p + 1) u := by
  have rest : t.drop (p + 1) = s := by rw [← drop_drop, here]; rfl
  rw [plainAt_unit here tick tilde]
  unfold goes
  rw [ahead_later (t := t) (p := p) (c := p + 1) (by omega) fun d eq => by
    have : d ≠ 0 := by rintro rfl; exact mail eq
    omega, rest]
  cases eq : ahead (emails t.length 0 true t) p with
  | none => rfl
  | some d =>
    cases d with
    | zero => exact absurd eq mail
    | succ d => dsimp only [cap, Option.map_some]; congr 2; omega

theorem plainAt_tildes {t s : Text} {p n : Nat} (here : t.drop p = replicate (n + 1) 126 ++ s) (next : s.head? ≠ some 126)
    (mark : mailStart s = false) (mail : ahead (emails t.length 0 true t) p ≠ some 0) :
    plainAt t p = n + 1 + goes t (p + (n + 1)) 126 := by
  have rest : t.drop (p + (n + 1)) = s := by rw [← drop_drop, here]; exact drop_left' (by simp)
  unfold plainAt goes
  rw [here, rest]
  cases eq : ahead (emails t.length 0 true t) p with
  | none =>
    rw [ahead_later (t := t) (p := p) (by omega) (by rw [eq]; simp), eq]
    exact wordsSize_tildes next mark
  | some d =>
    cases d with
    | zero => exact absurd eq mail
    | succ d =>
      rcases ahead_some.mp eq with h | ⟨_, covered, _⟩
      · omega
      obtain ⟨before, a, y, at', no⟩ := mail_border covered.1 (by omega)
      -- The address starts behind the run.
      have far : n ≤ d := by
        refine Nat.le_of_not_lt fun less => no.2.2.2.2 ?_
        have : t[p + (d + 1)]? = some 126 := by
          rw [← getElem?_drop, here, getElem?_append_left (by simp; omega), getElem?_replicate, ite_eq_left (by omega)]
        have first : (t.drop (p + (d + 1))).head? = some 126 := by rw [head?_drop, this]
        rw [at'] at first
        simpa using first
      rw [ahead_later (t := t) (p := p) (by omega) (by rw [eq]; intro e h; cases h; omega), eq, Option.map_some]
      dsimp only [reach]
      obtain ⟨k, rfl⟩ : ∃ k, d = n + k := ⟨d - n, by omega⟩
      have cut : (replicate (n + 1) 126 ++ s).take (n + k + 1) = replicate (n + 1) 126 ++ s.take k := by
        rw [take_append, length_replicate, take_of_length_le (by simp), show n + k + 1 - (n + 1) = k by omega]
      rw [cut, show n + k + 1 - (p + (n + 1) - p) = k by omega]
      have split : s = s.take k ++ a :: y := by
        have := take_append_drop k s
        conv => lhs; rw [← this]
        congr 1
        rw [← at', ← rest, drop_drop]
        congr 1; omega
      have size : (s.take k).length = k := by
        have whole := congrArg length at'
        have left := congrArg length rest
        rw [length_drop, length_cons] at whole
        rw [length_drop] at left
        rw [length_take]; omega
      have head : (s.take k).head? ≠ some 126 := by
        intro h
        refine next ?_
        rw [← h]
        exact (take_first (ne_nil_of_mem (mem_of_mem_head? h))).symm
      have mark : mailStart (s.take k) = false := by
        rw [Bool.eq_false_iff] at mark ⊢
        refine fun h => mark ?_
        unfold mailStart at h ⊢
        refine Bool.or_eq_true_iff.mpr ((Bool.or_eq_true_iff.mp h).imp ?_ ?_) <;>
          exact fun h => isPrefixOf_iff_prefix.mpr ((isPrefixOf_iff_prefix.mp h).trans (take_prefix _ _))
      rw [wordsSize_tildes head mark]
      congr 1
      have last : ∀ l, (s.take k).getLast? = some l → alphanumeric l = false := by
        intro l eq
        refine before l ?_
        have pos : 0 < k := by rw [← size]; exact length_pos_of_mem (mem_of_getLast? eq)
        rw [getLast?_eq_getElem?, size, getElem?_take_of_lt (by omega)] at eq
        rw [show p + (n + k + 1) - 1 = p + (n + 1) + (k - 1) by omega, ← getElem?_drop, rest]
        exact eq
      rw [stretch_cut last ⟨no.1, no.2.1, no.2.2.1, no.2.2.2.1⟩ 126 y, ← split, size]

/-! ## What the pass finds there -/

/-- A token of plain text -/
abbrev wordsOn (raw text : Text) : Token := .node raw (.words text (some false)) []

theorem glue_texts (r t r' t' : Text) (e e' : Option Bool) (calm : e.getD false = false) (calm' : e'.getD false = false)
    (more : List Token) : glue (.node r (.words t e) []) (glue (.node r' (.words t' e') []) more) =
      glue (.node (r ++ r') (.words (t ++ t') e) []) more := by
  rw [glue_glue]
  have : (Token.node r (.words t e) []).join (.node r' (.words t' e') []) = some (.node (r ++ r') (.words (t ++ t') e) []) := by
    rw [Token.join]; exact ite_eq_left (by rw [calm, calm']; rfl)
  rw [this]

theorem glue_words (r t r' t' : Text) (e : Option Bool) (calm : e.getD false = false) (more : List Token) :
    glue (.node r (.words t e) []) (glue (wordsOn r' t') more) = glue (.node (r ++ r') (.words (t ++ t') e) []) more :=
  glue_texts r t r' t' e _ calm rfl more

/-- After the unit `w` a link starts at `v` if and only if it would start there without it. -/
structure Passes (w v : UInt16) : Prop where
  word : alphanumeric w = false
  high : Plain.high w = false
  web : white w = true ∨ (units "*_~(").contains w = true ∨ v ≠ 119

theorem special_opens {u : UInt16} (h : special u = false) : Settle.opens u = false ∧ u ≠ 33 := by
  have list : units "\\<![`*~_" = [92, 60, 33, 91, 96, 42, 126, 95] := by decide
  unfold special at h
  rw [list] at h
  have this : ¬(u = 92 ∨ u = 60 ∨ u = 33 ∨ u = 91 ∨ u = 96 ∨ u = 42 ∨ u = 126 ∨ u = 95) := by simpa using h
  simp only [not_or] at this
  refine ⟨?_, this.2.2.1⟩
  simp [Settle.opens, this]

/-- Plain text does not stop at this place. So the pass finds plain text here, and as much of it. -/
theorem goes_step {t s : Text} {c : Nat} {w v : UInt16} (passes : Passes w v) (here : t.drop c = v :: s)
    (some : 0 < goes t c w) (b : Option Nat) : later unicode t c b =
      glue (wordsOn ((t.drop c).take (goes t c w)) (decode ((t.drop c).take (goes t c w))))
        (later unicode t (c + goes t c w) (lastPoint ((t.drop c).take (goes t c w)))) := by
  have less : c < t.length := by
    have := congrArg length here
    rw [length_drop, length_cons] at this; omega
  have mail : ahead (emails t.length 0 true t) c ≠ Option.some 0 := fun eq => by
    unfold goes at some; rw [eq] at some; simp at some
  have on : halts w (v :: s) = false := by
    rw [Bool.eq_false_iff]
    intro h
    have := stretch_halts h
    unfold goes at some
    rw [here, this] at some
    split at some <;> simp at some
  rw [halts] at on
  simp only [Bool.or_eq_false_iff] at on
  obtain ⟨⟨⟨⟨plain, protocol⟩, www⟩, mailto⟩, line⟩ := on
  obtain ⟨opens, image⟩ := special_opens plain
  have units := opens_units opens
  have dull : Dull (t.drop c) := by rw [here]; exact dull_unit opens fun eq => absurd eq image
  have noBreak : breakSize (t.drop c) = 0 := by
    rw [here]
    have slash : ((v :: s).head? == Option.some 92) = false := by simpa using units.1
    unfold breakSize
    rw [slash]
    dsimp only
    rw [ite_eq_right (by decide)]
    unfold hardBreak at line
    by_cases two : 2 ≤ indent (v :: s)
    · rw [ite_eq_left two]
      rw [decide_eq_true two, Bool.true_and] at line
      split
      · rename_i eq; rw [eq] at line; contradiction
      · rfl
    · rw [ite_eq_right two]; split <;> rfl
  have web : webAt t c = false := by
    unfold webAt
    rw [here, Bool.or_eq_false_iff]
    refine ⟨by simpa using mail, ?_⟩
    have zero : protocolSize (v :: s) = 0 := by
      rw [letter_word passes.word] at protocol; simpa using protocol
    have noMail : mailStart (v :: s) = false := by rw [passes.word] at mailto; simpa using mailto
    unfold urlStart
    rw [zero, noMail]
    cases at' : (Marked.units "www.").isPrefixOf (v :: s) with
    | false => simp
    | true =>
      exfalso
      rw [at', Bool.and_true, Bool.or_eq_false_iff] at www
      have first : v = 119 := by
        have := isPrefixOf_iff_prefix.mp at'
        exact (cons_prefix_cons.mp this).1.symm
      rcases passes.web with h | h | h
      · rw [h] at www; exact absurd www.1 (by decide)
      · rw [h] at www; exact absurd www.2 (by decide)
      · exact h first
  have size : plainAt t c = goes t c w := by
    rw [plainAt_goes here units.2.1 units.2.2.2.2.2.1 mail, goes_split (w := w) (k := 1) some, here]
    rfl
  rw [plain_step less dull noBreak (by rw [web]; exact fun h => absurd h (by decide)) b]
  unfold plainText
  rw [size]

/-- Plain text goes up to this place or over it, and its first part is not decoded. Then the
pass is this part and what it finds at the place. -/
theorem cross {t s : Text} {q c : Nat} {w v : UInt16} (passes : Passes w v) (here : t.drop c = v :: s) (less : q < c)
    (last : ((t.drop q).take (c - q)).getLast? = some w) {b b' : Option Nat}
    (step : later unicode t q b = glue (wordsOn ((t.drop q).take (c - q + goes t c w)) (decode ((t.drop q).take (c - q + goes t c w))))
      (later unicode t (q + (c - q + goes t c w)) (if goes t c w = 0 then b' else lastPoint ((t.drop q).take (c - q + goes t c w)))))
    (same : decode ((t.drop q).take (c - q + goes t c w)) =
      (t.drop q).take (c - q) ++ decode ((t.drop c).take (goes t c w))) :
    later unicode t q b = glue (wordsOn ((t.drop q).take (c - q)) ((t.drop q).take (c - q))) (later unicode t c b') := by
  have rest : (t.drop q).drop (c - q) = t.drop c := by rw [drop_drop]; congr 1; omega
  rw [step, same]
  by_cases zero : goes t c w = 0
  · rw [ite_eq_left zero, zero, take_zero, Nat.add_zero, show q + (c - q) = c by omega]
    have : decode [] = [] := rfl
    rw [this, append_nil]
  · rw [ite_eq_right zero, goes_step passes here (by omega) b', glue_words _ _ _ _ _ rfl, take_add, rest,
      show q + (c - q + goes t c w) = c + goes t c w by omega]
    congr 2
    refine lastPoint_append ?_ ?_
    · rw [here]
      obtain ⟨n, eq⟩ : ∃ n, goes t c w = n + 1 := ⟨goes t c w - 1, by omega⟩
      rw [eq]; simp
    · rw [last]
      show (Plain.high w && _) = false
      rw [passes.high]; rfl

end Incremental.Marked
