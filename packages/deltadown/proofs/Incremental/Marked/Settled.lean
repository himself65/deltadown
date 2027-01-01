import Incremental.Marked.Guards

/-!
# The pass behind a span that settles

A span that `Settle.advance` accepts is the same with every later text, and the pass over the
rest of the text goes on behind it. If the text behind the span settles it, this pass is the
pass over a text that starts there.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

theorem simple_last {s : Settle.Span} {text raw : Text} (auto : (s.kind == .link && s.autolink) = false)
    (h : Settle.simpleLink s text raw = true) : raw.getLast? = some 41 ∧ 4 ≤ raw.length := by
  obtain ⟨href, title, _, _, eq⟩ := simple_raw auto h
  have shape : raw = ((if s.kind == .image then [33] else []) ++ 91 :: text ++ 93 :: 40 :: href ++ title) ++ [41] := by
    rw [eq]; unfold linkRaw; simp
  exact ⟨by rw [shape]; exact getLast?_concat, by rw [shape]; simp; omega⟩

/-- A link that settles ends with its parenthesis. -/
theorem link_last {raw href x : Text} {title : Option Text} {image : Bool} {children : List Token}
    (whole : Settle.selfContained (viewSpan (.node raw (.link image false href title x) children)) = true) :
    raw.getLast? = some 41 := by
  have plain {s : Settle.Span} {text : Text} (auto : (s.kind == .link && s.autolink) = false)
    (h : Settle.simpleLink s text raw = true) : raw.getLast? = some 41 := (simple_last auto h).1
  cases image with
  | true => exact plain rfl whole
  | false =>
    cases children with
    | nil => exact plain rfl whole
    | cons c more =>
      cases more with
      | cons d more => exact plain rfl whole
      | nil =>
        have whole : (if ((viewSpan c).kind == .image && x == (viewSpan c).raw) = true then
            Settle.simpleLink (viewSpan c) (viewSpan c).text (viewSpan c).raw &&
              Settle.simpleLink (viewSpan (.node raw (.link false false href title x) [c])) []
                (raw.take 1 ++ raw.drop ((viewSpan c).raw.length + 1))
            else Settle.simpleLink (viewSpan (.node raw (.link false false href title x) [c])) x raw) = true := whole
        split at whole
        · obtain ⟨last, long⟩ := simple_last rfl (Bool.and_eq_true_iff.mp whole).2
          have more : raw.drop ((viewSpan c).raw.length + 1) ≠ [] := by
            intro none
            rw [none, length_append, length_take] at long
            simp at long; omega
          rw [getLast?_right more] at last
          rw [← take_append_drop ((viewSpan c).raw.length + 1) raw, getLast?_right more]
          exact last
        · exact plain rfl whole

/-- A link that shows its address and settles is not in angle brackets. -/
theorem auto_url {s : Text} {q : Piece} {other : Prop}
    (h : autolinkPiece {} s = some q ∧ s.headD 0 = 60 ∨ urlPiece {} s = some q ∧ other)
    (whole : Settle.selfContained (viewSpan q.token) = true) :
    urlPiece {} s = some q ∧ Settle.free [92, 96, 91, 42, 95, 126, 60] q.token.raw = true := by
  have auto : ∃ raw text href, q.token = .node raw (.link false true href none text) [.node text (.words text none) []] := by
    rcases h with ⟨h, _⟩ | ⟨h, _⟩
    · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; exact ⟨_, _, _, rfl⟩
    · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h; exact ⟨_, _, _, rfl⟩
  obtain ⟨_, _, _, eq⟩ := auto
  have free : Settle.free [92, 96, 91, 42, 95, 126, 60] q.token.raw = true := by
    rw [eq] at whole ⊢; exact whole
  refine ⟨?_, free⟩
  rcases h with ⟨h, angle⟩ | ⟨h, _⟩
  · obtain ⟨⟨size, isMail⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    have bounds := autolinkSize_bounds found
    have isIn : 60 ∈ s.take size := by
      obtain ⟨size, rfl⟩ : ∃ r, size = r + 1 := ⟨size - 1, by omega⟩
      cases s with
      | nil => exact absurd angle (by decide)
      | cons v s =>
        obtain rfl : v = 60 := angle
        exact mem_cons_self
    exact absurd (free_units free 60 isIn) (by decide)
  · exact h

