import Incremental.Marked.Plains

/-!
# One step of the pass

`later` are the tokens from a place of a text on. Each step gives one token, and its
source is the text at this place.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- The tokens of a text from a place on. -/
def later (unicode : Unicode) (t : Text) (p : Nat) (before : Option Nat) : List Token :=
  out unicode (veil unicode t) (emails t.length 0 true t) {} before (t.drop p)

/-- The token at a place. -/
def pieceOf (unicode : Unicode) (t : Text) (p : Nat) (before : Option Nat) : Piece :=
  piece unicode (fun _ => none) (deep unicode) {} (t.drop p) (veil unicode t) (emails t.length 0 true t) before

/-- The flag `emitted` is not read. -/
theorem out_like {masked : Text} {mails : List (Nat × Nat)} {before : Option Nat} {a b : State} (like : a.like b)
    (s : Text) : out unicode masked mails a before s = out unicode masked mails b before s :=
  (pass_agrees deep_respects (rel := fun _ b b' => b = b') (fun _ _ _ _ eq => eq ▸ .same ..)
    (fun _ _ _ _ _ _ eq h => h.elim id fun h => h.2.1.trans (eq.trans h.2.2.symm)) none like rfl).1

theorem later_step {t : Text} {p : Nat} {b : Option Nat} {q : Piece} (less : p < t.length)
    (eq : pieceOf unicode t p b = q) (size : 0 < q.size) (like : q.state.like {}) :
    later unicode t p b = glue q.token (later unicode t (p + q.size) q.before) := by
  unfold later
  rw [out_step (by rw [← length_pos_iff, length_drop]; omega) eq size, out_like like, drop_drop]

theorem later_end {t : Text} {p : Nat} (le : t.length ≤ p) (b : Option Nat) : later unicode t p b = [] := by
  unfold later; rw [drop_eq_nil_of_le le]; exact out_nil ..

theorem later_first {t : Text} {p : Nat} (less : p < t.length) (b : Option Nat) :
    ∃ more, later unicode t p b = glue (pieceOf unicode t p b).token more := by
  have more : t.drop p ≠ [] := by rw [← length_pos_iff, length_drop]; omega
  unfold later out
  rw [pass, dite_eq_right more]
  dsimp only [Option.bind_none]
  rw [pass_last]
  exact ⟨_, rfl⟩

/-! ## The source of a token -/

theorem piece_cases {nested : Nested} {state : State} {s masked : Text} {mails : List (Nat × Nat)} {before : Option Nat}
    {P : Piece → Prop} (escape : ∀ q, escapePiece state s = some q → P q) (tag : ∀ q, tagPiece state s = some q → P q)
    (link : ∀ q, linkPiece nested state s = some q → P q)
    (ref : ∀ q, refPiece (fun _ => none) nested state s = some q → P q)
    (surplus : ∀ q, surplusPiece state s masked mails before = some q → P q)
    (emphasis : ∀ q, emphasisPiece unicode nested state s masked before = some q → P q)
    (code : ∀ q, codePiece state s = some q → P q) (line : ∀ q, breakPiece state s = some q → P q)
    (auto : ∀ q, autolinkPiece state s = some q → P q) (plain : P (plainPiece state s masked.length mails before)) :
    P (piece unicode (fun _ => none) nested state s masked mails before) := by
  unfold piece
  have both {a b : Option Piece} (one : ∀ q, a = some q → P q) (two : ∀ q, b = some q → P q) :
      ∀ q, (a <|> b) = some q → P q := by
    intro q h
    rw [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.or_eq_some_iff] at h
    exact h.elim (one q) fun h => two q h.2
  have all := both escape (both tag (both link (both ref (both surplus (both emphasis (both code (both line auto)))))))
  generalize (escapePiece state s <|> _) = found at all
  cases found with
  | none => exact plain
  | some q => exact all q rfl

theorem trimLink_suffix (n : Nat) (s : Text) : trimLink n s <:+ s := by
  induction n generalizing s with
  | zero => exact suffix_refl _
  | succ n ih =>
    cases s with
    | nil => exact suffix_refl _
    | cons u after =>
      have next := (ih after).trans (suffix_cons u after)
      unfold trimLink
      dsimp only
      split
      · split
        · exact suffix_refl _
        · exact next
      · split
        · split
          · exact suffix_refl _
          · exact next
        · split
          · split
            · exact ((ih _).trans ((drop_suffix _ _).trans (drop_suffix _ _))).trans (suffix_cons u after)
            · exact next
          · split
            · exact next
            · exact suffix_refl _

