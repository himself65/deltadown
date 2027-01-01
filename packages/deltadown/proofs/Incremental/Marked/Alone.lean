import Incremental.Marked.Reader
import Incremental.Whole

/-!
# An input that is one block

The laws for an open block are about an input that has only this block. Its first visible
unit decides which rules can match.
-/
namespace Incremental.Marked
open List

theorem split_iff {text : Text} {left right : Text → Bool} : HtmlOpener.split text left right = true ↔
    ∃ a b, text = a ++ b ∧ left a = true ∧ right b = true := by
  simp only [HtmlOpener.split, any_eq_true, mem_range, Bool.and_eq_true]
  constructor
  · rintro ⟨i, _, one, two⟩
    exact ⟨_, _, (take_append_drop i text).symm, one, two⟩
  · rintro ⟨a, b, rfl, one, two⟩
    exact ⟨a.length, by simp; omega, by simpa using one, by simpa using two⟩

/-- A name, and what follows it. -/
theorem takeWhile_name {p : UInt16 → Bool} {name after : Text} (all : ∀ u ∈ name, p u = true)
    (stop : ∀ u, after.head? = some u → p u = false) :
    (name ++ after).takeWhile p = name ∧ (name ++ after).dropWhile p = after := by
  rw [takeWhile_append_of_pos all, dropWhile_append_of_pos all]
  cases after with
  | nil => simp
  | cons u after => simp [stop u rfl]

/-! ## One step -/

theorem blocks_nil (context : Context) (unicode : Unicode) : blocks context unicode [] = ([], []) := by
  unfold blocks; rw [run_nil]; rfl

/-- A step that takes the whole input gives its only token. -/
theorem blocks_single {context : Context} {unicode : Unicode} {src : Text} {s : Step} (more : src ≠ [])
    (h : step unicode (level unicode src.length) context none src = some s) (all : s.size = src.length) :
    blocks context unicode src = ([s.token], s.defs) := by
  unfold blocks
  rw [run_takes more h, all, drop_length, run_nil]
  cases s.amends <;> simp

section
variable {n : Nat} {u : UInt16} {t : Text}

theorem indent_shown (seen : blankUnit u = false) : indent (spaces n ++ u :: t) = n := by
  have no : (u == 32) = false := by
    simp only [blankUnit, Bool.or_eq_false_iff] at seen; exact seen.1.1
  unfold indent spaces
  rw [takeWhile_append_of_pos (by simp), takeWhile_cons, no]
  simp

theorem drop_shown : (spaces n ++ u :: t).drop n = u :: t := by
  have := drop_left (l₁ := spaces n) (l₂ := u :: t)
  rwa [spaces, length_replicate] at this

theorem within_shown (seen : blankUnit u = false) (near : n ≤ 3) {test : Text → Bool} :
    within 3 test (spaces n ++ u :: t) = test (u :: t) := by
  unfold within
  rw [indent_shown seen, drop_shown]
  simp [near]

theorem space_seen (seen : blankUnit u = false) : space (spaces n ++ u :: t) = [] := by
  have run : (spaces n ++ u :: t).takeWhile blankUnit = spaces n := by
    rw [takeWhile_append_of_pos (by simp [spaces, blankUnit]), takeWhile_cons, seen]
    simp
  unfold space
  dsimp only
  rw [run, ite_eq_right (by simp [spaces])]
  simp [trimEnd, spaces, reverse_replicate, HtmlGap.horizontal]

/-! ## The rules that do not match -/

section
variable {lexer : Lexer} {context : Context} {last : Option Token} {unicode : Unicode}
variable (seen : blankUnit u = false) (near : n ≤ 3)
include seen

theorem spaceStep_no : spaceStep last (spaces n ++ u :: t) = none := by
  unfold spaceStep
  rw [space_seen seen]
  rfl

include near

theorem codeStep_no : codeStep last (spaces n ++ u :: t) = none := by
  have no : codeLine (spaces n ++ u :: t) = false := by
    unfold codeLine codeStart
    rw [indent_shown seen, drop_shown]
    have tab : u ≠ 9 := by rintro rfl; revert seen; decide
    simp [tab, Nat.not_le.mpr (Nat.lt_succ_of_le near)]
  unfold codeStep
  simp [no]

