import Incremental.Marked.Alone
import Incremental.Marked.Flat

/-!
# An input that is one line of plain text

The three rules for plain text in the stream say which lines they accept. All of these lines
are flat and start with a letter, so they are one paragraph or one heading with one token
of text.
-/
namespace Incremental.Marked
open List

/-! ## The accepted text is flat -/

/-- All units with a meaning in flat text. -/
abbrev marks : Text := loud ++ [9, 35, 42, 58, 95, 96, 126]

theorem flatUnit_plain {prev u : UInt16} (h : u ∉ marks) : flatUnit prev u = true := by
  rw [mem_append, not_or] at h
  have two : u ≠ 9 ∧ u ≠ 35 ∧ u ≠ 42 ∧ u ≠ 58 ∧ u ≠ 95 ∧ u ≠ 96 ∧ u ≠ 126 := by simpa using h.2
  simp [flatUnit, h.1, two]

theorem flatScan_plain {prev : UInt16} {s : Text} (h : ∀ u ∈ s, u ∉ marks) : flatScan prev s = true := by
  induction s generalizing prev with
  | nil => rfl
  | cons u s ih =>
    rw [flatScan, flatUnit_plain (h u mem_cons_self), ih fun v member => h v (mem_cons_of_mem _ member)]
    rfl

/-- Without a hash and a colon there is no reference to a character and no scheme. -/
theorem Flat.of_scan {s : Text} (scan : flatScan 0 s = true) (ticks : s.count 96 ≤ 1) (link : ¬ units "www." <:+: s)
    (hash : 35 ∉ s) (colon : 58 ∉ s) : Flat s :=
  ⟨scan, ticks, link, fun sub => colon (sub.subset (by decide)), fun sub => hash (sub.subset (by decide))⟩

theorem marks_far : (marks.all fun u => u.toNat < 128 && !alphanumeric u) = true := by decide

theorem far_plain {u : UInt16} (h : 128 ≤ u.toNat ∨ alphanumeric u = true) : u ∉ marks := by
  intro member
  have := all_eq_true.mp marks_far u member
  simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true'] at this
  rcases h with h | h
  · omega
  · rw [this.2] at h; contradiction

/-! ### ASCII text -/

theorem tilde_alnum (u : UInt16) : Tilde.alnum u = alphanumeric u := by
  rw [Bool.eq_iff_iff, alphanumeric_iff]
  simp only [Tilde.alnum, Tilde.alpha, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le]
  simp
  omega

theorem flatUnit_tilde {prev u : UInt16} (h : Tilde.unit prev u = true) :
    flatUnit prev u = true ∧ u ∉ ([35, 58, 96] : Text) := by
  simp only [Tilde.unit, tilde_alnum, Bool.or_eq_true, Bool.and_eq_true, beq_iff_eq, contains_iff_mem] at h
  rcases h with ((word | other) | ⟨rfl, word⟩) | ⟨rfl, rfl⟩
  · have := far_plain (.inr word)
    exact ⟨flatUnit_plain this, fun member => this ((by decide : ([35, 58, 96] : Text) ⊆ marks) member)⟩
  · have : u ∉ marks := by
      simp only [mem_cons, not_mem_nil, or_false] at other
      rcases other with rfl | rfl | rfl | rfl | rfl | rfl <;> decide
    exact ⟨flatUnit_plain this, fun member => this ((by decide : ([35, 58, 96] : Text) ⊆ marks) member)⟩
  · refine ⟨?_, by decide⟩
    simp only [flatUnit, word]
    rfl
  · exact ⟨by decide, by decide⟩

theorem flatScan_tilde {prev : UInt16} {s : Text} (h : Tilde.scan prev s = true) :
    flatScan prev s = true ∧ ∀ u ∈ s, u ∉ ([35, 58, 96] : Text) := by
  induction s generalizing prev with
  | nil => exact ⟨rfl, by simp⟩
  | cons u s ih =>
    simp only [Tilde.scan, Bool.and_eq_true] at h
    obtain ⟨one, two⟩ := flatUnit_tilde h.1
    obtain ⟨rest, none⟩ := ih h.2
    exact ⟨by rw [flatScan, one, rest]; rfl, forall_mem_cons.mpr ⟨two, none⟩⟩