/-- What the source of a token is, and for text also its size -/
def Written (state : State) (s : Text) (q : Piece) : Prop := q.token.raw <+: s ∧ (q.token.isWords = true →
  q.token.raw = s.take q.size ∧ 0 < q.size ∧ q.size ≤ s.length ∧ q.state = state ∧
    (state.inRaw = false → ∃ raw text e, q.token = .node raw (.words text e) [] ∧ e.getD false = false))

/-- The source of each token stands at this place. For text it has the size of the token. -/
theorem piece_written {nested : Nested} {state : State} {s masked : Text} {mails : List (Nat × Nat)}
    {before : Option Nat} (more : s ≠ []) :
    Written state s (piece unicode (fun _ => none) nested state s masked mails before) := by
  have full := length_pos_iff.mpr more
  have other {q : Piece} (sub : q.token.raw <+: s) (no : q.token.isWords = false) : Written state s q :=
    ⟨sub, fun h => by rw [no] at h; contradiction⟩
  refine piece_cases ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_
  · intro q h
    unfold escapePiece at h
    split at h
    · obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h
      exact other ⟨_, rfl⟩ rfl
    · contradiction
  · intro q h
    obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact other (take_prefix _ _) rfl
  · intro q h
    obtain ⟨b, _, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    unfold outputLink at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact other (take_prefix _ _) rfl
  · intro q h
    obtain ⟨b, _, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact ⟨take_prefix _ _, fun _ => ⟨rfl, Nat.one_pos, full, rfl, fun calm => ⟨_, _, _, rfl, by rw [calm]; rfl⟩⟩⟩
  · intro q h
    have run (n : Nat) (before : Option Nat) (pos : 0 < n) (le : n ≤ s.length) :
        Written state s (plainRun state s n before) :=
      ⟨take_prefix _ _, fun _ => ⟨rfl, pos, le, rfl, fun calm => ⟨_, _, _, rfl, by rw [calm]; rfl⟩⟩⟩
    obtain ⟨u, t, rfl⟩ := exists_cons_of_ne_nil more
    have size := runOf_cons u t
    have le := runOf_le u (u :: t)
    unfold surplusPiece at h
    dsimp only [headD_cons] at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    split at h
    · cases h; exact run _ _ (by omega) le
    · obtain ⟨few, h⟩ := Option.ite_none_left_eq_some.mp h
      simp only [Bool.or_eq_true, decide_eq_true_eq, not_or] at few
      cases h; exact run _ _ (by omega) (by omega)
  · intro q h
    unfold emphasisPiece at h
    dsimp only at h
    split at h
    · obtain ⟨⟨_, outer⟩, _, rfl⟩ := Option.map_eq_some_iff.mp h
      refine other (take_prefix _ _) ?_
      dsimp only [spanPiece]
      cases outer == 1 <;> rfl
    · obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
      exact other (take_prefix _ _) rfl
  · intro q h
    obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact other (take_prefix _ _) rfl
  · intro q h
    unfold breakPiece at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact other (take_prefix _ _) rfl
  · intro q h
    obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact other (take_prefix _ _) rfl
  · rw [plain_ahead]
    dsimp only
    generalize (if state.inLink then none else ahead mails (masked.length - s.length)) = next
    have plain : Written state s (wordsPiece state (reach next s) before) := by
      have part : reach next s <+: s := by
        unfold reach; split
        · exact take_prefix _ _
        · exact prefix_refl _
      have some : reach next s ≠ [] := by
        unfold reach; split
        · rw [← length_pos_iff, length_take]; omega
        · exact more
      obtain ⟨pos, le⟩ := wordsSize_bounds some
      refine ⟨(take_prefix _ _).trans part, fun _ => ⟨?_, pos, Nat.le_trans le part.length_le, rfl,
        fun calm => ⟨_, _, _, rfl, by rw [calm]; rfl⟩⟩⟩
      show (reach next s).take (wordsSize (reach next s)) = s.take (wordsSize (reach next s))
      obtain ⟨w, eq⟩ := part
      exact (take_append_of_le_length le).symm.trans (congrArg _ eq)
    split
    · cases h : urlPiece state s with
      | none => exact plain
      | some q =>
        obtain ⟨⟨size, kind⟩, _, rfl⟩ := Option.map_eq_some_iff.mp h
        refine other ?_ rfl
        show (if kind == .email then s.take size else (trimLink size (s.take size).reverse).reverse) <+: s
        split
        · exact take_prefix _ _
        · refine IsPrefix.trans ?_ (take_prefix size s)
          have := reverse_prefix.mpr (trimLink_suffix size (s.take size).reverse)
          rwa [reverse_reverse] at this
    · exact plain

