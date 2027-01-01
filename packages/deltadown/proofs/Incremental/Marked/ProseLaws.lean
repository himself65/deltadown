import Incremental.Marked.ItemProse
import Incremental.Marked.Grammar

/-!
# The laws for a paragraph

`Quick.prose` and `Quick.text` are what the stream uses. Here they meet the rules of Marked:
all these lines are one paragraph, and its text is the one that the stream gives to the inline
lexer.
-/
namespace Incremental.Marked
open List
open Quick (startsText)

/-! ## From the checks of the stream to lines -/

theorem lines_single {s : Text} : ∀ l ∈ lines s, 10 ∉ l := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing s with
  | ind n ih =>
    by_cases has : 10 ∈ s
    · obtain ⟨l, b, rfl, single⟩ := rows_iff.append_of_mem_left has
      rw [lines, splitOn_append_cons_self_of_not_mem single]
      intro m member
      rcases mem_cons.mp member with rfl | member
      · exact single
      · exact ih b.length (by simp at size; omega) rfl m member
    · rw [lines, splitOn_eq_singleton has]
      simpa using has

theorem unlines_under (l : Text) (more : List Text) : unlines (l :: more) = l ++ under more [] := by
  induction more generalizing l with
  | nil => simp [unlines, under]
  | cons m more ih => rw [unlines_cons l (by simp), ih, under_cons]

section
variable {unicode : Unicode} {l x y : Text} {more : List Text} {after : Text}

theorem running_text (sound : unicode.Sound)
    (h : startsText unicode.toUnicode ((l ++ x).dropWhile Quick.blank) = true) : Running (l ++ x ++ y) := by
  have parts := takeWhile_append_dropWhile (p := Quick.blank) (l := l ++ x)
  generalize (l ++ x).dropWhile Quick.blank = s at h parts
  have blanks : ∀ v ∈ (l ++ x).takeWhile Quick.blank, spaceTab v = true := fun v m =>
    all_eq_true.mp (all_takeWhile (p := Quick.blank) (l := l ++ x)) v m
  cases s with
  | nil => simp [startsText] at h
  | cons u t =>
    rw [← parts, append_assoc, cons_append]
    exact .text blanks (textual sound (startsText_more y h))

/-- What follows the last line: an LF if the raw has one, and nothing otherwise. -/
def Follows (ended : Bool) (after : Text) : Prop := if ended then ∃ x, after = 10 :: x else after = []

