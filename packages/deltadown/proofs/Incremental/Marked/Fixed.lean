import Incremental.Marked.Texts

/-!
# Spans that no later text changes

`Settle.selfContained` holds for these spans. Here are the ones without delimiter runs and
without links: escapes, tags, code and hard breaks.
-/
namespace Incremental.Marked
open List

variable {unicode : Unicode}

/-! ## Which rule gave a token -/

theorem escape_none {state : State} {s : Text} (h : s.headD 0 ≠ 92) : escapePiece state s = none := by
  unfold escapePiece; split
  · exact absurd rfl h
  · rfl

theorem tag_none {state : State} {s : Text} (h : s.headD 0 ≠ 60) : tagPiece state s = none := by
  have : tagSize s = none := by
    unfold tagSize; dsimp only; split
    all_goals first | rfl | exact absurd rfl h
  unfold tagPiece; rw [this]; rfl

theorem autolink_none {state : State} {s : Text} (h : s.headD 0 ≠ 60) : autolinkPiece state s = none := by
  have : autolinkSize s = none := by
    unfold autolinkSize; split
    · exact absurd rfl h
    · rfl
  unfold autolinkPiece; rw [this]; rfl

theorem brackets_none {nested : Nested} {state : State} {s : Text} (h : s.headD 0 ≠ 91 ∧ s.headD 0 ≠ 33) :
    linkPiece nested state s = none ∧ refPiece (fun _ => none) nested state s = none := by
  have none := no_bracket (s := s) (by cases s with | nil => simp | cons u s => simpa using h.1)
    (by cases s with | nil => simp | cons u s => intro eq; exact absurd (Option.some.inj eq) h.2)
  unfold linkPiece refPiece
  rw [none.1, none.2]
  exact ⟨rfl, rfl⟩

theorem runs_none {nested : Nested} {state : State} {s masked : Text} {mails : List (Nat × Nat)} {b : Option Nat}
    (h : ¬runMark (s.headD 0)) :
    surplusPiece state s masked mails b = none ∧ emphasisPiece unicode nested state s masked b = none := by
  have run : s.headD 0 ≠ 42 ∧ s.headD 0 ≠ 95 ∧ s.headD 0 ≠ 126 := by
    generalize s.headD 0 = v at h ⊢
    simpa [runMark] using h
  constructor
  · unfold surplusPiece; generalize s.headD 0 = v at run ⊢; exact ite_eq_left (by simp [run])
  · unfold emphasisPiece; dsimp only; generalize s.headD 0 = v at run ⊢
    rw [ite_eq_right (by simp [run]), ite_eq_right (by simp [run])]

theorem code_none {state : State} {s : Text} (h : s.headD 0 ≠ 96) : codePiece state s = none := by
  have : runOf 96 s = 0 := by
    cases s with
    | nil => rfl
    | cons u s => have : u ≠ 96 := h; simp [runOf, this]
  unfold codePiece codeSpan
  dsimp only
  rw [this]; rfl

theorem urlPiece_token {state : State} {s : Text} {q : Piece} (h : urlPiece state s = some q) :
    ∃ raw href x children, q.token = .node raw (.link false true href none x) children := by
  obtain ⟨⟨size, kind⟩, _, rfl⟩ := Option.map_eq_some_iff.mp h
  exact ⟨_, _, _, _, rfl⟩

/-- The rule that gave a piece, and the token that this rule gives -/
def Ruled (unicode : Unicode) (nested : Nested) (state : State) (s masked : Text) (mails : List (Nat × Nat))
    (b : Option Nat) (q : Piece) : Prop :=
  (escapePiece state s = some q ∧ ∃ raw x, q.token = .node raw (.escape x) []) ∨
  (tagPiece state s = some q ∧ ∃ raw x inLink inRaw, q.token = .node raw (.tag x inLink inRaw) []) ∨
  (linkPiece nested state s = some q ∧ ∃ raw isImage href title x children,
    q.token = .node raw (.link isImage false href title x) children) ∨
  q.token.isWords = true ∨
  (emphasisPiece unicode nested state s masked b = some q ∧ ∃ raw x children,
    q.token = .node raw (.em x) children ∨ q.token = .node raw (.strong x) children ∨
      q.token = .node raw (.del x) children) ∨
  (codePiece state s = some q ∧ ∃ raw x, q.token = .node raw (.codespan x) []) ∨
  (breakPiece state s = some q ∧ ∃ raw, q.token = .node raw .br []) ∨
  (∃ raw href x children, q.token = .node raw (.link false true href none x) children ∧
    (autolinkPiece state s = some q ∧ s.headD 0 = 60 ∨ urlPiece state s = some q ∧
      plainPiece state s masked.length mails b = q))

