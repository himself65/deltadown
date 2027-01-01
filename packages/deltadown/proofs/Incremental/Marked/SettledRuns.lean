import Incremental.Marked.RunShape
import Incremental.Marked.FixedLinks

/-!
# Emphasis and deleted text are the same for all longer texts

The pass over a longer text finds the same run at the end of the span.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-- A text that starts with a run, `x` and the same run -/
abbrev framed (a : UInt16) (k : Nat) (x y : Text) : Text := replicate k a ++ (x ++ (replicate k a ++ y))

/-- What the rules for runs read in such a text -/
theorem framed_reads {a : UInt16} (mark : runMark a) {k : Nat} (pos : 0 < k) {x : Text} (full : x ≠ []) (clean : Clean x)
    {m y r : Text} (len : y.length = r.length) : (framed a k x r).headD 0 = a ∧ runOf a (framed a k x r) = k ∧
      (framed a k x r).drop k = x ++ (replicate k a ++ r) ∧ (m ++ framed a k x y).length - (framed a k x r).length = m.length ∧
        (m ++ framed a k x y).take m.length = m ∧
          (m ++ framed a k x y).drop (m.length + k) = x ++ (replicate k a ++ y) := by
  have start : (x ++ (replicate k a ++ r)).head? ≠ some a := by
    cases x with
    | nil => contradiction
    | cons v x => exact fun eq => clean.mark mark (Option.some.inj eq ▸ mem_cons_self)
  refine ⟨?_, runOf_of start, drop_left' length_replicate, ?_, take_left, ?_⟩
  · obtain ⟨k, rfl⟩ : ∃ i, k = i + 1 := ⟨k - 1, by omega⟩
    rfl
  · simp only [length_append, length_replicate]; omega
  · rw [drop_length_add_append, drop_left' length_replicate]

theorem framed_point {a : UInt16} (mark : runMark a) {k : Nat} (pos : 0 < k) {x : Text} (full : x ≠ []) (r : Text) :
    point (x ++ (replicate k a ++ r)) = point x := by
  obtain ⟨k, rfl⟩ : ∃ i, k = i + 1 := ⟨k - 1, by omega⟩
  exact point_before (runMark_plain mark).2 full _

theorem emphasis_eval {a : UInt16} (mark : runMark a) {k : Nat} (pos : 0 < k) {x : Text} (full : x ≠ []) (clean : Clean x)
    {m y r : Text} (len : y.length = r.length) (b : Option Nat) :
    emphasis unicode (m ++ framed a k x y) b (framed a k x r) = (point x).bind fun (c, _) =>
      emphasisAt unicode a m.length (lastCloser a (m ++ framed a k x y)) k (runOf a m.reverse)
        (lastPoint (m.take (m.length - runOf a m.reverse)))
        (if runOf a m.reverse != 0 then lastPoint (m.take (m.length - runOf a m.reverse)) else b) (b == some a.toNat)
        (x ++ (replicate k a ++ y)) c := by
  obtain ⟨one, two, three, four, five, six⟩ := framed_reads mark pos full clean (m := m) len
  rw [emphasis_at]
  dsimp only
  rw [one, two, three, four, five, six, framed_point mark pos full]

theorem deleted_eval {k : Nat} (pos : 0 < k) {x : Text} (full : x ≠ []) (clean : Clean x) {m y r : Text}
    (len : y.length = r.length) (b : Option Nat) :
    deleted unicode (m ++ framed 126 k x y) b (framed 126 k x r) = (point x).bind fun (c, _) =>
      deletedAt unicode m.length (lastCloser 126 (m ++ framed 126 k x y)) k b (m.getLast? == some 95)
        (x ++ (replicate k 126 ++ y)) c := by
  have mark : runMark 126 := by decide
  obtain ⟨_, two, three, four, five, six⟩ := framed_reads mark pos full clean (m := m) len
  rw [deleted_at]
  dsimp only
  rw [two, three, four, five, six, framed_point mark pos full]

/-- The run in front of the closing run -/
theorem framed_last {a : UInt16} {k : Nat} {x : Text} (full : x ≠ []) (tight : Tight a x) (m y : Text) :
    m ++ framed a k x y = (m ++ (replicate k a ++ x)) ++ (replicate k a ++ y) ∧ m ++ (replicate k a ++ x) ≠ [] ∧
      Tight a (m ++ (replicate k a ++ x)) := by
  refine ⟨by simp, by simp [full], fun v eq => tight v ?_⟩
  rw [← eq, ← append_assoc]
  exact (getLast?_right full).symm

theorem framed_closes {a : UInt16} {k : Nat} (pos : 0 < k) {x : Text} (full : x ≠ []) (tight : Tight a x) (m : Text) {y : Text}
    (next : y.head? ≠ some a) : (m.length + k + x.length : Int) ≤ lastCloser a (m ++ framed a k x y) := by
  obtain ⟨shape, some, ends⟩ := framed_last (k := k) full tight m y
  have := lastCloser_run ends some pos next
  rw [← shape] at this
  simp only [length_append, length_replicate] at this
  omega

/-- No run is left over. -/
theorem surplus_eval {a : UInt16} (mark : runMark a) {k : Nat} (pos : 0 < k) (le : k ≤ 3) {x : Text} (full : x ≠ [])
    (clean : Clean x) (tight : Tight a x) {m y r : Text} (len : y.length = r.length) (next : y.head? ≠ some a)
    (state : State) (mails : List (Nat × Nat)) (b : Option Nat) :
    surplusPiece state (framed a k x r) (m ++ framed a k x y) mails b = none := by
  obtain ⟨one, two, _, four, _, _⟩ := framed_reads mark pos full clean (m := m) len
  have closes := framed_closes pos full tight m next
  unfold surplusPiece
  dsimp only
  rw [one, two, four]
  split
  · rfl
  · split
    · rfl
    · rw [ite_eq_right (by omega), ite_eq_left]
      obtain ⟨shape, some, ends⟩ := framed_last (k := k) full tight m y
      have := partners_run ends some pos next (i := m.length + k) (by simp)
      rw [← shape] at this
      simp only [Bool.or_eq_true, decide_eq_true_eq]
      exact .inr this

/-! ## The same span in a longer text -/

/-- The mask of a framed text -/
theorem framed_mask {a : UInt16} (mark : runMark a) {k : Nat} {x : Text} (clean : Clean x) (y : Text) :
    scan unicode false (framed a k x y) = framed a k x (scan unicode false y) := by
  have run : ∀ u ∈ replicate k a, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60 :=
    fun u h => by rw [eq_of_mem_replicate h]; exact mark_walls mark
  rw [scan_units run, scan_units clean.units, scan_units run]

/-- The rule for emphasis finds the same span, and no run is left over before it. -/
theorem emphasis_lasts {a : UInt16} (mark : a = 42 ∨ a = 95) {k : Nat} {x r : Text} (pos : 0 < k) (full : x ≠ [])
    (clean : Clean x) (shown : Firm r) {m : Text} {b : Option Nat} {outer : Nat}
    (h : emphasis unicode (m ++ scan unicode false (framed a k x r)) b (framed a k x r) = some (2 * k + x.length, outer))
    (z : Text) : Tight a x ∧
      emphasis unicode (m ++ scan unicode false (framed a k x (r ++ z))) b (framed a k x (r ++ z)) =
        some (2 * k + x.length, outer) := by
  have isMark : runMark a := by rcases mark with rfl | rfl <;> decide
  have free : ∀ u ∈ x, u ≠ 42 ∧ u ≠ 95 := fun u h =>
    ⟨fun eq => clean.mark (a := 42) (by decide) (eq ▸ h), fun eq => clean.mark (a := 95) (by decide) (eq ▸ h)⟩
  obtain ⟨next, side⟩ := firm_side (unicode := unicode) shown isMark
  have side := side [] z
  have first := next []
  rw [append_nil] at side first
  rw [framed_mask isMark clean, emphasis_eval isMark pos full clean (scan_length ..)] at h
  rw [framed_mask isMark clean, emphasis_eval isMark pos full clean (scan_length ..)]
  cases here : point x with
  | none => rw [here] at h; contradiction
  | some c =>
    rw [here, Option.bind_some] at h
    rw [Option.bind_some]
    exact emphasisAt_keep mark free full pos first (next z) side
      (fun tight => framed_closes pos full tight m (next z)) h

/-- The rule for deleted text finds the same span. An underscore before it stands for each character before it. -/
theorem deleted_lasts {k : Nat} {x r : Text} (pos : 0 < k) (full : x ≠ []) (clean : Clean x) (shown : Firm r) {m : Text}
    {b b' : Option Nat} (same : b' = b ∨ m.getLast? = some 95) {outer : Nat}
    (h : deleted unicode (m ++ scan unicode false (framed 126 k x r)) b (framed 126 k x r) = some (2 * k + x.length, outer))
    (z : Text) : Tight 126 x ∧
      deleted unicode (m ++ scan unicode false (framed 126 k x (r ++ z))) b' (framed 126 k x (r ++ z)) =
        some (2 * k + x.length, outer) := by
  have isMark : runMark 126 := by decide
  obtain ⟨next, side⟩ := firm_side (unicode := unicode) shown isMark
  have side := side [] z
  have first := next []
  rw [append_nil] at side first
  rw [framed_mask isMark clean, deleted_eval pos full clean (scan_length ..)] at h
  rw [framed_mask isMark clean, deleted_eval pos full clean (scan_length ..)]
  cases here : point x with
  | none => rw [here] at h; contradiction
  | some c =>
    rw [here, Option.bind_some] at h
    rw [Option.bind_some]
    obtain ⟨tight, eq⟩ := deletedAt_keep (clean.mark isMark) full pos first (next z) side
      (fun tight => framed_closes pos full tight m (next z)) h
    refine ⟨tight, ?_⟩
    rcases same with rfl | line
    · exact eq
    · rw [← eq]
      have : (m.getLast? == some 95) = true := by rw [line]; rfl
      unfold deletedAt
      rw [this]
      simp only [Bool.or_true, Bool.not_true, Bool.or_false]

/-! ## The piece -/

theorem framed_take (a : UInt16) (k : Nat) (x r : Text) :
    (framed a k x r).take (2 * k + x.length) = replicate k a ++ (x ++ replicate k a) ∧
      (framed a k x r).drop (2 * k + x.length) = r := by
  have shape : framed a k x r = (replicate k a ++ (x ++ replicate k a)) ++ r := by simp
  have size : 2 * k + x.length = (replicate k a ++ (x ++ replicate k a)).length := by simp; omega
  rw [shape, size]
  exact ⟨take_left, drop_left⟩

/-- If the rules for runs give this span for all longer texts, the piece is the same for all of them. -/
theorem framed_lasts {u m : Text} {o : Nat} {β : Text → Option Nat} {a : UInt16} {k outer : Nat} {x r : Text} {info : Text → Info}
    (mark : runMark a) (pos : 0 < k) (le : k ≤ 3) (full : x ≠ []) (clean : Clean x) (tight : Tight a x) (shown : Firm r)
    (less : o ≤ u.length) (masked : ∀ z, veil unicode (u ++ z) = m ++ scan unicode false ((u ++ z).drop o))
    (split : u.drop o = framed a k x r)
    (rule : ∀ z, emphasisPiece unicode (deep unicode) {} (framed a k x (r ++ z)) (m ++ scan unicode false (framed a k x (r ++ z)))
      (β z) = some (spanPiece (deep unicode) {} (framed a k x (r ++ z)) info (2 * k + x.length) outer)) :
    Lasts unicode u o β (spanPiece (deep unicode) {} (u.drop o) info (2 * k + x.length) outer) := by
  have drop (z : Text) : (u ++ z).drop o = framed a k x (r ++ z) := by
    rw [drop_append_of_le_length less, split]; simp
  have other : ∀ v ∈ replicate k a ++ (x ++ replicate k a), v ≠ 92 ∧ v ≠ 96 ∧ v ≠ 91 ∧ v ≠ 60 := by
    intro v h
    rcases mem_append.mp h with h | h
    · rw [eq_of_mem_replicate h]; exact mark_walls mark
    · rcases mem_append.mp h with h | h
      · exact clean.units v h
      · rw [eq_of_mem_replicate h]; exact mark_walls mark
  have units : a ≠ 92 ∧ a ≠ 60 ∧ a ≠ 91 ∧ a ≠ 33 := by
    simp only [runMark, mem_cons, not_mem_nil, or_false] at mark
    rcases mark with rfl | rfl | rfl <;> decide
  refine ⟨fun z => ?_, ?_, ?_, rfl, replicate k a ++ (x ++ replicate k a), by simp [spanPiece]; omega, fun z => ?_⟩
  · have head : (framed a k x (r ++ z)).headD 0 = a := (framed_reads mark pos full clean (m := []) (y := r ++ z) rfl).1
    unfold pieceOf piece
    rw [drop, masked, drop, escape_none (by rw [head]; exact units.1), tag_none (by rw [head]; exact units.2.1),
      (brackets_none (by rw [head]; exact units.2.2)).1, (brackets_none (by rw [head]; exact units.2.2)).2, rule,
      framed_mask mark clean, surplus_eval mark pos le full clean tight (scan_length ..) ((firm_side shown mark).1 z)]
    have same : spanPiece (deep unicode) {} (framed a k x (r ++ z)) info (2 * k + x.length) outer =
        spanPiece (deep unicode) {} (u.drop o) info (2 * k + x.length) outer := by
      unfold spanPiece
      rw [split, (framed_take ..).1, (framed_take ..).1]
    exact same
  · show 2 * k + x.length = ((u.drop o).take (2 * k + x.length)).length
    rw [split, (framed_take ..).1]; simp; omega
  · refine deep_plain (fun h => ?_) _
    have := mem_of_mem_drop (mem_of_mem_take h)
    rw [split, (framed_take ..).1] at this
    exact (other _ this).2.2.2 rfl
  · rw [← drop_drop, drop, framed_mask mark clean]
    show _ = _ ++ scan unicode false ((framed a k x (r ++ z)).drop (2 * k + x.length))
    rw [(framed_take ..).2]; simp

/-! ## All spans that settle -/

theorem emphasisPiece_some {nested : Nested} {state : State} {s masked : Text} {b : Option Nat} {q : Piece}
    (h : emphasisPiece unicode nested state s masked b = some q) :
    ((s.headD 0 = 42 ∨ s.headD 0 = 95) ∧ ∃ size outer, emphasis unicode masked b s = some (size, outer) ∧
      q = spanPiece nested state s (if outer == 1 then .em else .strong) size outer) ∨
    s.headD 0 = 126 ∧ ∃ size outer, deleted unicode masked b s = some (size, outer) ∧
      q = spanPiece nested state s .del size outer := by
  unfold emphasisPiece at h
  dsimp only at h
  split at h
  · rename_i mark
    obtain ⟨⟨size, outer⟩, found, eq⟩ := Option.map_eq_some_iff.mp h
    exact .inl ⟨by simpa using mark, size, outer, found, eq.symm⟩
  · split at h
    · rename_i mark
      obtain ⟨⟨size, outer⟩, found, eq⟩ := Option.map_eq_some_iff.mp h
      exact .inr ⟨by simpa using mark, size, outer, found, eq.symm⟩
    · contradiction

theorem viewSpan_raw (c : Token) : (viewSpan c).raw = c.raw := by
  obtain ⟨raw, info, children⟩ := c
  cases info <;> rfl

/-- A text that is one strong emphasis without special characters -/
theorem deep_strong {t : Text} {c : Token} (h : (deep unicode {} t).1 = [c]) (kind : ((viewSpan c).kind == .strong) = true)
    (whole : c.raw = t) (clean : Clean (viewSpan c).text) : (t.headD 0 = 42 ∨ t.headD 0 = 95) ∧
      (viewSpan c).text ≠ [] ∧ t = replicate 2 (t.headD 0) ++ ((viewSpan c).text ++ replicate 2 (t.headD 0)) := by
  have other : c.isWords = false := by
    obtain ⟨raw, info, children⟩ := c
    cases info <;> first | rfl | exact absurd kind Bool.false_ne_true
  rw [deep_pass, pass] at h
  split at h
  · contradiction
  · rename_i more
    dsimp only at h
    rw [pass_last] at h
    obtain ⟨_, words⟩ := piece_written (unicode := unicode) (nested := deep unicode) (state := {})
      (masked := veil unicode t) (mails := emails t.length 0 true t) (before := none) more
    have rule := piece_rule (unicode := unicode) (nested := deep unicode) (state := {}) (s := t) (masked := veil unicode t)
      (mails := emails t.length 0 true t) (b := none)
    generalize piece unicode (fun _ => none) (deep unicode) {} t (veil unicode t) (emails t.length 0 true t) none = p
      at h words rule
    have h : glue p.token _ = [c] := h
    have same : p.token = c := by
      cases word : p.token.isWords with
      | true =>
        obtain ⟨_, _, _, eq, _⟩ := (words word).2.2.2.2 rfl
        rw [eq] at h
        obtain ⟨_, _, rfl⟩ := glue_head h
        contradiction
      | false =>
        rw [glue_cons (.inl word)] at h
        exact (cons.inj h).1
    subst same
    have found : emphasisPiece unicode (deep unicode) {} t (veil unicode t) none = some p := by
      rcases rule with ⟨_, _, _, eq⟩ | ⟨_, _, _, _, _, eq⟩ | ⟨_, _, isImage, _, _, _, _, eq⟩ | h |
        ⟨h, _⟩ | ⟨_, _, _, eq⟩ | ⟨_, _, eq⟩ | ⟨_, _, _, _, eq, _⟩
      · rw [eq] at kind; exact absurd kind Bool.false_ne_true
      · rw [eq] at kind; exact absurd kind Bool.false_ne_true
      · rw [eq] at kind; cases isImage <;> exact absurd kind Bool.false_ne_true
      · rw [other] at h; exact absurd h Bool.false_ne_true
      · exact h
      · rw [eq] at kind; exact absurd kind Bool.false_ne_true
      · rw [eq] at kind; exact absurd kind Bool.false_ne_true
      · rw [eq] at kind; exact absurd kind Bool.false_ne_true
    rw [veil_scan] at found
    rcases emphasisPiece_some found with ⟨mark, size, outer, found, eq⟩ | ⟨_, _, _, _, eq⟩
    · have two : outer = 2 := by
        rcases emphasis_outer found with rfl | rfl
        · rw [eq] at kind; exact absurd kind Bool.false_ne_true
        · rfl
      subst two
      have text : (viewSpan p.token).text = spanText t size 2 := by rw [eq]; rfl
      rw [text] at clean ⊢
      obtain ⟨_, _, _, full, _, ⟨r, split⟩, long⟩ := shape_clean (m := []) mark found clean
      refine ⟨mark, full, ?_⟩
      have raw : t.take size = t := by rw [eq] at whole; exact whole
      generalize spanText t size 2 = x at *
      generalize t.headD 0 = a at *
      rw [split, long, (framed_take ..).1] at raw
      rw [split]; exact raw.symm
    · rw [eq] at kind; exact absurd kind Bool.false_ne_true

/-- Emphasis that settles has the same run at both ends. -/
theorem emphasis_frame {m s : Text} {b : Option Nat} {size outer : Nat} (mark : s.headD 0 = 42 ∨ s.headD 0 = 95)
    (found : emphasis unicode (m ++ scan unicode false s) b s = some (size, outer))
    (whole : Settle.selfContained (viewSpan (spanPiece (deep unicode) {} s (if outer == 1 then .em else .strong)
      size outer).token) = true) : ∃ k x, Framed (s.headD 0) k x s size := by
  rcases emphasis_outer found with rfl | rfl
  · rcases Bool.or_eq_true_iff.mp whole with clean | nested
    · exact ⟨_, _, (shape_clean mark found (free_units clean)).2⟩
    · have nested := (Bool.and_eq_true_iff.mp nested).2
      cases list : (deep unicode {} (spanText s size 1)).1 with
      | nil =>
        have : (spanPiece (deep unicode) {} s .em size 1).token = .node (s.take size)
          (.em (spanText s size 1)) [] := by rw [← list]; rfl
        rw [ite_eq_left (beq_self_eq_true _), this] at nested
        exact absurd nested Bool.false_ne_true
      | cons c more =>
        have : (spanPiece (deep unicode) {} s .em size 1).token = .node (s.take size)
          (.em (spanText s size 1)) (c :: more) := by rw [← list]; rfl
        rw [ite_eq_left (beq_self_eq_true _), this] at nested
        cases more with
        | cons d more => exact absurd nested Bool.false_ne_true
        | nil =>
          have nested : ((viewSpan c).kind == .strong && (s.take size).head? == (spanText s size 1).head? &&
            (viewSpan c).raw == spanText s size 1 &&
              Settle.free [92, 96, 91, 42, 95, 126, 60] (viewSpan c).text) = true := nested
          obtain ⟨nested, clean⟩ := Bool.and_eq_true_iff.mp nested
          obtain ⟨nested, raw⟩ := Bool.and_eq_true_iff.mp nested
          obtain ⟨kind, same⟩ := Bool.and_eq_true_iff.mp nested
          rw [beq_iff_eq, viewSpan_raw] at raw
          obtain ⟨_, full, text⟩ := deep_strong list kind raw (free_units clean)
          have first : (spanText s size 1).headD 0 = s.headD 0 := by
            have same := beq_iff_eq.mp same
            generalize spanText s size 1 = t at same text
            generalize t.headD 0 = b at text
            have head : t.head? = some b := by rw [text]; rfl
            rw [head] at same
            have : s.head? = some b := by
              cases rest : s with
              | nil => rw [rest, take_nil] at same; contradiction
              | cons v t =>
                rw [rest] at same
                cases size with
                | zero => contradiction
                | succ size => exact same
            rw [headD_eq_head?_getD, this]; rfl
          rw [first] at text
          exact ⟨_, _, shape_nested mark found (free_units clean) full text⟩
  · rcases Bool.or_eq_true_iff.mp whole with clean | nested
    · exact ⟨_, _, (shape_clean mark found (free_units clean)).2⟩
    · exact absurd (Bool.and_eq_true_iff.mp nested).1 Bool.false_ne_true

/-- Deleted text that settles has the same run at both ends. -/
theorem deleted_frame {m s : Text} {b : Option Nat} {size outer : Nat}
    (found : deleted unicode (m ++ scan unicode false s) b s = some (size, outer))
    (whole : Settle.selfContained (viewSpan (spanPiece (deep unicode) {} s .del size outer).token) = true) :
    ∃ x, Framed 126 outer x s size := by
  refine ⟨_, (shape_deleted found ?_).2⟩
  rcases Bool.or_eq_true_iff.mp whole with clean | nested
  · exact free_units clean
  · exact absurd (Bool.and_eq_true_iff.mp nested).1 Bool.false_ne_true

/-- No later text changes emphasis or deleted text that settles. -/
theorem runs_lasts {u m : Text} {o n : Nat} {w : Option UInt16} {β : Text → Option Nat} {q : Piece}
    (stand : Stand unicode u o n w m β) (steady : Steady u o w β)
    (h : emphasisPiece unicode (deep unicode) {} (u.drop o) (veil unicode u) (β []) = some q)
    (whole : Settle.selfContained (viewSpan q.token) = true) (shown : Firm (u.drop (o + q.token.raw.length))) :
    Lasts unicode u o β q := by
  have mask := stand.masked []
  rw [append_nil] at mask
  rw [mask] at h
  rcases emphasisPiece_some h with ⟨mark, size, outer, found, eq⟩ | ⟨head, size, outer, found, eq⟩
  · have isMark : runMark ((u.drop o).headD 0) := by rcases mark with h | h <;> rw [h] <;> decide
    obtain ⟨k, x, frame⟩ := emphasis_frame mark found (eq ▸ whole)
    obtain ⟨pos, le, full, clean, ⟨r, split⟩, rfl⟩ := frame
    generalize (u.drop o).headD 0 = a at mark isMark split
    have raw : q.token.raw.length = 2 * k + x.length := by
      rw [eq]
      show ((u.drop o).take (2 * k + x.length)).length = _
      rw [split, (framed_take ..).1]; simp; omega
    rw [raw, ← drop_drop, split, (framed_take ..).2] at shown
    rw [split] at found
    have lasts := emphasis_lasts mark pos full clean shown found
    rw [eq]
    refine framed_lasts isMark pos le full clean (lasts []).1 shown stand.less stand.masked split fun z => ?_
    have head (r : Text) : (framed a k x r).headD 0 = a := (framed_reads isMark pos full clean (m := []) (y := r) rfl).1
    have before : β z = β [] := by
      unfold Steady at steady
      rw [split, head] at steady
      rcases steady with h | h | ⟨_, h⟩
      · exact h z
      · exact absurd isMark h
      · rw [← head r, headD_eq_head?_getD, h] at mark
        exact absurd mark (by decide)
    have pick : (a == 42 || a == 95) = true := by simpa using mark
    unfold emphasisPiece
    dsimp only
    rw [head, ite_eq_left pick, before, (lasts z).2]
    rfl
  · have isMark : runMark 126 := by decide
    obtain ⟨x, pos, le, full, clean, ⟨r, split⟩, rfl⟩ := deleted_frame found (eq ▸ whole)
    have raw : q.token.raw.length = 2 * outer + x.length := by
      rw [eq]
      show ((u.drop o).take (2 * outer + x.length)).length = _
      rw [split, (framed_take ..).1]; simp; omega
    rw [raw, ← drop_drop, split, (framed_take ..).2] at shown
    rw [split] at found
    have first (r : Text) : (framed 126 outer x r).headD 0 = 126 :=
      (framed_reads isMark pos full clean (m := []) (y := r) rfl).1
    have before (z : Text) : β z = β [] ∨ m.getLast? = some 95 := by
      unfold Steady at steady
      rw [split, first] at steady
      rcases steady with h | h | ⟨h, _⟩
      · exact .inl (h z)
      · exact absurd isMark h
      · exact .inr (stand.last _ h)
    have lasts (z : Text) := deleted_lasts pos full clean shown (before z) found z
    rw [eq]
    refine framed_lasts isMark pos le full clean (lasts []).1 shown stand.less stand.masked split fun z => ?_
    unfold emphasisPiece
    dsimp only
    rw [first, ite_eq_right (by decide), ite_eq_left (by decide), (lasts z).2]
    rfl

end Incremental.Marked