/-- The piece has the size of its text, and the pass starts anew behind it. -/
structure Sealed (q : Piece) : Prop where
  size : q.size = q.token.raw.length
  full : q.token.raw ≠ []
  calm : q.state.like {}
  before : q.before = none
  slash : q.token.raw.getLast? = some 92 → q.token.raw = [92, 92]

theorem framed_sealed {s x : Text} {a : UInt16} {k size outer : Nat} {info : Text → Info} (mark : runMark a)
    (frame : Framed a k x s size) : Sealed (spanPiece (deep unicode) {} s info size outer) := by
  obtain ⟨pos, _, _, clean, ⟨r, split⟩, long⟩ := frame
  have raw : s.take size = replicate k a ++ (x ++ replicate k a) := by rw [split, long]; exact (framed_take ..).1
  have other := mark_walls mark
  obtain ⟨k, rfl⟩ : ∃ n, k = n + 1 := ⟨k - 1, by omega⟩
  have last : (s.take size).getLast? = some a := by
    rw [raw]
    conv => lhs; rw [replicate_succ' (n := k)]
    rw [← append_assoc, ← append_assoc]; exact getLast?_concat
  refine ⟨?_, ?_, deep_plain (fun h => ?_) _, rfl, fun eq => absurd (Option.some.inj (last.symm.trans eq)) other.1⟩
  · show size = (s.take size).length
    rw [raw, long]; simp; omega
  · show s.take size ≠ []
    rintro none; rw [none] at last; contradiction
  · have := mem_of_mem_drop (mem_of_mem_take h)
    rw [raw] at this
    rcases mem_append.mp this with h | h
    · exact other.2.2.2 (eq_of_mem_replicate h).symm
    · rcases mem_append.mp h with h | h
      · exact (clean.units 60 h).2.2.2 rfl
      · exact other.2.2.2 (eq_of_mem_replicate h).symm

theorem span_sealed {u m : Text} {o : Nat} {b : Option Nat} {q : Piece}
    (mask : veil unicode u = m ++ scan unicode false (u.drop o)) (here : pieceOf unicode u o b = q)
    (other : q.token.isWords = false) (whole : Settle.selfContained (viewSpan q.token) = true) : Sealed q := by
  have rule := piece_rule (unicode := unicode) (nested := deep unicode) (state := {}) (s := u.drop o) (masked := veil unicode u)
      (mails := emails u.length 0 true u) (b := b)
  have here' : piece unicode (fun _ => none) (deep unicode) {} (u.drop o) (veil unicode u) (emails u.length 0 true u) b = q := here
  rw [here'] at rule
  have ended {v : UInt16} (last : q.token.raw.getLast? = some v) (no : v ≠ 92) :
      q.token.raw ≠ [] ∧ (q.token.raw.getLast? = some 92 → q.token.raw = [92, 92]) :=
    ⟨by rintro none; rw [none] at last; contradiction, fun eq => absurd (Option.some.inj (last.symm.trans eq)) no⟩
  rcases rule with ⟨h, _⟩ | ⟨h, _, _, _, _, eq⟩ | ⟨h, _, _, _, _, _, _, eq⟩ | h | ⟨h, _⟩ | ⟨h, _⟩ | ⟨h, _⟩ |
    ⟨_, _, _, _, eq, h⟩
  · unfold escapePiece at h
    split at h
    · rename_i x rest _
      obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h
      refine ⟨rfl, cons_ne_nil _ _, .same _, rfl, fun last => ?_⟩
      obtain rfl : x = 92 := Option.some.inj last
      rfl
    · contradiction
  · have bare := whole
    rw [eq] at bare
    obtain ⟨outside, bare⟩ := Bool.and_eq_true_iff.mp bare
    have fixed := fixes_tag (unicode := unicode) h (by rw [eq]; exact bare) (by rw [eq]; exact (Bool.not_eq_true' _).mp outside)
    have last := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp bare).1).1).2
    obtain ⟨full, slash⟩ := ended (v := 62) (by rw [eq]; exact beq_iff_eq.mp last) (by decide)
    exact ⟨fixed.size, full, fixed.calm, fixed.before, slash⟩
  · have fixed := fixes_link h whole
    obtain ⟨full, slash⟩ := ended (v := 41) (by rw [eq] at whole ⊢; exact link_last whole) (by decide)
    exact ⟨fixed.size, full, fixed.calm, fixed.before, slash⟩
  · rw [other] at h; contradiction
  · rw [mask] at h
    rcases emphasisPiece_some h with ⟨mark, size, outer, found, rfl⟩ | ⟨head, size, outer, found, rfl⟩
    · obtain ⟨k, x, frame⟩ := emphasis_frame mark found whole
      exact framed_sealed (by rcases mark with h | h <;> rw [h] <;> decide) frame
    · obtain ⟨x, frame⟩ := deleted_frame found whole
      exact framed_sealed (by decide) frame
  · obtain ⟨⟨run, close⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    obtain ⟨inner, after, split, long, pos, _⟩ := codeSpan_some found
    have width : close + run = (replicate run (96 : UInt16) ++ inner ++ replicate run 96).length := by simp; omega
    have raw : (u.drop o).take (close + run) = replicate run 96 ++ inner ++ replicate run 96 := by
      rw [split, width]; exact take_left
    obtain ⟨run, rfl⟩ : ∃ n, run = n + 1 := ⟨run - 1, by omega⟩
    have last : ((u.drop o).take (close + (run + 1))).getLast? = some 96 := by
      rw [raw, replicate_succ' (n := run), ← append_assoc]; exact getLast?_concat
    obtain ⟨full, slash⟩ := ended last (by decide)
    refine ⟨?_, full, .same _, rfl, slash⟩
    show close + (run + 1) = ((u.drop o).take (close + (run + 1))).length
    rw [raw]; exact width
  · obtain ⟨some, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    obtain ⟨x, after, split, start, full⟩ := breakSize_some (by simpa using some)
    have width : breakSize (u.drop o) = (x ++ 10 :: after.takeWhile spaceTab).length := by
      rw [split, breakSize_of start full]; simp; omega
    have raw : (u.drop o).take (breakSize (u.drop o)) = x ++ 10 :: after.takeWhile spaceTab := by
      have list : u.drop o = (x ++ 10 :: after.takeWhile spaceTab) ++ after.dropWhile spaceTab := by
        rw [split, append_assoc, cons_append, takeWhile_append_dropWhile]
      rw [width, list]; exact take_left
    refine ⟨?_, ?_, .same _, rfl, fun last => ?_⟩
    · show breakSize (u.drop o) = ((u.drop o).take (breakSize (u.drop o))).length
      rw [raw]; exact width
    · show (u.drop o).take (breakSize (u.drop o)) ≠ []
      rw [raw]; simp
    · have last : ((u.drop o).take (breakSize (u.drop o))).getLast? = Option.some 92 := last
      rw [raw, getLast?_right (cons_ne_nil _ _)] at last
      have isIn := mem_of_getLast? last
      rcases mem_cons.mp isIn with h | h
      · exact absurd h (by decide)
      · exact absurd (all_eq_true.mp all_takeWhile 92 h) (by decide)
  · obtain ⟨h, free⟩ := auto_url h whole
    obtain ⟨_, _, _, _, full, _, size, state, before⟩ := urlPiece_some h
    refine ⟨size, full, state ▸ .same _, before, fun last => absurd (free_units free 92 (mem_of_getLast? last)) (by decide)⟩

/-- No later text changes a span that settles. -/
theorem span_lasts (sound : unicode.Sound) {u m : Text} {o n : Nat} {w : Option UInt16} {β : Text → Option Nat} {q : Piece}
    {c : Token} (stand : Stand unicode u o n w m β) (steady : Steady u o w β) (here : pieceOf unicode u o (β []) = q)
    (other : q.token.isWords = false) (ok : Accepts q.token c) (part : c.raw <+: u.drop (o + q.token.raw.length))
    (less : o + q.token.raw.length < u.length) : Lasts unicode u o β q := by
  have mask := stand.masked []
  rw [append_nil] at mask
  have guard := span_guard mask here other ok part
  have rule := piece_rule (unicode := unicode) (nested := deep unicode) (state := {}) (s := u.drop o) (masked := veil unicode u)
      (mails := emails u.length 0 true u) (b := β [])
  have here' : piece unicode (fun _ => none) (deep unicode) {} (u.drop o) (veil unicode u) (emails u.length 0 true u) (β []) = q :=
    here
  rw [here'] at rule
  rcases rule with ⟨h, _⟩ | ⟨h, _, _, _, _, eq⟩ | ⟨h, _⟩ | h | ⟨h, _, _, _, eq⟩ | ⟨h, _⟩ | ⟨h, _⟩ |
    ⟨raw, href, x, children, eq, h⟩
  · exact (fixes_escape sound h).lasts stand.less β
  · have whole := ok.whole
    rw [eq] at whole
    obtain ⟨outside, bare⟩ := Bool.and_eq_true_iff.mp whole
    exact (fixes_tag h (by rw [eq]; exact bare) (by rw [eq]; exact (Bool.not_eq_true' _).mp outside)).lasts stand.less β
  · exact (fixes_link h ok.whole).lasts stand.less β
  · rw [other] at h; contradiction
  · exact runs_lasts stand steady h ok.whole (settles_firm (ok.settles (by rcases eq with eq | eq | eq <;> rw [eq] <;> rfl)
      (by rcases eq with eq | eq | eq <;> rw [eq] <;> rfl)) part)
  · refine (fixes_code h ?_).lasts stand.less β
    rw [(span_sealed mask here other ok.whole).size, length_drop]; omega
  · exact (fixes_break sound h).lasts stand.less β
  · obtain ⟨h, free⟩ := auto_url h ok.whole
    have spaced : Settle.spaced c.raw = true := by
      have next := ok.next
      rw [eq] at next
      exact next.resolve_left Bool.false_ne_true
    refine url_lasts guard ?_ h here free
    obtain ⟨x, y, split⟩ := spaced_split spaced
    have := part.subset (split ▸ mem_append_right x mem_cons_self)
    rw [← drop_drop] at this
    exact mem_of_mem_drop this

/-- Behind a text token comes a token of another kind, and the pass is at its place. -/
theorem later_after {t : Text} {p : Nat} {b : Option Nat} {a : Token} {more : List Token} (h : later unicode t p b = a :: more)
    (word : a.isWords = true) : (∀ c ∈ more.head?, c.isWords = false) ∧
      ∃ b', later unicode t (p + a.raw.length) b' = more := by
  have pos : 0 < a.raw.length := by
    have less : p < t.length := by
      refine Nat.lt_of_not_le fun le => ?_
      rw [later_end le] at h; contradiction
    obtain ⟨_, _, eq, _, full, _⟩ := later_raw (unicode := unicode) less b
    rw [h] at eq
    cases eq
    exact length_pos_iff.mpr (full word)
  have spelled : Spelled a.raw.length more (later unicode t p b) := .inr ⟨pos, a, h, word, rfl⟩
  clear h word
  generalize a.raw.length = n at pos spelled
  induction n using Nat.strongRecOn generalizing p b with
  | ind n ih =>
    obtain ⟨less, words, le, next⟩ := spelled.step pos
    obtain ⟨_, size, _, state, calm⟩ := (pieceOf_written (unicode := unicode) less b).2 words
    rcases next with ⟨zero, eq⟩ | next
    · have whole : (pieceOf unicode t p b).size = n := by omega
      rw [whole] at eq
      refine ⟨fun c first => Bool.eq_false_iff.mpr fun text => ?_, _, eq⟩
      have step := later_step less rfl size (state ▸ .same _)
      rw [whole, eq] at step
      rcases spelled with ⟨zero, _⟩ | ⟨_, a, start, _⟩
      · omega
      rw [start] at step
      cases more with
      | nil => contradiction
      | cons d more =>
        obtain rfl : d = c := Option.some.inj first
        obtain ⟨r, info, children⟩ := d
        cases info <;> first | contradiction | skip
        obtain ⟨rfl, calm'⟩ := later_calm eq
        obtain ⟨r', x', e', token, calm⟩ := calm
        rw [token, glue, Token.join, ite_eq_left (by rw [calm, calm']; rfl)] at step
        exact absurd (congrArg length step) (by simp)
    · obtain ⟨apart, b', eq⟩ := ih _ (by omega) next.1 (.inr next)
      exact ⟨apart, b', by rw [← eq]; congr 1; omega⟩

/-- A token that is no text is the piece at its place. -/
theorem later_other {t : Text} {p : Nat} {b : Option Nat} {a : Token} {more : List Token} (h : later unicode t p b = a :: more)
    (other : a.isWords = false) : p < t.length ∧ (pieceOf unicode t p b).token = a ∧ a.raw <+: t.drop p := by
  have less : p < t.length := by
    refine Nat.lt_of_not_le fun le => ?_
    rw [later_end le] at h; contradiction
  obtain ⟨_, _, eq, raw, _, same⟩ := later_raw (unicode := unicode) less b
  rw [h] at eq
  cases eq
  rw [other] at same
  obtain ⟨rest, eq⟩ := later_first (unicode := unicode) less b
  rw [h, glue_cons (.inl same.symm)] at eq
  exact ⟨less, (cons.inj eq).1.symm, raw⟩

/-- The tokens behind a self-contained span -/
theorem span_next {u m : Text} {o : Nat} {b : Option Nat} {a c : Token} {more : List Token}
    (mask : veil unicode u = m ++ scan unicode false (u.drop o)) (start : later unicode u o b = a :: c :: more)
    (other : a.isWords = false) (whole : Settle.selfContained (viewSpan a) = true) :
    o + a.raw.length < u.length ∧ later unicode u (o + a.raw.length) none = c :: more ∧ c.raw <+: u.drop (o + a.raw.length) := by
  obtain ⟨less, token, _⟩ := later_other start other
  generalize here : pieceOf unicode u o b = q at token
  subst token
  have sealed := span_sealed mask here other whole
  have rest : later unicode u (o + q.token.raw.length) none = c :: more := by
    rw [later_step less here (by rw [sealed.size]; exact length_pos_iff.mpr sealed.full) sealed.calm, glue_cons (.inl other),
      sealed.before, sealed.size] at start
    exact (cons.inj start).2
  have less' : o + q.token.raw.length < u.length := by
    refine Nat.lt_of_not_le fun le => ?_
    rw [later_end le] at rest; contradiction
  obtain ⟨_, _, eq, part, _⟩ := later_raw (unicode := unicode) less' none
  rw [rest] at eq
  cases eq
  exact ⟨less', rest, part⟩

/-- The place behind a span `a` at the place `o`, for all longer texts -/
structure Crossed (unicode : Unicode) (u : Text) (o : Nat) (β : Text → Option Nat) (a : Token) (more : List Token)
    (m : Text) : Prop where
  size : m.length = o + a.raw.length
  less : o + a.raw.length < u.length
  masked : ∀ z, veil unicode (u ++ z) = m ++ scan unicode false ((u ++ z).drop (o + a.raw.length))
  rest : later unicode u (o + a.raw.length) none = more
  same : ∀ z, later unicode (u ++ z) o (β z) = a :: later unicode (u ++ z) (o + a.raw.length) none
  part : a.raw <+: u.drop o
  full : a.raw ≠ []
  slash : a.raw.getLast? = some 92 → a.raw = [92, 92]

theorem span_step (sound : unicode.Sound) {u m : Text} {o n : Nat} {w : Option UInt16} {β : Text → Option Nat}
    {a c : Token} {more : List Token} (stand : Stand unicode u o n w m β) (steady : Steady u o w β)
    (start : later unicode u o (β []) = a :: c :: more) (other : a.isWords = false) (ok : Accepts a c) :
    ∃ m', Crossed unicode u o β a (c :: more) m' := by
  have mask := stand.masked []
  rw [append_nil] at mask
  obtain ⟨less', rest, part⟩ := span_next mask start other ok.whole
  obtain ⟨_, token, raw⟩ := later_other start other
  generalize here : pieceOf unicode u o (β []) = q at token
  subst token
  have sealed := span_sealed mask here other ok.whole
  have lasts := span_lasts sound stand steady here other ok part less'
  obtain ⟨hide, size, masked⟩ := lasts.mask
  refine ⟨m ++ hide, by rw [length_append, stand.size, size, sealed.size], less', fun z => ?_, rest, fun z => ?_, raw,
    sealed.full, sealed.slash⟩
  · rw [stand.masked, masked, append_assoc, sealed.size]
  · rw [later_step (by rw [length_append]; omega) (lasts.rule z) (by rw [sealed.size]; exact length_pos_iff.mpr sealed.full)
      sealed.calm, glue_cons (.inl other), sealed.before, sealed.size]

/-- If the text behind a span settles it, the pass over the rest is the pass over a text that starts there. -/
theorem Crossed.inline (sound : unicode.Sound) {u m : Text} {o : Nat} {β : Text → Option Nat}
    {a c : Token} {more : List Token} (h : Crossed unicode u o β a (c :: more) m) (ok : Accepts a c)
    (settles : Settle.settles c.raw = true) (z : Text) : later unicode (u ++ z) (o + a.raw.length) none =
      inline unicode [] ((u ++ z).drop (o + a.raw.length)) := by
  obtain ⟨_, _, eq, part, _⟩ := later_raw (unicode := unicode) h.less none
  rw [h.rest] at eq
  cases eq
  have drop : (u ++ z).drop (o + a.raw.length) = u.drop (o + a.raw.length) ++ z :=
    drop_append_of_le_length (Nat.le_of_lt h.less)
  have part : c.raw <+: (u ++ z).drop (o + a.raw.length) := by rw [drop]; exact part.trans (prefix_append _ _)
  obtain ⟨v, r, list, opens, low, _⟩ := settles_firm settles part
  have front : (u ++ z).take (o + a.raw.length) = u.take o ++ a.raw := by
    rw [take_append_of_le_length (Nat.le_of_lt h.less), take_add, ← prefix_iff_eq_take.mp h.part]
  refine later_inline sound h.size (by rw [length_append]; have := h.less; omega) (h.masked z) ⟨fun x isIn => ?_, ?_⟩ ?_
    (.inl (.inl rfl))
  · refine .inr (.inr (.inr fun eq => ?_))
    rw [list] at eq
    obtain rfl : v = x := Option.some.inj eq
    simp only [mem_cons, not_mem_nil, or_false] at isIn
    rcases isIn with rfl | rfl | rfl <;> exact absurd opens (by decide)
  · rw [list, head?_cons, Option.any_some, low, Bool.and_false]
  · rw [front]
    cases address : c.raw.head?.any Settle.address with
    | false =>
      refine .next fun x isIn => ?_
      rw [list] at isIn
      obtain rfl : v = x := Option.some.inj isIn
      refine ⟨?_, by rintro rfl; exact absurd opens (by decide)⟩
      cases next : c.raw with
      | nil => rw [next] at settles; exact absurd settles (by decide)
      | cons v' n =>
        obtain ⟨w, eq⟩ := part
        rw [next, list] at eq
        obtain ⟨rfl, _⟩ := cons.inj eq
        rw [next] at address
        exact address
    | true =>
      have apart := ok.apart
      rw [address, Bool.and_true] at apart
      obtain ⟨y, l, eq⟩ := eq_nil_or_concat a.raw |>.resolve_left h.full
      rw [eq, concat_eq_append, getLast?_concat] at apart
      by_cases slash : l = 92
      · rw [h.slash (by rw [eq, concat_eq_append, getLast?_concat, slash])]
        exact .slashes
      · rw [eq, concat_eq_append, ← append_assoc]
        exact .unit apart slash

end Incremental.Marked