theorem piece_rule {nested : Nested} {state : State} {s masked : Text} {mails : List (Nat × Nat)} {b : Option Nat} :
    Ruled unicode nested state s masked mails b (piece unicode (fun _ => none) nested state s masked mails b) := by
  refine piece_cases ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_
  · intro q h
    refine .inl ⟨h, ?_⟩
    unfold escapePiece at h
    split at h
    · obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      cases h
      exact ⟨_, _, rfl⟩
    · contradiction
  · intro q h
    refine .inr (.inl ⟨h, ?_⟩)
    obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact ⟨_, _, _, _, rfl⟩
  · intro q h
    refine .inr (.inr (.inl ⟨h, ?_⟩))
    obtain ⟨k, _, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    unfold outputLink at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact ⟨_, _, _, _, _, _, rfl⟩
  · intro q h
    refine .inr (.inr (.inr (.inl ?_)))
    obtain ⟨k, _, h⟩ := Option.bind_eq_some_iff.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    rfl
  · intro q h
    refine .inr (.inr (.inr (.inl ?_)))
    unfold surplusPiece at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    split at h
    · cases h; rfl
    · obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
      cases h; rfl
  · intro q h
    refine .inr (.inr (.inr (.inr (.inl ⟨h, ?_⟩))))
    unfold emphasisPiece at h
    dsimp only at h
    split at h
    · obtain ⟨⟨_, outer⟩, _, rfl⟩ := Option.map_eq_some_iff.mp h
      dsimp only [spanPiece]
      cases outer == 1
      · exact ⟨_, _, _, .inr (.inl rfl)⟩
      · exact ⟨_, _, _, .inl rfl⟩
    · obtain ⟨_, h⟩ := Option.ite_none_right_eq_some.mp h
      obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
      exact ⟨_, _, _, .inr (.inr rfl)⟩
  · intro q h
    refine .inr (.inr (.inr (.inr (.inr (.inl ⟨h, ?_⟩)))))
    obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact ⟨_, _, rfl⟩
  · intro q h
    refine .inr (.inr (.inr (.inr (.inr (.inr (.inl ⟨h, ?_⟩))))))
    unfold breakPiece at h
    obtain ⟨_, h⟩ := Option.ite_none_left_eq_some.mp h
    cases h
    exact ⟨_, rfl⟩
  · intro q h
    refine .inr (.inr (.inr (.inr (.inr (.inr (.inr ?_))))))
    have head : s.headD 0 = 60 := by
      refine Decidable.byContradiction fun no => ?_
      rw [autolink_none no] at h; contradiction
    have keep := h
    obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact ⟨_, _, _, _, rfl, .inl ⟨keep, head⟩⟩
  · generalize plain : plainPiece state s masked.length mails b = q
    have keep := plain
    rw [plain_ahead] at plain
    dsimp only at plain
    generalize (if state.inLink = true then none else ahead mails (masked.length - s.length)) = next at plain
    split at plain
    · cases url : urlPiece state s with
      | none => rw [url] at plain; subst plain; exact .inr (.inr (.inr (.inl rfl)))
      | some q' =>
        rw [url] at plain
        cases plain
        obtain ⟨raw, href, x, children, shape⟩ := urlPiece_token url
        exact .inr (.inr (.inr (.inr (.inr (.inr (.inr ⟨raw, href, x, children, shape, .inr ⟨url, keep⟩⟩))))))
    · subst plain; exact .inr (.inr (.inr (.inl rfl)))

/-! ## Spans that stay the same -/

/-- With every text `z` after it, the piece at the start of `s` is `q`, and the mask of it is the same. -/
structure Fixes (unicode : Unicode) (s : Text) (q : Piece) : Prop where
  rule : ∀ z masked mails b, piece unicode (fun _ => none) (deep unicode) {} (s ++ z) masked mails b = q
  size : q.size = q.token.raw.length
  calm : q.state.like {}
  before : q.before = none
  mask : ∃ hide : Text, hide.length = q.size ∧ ∀ z, scan unicode false (s ++ z) =
    hide ++ scan unicode false ((s ++ z).drop q.size)