theorem nextLines_runs (sound : unicode.Sound) {ended : Bool}
    (h : Quick.nextLines unicode.toUnicode ended more = true) (single : ∀ l ∈ more, 10 ∉ l)
    (full : ended = false → ∀ l, more.getLast? = some l → l ≠ []) (follows : Follows ended after) :
    Runs after more := by
  induction more with
  | nil => trivial
  | cons l more ih =>
    cases more with
    | nil =>
      refine ⟨single l (by simp), ?_, trivial⟩
      rw [show under [] after = after by simp [under]]
      rw [Quick.nextLines, Bool.or_eq_true] at h
      rcases h with h | h
      · cases ended with
        | false =>
          have := running_text (y := []) sound h
          simpa [show after = [] from follows] using this
        | true =>
          obtain ⟨x, rfl⟩ := follows
          have := running_text (y := x) sound h
          simpa using this
      · unfold Quick.partialLine at h
        dsimp only at h
        have parts := takeWhile_append_dropWhile (p := Quick.blank) (l := l)
        have blanks : ∀ v ∈ l.takeWhile Quick.blank, spaceTab v = true := fun v m =>
          all_eq_true.mp (all_takeWhile (p := Quick.blank) (l := l)) v m
        rw [Bool.or_eq_true] at h
        rcases h with h | h
        · simp only [Bool.and_eq_true, isEmpty_iff, Bool.not_eq_true'] at h
          obtain ⟨none, rfl⟩ := h
          rw [show after = [] from follows, append_nil]
          rw [none, append_nil] at parts
          rw [parts] at blanks
          exact .white blanks (full rfl l (by simp))
        · rw [← parts, append_assoc]
          refine .marks blanks (by simpa [partials] using h) ?_
          cases ended with
          | false => exact .inl follows
          | true => exact .inr follows
    | cons m more =>
      rw [Quick.nextLines, Bool.and_eq_true] at h
      · refine ⟨single l (by simp), ?_, ih h.2 (fun l h => single l (mem_cons_of_mem _ h)) fun e l last =>
          full e l (by simpa using last)⟩
        rw [under_cons]
        have := running_text (y := m ++ under more after) sound h.1
        simpa using this
      · simp

/-- The LF that `HeldLine.view` holds back. -/
def heldLF (ended : Bool) : Text := if ended then [10] else []

theorem view_parts (raw : Text) : ∃ body ended, raw = body ++ heldLF ended ∧
    HeldLine.view raw = ⟨raw, body, ended⟩ ∧ (ended = false → body.getLast? ≠ some 10) := by
  cases lf : raw.getLast? == some 10 with
  | false =>
    refine ⟨raw, false, by simp [heldLF], ?_, fun _ => by simpa using lf⟩
    change (⟨raw, if raw.getLast? == some 10 then raw.dropLast else raw, raw.getLast? == some 10⟩ : HeldLine.State) = _
    rw [lf]; rfl
  | true =>
    obtain ⟨body, rfl⟩ := getLast?_eq_some_iff.mp (by simpa using lf)
    refine ⟨body, true, rfl, ?_, fun h => by simp at h⟩
    change (⟨_, if (body ++ [10]).getLast? == some 10 then (body ++ [10]).dropLast else _,
      (body ++ [10]).getLast? == some 10⟩ : HeldLine.State) = _
    rw [lf]; simp

/-- The view tells where the LF is. -/
theorem view_whole {raw body : Text} {ended : Bool} (view : HeldLine.view raw = ⟨raw, body, ended⟩) :
    raw = body ++ heldLF ended ∧ (ended = false → body.getLast? ≠ some 10) := by
  obtain ⟨b, e, whole, eq, last⟩ := view_parts raw
  rw [eq] at view
  obtain ⟨_, rfl, rfl⟩ := HeldLine.State.mk.injEq .. ▸ view
  exact ⟨whole, last⟩

theorem view_lf (body : Text) : HeldLine.view (body ++ [10]) = ⟨body ++ [10], body, true⟩ := by
  obtain ⟨b, e, eq, view, no⟩ := view_parts (body ++ [10])
  cases e with
  | true => rw [view, append_cancel_right eq]
  | false =>
    refine absurd ?_ (no rfl)
    rw [show b = body ++ [10] by simpa [heldLF] using eq.symm, getLast?_concat]

theorem view_open {body : Text} (last : body.getLast? ≠ some 10) : HeldLine.view body = ⟨body, body, false⟩ := by
  obtain ⟨b, e, eq, view, _⟩ := view_parts body
  cases e with
  | true => exact absurd (by rw [eq]; simp [heldLF]) last
  | false => rw [view]; simpa [heldLF] using eq.symm

theorem stripLines_unlines {rows : List Text} (clean : ∀ l ∈ rows, ∀ u ∈ l, terminator u = false) :
    stripLines true (unlines rows) = unlines (rows.map (dropWhile spaceTab)) := by
  induction rows with
  | nil => simp [unlines, stripLines]
  | cons l rows ih =>
    have here := clean l mem_cons_self
    have later := ih fun l m => clean l (mem_cons_of_mem _ m)
    cases rows with
    | nil =>
      have := stripLines_row here true []
      simpa [unlines, stripLines] using this
    | cons m rows =>
      rw [unlines_cons l (by simp), map_cons, unlines_cons (l.dropWhile spaceTab) (by simp), ← later,
        stripLines_row here true]
      have (start : Bool) (x : Text) : stripLines start (10 :: x) = 10 :: stripLines true x := by
        rw [stripLines]; simp [HtmlGap.horizontal, terminator]
      rw [this]
      rfl

theorem lines_unlines {rows : List Text} (single : ∀ l ∈ rows, 10 ∉ l) (some : rows ≠ []) :
    lines (unlines rows) = rows := splitOn_intercalate 10 single some

theorem unlines_mem {rows : List Text} {l : Text} {v : UInt16} (member : l ∈ rows) (inside : v ∈ l) :
    v ∈ unlines rows := by
  induction rows with
  | nil => simp at member
  | cons m rows ih =>
    cases rows with
    | nil => simp only [mem_cons, not_mem_nil, or_false] at member; subst member; simpa [unlines] using inside
    | cons k rows =>
      rw [unlines_cons m (by simp)]
      rcases mem_cons.mp member with rfl | member
      · exact mem_append_left _ inside
      · exact mem_append_right _ (mem_cons_of_mem _ (ih member))

theorem quick_text {raw body : Text} {ended : Bool} (view : HeldLine.view raw = ⟨raw, body, ended⟩) :
    Quick.text raw = unlines ((lines body).map (dropWhile spaceTab)) := by
  rw [Quick.text, view]; rfl

/-- The checks of the stream give the lines of the paragraph, and the text is the one of Marked. -/
theorem prose_parts (sound : unicode.Sound) {raw body : Text} {ended : Bool}
    (view : HeldLine.view raw = ⟨raw, body, ended⟩) (h : Quick.prose unicode.toUnicode raw = true) :
    ∃ n u t more, body = spaces n ++ u :: t ++ under more [] ∧ n ≤ 3 ∧ 10 ∉ spaces n ++ u :: t ∧
      Quick.unlabelled raw = true ∧ proseText body = Quick.text raw ∧
      ∀ after, Follows ended after → Textual u (t ++ under more after) ∧ Runs after more := by
  obtain ⟨whole, last⟩ := view_whole view
  have text := quick_text view
  unfold Quick.prose at h
  rw [view] at h
  dsimp only at h
  have single := lines_single (s := body)
  have parts := unlines_lines body
  rw [show body.splitOn 10 = lines body from rfl] at h
  split at h
  · contradiction
  rename_i first more split
  rw [split] at single parts text
  rw [unlines_under] at parts
  obtain ⟨h, free⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨h, clean⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨h, _⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨start, later⟩ := Bool.and_eq_true_iff.mp h
  have start := Bool.and_eq_true_iff.mp start
  rw [decide_eq_true_eq] at start
  have one := single first mem_cons_self
  -- The line starts with spaces, and its text has a first unit.
  obtain ⟨n, u, t, rfl, near, started⟩ : ∃ n u t, first = spaces n ++ u :: t ∧ n ≤ 3 ∧
      startsText unicode.toUnicode (u :: t ++ if (more.isEmpty && !ended) = true then [] else [10]) = true := by
    obtain ⟨n, t, eq, shown⟩ : ∃ n t, first = spaces n ++ t ∧ ∀ u, t.head? = some u → (u == 32) = false := by
      refine ⟨(first.takeWhile (· == 32)).length, first.dropWhile (· == 32), ?_, fun u h => by
        have := head?_dropWhile_not (· == 32) first
        rw [h] at this; simpa using this⟩
      conv => lhs; rw [← takeWhile_append_dropWhile (p := (· == 32)) (l := first)]
      congr 1
      exact eq_replicate_of_mem fun u m => by simpa using all_eq_true.mp all_takeWhile u m
    generalize gap : (if (more.isEmpty && !ended) = true then ([] : Text) else [10]) = lf at start
    have apart : ∀ u, lf.head? = some u → (u == 32) = false := by
      intro u h; rw [← gap] at h; split at h <;> simp at h; subst h; decide
    have parts := takeWhile_name (p := (· == 32)) (name := spaces n) (after := t ++ lf) (by simp [spaces]) (by
      intro u h
      cases t with
      | nil => exact apart u h
      | cons v t => exact shown u h)
    rw [eq, append_assoc, parts.1, parts.2] at start
    cases t with
    | nil =>
      rw [nil_append, ← gap] at start
      split at start <;> simp [startsText, BlockCuts.space, HtmlOpener.digit] at start
    | cons u t => exact ⟨n, u, t, eq, by simpa [spaces] using start.2, start.1⟩
  refine ⟨n, u, t, more, parts.symm, near, one, free, ?_, ?_⟩
  · have full : body.head? = some ((spaces n ++ u :: t).head?.getD 0) := by
      rw [← parts]; cases n <;> simp [spaces, replicate_succ]
    rw [text, proseText]
    split
    · rename_i alone
      simp only [Bool.and_eq_true, Bool.not_eq_true', contains_eq_mem, decide_eq_false_iff_not] at alone
      obtain ⟨noLF, visible⟩ := alone
      obtain rfl : more = [] := by
        cases more with
        | nil => rfl
        | cons m more => rw [← parts, under_cons] at noLF; simp at noLF
      rw [show under [] [] = [] from rfl, append_nil] at parts
      rw [map_singleton, parts]
      have : body.dropWhile spaceTab = body := by
        cases body with
        | nil => rfl
        | cons v body =>
          simp only [head?_cons, Option.any_some, decide_eq_true_eq] at visible
          have a : v ≠ 32 := by rintro rfl; simp at visible
          have b : v ≠ 9 := by rintro rfl; simp at visible
          simp [HtmlGap.horizontal, a, b]
      simp [unlines, this]
    · rename_i alone
      have dirty : (raw.contains 10 || raw.head?.any (· ≤ 32)) = true := by
        rw [Bool.and_eq_true, Classical.not_and_iff_not_or_not] at alone
        rw [Bool.or_eq_true]
        rcases alone with h | h
        · left
          have : body.contains 10 = true := by simpa using h
          rw [whole]
          simp only [contains_eq_mem, decide_eq_true_eq, mem_append] at this ⊢
          exact .inl this
        · right
          rw [whole, head?_append, full]
          rw [full] at h
          simpa [UInt16.lt_iff_toNat_lt, UInt16.le_iff_toNat_le] using h
      rw [dirty] at clean
      simp only [Bool.not_true, Bool.false_or, Bool.not_eq_true', any_eq_false, contains_eq_mem,
        decide_eq_true_eq, mem_cons, not_mem_nil, or_false, forall_eq_or_imp, forall_eq] at clean
      rw [← split, ← stripLines_unlines, unlines_lines]
      intro l member v inside
      have other : v ≠ 10 := by rintro rfl; exact lines_single l member inside
      have inRaw : v ∈ raw := by
        rw [whole, ← unlines_lines body, mem_append]
        exact .inl (unlines_mem member inside)
      have a : v ≠ 13 := by rintro rfl; exact clean.1 inRaw
      have b : v ≠ 0x2028 := by rintro rfl; exact clean.2.1 inRaw
      have c : v ≠ 0x2029 := by rintro rfl; exact clean.2.2 inRaw
      simp [terminator, other, a, b, c]
  · intro after follows
    have below : (more = [] ∧ ended = false) ∨
        ¬(more.isEmpty && !ended) = true ∧ ∃ x, under more after = 10 :: x := by
      cases more with
      | cons m more => exact .inr ⟨by simp, _, under_cons ..⟩
      | nil =>
        cases ended with
        | false => exact .inl ⟨rfl, rfl⟩
        | true =>
          obtain ⟨x, rfl⟩ := follows
          exact .inr ⟨by simp, x, rfl⟩
    refine ⟨?_, nextLines_runs sound later (fun l m => single l (mem_cons_of_mem _ m)) ?_ follows⟩
    · rcases below with ⟨rfl, rfl⟩ | ⟨no, x, eq⟩
      · rw [show after = [] from follows]
        exact textual sound started
      · rw [eq]
        rw [ite_eq_right no] at started
        have := startsText_more x started
        exact textual sound (by simpa using this)
    · rintro rfl l lastLine rfl
      refine last rfl ?_
      obtain ⟨init, rfl⟩ := getLast?_eq_some_iff.mp lastLine
      rw [← parts, show under (init ++ [[]]) [] = (init.map (10 :: ·)).flatten ++ [10] by simp [under],
        ← append_assoc, getLast?_concat]

/-! ## In an item -/

/-- Several lines of prose have no angle bracket and no other line end. -/
theorem prose_clean {raw : Text} (h : Quick.prose unicode.toUnicode raw = true) (lf : 10 ∈ raw) :
    60 ∉ raw ∧ ∀ v ∈ raw, v ≠ 10 → terminator v = false := by
  unfold Quick.prose at h
  dsimp only at h
  split at h
  · contradiction
  have has : raw.contains 10 = true := by simpa using lf
  simp only [has, Bool.and_eq_true, Bool.not_true, Bool.false_or, Bool.true_or, Bool.not_eq_true', any_eq_false,
    contains_eq_mem, decide_eq_false_iff_not, decide_eq_true_eq, mem_cons, not_mem_nil, or_false, forall_eq_or_imp,
    forall_eq] at h
  obtain ⟨⟨⟨_, angle⟩, one, two, three⟩, _⟩ := h
  refine ⟨angle, fun v member other => ?_⟩
  have a : v ≠ 13 := by rintro rfl; exact one member
  have b : v ≠ 0x2028 := by rintro rfl; exact two member
  have c : v ≠ 0x2029 := by rintro rfl; exact three member
  simp [terminator, other, a, b, c]

theorem lines_under {l : Text} {more : List Text} (single : 10 ∉ l) (runs : Runs after more) (stops : Stops after) :
    ∃ tail, lines (l ++ under more after) = l :: more ++ tail := by
  induction more generalizing l with
  | nil =>
    rw [show under [] after = after by simp [under]]
    rcases stops with rfl | rfl | ⟨rest, rfl⟩
    · exact ⟨[], by rw [append_nil, lines, splitOn_eq_singleton single, append_nil]⟩
    · exact ⟨[[]], by rw [lines, splitOn_append_cons_self_of_not_mem single]; rfl⟩
    · exact ⟨lines (10 :: rest), by rw [lines, splitOn_append_cons_self_of_not_mem single]; rfl⟩
  | cons m more ih =>
    obtain ⟨tail, eq⟩ := ih runs.1 runs.2.2
    exact ⟨tail, by rw [under_cons, lines, splitOn_append_cons_self_of_not_mem single, ← lines, eq]; rfl⟩

/-- What `Quick.flush` says about the lines. -/
theorem flush_lines {l : Text} {more : List Text} (some : l ≠ []) (single : 10 ∉ l) (runs : Runs after more)
    (stops : Stops after) (h : Quick.flush (l ++ under more after) = true) :
    ∀ m ∈ l :: more, ∃ u t, m = u :: t ∧ blankUnit u = false ∧ (u ≠ 91 ∨ Cut.Quiet (l ++ under more after)) := by
  obtain ⟨tail, eq⟩ := lines_under single runs stops
  have full : ∀ m ∈ l :: more, 10 ∉ m ∧ m ≠ [] := by
    intro m member
    rcases mem_cons.mp member with rfl | member
    · exact ⟨single, some⟩
    · clear eq h
      induction more with
      | nil => simp at member
      | cons k more ih =>
        rcases mem_cons.mp member with rfl | member
        · refine ⟨runs.1, ?_⟩
          rintro rfl
          have := runs.2.1.more
          rw [nil_append] at this
          rcases under_start (more := more) stops with none | ⟨x, eq⟩
          · rw [none] at this; exact this rfl
          · rw [eq] at this; exact this (by simp [line])
        · exact ih runs.2.2 (mem_cons_of_mem _ member) member
  intro m member
  obtain ⟨alone, more'⟩ := full m member
  unfold Quick.flush at h
  rw [show (l ++ under more after).splitOn 10 = lines (l ++ under more after) from rfl, eq,
    takeWhile_append_of_pos (fun m member => by simpa using (full m member).2)] at h
  have here := all_eq_true.mp h m (mem_append_left _ member)
  cases m with
  | nil => exact absurd rfl more'
  | cons u t =>
    refine ⟨u, t, rfl, ?_⟩
    simp only [head?_cons, Option.any_some, Quick.blank, Bool.and_eq_true, Bool.not_eq_true', Bool.or_eq_false_iff,
      beq_eq_false_iff_ne, Bool.or_eq_true, bne_iff_ne, decide_eq_true_eq] at here
    refine ⟨?_, here.2⟩
    simp only [blankUnit, Bool.or_eq_false_iff, beq_eq_false_iff_ne]
    exact ⟨here.1, fun lf => alone (by simp [lf])⟩

/-! ## The laws -/

/-- Which prose is one block in this context. -/
def Context.admits (context : Context) (src : Text) : Bool := context.top || Quick.flush src

theorem lines_append (a b : Text) : lines (a ++ 10 :: b) = lines a ++ lines b := by
  have rows (rows : List Text) (single : ∀ l ∈ rows, 10 ∉ l) (some : rows ≠ []) :
      lines (unlines rows ++ 10 :: b) = rows ++ lines b := by
    induction rows with
    | nil => exact absurd rfl some
    | cons l rows ih =>
      have one := single l mem_cons_self
      cases rows with
      | nil => simpa [unlines, lines] using splitOn_append_cons_self_of_not_mem one b
      | cons m rows =>
        rw [unlines_cons l (by simp), append_assoc, cons_append, lines, splitOn_append_cons_self_of_not_mem one, ← lines,
          ih (fun l member => single l (mem_cons_of_mem _ member)) (by simp)]
        rfl
  have := rows (lines a) lines_single (by simp [lines])
  rwa [unlines_lines] at this

/-- Above an LF the lines are the same. -/
theorem Context.admits_less {context : Context} {raw x : Text} (h : context.admits (raw ++ 10 :: x) = true) :
    context.admits raw = true := by
  unfold Context.admits at h ⊢
  refine Bool.or_eq_true_iff.mpr ((Bool.or_eq_true_iff.mp h).imp_right fun h => ?_)
  unfold Quick.flush at h ⊢
  rw [show (raw ++ 10 :: x).splitOn 10 = lines raw ++ lines x from lines_append raw x] at h
  refine all_eq_true.mpr fun l member => ?_
  have inside : l ∈ (lines raw ++ lines x).takeWhile (!·.isEmpty) := by
    rw [takeWhile_append]
    split
    · rename_i all
      have : (lines raw).takeWhile (!·.isEmpty) = lines raw := (takeWhile_prefix _).eq_of_length all
      exact mem_append_left _ (this ▸ member)
    · exact member
  have here := all_eq_true.mp h l inside
  cases l with
  | nil => exact here
  | cons u t =>
    simp only [head?_cons, Option.any_some, Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at here ⊢
    exact ⟨here.1, here.2.imp_right fun quiet found => quiet (found.trans (infix_append' [] raw _))⟩

/-- All lines are one block. The end of the text, one LF or a blank line is below them. -/
theorem prose_first {context : Context} (plain : context.column = none) (sound : unicode.Sound) {raw body after : Text}
    {ended : Bool} (view : HeldLine.view raw = ⟨raw, body, ended⟩) (h : Quick.prose unicode.toUnicode raw = true)
    (follows : Follows ended after) (stops : Stops after) (free : Quick.unlabelled (body ++ after) = true)
    (admits : context.admits (body ++ after) = true) :
    First context unicode body after (context.prose (Quick.text raw) (Quick.text raw)) [] := by
  obtain ⟨n, u, t, more, eq, near, single, _, text, runs⟩ := prose_parts sound view h
  obtain ⟨start, runs⟩ := runs after follows
  have joined : body ++ after = spaces n ++ u :: t ++ under more after := by rw [eq, append_assoc, under_append]
  rw [joined] at free admits
  cases top : context.top with
  | true =>
    refine .of_step (by rw [eq]; simp) ?_
    rw [joined, prose_step top plain near single start runs stops free, ← eq, text, Context.prose, top]
    rfl
  | false =>
    rw [Context.admits, top, Bool.false_or] at admits
    have flush := flush_lines (by simp) single runs stops admits
    obtain rfl : n = 0 := by
      obtain ⟨v, r, eq, seen, _⟩ := flush _ mem_cons_self
      cases n with
      | zero => rfl
      | succ n =>
        rw [spaces, replicate_succ, cons_append] at eq
        obtain ⟨rfl, _⟩ := cons.inj eq
        exact absurd seen (by decide)
    simp only [show spaces 0 = [] from rfl, nil_append] at *
    have next (a : List Text) (l : Text) (b : List Text) (split : more = a ++ l :: b) : Flush l (l ++ under b after) := by
      obtain ⟨v, r, rfl, seen, label⟩ := flush l (by rw [split]; simp)
      have within : ∀ w ∈ v :: r, w ∈ raw := fun w member => by
        rw [(view_whole view).1, eq, split]
        refine mem_append_left _ (mem_append_right _ ?_)
        simp only [under, map_append, map_cons, flatten_append, flatten_cons, append_nil]
        exact mem_append_right _ (mem_append_left _ (mem_cons_of_mem _ member))
      obtain ⟨angle, clean⟩ := prose_clean h (by rw [(view_whole view).1, eq, split]; simp [under])
      have alone : 10 ∉ v :: r := runs.single _ (by rw [split]; simp)
      refine ⟨⟨v, r, rfl, seen, fun same => angle (same ▸ within v mem_cons_self)⟩, ?_, fun w member =>
        clean w (within w member) fun lf => alone (lf ▸ member)⟩
      have tab := blank_tab seen
      simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_false_iff, beq_eq_false_iff_ne] at tab
      rw [Quick.unlabelled, cons_append, dropWhile_cons_of_neg (by simp [Quick.blank, tab])]
      rcases label with other | quiet
      · simp [other]
      · have : Cut.Quiet (v :: (r ++ under b after)) := fun found => quiet (found.trans (by
          rw [split]
          exact ⟨u :: t ++ under a [] ++ [10], [], by simp [under]⟩))
        rw [decide_eq_true this, Bool.or_true]
    have same : Quick.text raw = u :: t ++ under more [] := by
      rw [quick_text view, eq, ← unlines_under, lines_unlines (fun l member => ?_) (by simp)]
      · congr 1
        refine (map_congr_left fun l member => ?_).trans (map_id _)
        obtain ⟨v, r, rfl, seen, _⟩ := flush l member
        exact dropWhile_cons_of_neg (by simp [blank_tab seen])
      · rcases mem_cons.mp member with rfl | member
        · exact single
        · exact runs.single l member
    have first := prose_text (unicode := unicode) (lexer := level unicode (body ++ after).length) top plain single start runs
      stops (fun m member => by
        cases more with
        | nil => simp at member
        | cons k more =>
          obtain rfl : k = m := by simpa using member
          obtain ⟨v, r, eq, seen, _⟩ := (next [] k more rfl).seen
          exact ⟨v, r, eq, seen⟩) free
    unfold First
    dsimp only
    generalize level unicode (body ++ after).length = lexer at first ⊢
    rw [joined, run_takes (by simp) first,
      show (Marked.single (u :: t) (.textBlock (u :: t) (u :: t))).size = (u :: t).length from rfl, drop_left,
      Context.prose, top, same, eq]
    exact run_lines top plain stops runs next

theorem prose_fill (context : Context) (links : Links) (raw text : Text) :
    fill (inline unicode links) (.node raw (context.prose text text) []) =
      .node raw (context.prose text text) (inline unicode links text) := by
  unfold Context.prose
  split <;> rfl

/-- One LF more does not change the text. -/
theorem text_lf {raw : Text} (last : raw.getLast? ≠ some 10) : Quick.text (raw ++ [10]) = Quick.text raw := by
  rw [quick_text (view_lf raw), quick_text (view_open last)]

/-- One paragraph, and maybe the LF after it. -/
theorem prose_law {context : Context} (plain : context.column = none) (sound : unicode.Sound) (links : Links)
    (raw : Text) (h : Quick.prose unicode.toUnicode raw = true) (admits : context.admits raw = true) :
    parse context unicode links raw = [.node raw (context.prose (Quick.text raw) (Quick.text raw))
      (inline unicode links (Quick.text raw))] ∧ definitions context unicode raw = [] := by
  obtain ⟨body, ended, whole, view, _⟩ := view_parts raw
  obtain ⟨_, _, _, _, _, _, _, free, _⟩ := prose_parts sound view h
  obtain ⟨follows, stops⟩ : Follows ended (heldLF ended) ∧ Stops (heldLF ended) := by
    cases ended with
    | false => exact ⟨rfl, .inl rfl⟩
    | true => exact ⟨⟨[], rfl⟩, .inr (.inl rfl)⟩
  have made := (prose_first plain sound view h follows stops (by rwa [← whole]) (by rwa [← whole])).alone
    (by cases ended <;> simp [heldLF]) links
  rwa [← whole, prose_fill] at made

/-- After the blank line the lexer goes on as in a new text. -/
theorem prose_gap_law {context : Context} (plain : context.column = none) (sound : unicode.Sound) (links : Links)
    (raw rest : Text) (ended : Quick.prose unicode.toUnicode (raw ++ [10]) = true) (last : raw.getLast? ≠ some 10)
    (free : Quick.unlabelled (raw ++ ([10, 10] ++ rest)) = true)
    (admits : context.admits (raw ++ ([10, 10] ++ rest)) = true) (next : Quick.visible rest)
    (none : definitions context unicode rest = []) :
    parse context unicode links (raw ++ ([10, 10] ++ rest)) =
      .node raw (context.prose (Quick.text raw) (Quick.text raw)) (inline unicode links (Quick.text raw)) ::
        spaceToken [10, 10] :: parse context unicode links rest ∧
    definitions context unicode (raw ++ ([10, 10] ++ rest)) = [] := by
  have made := (prose_first plain sound (view_lf raw) ended (after := [10, 10] ++ rest) ⟨_, rfl⟩ (.inr (.inr ⟨rest, rfl⟩))
    free admits).gap (anew_visible (.inr next)) none links
  rwa [text_lf last, prose_fill] at made

end

end Incremental.Marked