theorem pieceOf_written {t : Text} {p : Nat} (less : p < t.length) (b : Option Nat) :
    (pieceOf unicode t p b).token.raw <+: t.drop p ∧ ((pieceOf unicode t p b).token.isWords = true →
      (pieceOf unicode t p b).token.raw = (t.drop p).take (pieceOf unicode t p b).size ∧
        0 < (pieceOf unicode t p b).size ∧ (pieceOf unicode t p b).size ≤ t.length - p ∧
          (pieceOf unicode t p b).state = {} ∧
            ∃ raw text e, (pieceOf unicode t p b).token = .node raw (.words text e) [] ∧ e.getD false = false) := by
  have h := piece_written (unicode := unicode) (nested := deep unicode) (state := {}) (masked := veil unicode t)
    (mails := emails t.length 0 true t) (before := b) (s := t.drop p) (by rw [← length_pos_iff, length_drop]; omega)
  unfold Written at h
  rw [length_drop] at h
  refine ⟨h.1, fun words => ?_⟩
  obtain ⟨one, two, three, four, five⟩ := h.2 words
  exact ⟨one, two, three, four, five rfl⟩

/-- The first token is a prefix of the rest, and it is not empty if it is text. -/
theorem later_raw {t : Text} {p : Nat} (less : p < t.length) (b : Option Nat) : ∃ a more, later unicode t p b = a :: more ∧
    a.raw <+: t.drop p ∧ (a.isWords = true → a.raw ≠ []) ∧
      (a.isWords = (pieceOf unicode t p b).token.isWords) := by
  generalize size : t.length - p = n
  induction n using Nat.strongRecOn generalizing p b with
  | ind n ih =>
    obtain ⟨sub, text⟩ := pieceOf_written (unicode := unicode) less b
    obtain ⟨rest, eq⟩ := later_first (unicode := unicode) less b
    by_cases words : (pieceOf unicode t p b).token.isWords = true
    · obtain ⟨raw, pos, le, same, _⟩ := text words
      have full : (pieceOf unicode t p b).token.raw ≠ [] := by
        rw [raw, ← length_pos_iff, length_take, length_drop]; omega
      rw [later_step less rfl pos (by rw [same]; exact .same _)]
      by_cases last : t.length ≤ p + (pieceOf unicode t p b).size
      · rw [later_end last]
        exact ⟨_, [], rfl, sub, fun _ => full, rfl⟩
      · obtain ⟨a, more, eq, part, _, _⟩ := ih _ (by omega) (p := p + (pieceOf unicode t p b).size)
          (by omega) (pieceOf unicode t p b).before rfl
        rw [eq, glue]
        cases join : (pieceOf unicode t p b).token.join a with
        | none => exact ⟨_, _, rfl, sub, fun _ => full, rfl⟩
        | some c =>
          refine ⟨c, more, rfl, ?_⟩
          generalize (pieceOf unicode t p b) = q at *
          obtain ⟨⟨r, info, children⟩, size, state, before⟩ := q
          obtain ⟨r', info', children'⟩ := a
          cases info <;> first | contradiction | skip
          cases info' <;> first | contradiction | skip
          rename_i text escaped text' escaped'
          obtain ⟨_, join⟩ := Option.ite_none_right_eq_some.mp join
          cases join
          have raw : r = (t.drop p).take size := raw
          have part : r' <+: t.drop (p + size) := part
          refine ⟨?_, fun _ => ?_, rfl⟩
          · show r ++ r' <+: t.drop p
            obtain ⟨w, eq⟩ := part
            refine ⟨w, ?_⟩
            rw [append_assoc, eq, raw, ← drop_drop, take_append_drop]
          · show r ++ r' ≠ []
            exact fun none => full (append_eq_nil_iff.mp none).1
    · rw [eq, glue_cons (.inl (by simpa using words))]
      exact ⟨_, rest, rfl, sub, fun h => absurd h words, rfl⟩