/-- The token at the place `o` is the same with every text `z` after `u`. `β` is the character before it. -/
structure Lasts (unicode : Unicode) (u : Text) (o : Nat) (β : Text → Option Nat) (q : Piece) : Prop where
  rule : ∀ z, pieceOf unicode (u ++ z) o (β z) = q
  size : q.size = q.token.raw.length
  calm : q.state.like {}
  before : q.before = none
  mask : ∃ hide : Text, hide.length = q.size ∧ ∀ z, scan unicode false ((u ++ z).drop o) =
    hide ++ scan unicode false ((u ++ z).drop (o + q.size))

theorem Fixes.lasts {u : Text} {o : Nat} {q : Piece} (h : Fixes unicode (u.drop o) q) (le : o ≤ u.length)
    (β : Text → Option Nat) : Lasts unicode u o β q := by
  have drop (z : Text) : (u ++ z).drop o = u.drop o ++ z := drop_append_of_le_length le
  obtain ⟨hide, size, mask⟩ := h.mask
  refine ⟨fun z => ?_, h.size, h.calm, h.before, hide, size, fun z => ?_⟩
  · unfold pieceOf; rw [drop]; exact h.rule ..
  · rw [← drop_drop, drop]; exact mask z

theorem punctuation_small {u : UInt16} (h : punctuation u = true) : u < 128 := by
  unfold punctuation at h
  simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le] at h
  have : u.toNat < 128 := by
    rcases h with ((⟨_, h⟩ | ⟨_, h⟩) | ⟨_, h⟩) | ⟨_, h⟩ <;> exact Nat.lt_of_le_of_lt h (by decide)
  exact this

theorem fixes_escape (sound : unicode.Sound) {s : Text} {q : Piece} (h : escapePiece {} s = some q) :
    Fixes unicode s q := by
  unfold escapePiece at h
  split at h
  · rename_i x rest
    obtain ⟨mark, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h
    have small : x < 128 := punctuation_small mark
    refine ⟨fun z masked mails b => ?_, rfl, .same _, rfl, [43, 43], rfl, fun z => ?_⟩
    · have : escapePiece {} (92 :: x :: rest ++ z) =
          some { token := .node [92, x] (.escape [x]) [], size := 2, state := {} } := ite_eq_left mark
      unfold piece; rw [this]; rfl
    · have high : Plain.high x = false := by
        unfold Plain.high
        have : x.toNat < 128 := small
        simp [UInt16.le_iff_toNat_le]; omega
      exact scan_escape high (by rw [sound.ascii x small]; exact mark) false (rest ++ z)
  · contradiction