theorem flat_tilde {s : Text} (h : Tilde.valid s = true) : Flat s := by
  simp only [Tilde.valid, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨_, scan⟩, www⟩ := h
  obtain ⟨scan, none⟩ := flatScan_tilde scan
  have no {v : UInt16} (known : v ∈ ([35, 58, 96] : Text)) : v ∉ s := fun member => none v member known
  exact .of_scan scan (by rw [count_eq_zero.mpr (no (by decide))]; omega) (fun h => www (h.map Tilde.foldW))
    (no (by decide)) (no (by decide))

/-! ### Text with the tables of Unicode -/

theorem surrogate_far {u : UInt16} (h : Plain.high u = true ∨ Plain.low u = true) : 128 ≤ u.toNat := by
  simp only [Plain.high, Plain.low, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le] at h
  simp at h
  omega

theorem every_units {accept : Nat → Bool} {s : Text} (h : Plain.every accept s = true) :
    ∀ u ∈ s, 128 ≤ u.toNat ∨ accept u.toNat = true := by
  fun_induction Plain.every accept s with
  | case1 => simp
  | case2 u =>
    simp only [Bool.and_eq_true] at h
    simp [h.2]
  | case3 u v rest isHigh ih =>
    simp only [Bool.and_eq_true] at h
    intro w member
    rcases mem_cons.mp member with rfl | member
    · exact .inl (surrogate_far (.inl isHigh))
    · rcases mem_cons.mp member with rfl | member
      · exact .inl (surrogate_far (.inr h.1.1))
      · exact ih h.2 w member
  | case4 u v rest notHigh ih =>
    simp only [Bool.and_eq_true] at h
    intro w member
    rcases mem_cons.mp member with rfl | member
    · exact .inr h.1.2
    · exact ih h.2 w member

theorem specials_plain : (".,，。！?？、：；’'“”()%–—-".toList.all fun p =>
    marks.all fun u => u.toNat != p.toNat) = true := by decide

theorem Unicode.Sound.word_plain {unicode : Unicode} (sound : unicode.Sound) {u : UInt16}
    (h : 128 ≤ u.toNat ∨ Plain.word unicode.toUnicode u.toNat = true) : u ∉ marks := by
  rcases Nat.lt_or_ge u.toNat 128 with small | far
  · have h := h.resolve_left (by omega)
    simp only [Plain.word, Bool.or_eq_true, beq_iff_eq] at h
    rcases h with (h | h) | h
    · exact far_plain (.inr (alphanumeric_iff.mpr (.inr ((sound.letter _ small).mp h))))
    · exact far_plain (.inr (alphanumeric_iff.mpr (.inl ((sound.number _ small).mp h))))
    · obtain rfl : u = 32 := UInt16.toNat_inj.mp h
      decide
  · exact far_plain (.inl far)

theorem Unicode.Sound.literal_plain {unicode : Unicode} (sound : unicode.Sound) {s : Text}
    (h : Plain.literal unicode.toUnicode s = true) : ∀ u ∈ s, u ∉ marks := by
  intro u member
  rcases every_units h u member with far | h
  · exact far_plain (.inl far)
  · rcases Nat.lt_or_ge u.toNat 128 with small | far
    · simp only [Plain.allowed, Bool.or_eq_true] at h
      rcases h with (h | h) | h
      · exact sound.word_plain (.inr h)
      · rw [sound.mark _ small] at h; contradiction
      · intro isMark
        obtain ⟨p, known, same⟩ := any_eq_true.mp h
        have := all_eq_true.mp (all_eq_true.mp specials_plain p known) u isMark
        simp only [bne_iff_ne, beq_iff_eq] at this same
        exact this same.symm
    · exact far_plain (.inl far)

theorem plain_count {s : Text} (h : ∀ u ∈ s, u ∉ marks) : s.count 96 = 0 :=
  count_eq_zero.mpr fun member => h 96 member (by decide)

theorem www_lower {s : Text} (h : Plain.www s = false) : ¬ units "www." <:+: s := by
  intro sub
  have : Plain.www s = true := decide_eq_true (sub.map HtmlOpener.lower)
  rw [h] at this
  contradiction

theorem flat_plain {unicode : Unicode} (sound : unicode.Sound) {s : Text} (h : Plain.line unicode.toUnicode s = true) :
    Flat s := by
  simp only [Plain.line, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨⟨_, body⟩, www⟩ := h
  refine (fun (all : flatScan 0 s = true ∧ s.count 96 ≤ 1 ∧ 35 ∉ s ∧ 58 ∉ s) =>
    .of_scan all.1 all.2.1 (www_lower www) all.2.2.1 all.2.2.2) ?_
  rcases Bool.or_eq_true_iff.mp body with h | h
  · have plain := sound.literal_plain h
    exact ⟨flatScan_plain plain, by rw [plain_count plain]; omega,
      fun h => plain 35 h (by decide), fun h => plain 58 h (by decide)⟩
  obtain ⟨head, rest, rfl, one, two⟩ := split_iff.mp h
  simp only [Bool.and_eq_true, beq_iff_eq] at one
  have words : ∀ u ∈ head, u ∉ marks := fun u member => sound.word_plain (every_units one.1 u member)
  simp only [any_eq_true, Bool.and_eq_true, isPrefixOf_iff_prefix] at two
  obtain ⟨run, known, ⟨more, rfl⟩, h⟩ := two
  rw [flatScan_append, one.2, flatScan_plain words, count_append, plain_count words, Option.getD_some, Bool.true_and]
  simp only [mem_cons, not_mem_nil, or_false] at known
  rcases known with rfl | rfl | rfl | rfl
  all_goals
    have plain : ∀ u ∈ more, u ∉ marks := sound.literal_plain h
    have no {v : UInt16} (known : v ∈ marks) : v ∉ head ∧ v ∉ more :=
      ⟨fun h => words v h known, fun h => plain v h known⟩
    rw [flatScan_append, flatScan_plain plain, count_append, plain_count plain]
    simp only [mem_append, no (v := 35) (by decide), no (v := 58) (by decide), or_false, false_or]
    decide

/-! ## The line is one block -/

/-- A unit that starts a line of plain text. -/
def Leads (u : UInt16) : Prop := 128 ≤ u.toNat ∨ letter u = true

theorem letter_first {unicode : Unicode} (sound : unicode.Sound) {s : Text}
    (h : Plain.startsWithLetter unicode.toUnicode s = true) : ∃ u t, s = u :: t ∧ Leads u := by
  have first {u : UInt16} {t : Text} (h : Plain.every unicode.letter (u :: t) = true) : Leads u := by
    rcases every_units h u mem_cons_self with far | h
    · exact .inl far
    · rcases Nat.lt_or_ge u.toNat 128 with small | far
      · exact .inr (letter_iff.mpr ((sound.letter _ small).mp h))
      · exact .inl far
  unfold Plain.startsWithLetter at h
  split at h
  · contradiction
  · exact ⟨_, _, rfl, first h⟩
  · refine ⟨_, _, rfl, ?_⟩
    split at h <;> exact first h

/-- No white space is a letter. -/
theorem letter_seen {unicode : Unicode} (sound : unicode.Sound) {u : UInt16} {t : Text}
    (h : Plain.startsWithLetter unicode.toUnicode (u :: t) = true) : white u = false := by
  have pair (isHigh : Plain.high u = true) : white u = false := by
    simp only [Plain.high, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le] at isHigh
    rw [Bool.eq_false_iff]
    intro space
    simp only [HtmlOpener.space, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le,
      contains_eq_mem, mem_cons, not_mem_nil, or_false, ← UInt16.toNat_inj] at space
    simp at isHigh space
    omega
  have one (h : Plain.every unicode.letter [u] = true) : white u = false := by
    simp only [Plain.every, Bool.and_eq_true] at h
    rw [Bool.eq_false_iff]
    intro space
    rw [sound.space u space] at h
    simp at h
  unfold Plain.startsWithLetter at h
  split at h
  · contradiction
  · rename_i v eq; cases eq; exact one h
  · rename_i v w r eq
    cases eq
    split at h
    · rename_i isHigh; exact pair isHigh
    · exact one h

theorem tilde_first {s : Text} (h : Tilde.valid s = true) : ∃ u t, s = u :: t ∧ Leads u := by
  simp only [Tilde.valid, Bool.and_eq_true] at h
  cases s with
  | nil => exact absurd h.1.1 (by decide)
  | cons u t =>
    refine ⟨u, t, rfl, .inr (letter_iff.mpr ?_)⟩
    have := h.1.1
    simp only [Tilde.alpha, head?_cons, Option.any_some, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
      UInt16.le_iff_toNat_le] at this
    simpa using this

/-- All units with a meaning at the start of a line are in ASCII, and they are no letters. -/
theorem Leads.not {u v : UInt16} (starts : Leads u) (h : (v.toNat < 128 && !letter v) = true) : u ≠ v := by
  rintro rfl
  simp only [Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true'] at h
  rcases starts with far | isLetter
  · omega
  · rw [h.2] at isLetter; contradiction

theorem Leads.seen {u : UInt16} (starts : Leads u) : blankUnit u = false := by
  simp only [blankUnit, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
  exact ⟨⟨starts.not (by decide), starts.not (by decide)⟩, starts.not (by decide)⟩

theorem Leads.noBullet {u : UInt16} (starts : Leads u) : BlockCuts.bullet u = false := by
  rw [Bool.eq_false_iff]
  intro h
  simp only [BlockCuts.bullet, Bool.or_eq_true, beq_iff_eq] at h
  rcases h with (h | h) | h <;> exact absurd h (starts.not (by decide))

theorem Leads.noDigit {u : UInt16} (starts : Leads u) : digit u = false := by
  rw [Bool.eq_false_iff]
  intro h
  have := digit_iff.mp h
  rcases starts with far | isLetter
  · omega
  · have := letter_iff.mp isLetter; omega

theorem Leads.noList {u : UInt16} (starts : Leads u) (t : Text) : listStart 3 (u :: t) = false := by
  have pad : indent (u :: t) = 0 := by simp [indent, starts.not (v := 32) (by decide)]
  have none : bullet (u :: t) = 0 := by simp [bullet, starts.noBullet, starts.noDigit]
  simp [listStart, within, pad, none]

theorem line_whole {s : Text} (single : 10 ∉ s) : line s = s ∧ rest s = [] := by
  have parts := takeWhile_name (p := (· != 10)) (name := s) (after := [])
    (fun u member => by simpa using fun h : u = 10 => single (h ▸ member)) (by simp)
  rwa [append_nil] at parts

/-- Prose is text in an item and a paragraph everywhere else. -/
def Context.prose (context : Context) (text job : Text) : Info :=
  if context.top then .paragraph text job else .textBlock text job

/-- A pipe at the start means nothing without a second line. -/
theorem line_blocks {context : Context} (flat : context.column = none) {unicode : Unicode}
    {u : UInt16} {t : Text} (starts : Leads u ∨ u = 124) (single : 10 ∉ u :: t) : blocks context unicode (u :: t) =
      ([.node (u :: t) (context.prose (u :: t) (u :: t)) []], []) := by
  have seen : blankUnit u = false := starts.elim Leads.seen fun h => by rw [h]; decide
  have isBullet : BlockCuts.bullet u = false := starts.elim Leads.noBullet fun h => by rw [h]; decide
  have isDigit : digit u = false := starts.elim Leads.noDigit fun h => by rw [h]; decide
  have other {v : UInt16} (h : (v.toNat < 128 && !letter v) = true) (pipe : 124 ≠ v) : u ≠ v :=
    starts.elim (Leads.not · h) fun h => by rw [h]; exact pipe
  have big : 32 < u := by
    rw [UInt16.lt_iff_toNat_lt]
    have : 32 < u.toNat := by
      rcases starts with (far | isLetter) | rfl
      · omega
      · have := letter_iff.mp isLetter; omega
      · decide
    simpa using this
  have whole : line (u :: t) = u :: t := (line_whole single).1
  have last : rest (u :: t) = [] := (line_whole single).2
  have noLf : (u :: t).contains 10 = false := by
    rw [Bool.eq_false_iff]; exact fun h => single (contains_iff_mem.mp h)
  have bigUnit : ((u :: t).head?.any (32 < ·)) = true := by simpa using big
  have asProse : paragraphStep context none (u :: t) =
      if context.top then some (Marked.single (u :: t) (.paragraph (u :: t) (u :: t))) else none := by
    have raw : u :: t ++ moreLines (paragraphEnds false (tableHeader (u :: t)).isNone) [] = u :: t := by
      rw [moreLines, append_nil]
    unfold paragraphStep paragraph
    dsimp only
    rw [whole, last, raw, noLf, bigUnit]
    cases context.top <;> rfl
  have asText : textStep context none (u :: t) = some (Marked.single (u :: t) (.textBlock (u :: t) (u :: t))) := by
    unfold textStep
    rw [whole, last]
    simp [indentedLines, Context.isLazy, flat]
  have made : step unicode (level unicode (u :: t).length) context none (u :: t) =
      some (Marked.single (u :: t) (context.prose (u :: t) (u :: t))) := by
    rw [step_iff]
    refine .inr ⟨spaceStep_no (n := 0) seen, .inr ⟨codeStep_no (n := 0) seen (by omega),
      .inr ⟨fenceStep_no (n := 0) seen (by omega) (other (by decide) (by decide)) (other (by decide) (by decide)),
      .inr ⟨headingStep_no (n := 0) seen (by omega) (other (by decide) (by decide)),
      .inr ⟨hrStep_no (n := 0) seen (by omega) (other (by decide) (by decide)) (other (by decide) (by decide)) (other (by decide) (by decide)),
      .inr ⟨quoteStep_no (n := 0) seen (by omega) (other (by decide) (by decide)),
      .inr ⟨listStep_no (n := 0) seen (by omega) isBullet isDigit,
      .inr ⟨htmlStep_no (n := 0) seen (other (by decide) (by decide)),
      .inr ⟨definitionStep_no (n := 0) seen (other (by decide) (by decide)), .inr ⟨?_, .inr ⟨?_, ?_⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩⟩
    · unfold tableStep tableAt tableHeader
      rw [last]
      simp
    · unfold setextStep setext
      rw [last]
      simp [setextLines]
    · rw [asProse, asText, Context.prose]
      cases context.top
      · exact .inr ⟨rfl, rfl⟩
      · exact .inl rfl
  exact blocks_single (by simp) made rfl

theorem line_alone {context : Context} (flat : context.column = none) {unicode : Unicode} {links : Links}
    {u : UInt16} {t : Text} (starts : Leads u ∨ u = 124) (single : 10 ∉ u :: t) : parse context unicode links (u :: t) =
      [.node (u :: t) (context.prose (u :: t) (u :: t)) (inline unicode links (u :: t))] ∧
    definitions context unicode (u :: t) = [] := by
  have all := line_blocks (unicode := unicode) flat starts single
  refine ⟨?_, by rw [definitions, all]⟩
  rw [parse, all, Context.prose]
  cases context.top <;> rfl

/-! ## A heading -/

/-- The heading with this marker, raw and one token of text. -/
def headingToken (marker raw text : Text) : Token :=
  .node raw (.heading (marker.takeWhile (· == 35)).length text) [wordsToken text]

theorem heading_alone {context : Context} {unicode : Unicode} (sound : unicode.Sound) {links : Links} {marker body : Text}
    (h : Heading.title unicode.toUnicode marker body = true) : parse context unicode links (marker ++ body) =
      [headingToken marker (marker ++ body) (ListTail.full body).body] ∧ definitions context unicode (marker ++ body) = [] := by
  simp only [Heading.title, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨⟨⟨isMarker, isLetter⟩, literal⟩, www⟩ := h
  obtain ⟨run, gap, rfl, isRun, isGap⟩ := split_iff.mp isMarker
  obtain ⟨u, t, eq, leads⟩ := letter_first sound isLetter
  have plain := sound.literal_plain literal
  -- The text without the spaces at its end.
  obtain ⟨T, pad, split, isPad, last⟩ : ∃ T pad, body = T ++ pad ∧ (∀ v ∈ pad, v = 32) ∧
      T = trimEnd (· == 32) body := by
    obtain ⟨pad, split, isPad⟩ := trimEnd_split (· == 32) body
    exact ⟨_, pad, split, by simpa using isPad, rfl⟩
  have shown : (ListTail.full body).body = T := by rw [last]; rfl
  rw [shown]
  obtain ⟨t', start⟩ : ∃ t', T = u :: t' := by
    have keeps := trimEnd_keeps (p := (· == 32)) (a := []) (b := t) (u := u)
      (by simpa using leads.not (v := 32) (by decide))
    rw [nil_append, nil_append, ← eq, ← last] at keeps
    obtain ⟨t', h⟩ := keeps
    exact ⟨t', h.symm⟩
  have inside : ∀ v ∈ T, v ∉ marks := fun v member => plain v (by rw [split]; exact mem_append_left _ member)
  have final : ∀ v, T.getLast? = some v → blankUnit v = false := by
    intro v h
    have one := trimEnd_last (p := (· == 32)) (s := body) (by rw [← last]; exact h)
    have two := inside v (mem_of_getLast? h)
    have : v ≠ 9 ∧ v ≠ 10 := by
      constructor <;> (rintro rfl; exact two (by decide))
    simp only [blankUnit, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
    exact ⟨⟨by simpa using one, this.1⟩, this.2⟩
  have padBlank : ∀ v ∈ pad, blankUnit v = true := fun v member => by rw [isPad v member]; rfl
  have isGap : gap ≠ [] ∧ ∀ v ∈ gap, spaceTab v = true := by
    simpa [Heading.gap] using isGap
  obtain ⟨g, gap, rfl⟩ := exists_cons_of_ne_nil isGap.1
  have firstGap : spaceTab g = true := isGap.2 g mem_cons_self
  have isRun : (1 ≤ run.length ∧ run.length ≤ 6) ∧ ∀ v ∈ run, v = 35 := by
    simpa [Heading.hashes] using isRun
  have whole : run ++ g :: gap ++ body = run ++ (g :: gap ++ body) := by simp
  have gap35 : g ≠ 35 := by rintro rfl; revert firstGap; decide
  have hashes : (run ++ (g :: gap ++ body)).takeWhile (· == 35) = run := by
    refine (takeWhile_name (fun v member => by simpa using isRun.2 v member) fun v first => ?_).1
    obtain rfl : g = v := by simpa using first
    simpa using gap35
  have depth : (run ++ g :: gap).takeWhile (· == 35) = run := by
    refine (takeWhile_name (fun v member => by simpa using isRun.2 v member) fun v first => ?_).1
    obtain rfl : g = v := by simpa using first
    simpa using gap35
  have single : 10 ∉ run ++ (g :: gap ++ body) := by
    intro member
    rcases mem_append.mp member with h | h
    · exact absurd (isRun.2 10 h) (by decide)
    · rcases mem_append.mp h with h | h
      · exact absurd (isGap.2 10 h) (by decide)
      · exact plain 10 h (by decide)
  obtain ⟨src, first⟩ : ∃ src, run ++ (g :: gap ++ body) = spaces 0 ++ 35 :: src := by
    obtain ⟨v, r, rfl⟩ := exists_cons_of_ne_nil (l := run) (by rintro rfl; simp at isRun)
    obtain rfl := isRun.2 v mem_cons_self
    exact ⟨r ++ (g :: gap ++ body), rfl⟩
  have seen : blankUnit 35 = false := by decide
  have starts : headingStart 3 (run ++ (g :: gap ++ body)) = true := by
    unfold headingStart
    rw [first, within_shown seen (by omega)]
    rw [show (35 :: src : Text) = spaces 0 ++ 35 :: src from rfl, ← first, hashes]
    dsimp only
    rw [drop_left]
    have : breaks (g :: gap ++ body) = true := by
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at firstGap
      rcases firstGap with rfl | rfl <;> rfl
    rw [this]
    simp [isRun.1.1, isRun.1.2]
  have more : T ≠ [] := by rw [start]; simp
  have tail : (g :: gap ++ T).getLast? = T.getLast? := getLast?_right more
  have ends : trimEnd blankUnit (g :: gap ++ body) = g :: gap ++ T := by
    rw [split, ← append_assoc, trimEnd_all padBlank]
    exact trimEnd_self fun v h => final v (by rw [← tail]; exact h)
  have noHash : trimEnd (· == 35) (g :: gap ++ T) = g :: gap ++ T := by
    refine trimEnd_self fun v h => ?_
    rw [tail] at h
    simpa using fun h' : v = 35 => inside v (mem_of_getLast? h) (by rw [h']; decide)
  have begins : trimStart spaceTab (g :: gap ++ T) = T := by
    unfold trimStart
    rw [dropWhile_append_of_pos isGap.2, start, dropWhile_cons]
    have : spaceTab u = false := by
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
      exact ⟨leads.not (by decide), leads.not (by decide)⟩
    rw [this]
    rfl
  have noIndent : indent (run ++ (g :: gap ++ body)) = 0 := by rw [first, indent_shown seen]
  have found : heading (run ++ (g :: gap ++ body)) = some (run.length, T) := by
    unfold heading
    rw [starts]
    simp only [↓reduceIte]
    rw [(line_whole single).1, noIndent, drop_zero, hashes, drop_left, ends, noHash]
    rw [show ((g :: gap ++ T).length != (g :: gap ++ T).length) = false by simp]
    simp only [Bool.false_and, Bool.false_eq_true, ↓reduceIte, begins]
  have flat : Flat T := by
    refine .of_scan (flatScan_plain inside) (by rw [plain_count inside]; omega) (fun h => www_lower www (h.trans ?_))
      (fun h => inside 35 h (by decide)) fun h => inside 58 h (by decide)
    rw [split]
    exact ⟨run ++ g :: gap, pad, by simp⟩
  have made : step unicode (level unicode (run ++ (g :: gap ++ body)).length) context none (run ++ (g :: gap ++ body)) =
      some (Marked.single (run ++ (g :: gap ++ body)) (.heading run.length T)) := by
    rw [step_iff]
    refine .inr ⟨by rw [first]; exact spaceStep_no seen, .inr ⟨by rw [first]; exact codeStep_no seen (by omega),
      .inr ⟨by rw [first]; exact fenceStep_no seen (by omega) (by decide) (by decide), .inl ?_⟩⟩⟩
    rw [headingStep, found, (line_whole single).1]
    rfl
  have all := blocks_single (by rw [first]; simp) made rfl
  rw [whole]
  refine ⟨?_, by rw [definitions, all]; rfl⟩
  rw [parse, all, headingToken, depth, ← inline_flat sound (links := links) flat more]
  rfl

end Incremental.Marked