theorem fenceStep_no (no : u ≠ 96) (two : u ≠ 126) : fenceStep context (spaces n ++ u :: t) = none := by
  have no : fenceStart 3 (spaces n ++ u :: t) = false := by
    unfold fenceStart
    rw [within_shown seen near]
    have one : (units "~~~").isPrefixOf (u :: t) = false := by
      rw [Bool.eq_false_iff, ne_eq, isPrefixOf_iff_prefix]
      exact fun pre => two (cons_prefix_cons.mp pre).1.symm
    have two : (units "```").isPrefixOf (u :: t) = false := by
      rw [Bool.eq_false_iff, ne_eq, isPrefixOf_iff_prefix]
      exact fun pre => no (cons_prefix_cons.mp pre).1.symm
    rw [one, two]; rfl
  simp [fenceStep, fence, no]

theorem headingStep_no (no : u ≠ 35) : headingStep (spaces n ++ u :: t) = none := by
  have no : headingStart 3 (spaces n ++ u :: t) = false := by
    unfold headingStart
    rw [within_shown seen near]
    simp [no]
  simp [headingStep, heading, no]

theorem hrStep_no (one : u ≠ 45) (two : u ≠ 95) (three : u ≠ 42) : hrStep (spaces n ++ u :: t) = none := by
  have no : hr 3 (spaces n ++ u :: t) = false := by
    unfold hr
    rw [within_shown seen near]
    simp [one, two, three]
  simp [hrStep, no]

theorem quoteStep_no (no : u ≠ 62) : quoteStep lexer context (spaces n ++ u :: t) = none := by
  rw [quoteStep_none]
  unfold quoteStart
  rw [within_shown seen near]
  simp [no]

theorem listStep_no (one : BlockCuts.bullet u = false) (two : digit u = false) :
    listStep lexer context last (spaces n ++ u :: t) = none := by
  rw [listStep_none (by simp)]
  left
  unfold listStart
  rw [within_shown seen near]
  have : bullet (u :: t) = 0 := by simp [bullet, one, two]
  simp [this]

omit near in
theorem htmlStep_no (no : u ≠ 60) : htmlStep last (spaces n ++ u :: t) = none := by
  unfold htmlStep html
  rw [indent_shown seen]
  dsimp only
  rw [drop_shown]
  simp [no]

omit near in
theorem definitionStep_no (no : u ≠ 91) : definitionStep unicode last (spaces n ++ u :: t) = none := by
  apply definitionStep_none
  unfold definition
  rw [indent_shown seen]
  dsimp only
  rw [drop_shown]
  split
  · rename_i eq; exact absurd (cons.inj eq).1 no
  · rfl

end

end

/-! ## An open code fence -/

section
variable {marker : UInt16} {width : Nat}

theorem closing_closes {a b : Text} (lf : marker ≠ 10) (pos : 0 < width) (start : FenceEnd.lineStart a = true)
    (h : closing (replicate width marker) (line b) = true) : FenceEnd.closes marker width (a ++ b) = true := by
  have head : (replicate width marker).head? = some marker := by
    obtain ⟨k, rfl⟩ : ∃ k, width = k + 1 := ⟨width - 1, by omega⟩
    rfl
  unfold closing within at h
  rw [head] at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, isPrefixOf_iff_prefix] at h
  obtain ⟨near, ⟨t, run⟩, gap⟩ := h
  have pad : (line b).takeWhile (· == 32) = replicate (indent (line b)) 32 :=
    eq_replicate_iff.mpr ⟨rfl, fun u m => by simpa using all_eq_true.mp all_takeWhile u m⟩
  have whole : line b = replicate (indent (line b)) 32 ++ (replicate width marker ++ t) := by
    rw [run, ← pad]
    exact (drop_prefix (takeWhile_prefix _)).symm
  have same : (fun u => some u == some marker) = (· == marker) := by funext u; simp
  rw [← run, same, dropWhile_append_of_pos (by simp)] at gap
  have below : ∀ p : UInt16 → Bool, p 10 = false → (rest b).dropWhile p = rest b := by
    intro p no
    rcases rest_cases b with last | ⟨r, lf⟩
    · rw [last]; rfl
    · rw [lf, dropWhile_cons, no]; rfl
  refine (FenceEnd.closes_iff marker width _).mpr
    ⟨a, indent (line b), t ++ rest b, by omega, start, ?_, ?_⟩
  · unfold FenceEnd.ended
    have first : (t ++ rest b).dropWhile (· == marker) = t.dropWhile (· == marker) ++ rest b := by
      rw [dropWhile_append]
      split
      · rename_i none
        rw [isEmpty_iff.mp none, below _ (by simpa using Ne.symm lf)]; rfl
      · rfl
    rw [first, dropWhile_append_of_pos (by simpa [blank] using gap), below _ (by decide)]
    rcases rest_cases b with last | ⟨r, lf⟩
    · rw [last]; rfl
    · rw [lf]; rfl
  · conv => lhs; rw [← line_rest b, whole]
    simp