/-- A text token outside of raw HTML -/
theorem later_calm {t : Text} {p : Nat} {b : Option Nat} {raw text : Text} {e : Option Bool} {children more : List Token}
    (h : later unicode t p b = .node raw (.words text e) children :: more) : children = [] ∧ e.getD false = false := by
  have less : p < t.length := by
    refine Nat.lt_of_not_le fun le => ?_
    rw [later_end le] at h; contradiction
  obtain ⟨_, _, eq, _, _, same⟩ := later_raw (unicode := unicode) less b
  rw [h] at eq
  cases eq
  obtain ⟨_, _, _, _, r, x, e', shape, calm⟩ := (pieceOf_written (unicode := unicode) less b).2 same.symm
  obtain ⟨rest, eq⟩ := later_first (unicode := unicode) less b
  rw [h, shape] at eq
  cases rest with
  | nil => cases eq; exact ⟨rfl, calm⟩
  | cons c rest =>
    rw [glue] at eq
    cases join : (Token.node r (.words x e') []).join c with
    | none => rw [join] at eq; cases eq; exact ⟨rfl, calm⟩
    | some d =>
      rw [join] at eq
      obtain ⟨r', info', children'⟩ := c
      cases info' <;> first | contradiction | skip
      obtain ⟨_, join⟩ := Option.ite_none_right_eq_some.mp join
      cases join
      cases eq
      exact ⟨rfl, calm⟩

/-! ## A text token in steps -/

/-- The tokens are text of this size, and then `more`. -/
def Spelled (n : Nat) (more tokens : List Token) : Prop := (n = 0 ∧ tokens = more) ∨
  0 < n ∧ ∃ a, tokens = a :: more ∧ a.isWords = true ∧ a.raw.length = n

/-- In a text token each step gives text, and the rest of the token follows. -/
theorem Spelled.glue {t : Text} {p n : Nat} {b : Option Nat} {more : List Token} {a : Token} (words : a.isWords = true)
    (some : 0 < n) (h : Spelled n more (glue a (later unicode t p b))) :
    a.raw.length ≤ n ∧ Spelled (n - a.raw.length) more (later unicode t p b) := by
  obtain ⟨zero, _⟩ | ⟨_, d, eq, isWords, size⟩ := h
  · omega
  by_cases last : t.length ≤ p
  · rw [later_end last] at eq ⊢
    cases eq
    exact ⟨by omega, .inl ⟨by omega, rfl⟩⟩
  · obtain ⟨c, rest, eq', _, full, _⟩ := later_raw (unicode := unicode) (by omega : p < t.length) b
    rw [eq'] at eq ⊢
    rw [Marked.glue] at eq
    cases join : a.join c with
    | some d =>
      rw [join] at eq
      cases eq
      obtain ⟨r, info, children⟩ := a
      obtain ⟨r', info', children'⟩ := c
      cases info <;> first | contradiction | skip
      cases info' <;> first | contradiction | skip
      obtain ⟨_, join⟩ := Option.ite_none_right_eq_some.mp join
      cases join
      have size : (r ++ r').length = n := size
      have full := length_pos_iff.mpr (full rfl)
      change 0 < r'.length at full
      change r.length ≤ n ∧ Spelled (n - r.length) _ _
      rw [length_append] at size
      exact ⟨by omega, .inr ⟨by omega, _, rfl, rfl, by change r'.length = _; omega⟩⟩
    | none =>
      rw [join] at eq
      cases eq
      exact ⟨by omega, .inl ⟨by omega, rfl⟩⟩

theorem Spelled.step {t : Text} {p n : Nat} {b : Option Nat} {more : List Token} (some : 0 < n)
    (h : Spelled n more (later unicode t p b)) : p < t.length ∧ (pieceOf unicode t p b).token.isWords = true ∧
      (pieceOf unicode t p b).size ≤ n ∧
      Spelled (n - (pieceOf unicode t p b).size) more
        (later unicode t (p + (pieceOf unicode t p b).size) (pieceOf unicode t p b).before) := by
  have less : p < t.length := by
    refine Nat.lt_of_not_le fun le => ?_
    rw [later_end le] at h
    rcases h with h | ⟨_, a, eq, _⟩
    · omega
    · contradiction
  have words : (pieceOf unicode t p b).token.isWords = true := by
    obtain ⟨_, _, eq', _, _, same⟩ := later_raw (unicode := unicode) less b
    rcases h with h | ⟨_, a, eq, words, _⟩
    · omega
    · rw [eq] at eq'
      cases eq'
      rw [← same, words]
  obtain ⟨raw, pos, le, state, _⟩ := (pieceOf_written (unicode := unicode) less b).2 words
  have width : (pieceOf unicode t p b).token.raw.length = (pieceOf unicode t p b).size := by
    rw [raw, length_take, length_drop]; omega
  rw [later_step less rfl pos (by rw [state]; exact .same _)] at h
  obtain ⟨short, rest⟩ := h.glue words some
  rw [width] at short rest
  exact ⟨less, words, short, rest⟩

end Incremental.Marked