/-- The name in a bare tag, with its slash -/
theorem bare_name {raw : Text} (h : Settle.bareTag raw = true) : ∃ slash name : Text, raw = 60 :: (slash ++ name) ++ [62] ∧
    (slash = [] ∨ slash = [47]) ∧ name.head?.any letter = true ∧
      ∀ u ∈ name, (letter u || digit u || u == 45) = true := by
  have units {name : Text} (first : name.head?.any (fun u : UInt16 => (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)) = true)
      (all : name.all (fun u => ((65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)) || BlockCuts.digit u || u == 45) = true) :
      name.head?.any letter = true ∧ ∀ u ∈ name, (letter u || digit u || u == 45) = true := by
    have same (u : UInt16) : ((65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)) = letter u := by
      rw [Bool.eq_iff_iff, letter_iff]
      simp [UInt16.le_iff_toNat_le]
    have same' (u : UInt16) : BlockCuts.digit u = digit u := rfl
    constructor
    · cases name with
      | nil => exact absurd first Bool.false_ne_true
      | cons u name => exact (same u).symm.trans first
    · intro u isIn
      rw [← same u, ← same' u]
      exact all_eq_true.mp all u isIn
  unfold Settle.bareTag at h
  dsimp only at h
  obtain ⟨h, four⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨h, three⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨one, two⟩ := Bool.and_eq_true_iff.mp h
  cases raw with
  | nil => exact absurd one Bool.false_ne_true
  | cons a t =>
    obtain rfl : a = 60 := by simpa using one
    obtain ⟨t, rfl⟩ : ∃ r, t = r ++ [62] := by
      obtain ⟨r, eq⟩ := getLast?_eq_some_iff.mp (beq_iff_eq.mp two)
      cases r with
      | nil => cases eq
      | cons b r => exact ⟨r, (cons.inj eq).2⟩
    have both := And.intro three four
    rw [drop_succ_cons, drop_zero] at both
    split at both
    · rename_i r eq
      obtain ⟨r, rfl⟩ : ∃ x, r = x ++ [62] := by
        cases t with
        | nil => exact absurd (cons.inj eq).1 (by decide)
        | cons b t => exact ⟨t, (cons.inj eq).2.symm⟩
      rw [dropLast_concat] at both
      obtain ⟨first, all⟩ := units both.1 both.2
      exact ⟨[47], r, by rw [eq]; rfl, .inr rfl, first, all⟩
    · rw [dropLast_concat] at both
      obtain ⟨first, all⟩ := units both.1 both.2
      exact ⟨[], t, rfl, .inl rfl, first, all⟩

theorem tagSize_letter {a : UInt16} (isLetter : letter a = true) (t : Text) : tagSize (60 :: a :: t) =
    (attributes white (60 :: a :: t).length ((a :: t).dropWhile fun u => letter u || digit u || u == 45)).map
      fun after => (60 :: a :: t).length - after.length := by
  have range := letter_iff.mp isLetter
  unfold tagSize
  dsimp only
  split
  · rename_i eq; rw [(cons.inj (cons.inj eq).2).1] at range; exact absurd range (by decide)
  · rename_i eq; rw [(cons.inj (cons.inj eq).2).1] at range; exact absurd range (by decide)
  · rename_i eq; rw [(cons.inj (cons.inj eq).2).1] at range; exact absurd range (by decide)
  · rename_i eq; rw [(cons.inj (cons.inj eq).2).1] at range; exact absurd range (by decide)
  · rename_i inner _ _ _ _ eq
    rw [← (cons.inj eq).2, ite_eq_right (by simp [isLetter])]
  · rename_i no; exact absurd rfl (no _)

/-- The size of a bare tag -/
theorem tagSize_bare {slash name : Text} (start : slash = [] ∨ slash = [47]) (first : name.head?.any letter = true)
    (all : ∀ u ∈ name, (letter u || digit u || u == 45) = true) (y : Text) :
    tagSize (60 :: (slash ++ name) ++ 62 :: y) = some ((slash ++ name).length + 2) := by
  have skip : (name ++ 62 :: y).dropWhile (fun u => letter u || digit u || u == 45) = 62 :: y := by
    rw [dropWhile_append_of_pos all]; rfl
  have size (w : Text) : (60 :: (w ++ 62 :: y)).length - y.length = w.length + 2 := by simp; omega
  rcases start with rfl | rfl
  · obtain ⟨a, x, rfl⟩ : ∃ a x, name = a :: x := by
      cases name with
      | nil => exact absurd first Bool.false_ne_true
      | cons a x => exact ⟨a, x, rfl⟩
    have := tagSize_letter first (x ++ 62 :: y)
    rw [← cons_append (a := a), skip] at this
    rw [nil_append]
    exact this.trans (congrArg some (size (a :: x)))
  · have isLetter : (name ++ 62 :: y).head?.any letter = true := by
      cases name with
      | nil => exact absurd first Bool.false_ne_true
      | cons a x => exact first
    show (if (!(name ++ 62 :: y).head?.any letter) = true then none
      else match ((name ++ 62 :: y).dropWhile fun u => letter u || digit u || u == 45).dropWhile white with
        | 62 :: after => some ((60 :: 47 :: (name ++ 62 :: y)).length - after.length)
        | _ => none) = _
    rw [isLetter, skip]
    exact congrArg some (size (47 :: name))

theorem rules_first {nested : Nested} {s masked : Text} {mails : List (Nat × Nat)} {b : Option Nat}
    (slash : s.headD 0 ≠ 92) (tag : tagPiece {} s = none) (brackets : s.headD 0 ≠ 91 ∧ s.headD 0 ≠ 33)
    (run : ¬runMark (s.headD 0)) : piece unicode (fun _ => none) nested {} s masked mails b =
      (codePiece {} s <|> breakPiece {} s <|> autolinkPiece {} s).getD (plainPiece {} s masked.length mails b) := by
  unfold piece
  have runs := runs_none (unicode := unicode) (nested := nested) (state := {}) (masked := masked) (mails := mails) (b := b) run
  rw [escape_none slash, tag, (brackets_none brackets).1, (brackets_none brackets).2, runs.1, runs.2]
  rfl

theorem fixes_tag {s : Text} {q : Piece} (h : tagPiece {} s = some q) (bare : Settle.bareTag q.token.raw = true)
    (outside : (viewSpan q.token).inside = false) : Fixes unicode s q := by
  obtain ⟨size, found, rfl⟩ := Option.map_eq_some_iff.mp h
  obtain ⟨_, le⟩ := tagSize_bounds found
  have outside := Bool.or_eq_false_iff.mp outside
  obtain ⟨slash, name, raw, start, first, all⟩ := bare_name bare
  have raw : s.take size = 60 :: (slash ++ name) ++ [62] := raw
  have long : size = (slash ++ name).length + 2 := by
    have := congrArg length raw
    rw [length_take, Nat.min_eq_left le] at this
    rw [this]; simp; omega
  have whole (z : Text) : s ++ z = 60 :: (slash ++ name) ++ 62 :: (s.drop size ++ z) := by
    conv => lhs; rw [← take_append_drop size s, raw]
    simp
  have same (z : Text) : tagSize (s ++ z) = some size := by rw [whole, tagSize_bare start first all, long]
  have full : (s.take size).length = size := by rw [length_take]; omega
  refine ⟨fun z masked mails b => ?_, full.symm, outside, rfl, cover size, cover_length (by omega), fun z => ?_⟩
  · have : tagPiece {} (s ++ z) = tagPiece {} s := by
      unfold tagPiece
      rw [same, found, Option.map_some, Option.map_some, take_append_of_le_length le]
    unfold piece
    rw [this, h, escape_none (by rw [whole]; exact (by decide : (60 : UInt16) ≠ 92))]
    rfl
  · have free : ∀ u ∈ slash ++ name, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 60 ∧ u ≠ 62 := by
      intro u isIn
      rcases mem_append.mp isIn with h | h
      · rcases start with rfl | rfl
        · exact absurd h not_mem_nil
        · rw [mem_singleton.mp h]; decide
      · have := all u h
        refine ⟨?_, ?_, ?_, ?_⟩ <;> (rintro rfl; exact absurd this (by decide))
    have := scan_tag (unicode := unicode) free (by
        rcases start with rfl | rfl
        · cases name with
          | nil => exact absurd first Bool.false_ne_true
          | cons a x =>
            intro eq
            have first : letter a = true := first
            rw [Option.some.inj eq] at first
            exact absurd first (by decide)
        · exact fun eq => absurd (Option.some.inj eq) (by decide)) (tagSize_bare start first all (s.drop size ++ z)) false
    rw [whole, this, ← long]
    congr 2
    rw [show 60 :: (slash ++ name) ++ 62 :: (s.drop size ++ z) = (60 :: (slash ++ name) ++ [62]) ++ (s.drop size ++ z) by simp,
      drop_left' (by rw [long]; simp; omega)]

theorem fixes_code {s : Text} {q : Piece} (h : codePiece {} s = some q) (more : q.size < s.length) : Fixes unicode s q := by
  obtain ⟨⟨run, close⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
  have more : close + run < s.length := more
  obtain ⟨inner, after, eq, size, pos, full, first, _, next⟩ := codeSpan_some found
  have head (z : Text) : (s ++ z).headD 0 = 96 := by
    obtain ⟨r, rfl⟩ : ∃ r, run = r + 1 := ⟨run - 1, by omega⟩
    rw [eq, replicate_succ]; rfl
  have long : (replicate run 96 ++ inner ++ replicate run 96).length = close + run := by simp [size]; omega
  have stop : after ≠ [] := by
    rintro rfl
    have := congrArg length eq
    rw [append_nil, long] at this; omega
  have taken : (s.take (close + run)).length = close + run := by rw [length_take]; omega
  refine ⟨fun z masked mails b => ?_, taken.symm, .same _, rfl, cover (close + run), cover_length (by omega), fun z => ?_⟩
  · rw [rules_first (by rw [head]; decide) (tag_none (by rw [head]; decide)) (by rw [head]; decide)
      (by rw [head]; decide)]
    have : codePiece {} (s ++ z) = codePiece {} s := by
      unfold codePiece
      rw [codeSpan_more z found more, found, Option.map_some, Option.map_some]
      dsimp only
      rw [take_append_of_le_length (i := close) (by omega), take_append_of_le_length (i := close + run) (by omega)]
    rw [this, h]
    rfl
  · rw [scan_code (codeSpan_more z found more)]
    refine congrArg (_ ++ ·) (scan_tick ?_ true)
    show ((s ++ z).drop (close + run)).head? ≠ some 96
    rw [eq, append_assoc _ after z, drop_left' long]
    cases after with
    | nil => exact absurd rfl stop
    | cons a x => exact next

/-! ## Hard breaks -/

/-- What stands before the line feed of a hard break -/
def Breaks (x : Text) : Prop := x = [92] ∨ ∃ n, 2 ≤ n ∧ x = replicate n 32

theorem breakSize_of {x after : Text} (start : Breaks x) (full : after.all blankUnit = false) :
    breakSize (x ++ 10 :: after) = x.length + 1 + (after.takeWhile spaceTab).length := by
  rcases start with rfl | ⟨n, two, rfl⟩
  · show (if (1 == 0 || after.all blankUnit) = true then 0 else 1 + 1 + (after.takeWhile spaceTab).length) = _
    rw [full]; rfl
  · have size : indent (replicate n 32 ++ 10 :: after) = n := by
      unfold indent
      rw [takeWhile_append_of_pos fun u h => by rw [eq_of_mem_replicate h]; rfl]
      simp
    have head : (replicate n 32 ++ 10 :: after).head? = some 32 := by
      obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩; rfl
    unfold breakSize
    rw [head, size, ite_eq_right (by decide), ite_eq_left two]
    dsimp only
    rw [drop_left' (length_replicate ..)]
    show (if (n == 0 || after.all blankUnit) = true then 0 else n + 1 + (after.takeWhile spaceTab).length) = _
    rw [full, ite_eq_right (by simp; omega), length_replicate]

theorem breakSize_some {s : Text} (h : breakSize s ≠ 0) : ∃ x after, s = x ++ 10 :: after ∧ Breaks x ∧
    after.all blankUnit = false := by
  have full {n : Nat} {after : Text} (h : (if (n == 0 || after.all blankUnit) = true then 0
      else n + 1 + (after.takeWhile spaceTab).length) ≠ 0) : n ≠ 0 ∧ after.all blankUnit = false := by
    have := Bool.or_eq_false_iff.mp (Bool.eq_false_iff.mpr fun all => h (ite_eq_left all))
    exact ⟨by simpa using this.1, this.2⟩
  unfold breakSize at h
  dsimp only at h
  split at h
  · rename_i after eq
    obtain ⟨some, full⟩ := full h
    refine ⟨s.take (if (s.head? == Option.some 92) = true then 1 else if 2 ≤ indent s then indent s else 0), after,
      by rw [← eq, take_append_drop], ?_, full⟩
    split at some
    · rename_i slash
      rw [ite_eq_left slash]
      cases s with
      | nil => exact absurd slash (by decide)
      | cons u s => rw [show u = 92 by simpa using slash]; exact .inl rfl
    · rename_i slash
      split at some
      · rename_i two
        rw [ite_eq_right slash, ite_eq_left two]
        refine .inr ⟨indent s, two, ?_⟩
        unfold indent
        rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
        exact eq_replicate_iff.mpr ⟨rfl, fun u h => by simpa using all_eq_true.mp all_takeWhile u h⟩
      · exact absurd rfl some
  · exact absurd rfl h

theorem fixes_break (sound : unicode.Sound) {s : Text} {q : Piece} (h : breakPiece {} s = some q) : Fixes unicode s q := by
  obtain ⟨some, h⟩ := Option.ite_none_left_eq_some.mp h
  cases h
  obtain ⟨x, after, rfl, start, full⟩ := breakSize_some (by simpa using some)
  have stop : ¬∀ u ∈ after, spaceTab u = true := fun all => by
    have : after.all blankUnit = true := all_eq_true.mpr fun u h => by
      have := all u h
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
      rcases this with rfl | rfl <;> rfl
    rw [this] at full; exact absurd full (by decide)
  obtain ⟨w, rest, eq, size, blanks⟩ : ∃ w rest, after = w ++ rest ∧ (∀ z, (after ++ z).takeWhile spaceTab = w) ∧
      ∀ u ∈ w, spaceTab u = true :=
    ⟨after.takeWhile spaceTab, after.dropWhile spaceTab, takeWhile_append_dropWhile.symm,
      fun z => takeWhile_append_not stop, all_eq_true.mp all_takeWhile⟩
  have whole (z : Text) : x ++ 10 :: after ++ z = x ++ 10 :: (after ++ z) := by simp
  have long (z : Text) : breakSize (x ++ 10 :: after ++ z) = x.length + 1 + w.length := by
    rw [whole, breakSize_of start (by rw [all_append, full]; rfl), size]
  have parts (z : Text) : x ++ 10 :: after ++ z = (x ++ 10 :: w) ++ (rest ++ z) := by rw [eq]; simp
  have len : (x ++ 10 :: w).length = x.length + 1 + w.length := by simp; omega
  have short := long []
  rw [append_nil] at short
  have taken (z : Text) : (x ++ 10 :: after ++ z).take (x.length + 1 + w.length) = x ++ 10 :: w := by
    rw [parts, take_left' len]
  have taken' := taken []
  rw [append_nil] at taken'
  rw [short, taken']
  refine ⟨fun z masked mails b => ?_, len.symm, .same _, rfl, x ++ 10 :: w, len, fun z => ?_⟩
  · have head : (x ++ 10 :: after ++ z).headD 0 = 92 ∨ (x ++ 10 :: after ++ z).headD 0 = 32 := by
      rcases start with rfl | ⟨n, two, rfl⟩
      · exact .inl rfl
      · obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩; exact .inr rfl
    have escape : escapePiece {} (x ++ 10 :: after ++ z) = none := by
      rcases start with rfl | ⟨n, two, rfl⟩
      · rfl
      · obtain ⟨n, rfl⟩ : ∃ r, n = r + 1 := ⟨n - 1, by omega⟩
        exact escape_none (show (32 : UInt16) ≠ 92 by decide)
    have piece' : breakPiece {} (x ++ 10 :: after ++ z) =
        Option.some { token := .node (x ++ 10 :: w) .br [], size := x.length + 1 + w.length, state := {} } := by
      unfold breakPiece
      rw [long]
      dsimp only
      rw [taken, ite_eq_right (by simp)]
    generalize x ++ 10 :: after ++ z = t at *
    have no : t.headD 0 ≠ 60 ∧ (t.headD 0 ≠ 91 ∧ t.headD 0 ≠ 33) ∧ ¬runMark (t.headD 0) ∧ t.headD 0 ≠ 96 := by
      rcases head with eq | eq <;> (rw [eq]; decide)
    have runs := runs_none (unicode := unicode) (nested := deep unicode) (state := {}) (masked := masked)
      (mails := mails) (b := b) no.2.2.1
    unfold piece
    rw [escape, tag_none no.1, (brackets_none no.2.1).1, (brackets_none no.2.1).2, runs.1, runs.2, code_none no.2.2.2, piece']
    rfl
  · rw [show (x ++ 10 :: after ++ z).drop (x.length + 1 + w.length) = rest ++ z by rw [parts, drop_left' len], parts]
    have calm : ∀ u ∈ 10 :: w, u ≠ 92 ∧ u ≠ 96 ∧ u ≠ 91 ∧ u ≠ 60 := by
      intro u h
      rcases mem_cons.mp h with rfl | h
      · decide
      · have := blanks u h
        simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at this
        rcases this with rfl | rfl <;> decide
    rcases start with rfl | ⟨n, two, rfl⟩
    · have := scan_units (unicode := unicode) calm (rest ++ z)
      show scan unicode false (92 :: (10 :: w ++ (rest ++ z))) = 92 :: (10 :: w ++ scan unicode false (rest ++ z))
      rw [scan_slash (fun c size eq => ?_) false, this]
      have : point (10 :: w ++ (rest ++ z)) = Option.some (10, 1) := by
        rw [cons_append]; cases w ++ (rest ++ z) <;> rfl
      rw [this] at eq
      cases eq
      exact sound.ascii 10 (by decide)
    · refine scan_units (fun u h => ?_) _
      rcases mem_append.mp h with h | h
      · rw [eq_of_mem_replicate h]; decide
      · exact calm u h

end Incremental.Marked