theorem fenceBody_open (lf : marker ≠ 10) (pos : 0 < width) {a b : Text} (start : FenceEnd.lineStart a = true)
    (still : FenceEnd.closes marker width (a ++ b) = false) :
    fenceBody (replicate width marker) b = (b, []) := by
  generalize size : b.length = n
  induction n using Nat.strongRecOn generalizing a b with
  | ind n ih =>
    have no : closing (replicate width marker) (line b) = false := by
      rw [Bool.eq_false_iff]
      intro h
      rw [closing_closes lf pos start h] at still
      contradiction
    rw [fenceBody, no]
    simp only [Bool.false_eq_true, ↓reduceIte]
    have parts := line_rest b
    by_cases last : rest b = []
    · rw [dite_eq_left last]
      rw [last, append_nil] at parts
      rw [parts]
    · rw [dite_eq_right last]
      obtain ⟨more, lf'⟩ := (rest_cases b).resolve_left last
      have next : rest b = 10 :: next b := by rw [Marked.next, lf']; rfl
      have inner := ih _ (by rw [← size]; exact next_length last) (a := a ++ line b ++ [10]) (b := Marked.next b)
        (by simp [FenceEnd.lineStart]) (by
          have whole : a ++ line b ++ [10] ++ Marked.next b = a ++ b := by
            conv => rhs; rw [← parts, next]
            simp
          rw [whole]; exact still) rfl
      rw [inner]
      dsimp only
      rw [← next, parts]

/-- A line with these units alone ends the fence. -/
theorem fenceBody_closed (lf : marker ≠ 10) (space : marker ≠ 32) (pos : 0 < width) {a b after : Text}
    (start : FenceEnd.lineStart a = true) (rows : Rows b) (still : FenceEnd.closes marker width (a ++ b) = false)
    (ends : after = [] ∨ ∃ x, after = 10 :: x) :
    fenceBody (replicate width marker) (b ++ (replicate width marker ++ after)) = (b, replicate width marker) := by
  have single : 10 ∉ replicate width marker := fun h => lf (mem_replicate.mp h).2.symm
  induction rows generalizing a with
  | nil =>
    have full : closing (replicate width marker) (replicate width marker) = true := by
      obtain ⟨k, rfl⟩ : ∃ k, width = k + 1 := ⟨width - 1, by omega⟩
      have same : (fun u => some u == some marker) = (· == marker) := by funext u; simp
      have none : (replicate (k + 1) marker).dropWhile (· == marker) = [] := dropWhile_all (by simp)
      unfold closing within
      rw [show indent (replicate (k + 1) marker) = 0 by simp [indent, replicate_succ, space], drop_zero,
        show (replicate (k + 1) marker).head? = some marker from rfl, same]
      dsimp only
      rw [none]
      simp [blank]
    have first : line (replicate width marker ++ after) = replicate width marker := by
      rcases ends with rfl | ⟨x, rfl⟩
      · rw [append_nil, line, takeWhile_all fun u h => ?_]
        rw [(mem_replicate.mp h).2]; simpa using lf
      · exact line_line single
    rw [nil_append, fenceBody, first, full]
    rfl
  | @cons l x one _ ih =>
    have no : closing (replicate width marker) l = false := by
      rw [Bool.eq_false_iff]
      intro h
      have := closing_closes (a := a) (b := l ++ 10 :: x) lf pos start (by rwa [line_line one])
      rw [this] at still; contradiction
    rw [append_assoc, cons_append, fenceBody, line_line one, rest_line one, no]
    simp only [Bool.false_eq_true, ↓reduceIte, next_line one]
    rw [dite_eq_right (by simp), ih (a := a ++ l ++ [10]) (by simp [FenceEnd.lineStart]) (by simpa using still)]

/-- What the fence rule finds below its opening line. -/
theorem fence_read {header src body last : Text} (opener : Whole.FenceOpener marker width header)
    (read : fenceBody (replicate width marker) src = (body, last)) :
    ∃ info, header = replicate width marker ++ info ++ [10] ∧
      fence (header ++ src) = some ⟨header ++ (body ++ last), replicate width marker, info,
        if body.isEmpty then none else if body.getLast? == some 10 then some body.dropLast else some body⟩ := by
  obtain ⟨kind, long, info, rfl, apart, single, free⟩ := opener
  refine ⟨info, rfl, ?_⟩
  obtain ⟨k, rfl⟩ : ∃ k, width = k + 3 := ⟨width - 3, by omega⟩
  have lf : marker ≠ 10 := by rintro rfl; revert kind; decide
  have space : marker ≠ 32 := by rintro rfl; revert kind; decide
  have one : 10 ∉ replicate (k + 3) marker ++ info := by
    simp only [mem_append, mem_replicate, not_or, single, not_false_eq_true, and_true]
    exact fun h => lf h.2.symm
  have whole : replicate (k + 3) marker ++ info ++ [10] ++ src =
      (replicate (k + 3) marker ++ info) ++ 10 :: src := by simp
  rw [whole]
  have lineIs := line_line (x := src) one
  have restIs := rest_line (x := src) one
  generalize eq : replicate (k + 3) marker ++ info ++ 10 :: src = s at lineIs restIs ⊢
  have pad : indent s = 0 := by
    rw [← eq]; simp [indent, replicate_succ, space]
  have run : (replicate (k + 3) marker ++ info).takeWhile (· == marker) = replicate (k + 3) marker := by
    rw [takeWhile_append_of_pos (by simp)]
    cases info with
    | nil => simp
    | cons u info =>
      have : u ≠ marker := by simpa using apart
      simp [this]
  have after : (replicate (k + 3) marker ++ info).dropWhile (· == marker) = info := by
    rw [dropWhile_append_of_pos (by simp)]
    cases info with
    | nil => rfl
    | cons u info =>
      have : u ≠ marker := by simpa using apart
      simp [this]
  have start : fenceStart 3 s = true := by
    unfold fenceStart within
    rw [pad]
    simp only [Nat.zero_le, decide_true, Bool.true_and, drop_zero, Bool.or_eq_true, Bool.and_eq_true,
      isPrefixOf_iff_prefix]
    have three : replicate 3 marker <+: s := by
      rw [← eq]
      exact ⟨replicate k marker ++ info ++ 10 :: src, by
        rw [Nat.add_comm k 3, ← replicate_append_replicate]; simp⟩
    rcases kind with rfl | rfl
    · refine .inr ⟨three, ?_⟩
      rw [lineIs, after]
      simpa using free rfl
    · exact .inl three
  have first : (replicate (k + 3) marker ++ info).head? = some marker := by simp [replicate_succ]
  have same : (fun u => some u == some marker) = (· == marker) := by funext u; simp
  unfold fence
  rw [start, pad, lineIs, restIs]
  simp only [↓reduceIte, drop_zero, first, same, run]
  rw [read]
  simp

/-- The code token with this opening line. -/
def codeToken (header raw text : Text) : Token :=
  .node raw (.code text (some (unescape (trimEnd spaceTab (trimStart spaceTab
    (((fence header).map (·.info)).getD [])))))) []

theorem parseOpen_text (header body : Text) : (Fence.parseOpen header body).text =
    if (body.getLast? == some 10 && !(body.dropLast.isEmpty || body.dropLast.getLast? == some 10)) = true
      then body.dropLast else body := rfl

/-- The fence is the first token, whatever the lexer reads below it. -/
theorem fence_step {unicode : Unicode} {lexer : Lexer} {context : Context} {last : Option Token}
    {header src body below : Text} (opener : Whole.FenceOpener marker width header)
    (read : fenceBody (replicate width marker) src = (body, below)) :
    step unicode lexer context last (header ++ src) = some (single (header ++ (body ++ below))
      (codeToken header (header ++ (body ++ below)) (Fence.parseOpen header body).text).info) := by
  obtain ⟨info, shape, found⟩ := fence_read opener read
  have lf : marker ≠ 10 := by rcases opener.1 with rfl | rfl <;> decide
  have space : marker ≠ 32 := by rcases opener.1 with rfl | rfl <;> decide
  have pos : 0 < width := by have := opener.2.1; omega
  obtain ⟨info', shape', alone⟩ := fence_read (src := []) opener (by
    rw [fenceBody, show closing (replicate width marker) (line []) = false by
      obtain ⟨k, rfl⟩ : ∃ k, width = k + 1 := ⟨width - 1, by omega⟩
      simp [closing, within, line, replicate_succ]])
  obtain rfl : info = info' := by simpa [shape] using shape'
  rw [append_nil] at alone
  have seen : blankUnit marker = false := by rcases opener.1 with rfl | rfl <;> decide
  obtain ⟨t, first⟩ : ∃ t, ∀ x, header ++ x = spaces 0 ++ marker :: (t ++ x) := by
    obtain ⟨k, rfl⟩ : ∃ k, width = k + 1 := ⟨width - 1, by omega⟩
    exact ⟨replicate k marker ++ info ++ [10], fun x => by simp [shape, spaces, replicate_succ]⟩
  have pad : fenceIndent (header ++ (body ++ below)) = 0 := by
    rw [first]; unfold fenceIndent; rw [indent_shown seen]; simp
  rw [step_iff]
  refine .inr ⟨by rw [first]; exact spaceStep_no seen, .inr ⟨by rw [first]; exact codeStep_no seen (by omega),
    .inl ?_⟩⟩
  unfold fenceStep
  rw [found, Option.map_some]
  unfold codeToken dedentFence
  rw [alone, parseOpen_text]
  simp only [pad, Token.info, Option.map_some, Option.getD_some, beq_self_eq_true, ↓reduceIte]
  congr 3
  by_cases none : body = []
  · subst none; rfl
  · obtain ⟨front, v, rfl⟩ := (eq_nil_or_concat body).resolve_left none
    rw [concat_eq_append, getLast?_append, dropLast_concat]
    by_cases lf : v = 10
    · subst lf
      cases h : front.isEmpty || front.getLast? == some 10 <;> simp [h]
    · simp [lf]

theorem fence_alone {context : Context} {unicode : Unicode} {links : Links} {header body : Text}
    (opener : Whole.FenceOpener marker width header) (still : FenceEnd.closes marker width body = false) :
    parse context unicode links (header ++ body) =
      [codeToken header (header ++ body) (Fence.parseOpen header body).text] ∧
    definitions context unicode (header ++ body) = [] := by
  have lf : marker ≠ 10 := by rcases opener.1 with rfl | rfl <;> decide
  have pos : 0 < width := by have := opener.2.1; omega
  have made := fence_step (unicode := unicode) (lexer := level unicode (header ++ body).length) (context := context)
    (last := none) opener (fenceBody_open (a := []) lf pos rfl still)
  rw [append_nil] at made
  have more : header ++ body ≠ [] := by
    obtain ⟨info, shape, _⟩ := opener.2.2
    rw [shape]; simp
  have all := blocks_single more made rfl
  refine ⟨?_, by rw [definitions, all]; rfl⟩
  rw [parse, all]
  rfl

end

end Incremental.Marked
