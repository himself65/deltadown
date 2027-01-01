import Incremental.DefinitionRun
import Incremental.Interrupt
import Incremental.LabelEnd
import Incremental.ListEdit
import Incremental.Rewind

/-!
# What a cut is

A cut splits the input into `before` and `tail`. It is safe if Marked reads
both parts like it reads them in the document, for every text that can still
stand after the cut. `Cut` says this as an equation about complete inputs, so
there is nothing to believe about a cut: it has to be proved. The two proofs here
are the start of the input and `advance`, which moves a cut to a later block.

The text after a cut can define links, and they change the text before it. So
the tokens before a cut are a function of the dictionary (`prior`). A label may
not start before the cut and end after it. `Local` is the reason why it does not.
-/
namespace Incremental.Cut
open List

abbrev Text := List UInt16

/-- No label ends here, so there is no definition. -/
def Quiet (src : Text) : Prop := ¬ [93, 58] <:+: src

instance (src : Text) : Decidable (Quiet src) := by unfold Quiet; infer_instance

/-- No label from before this text ends in it. The first bracket without a
backslash is an opening one, or it closes something that is no definition. -/
def fits : Text → Bool
  | [] => true
  | [_] => true
  | u :: v :: rest =>
    if u = 92 then fits rest
    else if u = 91 then true
    else if u = 93 then v != 58
    else fits (v :: rest)

/-- A bracket of any kind. -/
def bracketed (src : Text) : Bool := src.any fun u => u == 91 || u == 93

/-- The kinds of blocks that the rules of boundaries.ts tell apart. -/
inductive Kind where
  | list (ordered : Bool) | heading | hr | fence | code | table | paragraph | text | quote | other
  deriving DecidableEq

def blank (raw : Text) : Bool := raw.all BlockCuts.space

/-- No label is open at the end: there is no `[` after the last `]`. An escaped
`]` closes nothing. -/
def closed (before : Text) : Bool :=
  match before.reverse.dropWhile fun u => u != 91 && u != 93 with
  | [] => true
  | u :: rest => u == 93 && rest.head? != some 92

/-- Whether no label is open after `first`, if this was `isSealed` before it. -/
def sealing (isSealed : Bool) (first : Text) : Bool :=
  if bracketed first then closed first else isSealed

def Local (isSealed : Bool) (tail : Text) : Prop := isSealed = true ∨ fits tail = true

instance (isSealed : Bool) (tail : Text) : Decidable (Local isSealed tail) := by
  unfold Local; infer_instance

theorem quiet_fits (src : Text) (quiet : Quiet src) : fits src = true := by
  fun_induction fits src with
  | case1 | case2 => rfl
  | case3 v rest ih =>
    exact ih fun h => quiet (h.trans ((suffix_cons v rest).trans (suffix_cons 92 _)).isInfix)
  | case4 => rfl
  | case5 v rest _ _ =>
    simp only [bne_iff_ne, ne_eq]
    rintro rfl
    exact quiet (prefix_append [93, 58] rest).isInfix
  | case6 u v rest _ _ _ ih => exact ih fun h => quiet (h.trans (suffix_cons u _).isInfix)

/-- Less text can only leave the label open. -/
theorem fits_prefix {a b : Text} (h : fits (a ++ b) = true) : fits a = true := by
  fun_induction fits a with
  | case1 | case2 => rfl
  | case3 v rest ih => exact ih (by simpa [fits] using h)
  | case4 => rfl
  | case5 v rest => simpa [fits] using h
  | case6 u v rest no₁ no₂ no₃ ih => exact ih (by simpa [fits, no₁, no₂, no₃] using h)

/-- Text without a colon ends no label of a definition. -/
theorem fits_append {a b : Text} (h : fits a = true) (plain : 58 ∉ b) : fits (a ++ b) = true := by
  have alone {b : Text} (plain : 58 ∉ b) : fits b = true :=
    quiet_fits b fun found => plain (found.subset (by simp))
  fun_induction fits a with
  | case1 => exact alone plain
  | case2 u =>
    cases b with
    | nil => rfl
    | cons v b =>
      have tail := alone (b := b) fun m => plain (mem_cons_of_mem _ m)
      have all := alone plain
      have colon : v ≠ 58 := fun h => plain (h ▸ mem_cons_self)
      simp only [singleton_append]
      unfold fits
      split
      · exact tail
      · split
        · rfl
        · split
          · simpa using colon
          · exact all
  | case3 v rest ih => simpa [fits] using ih h
  | case4 => simp [fits]
  | case5 v rest => simpa [fits] using h
  | case6 u v rest no₁ no₂ no₃ ih => simpa [fits, no₁, no₂, no₃] using ih h

/-- The verdict about a text with an unescaped `]` does not need what follows. -/
private theorem fits_early (a b : Text) (last : a.getLast? ≠ some 92) (more : b ≠ [])
    (x y : Text) : fits (a ++ 93 :: b ++ x) = fits (a ++ 93 :: b ++ y) := by
  obtain ⟨c, b, rfl⟩ := exists_cons_of_ne_nil more
  match a with
  | [] => simp [fits]
  | [u] =>
    have h : u ≠ 92 := by simpa using last
    by_cases o : u = 91 <;> by_cases e : u = 93 <;> simp [fits, h, o, e]
  | u :: v :: a =>
    have one := fits_early (v :: a) (c :: b) (by simpa using last) more x y
    have two := fits_early a (c :: b) (by
      cases a with
      | nil => simp
      | cons => simpa using last) more x y
    simp only [cons_append, append_assoc] at one two ⊢
    unfold fits
    split
    · exact two
    · split
      · rfl
      · split
        · rfl
        · exact one

private theorem fits_join (first tail other : Text) (line : first = [] ∨ first.getLast? = some 10)
    (old : fits (first ++ tail) = true) (new : fits other = true) :
    fits (first ++ other) = true := by
  match first with
  | [] => exact new
  | [u] =>
    have h : u = 10 := by simpa using line
    subst h
    cases other <;> simp [fits, new]
  | u :: v :: first =>
    have next : (v :: first).getLast? = some 10 := by simpa using line
    have one := fits_join (v :: first) tail other (.inr next)
    have two := fits_join first tail other (by
      cases first with
      | nil => exact .inl rfl
      | cons => exact .inr (by simpa using line))
    simp only [cons_append] at old one ⊢
    unfold fits at old ⊢
    split
    · rename_i h; simp only [h, ↓reduceIte] at old; exact two old new
    · rename_i h
      simp only [h, ↓reduceIte] at old
      split
      · rfl
      · rename_i h
        simp only [h, ↓reduceIte] at old
        split
        · rename_i h; simpa only [h, ↓reduceIte] using old
        · rename_i h; simp only [h, ↓reduceIte] at old; exact one old new

private theorem dropWhile_nil {p : UInt16 → Bool} {l : Text} (h : l.dropWhile p = []) :
    ∀ u ∈ l, p u = true := by
  have := takeWhile_append_dropWhile (p := p) (l := l)
  rw [h, append_nil] at this
  rw [← this]
  exact fun u member => all_eq_true.mp all_takeWhile u member

private theorem dropWhile_nil_of {p : UInt16 → Bool} {l : Text} (h : ∀ u ∈ l, p u = true) :
    l.dropWhile p = [] := by
  induction l with
  | nil => rfl
  | cons u l ih => simp_all

theorem closed_split (first : Text) (has : bracketed first = true)
    (h : closed first = true) :
    ∃ a b, first = a ++ 93 :: b ∧ a.getLast? ≠ some 92 := by
  unfold closed at h
  split at h
  · rename_i none
    replace none := dropWhile_nil none
    obtain ⟨u, member, hit⟩ := any_eq_true.mp has
    have := none u (mem_reverse.mpr member)
    simp only [Bool.and_eq_true, bne_iff_ne, Bool.or_eq_true, beq_iff_eq] at this hit
    grind
  · rename_i u rest found
    simp only [Bool.and_eq_true, beq_iff_eq, bne_iff_ne] at h
    obtain ⟨rfl, slash⟩ := h
    have whole := takeWhile_append_dropWhile (p := fun u : UInt16 => u != 91 && u != 93)
      (l := first.reverse)
    rw [found] at whole
    have := congrArg reverse whole
    simp only [reverse_append, reverse_cons, reverse_reverse, append_assoc] at this
    exact ⟨rest.reverse, _, by simpa using this.symm, by simpa using slash⟩

/-- No label from before `first` reaches across the later cut either. -/
theorem local_join {isSealed : Bool} {first tail other : Text} (line : first.getLast? = some 10)
    (old : Local isSealed (first ++ tail)) (new : Local (sealing isSealed first) other) :
    Local isSealed (first ++ other) := by
  rcases old with old | old
  · exact .inl old
  rcases new with new | new
  · unfold sealing at new
    split at new
    · rename_i has
      obtain ⟨a, b, rfl, last⟩ := closed_split first has new
      have more : b ≠ [] := by
        rintro rfl
        simp at line
      exact .inr (fits_early a b last more other tail ▸ old)
    · exact .inl new
  · exact .inr (fits_join first tail other (.inr line) old new)

theorem local_closed {isSealed : Bool} {first other : Text}
    (new : Local (sealing isSealed first) other) :
    closed first = true ∨ fits other = true := by
  refine new.imp_left fun h => ?_
  unfold sealing at h
  split at h
  · exact h
  · rename_i none
    unfold closed
    rw [dropWhile_nil_of]
    intro u member
    simp only [bracketed, any_eq_true, not_exists, not_and] at none
    simpa [not_or] using none u (mem_reverse.mp member)

/-! ## Other text after a cut -/

def common : Text → Text → Text
  | u :: a, v :: b => if u = v then u :: common a b else []
  | _, _ => []

theorem common_append (first a b : Text) :
    common (first ++ a) (first ++ b) = first ++ common a b := by
  induction first with
  | nil => rfl
  | cons u first ih => simp [common, ih]

theorem common_prefix (a b : Text) : common a b <+: a := by
  induction a generalizing b with
  | nil => simp [common]
  | cons u a ih =>
    cases b with
    | nil => simp [common]
    | cons v b =>
      unfold common
      split
      · exact cons_prefix_cons.mpr ⟨rfl, ih b⟩
      · exact nil_prefix

theorem common_longer (tail chunk other : Text) :
    tail <+: other ∨ common (tail ++ chunk) other = common tail other := by
  induction tail generalizing other with
  | nil => exact .inl nil_prefix
  | cons u tail ih =>
    cases other with
    | nil => simp [common]
    | cons v other =>
      by_cases same : u = v
      · subst same
        rcases ih other with h | h
        · exact .inl (cons_prefix_cons.mpr ⟨rfl, h⟩)
        · exact .inr (by simp [common, h])
      · simp [common, same]

/-- With three texts, the shared start of two of them bounds the third pair. -/
private theorem common_three (old tail other : Text) :
    common old tail <+: common old other ∨ common old other = common tail other := by
  induction old generalizing tail other with
  | nil => exact .inl nil_prefix
  | cons a old ih =>
    match tail, other with
    | [], _ => exact .inl nil_prefix
    | _ :: _, [] => exact .inr rfl
    | b :: tail, c :: other =>
      simp only [common]
      by_cases same : a = b
      · subst same
        by_cases again : a = c
        · simp only [again, ↓reduceIte, cons_prefix_cons, true_and, cons.injEq]
          exact ih tail other
        · simp [again]
      · simp [same]

/-- A list label or a double asterisk, through the first letter or number. -/
def head (letter : Text → Bool) (text : Text) : Bool :=
  let h := ListEdit.read text
  ((h.raw == text && h.valid letter) || Rewind.strong letter text) &&
    !text.contains 10 && !text.contains 60

def listHead (letter : Text → Bool) (text : Text) : Bool :=
  (range (text.length + 1)).any fun n => head letter (text.take n)

variable {letter : Text → Bool}

theorem listHead_iff (text : Text) :
    listHead letter text = true ↔ ∃ w, w <+: text ∧ head letter w = true := by
  simp only [listHead, any_eq_true]
  constructor
  · rintro ⟨n, _, hit⟩
    exact ⟨text.take n, take_prefix n text, hit⟩
  · rintro ⟨w, pre, hit⟩
    refine ⟨w.length, mem_range.mpr (Nat.lt_succ_of_le pre.length_le), ?_⟩
    rwa [← prefix_iff_eq_take.mp pre]

private theorem listHead_longer {a b : Text} (pre : a <+: b) (h : listHead letter a = true) :
    listHead letter b = true := by
  rw [listHead_iff] at h ⊢
  obtain ⟨w, x, hit⟩ := h
  exact ⟨w, x.trans pre, hit⟩

/-- The head stands in the first line, before any tag. -/
private theorem listHead_line {a b : Text} (pre : a <+: b) (past : 1 ≤ a.count 10 ∨ 60 ∈ a)
    (h : listHead letter b = true) : listHead letter a = true := by
  rw [listHead_iff] at h ⊢
  obtain ⟨w, x, hit⟩ := h
  rcases prefix_or_prefix_of_prefix x pre with short | long
  · exact ⟨w, short, hit⟩
  · simp only [head, Bool.and_eq_true, Bool.not_eq_true', contains_eq_mem,
      decide_eq_false_iff_not] at hit
    rcases past with line | tag
    · exact (hit.1.2 (long.subset (count_pos_iff.mp line))).elim
    · exact (hit.2 (long.subset tag)).elim

private theorem listHead_filled {text : Text} (h : listHead letter text = true) : text ≠ [] := by
  rintro rfl
  revert h
  simp [listHead, head, ListEdit.read, ListEdit.Head.valid, ListEdit.validMarker, Rewind.strong]

/-- The rules of preservesCut for text that replaces the tail. It continues the
tail, or keeps its first two lines, or a blank line stands before the cut and the
new text cannot continue what is above it. One line can also change behind the
start of a tag. -/
def follows (letter : Text → Bool) (fixed tail other : Text) : Bool :=
  let c := common tail other
  tail.isPrefixOf other || 2 ≤ c.count 10 || (c.count 10 == 1 && tail.count 10 == 1) ||
  (tail.count 10 == 0 && c.contains 60) ||
  ([10, 10].isSuffixOf fixed && (other.head?.any (Rewind.simple fixed) || listHead letter c))

theorem follows_iff (fixed tail other : Text) :
    follows letter fixed tail other = true ↔
      tail <+: other ∨ 2 ≤ (common tail other).count 10 ∨
      ((common tail other).count 10 = 1 ∧ tail.count 10 = 1) ∨
      (tail.count 10 = 0 ∧ 60 ∈ common tail other) ∨
      ([10, 10] <:+ fixed ∧ ((∃ u, other.head? = some u ∧ Rewind.simple fixed u = true) ∨
        listHead letter (common tail other) = true)) := by
  simp [follows, or_assoc, Option.any_eq_true]

/-- This guarded replacement is an admissible edit of the existing cut.
A Unicode letter or number contains neither LF nor a tag opener. -/
theorem follows_strong {fixed tail input : Text} {valid list : Bool}
    (ok : Rewind.keepStrong letter valid list fixed tail input = true)
    (clean : ∀ w, letter w = true → 10 ∉ w ∧ 60 ∉ w) :
    follows letter fixed tail (input.drop fixed.length) = true := by
  obtain ⟨_, _, _, gap, hit, old, _, fresh⟩ := Rewind.strong_shared ok
  rw [follows_iff]
  refine .inr (.inr (.inr (.inr ⟨gap, .inr ?_⟩)))
  rw [listHead_iff]
  refine ⟨Rewind.strongHead tail, ?_, ?_⟩
  · have shared {h a b : Text} (x : h <+: a) (y : h <+: b) : h <+: common a b := by
      obtain ⟨_, rfl⟩ := x
      obtain ⟨_, rfl⟩ := y
      rw [common_append]
      exact prefix_append ..
    exact shared old fresh
  · have word := hit
    simp only [Rewind.strong, Bool.and_eq_true] at word
    have safe := clean _ word.2
    simp [head, hit]
    simpa [Rewind.strongHead] using safe

/-- A stream that was longer allows no more than a shorter one. -/
theorem follows_shorter (fixed tail chunk other : Text)
    (h : follows letter fixed (tail ++ chunk) other = true) :
    follows letter fixed tail other = true := by
  rw [follows_iff] at h ⊢
  rcases common_longer tail chunk other with short | same
  · exact .inl short
  · rw [same] at h
    have most := (common_prefix tail other).sublist.count_le (10 : UInt16)
    rcases h with h | h | ⟨one, h⟩ | ⟨none, h⟩ | h
    · exact .inl ((prefix_append tail chunk).trans h)
    · exact .inr (.inl h)
    · rw [count_append] at h
      exact .inr (.inr (.inl ⟨one, by omega⟩))
    · rw [count_append] at none
      exact .inr (.inr (.inr (.inl ⟨by omega, h⟩)))
    · exact .inr (.inr (.inr (.inr h)))

private theorem head_prefix {a b : Text} {u : UInt16} (pre : a <+: b) (h : a.head? = some u) :
    b.head? = some u := by
  obtain ⟨c, rfl⟩ := pre
  cases a <;> simp_all

private theorem common_right (a b : Text) : common a b <+: b := by
  induction a generalizing b with
  | nil => simp [common]
  | cons u a ih =>
    cases b with
    | nil => simp [common]
    | cons v b =>
      unfold common
      split
      · rename_i same; exact cons_prefix_cons.mpr ⟨same, ih b⟩
      · exact nil_prefix

private theorem common_self {a b : Text} (h : a <+: b) : common a b = a := by
  obtain ⟨c, rfl⟩ := h
  have := common_append a [] c
  simpa [common] using this

/-- The text after a cut can be replaced any number of times. -/
theorem follows_trans (fixed old tail other : Text)
    (one : follows letter fixed old tail = true) (two : follows letter fixed tail other = true) :
    follows letter fixed old other = true := by
  by_cases longer : old <+: tail
  · obtain ⟨chunk, rfl⟩ := longer
    exact follows_shorter fixed old chunk other two
  rw [follows_iff] at one two ⊢
  have a := (common_right old tail).sublist.count_le (10 : UInt16)
  have b := (common_prefix old other).sublist.count_le (10 : UInt16)
  -- A blank line and a plain first unit need no old text.
  by_cases plain : [10, 10] <:+ fixed ∧ ∃ u, other.head? = some u ∧ Rewind.simple fixed u = true
  · exact .inr (.inr (.inr (.inr ⟨plain.1, .inl plain.2⟩)))
  have same (seen : common tail other ≠ []) : other.head? = tail.head? := by
    obtain ⟨u, rest, eq⟩ := exists_cons_of_ne_nil seen
    have h : (common tail other).head? = some u := by simp [eq]
    rw [head_prefix (common_right tail other) h, head_prefix (common_prefix tail other) h]
  -- Then the new text shares its first unit with the text before.
  have shared : common tail other ≠ [] ∨ tail = [] := by
    rcases two with h | h | ⟨h, _⟩ | ⟨_, h⟩ | ⟨gap, h | h⟩
    · rw [common_self h]
      exact (Classical.em (tail = [])).symm
    · exact .inl fun e => by simp [e] at h
    · exact .inl fun e => by simp [e] at h
    · exact .inl fun e => by simp [e] at h
    · exact (plain ⟨gap, h⟩).elim
    · exact .inl (listHead_filled h)
  rcases one with h | h | ⟨h, single⟩ | ⟨none, h⟩ | ⟨gap, ⟨u, h, unit⟩ | h⟩
  · exact (longer h).elim
  · rcases common_three old tail other with long | eq
    · exact .inr (.inl (Nat.le_trans h (long.sublist.count_le 10)))
    · rw [eq]
      rcases two with t | t | ⟨_, t⟩ | ⟨t, _⟩ | ⟨gap, t | t⟩
      · rw [common_self t]; exact .inr (.inl (Nat.le_trans h a))
      · exact .inr (.inl t)
      · omega
      · omega
      · exact (plain ⟨gap, t⟩).elim
      · exact .inr (.inr (.inr (.inr ⟨gap, .inr t⟩)))
  · rcases common_three old tail other with long | eq
    · have := long.sublist.count_le (10 : UInt16)
      exact .inr (.inr (.inl ⟨by omega, single⟩))
    · rcases two with t | t | ⟨t, _⟩ | ⟨t, _⟩ | ⟨gap, t | t⟩
      · rw [eq, common_self t] at b ⊢
        exact .inr (.inr (.inl ⟨by omega, single⟩))
      · exact .inr (.inl (eq ▸ t))
      · exact .inr (.inr (.inl ⟨eq ▸ t, single⟩))
      · omega
      · exact (plain ⟨gap, t⟩).elim
      · exact .inr (.inr (.inr (.inr ⟨gap, .inr (eq ▸ t)⟩)))
  · rcases common_three old tail other with long | eq
    · exact .inr (.inr (.inr (.inl ⟨none, long.subset h⟩)))
    · rcases two with t | t | ⟨t, _⟩ | ⟨_, t⟩ | ⟨gap, t | t⟩
      · rw [eq, common_self t]
        exact .inr (.inr (.inr (.inl ⟨none, (common_right old tail).subset h⟩)))
      · rw [eq] at b; omega
      · rw [eq] at b; omega
      · exact .inr (.inr (.inr (.inl ⟨none, eq ▸ t⟩)))
      · exact (plain ⟨gap, t⟩).elim
      · exact .inr (.inr (.inr (.inr ⟨gap, .inr (eq ▸ t)⟩)))
  · rcases shared with seen | rfl
    · exact (plain ⟨gap, u, (same seen).trans h, unit⟩).elim
    · simp at h
  · rcases common_three old tail other with long | eq
    · exact .inr (.inr (.inr (.inr ⟨gap, .inr (listHead_longer long h)⟩)))
    · have part : listHead letter (common tail other) = true ∨
          (1 ≤ (common tail other).count 10 ∨ 60 ∈ common tail other) ∨
          common old tail <+: common tail other := by
        rcases two with t | t | ⟨t, _⟩ | ⟨_, t⟩ | ⟨gap, t | t⟩
        · rw [common_self t]; exact .inr (.inr (common_right old tail))
        · exact .inr (.inl (.inl (by omega)))
        · exact .inr (.inl (.inl (by omega)))
        · exact .inr (.inl (.inr t))
        · exact (plain ⟨gap, t⟩).elim
        · exact .inl t
      refine .inr (.inr (.inr (.inr ⟨gap, .inr (eq ▸ ?_)⟩)))
      rcases part with t | t | t
      · exact t
      · rcases prefix_or_prefix_of_prefix (common_prefix tail other) (common_right old tail) with
          short | long
        · exact listHead_line short t h
        · exact listHead_longer long h
      · exact listHead_longer t h

/-- Text that can follow a later cut can follow the one before it as well. -/
theorem follows_join (fixed first tail other : Text) (line : first.getLast? = some 10)
    (h : follows letter first tail other = true) :
    follows letter fixed (first ++ tail) (first ++ other) = true := by
  have one : 1 ≤ first.count 10 :=
    count_pos_iff.mpr (mem_of_getLast? line)
  rw [follows_iff] at h ⊢
  simp only [common_append, count_append]
  have less := (common_prefix tail other).sublist.count_le (10 : UInt16)
  rcases h with h | h | ⟨h, _⟩ | ⟨h, _⟩ | ⟨gap, _⟩
  · exact .inl ((prefix_append_right_inj first).mpr h)
  · exact .inr (.inl (by omega))
  · exact .inr (.inl (by omega))
  · by_cases more : 2 ≤ first.count 10
    · exact .inr (.inl (by omega))
    · exact .inr (.inr (.inl ⟨by omega, by omega⟩))
  · have two : 2 ≤ first.count 10 := by simpa using gap.sublist.count_le 10
    exact .inr (.inl (by omega))

/-- The blank line before a cut is in the last blocks, not only in the document. -/
theorem follows_first (before first tail other : Text) (long : 2 ≤ first.length)
    (h : follows letter (before ++ first) tail other = true) :
    follows letter first tail other = true := by
  rw [follows_iff] at h ⊢
  have simple (u : UInt16) (h : Rewind.simple (before ++ first) u = true) :
      Rewind.simple first u = true := by
    simp only [Rewind.simple, contains_eq_mem, mem_append] at h ⊢
    grind
  exact h.imp_right (Or.imp_right (Or.imp_right (Or.imp_right fun ⟨gap, b⟩ =>
    ⟨suffix_of_suffix_length_le gap (suffix_append before first) long,
      b.imp_left fun ⟨u, x, y⟩ => ⟨u, x, simple u y⟩⟩)))

section
variable {Token : Type} (kind : Token → Kind) (raw : Token → Text) (leaks : Token → Bool)

def raws (tokens : List Token) : Text := (tokens.map raw).flatten

/-- White space after a list still belongs to the question whether it goes on. -/
def inList (tokens : List Token) : Bool :=
  (tokens.reverse.find? fun t => !blank (raw t)).any fun t => match kind t with
    | .list _ => true
    | _ => false

/-- A block of whole lines that no later text can change. -/
def solid (t : Token) : Bool :=
  (raw t).getLast? == some 10 && match kind t with
    | .hr | .fence => true
    | .heading => BlockCuts.atx (raw t)
    | _ => false

/-- The rules for a blank line and for a finished line in splitAt. -/
def ends (tokens : List Token) (tail : Text) : Bool :=
  !tokens.any leaks &&
  (tokens.getLast?.any (solid kind raw) || decide ([10, 10] <:+ raws raw tokens)) &&
  if inList kind raw tokens then BlockCuts.afterList tail else !BlockCuts.boundary tail

/-- The tokens from the last block up. Gaps below it do not count. -/
def upwards (tokens : List Token) : List Token :=
  tokens.reverse.dropWhile fun t => blank (raw t) && kind t == .other

/-- The last block, for the rules about an interruption. -/
def above (tokens : List Token) : Interrupt.Above :=
  match upwards kind raw tokens with
  | [] => .other
  | t :: _ => if blank (raw t) then .other else match kind t with
    | .list _ => .list
    | .heading => .heading
    | .hr => .hr
    | .fence | .code => .code
    | .table => .table
    | .paragraph => .paragraph
    | .text => .text
    | .quote | .other => .other

/-- No prose and no quote stands above the last block. -/
def alone (tokens : List Token) : Bool :=
  ((upwards kind raw tokens).drop 1).all fun t =>
    kind t != .paragraph && kind t != .text && kind t != .quote

/-- A list item with visible text. The rule for bullets excludes rules and emphasis. -/
def itemText (ordered : Bool) (tail : Text) : Bool :=
  let line := tail.dropWhile (· == 32)
  let body := if ordered then line.dropWhile BlockCuts.digit else line
  let digits := line.length - body.length
  (tail.takeWhile (· == 32)).length ≤ 3 && (!ordered || (1 ≤ digits && digits ≤ 9)) &&
  match body with
  | p :: 32 :: rest => (if ordered then BlockCuts.stop p else BlockCuts.bullet p) &&
      match rest.dropWhile (· == 32) with
      | u :: _ => !BlockCuts.space u && (ordered || !([42, 95, 45] : Text).contains u)
      | [] => false
  | _ => false

/-- A list of the other kind follows, at most after a gap. -/
def otherList (tokens : List Token) (next : Option Kind) (tail : Text) : Bool :=
  match tokens, next with
  | first :: gap, some (.list ordered) => kind first == .list (!ordered) &&
      (raws raw tokens).getLast? == some 10 && itemText ordered tail &&
      match gap with
      | [] => true
      | [t] => kind t == .other && !(raw t).isEmpty && (raw t).all fun u => u == 32 || u == 10
      | _ => false
  | _, _ => false

/-- The next block ends the one above it, whatever follows. -/
def stops (tokens : List Token) (next : Option Kind) (tail : Text) : Bool :=
  !tokens.any leaks &&
  (Interrupt.accept (above kind raw tokens) (alone kind raw tokens) (next == some .table)
      (raws raw tokens) tail ||
    otherList kind raw tokens next tail)

variable (defines : Token → Bool) (fenced : Token → Nat)

/-- A destination with a word behind it is no definition. -/
def dead (after : Text) : Bool :=
  let text := (after.take 128).dropWhile (· == 32)
  let rest := text.dropWhile fun u => !BlockCuts.space u
  text.head?.any (fun u => u != 60 && !BlockCuts.space u) && rest.head? == some 32 &&
    (rest.dropWhile (· == 32)).head?.any fun u => (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)

/-- A label of this text can end at this `]:`. It starts at a bracket before it. -/
def marks (src : Text) (i : Nat) : Bool :=
  src[i]? == some 93 && src[i + 1]? == some 58 && !dead (src.drop (i + 2)) &&
    (src.take i).contains 91 && LabelEnd.endsLabel (src.take i)

/-- The next text cannot become the title of a definition that ends here. -/
def untitled (raw next : Text) : Bool :=
  raw.getLast? == some 10 &&
    (!next.head?.any ([32, 9, 34, 39, 40] : Text).contains || Checkpoint.indented next)

/-- A definition whose parts cannot change. -/
def fixed (raw : Text) : Bool :=
  !raw.contains 92 && (!raw.contains 60 || raw.filter (fun u => u == 60 || u == 62) == [60, 62])

/-- The loop of canResume: each `]:` is part of a finished definition or of code,
or no label can end there. `left` is the text before the tokens. -/
def settled (left : Text) : List Token → Text → Bool
  | [], _ => true
  | t :: tokens, tail =>
    let next := raws raw tokens ++ tail
    let isLocal := CodeLabels.check ⟨false, false⟩ (raw t)
    let code := kind t == .fence || kind t == .code
    let list := match kind t with
      | .list _ => fenced t == (MarkerOwnership.positions (raw t)).length
      | _ => false
    (decide (Quiet (raw t)) || (isLocal && (code || list)) ||
      (if defines t then fixed (raw t) && ([10, 10].isPrefixOf next || untitled (raw t) next)
       else (List.range (raw t).length).all fun i =>
        !marks (left ++ raw t ++ next) (left.length + i))) &&
    settled (left ++ raw t) tokens tail

/-- The rule of definitionRun: complete definitions before another label. -/
def run (tokens : List Token) (tail : Text) : Bool :=
  tokens.all defines && (raws raw tokens).getLast? == some 10 &&
    (tail.head? == some 91 || Checkpoint.indented tail)

/-- The token leaves no anchor open. In code and in HTML there are no links, and no other token
without a bracket has one. If a token has both an anchor and a bracket, a link could take in the
end of the anchor. -/
def linkable (t : Token) : Bool :=
  !leaks t && ([.fence, .code, .other].contains (kind t) || !(raw t).contains 91 || Checkpoint.safe (raw t))

/-- All rules for a cut after these tokens. -/
def splits (tokens : List Token) (next : Option Kind) (tail : Text) : Bool :=
  let first := raws raw tokens
  first.getLast? == some 10 && 2 ≤ first.length && settled kind raw defines fenced [] tokens tail &&
    (ends kind raw leaks tokens tail || stops kind raw leaks tokens next tail || run raw defines tokens tail)
end

/-- Marked, seen from outside. `defs` is the dictionary of a complete input and
`parse` gives its tokens for a known dictionary. -/
structure Reader (Token Links : Type) where
  parse : Links → Text → List Token
  defs : Text → Links
  empty : Links
  /-- The first definition of a label counts. -/
  merge : Links → Links → Links
  kind : Token → Kind
  raw : Token → Text
  /-- An anchor in the token can still be open at its end. It changes later links. -/
  leaks : Token → Bool
  /-- The token is a definition. -/
  defines : Token → Bool
  /-- How many `]:` stand in the bodies of fences inside a list. -/
  fenced : Token → Nat
  /-- The text is one letter or number. -/
  letter : Text → Bool
  /-- A definition needs a `]:`. -/
  quiet : ∀ src, Quiet src → defs src = empty
  merge_empty : ∀ a, merge a empty = a
  empty_merge : ∀ a, merge empty a = a
  merge_assoc : ∀ a b c, merge (merge a b) c = merge a (merge b c)
  /-- If the first tokens of an input end like this, they stay the same before every
  other text that can follow, as long as no label reaches across. -/
  keep : ∀ links tokens rest tail other,
    parse links (raws raw tokens ++ tail) = tokens ++ rest →
    splits kind raw leaks defines fenced tokens (rest.head?.map kind) tail = true →
    follows letter (raws raw tokens) tail other = true →
    closed (raws raw tokens) = true ∨ fits other = true →
    parse links (raws raw tokens ++ other) = tokens ++ parse links other ∧
      defs (raws raw tokens ++ other) = merge (defs (raws raw tokens)) (defs other)
  /-- This holds for every dictionary if no link can take in the end of an anchor. -/
  join : ∀ links tokens rest tail other,
    parse links (raws raw tokens ++ tail) = tokens ++ rest →
    splits kind raw leaks defines fenced tokens (rest.head?.map kind) tail = true →
    follows letter (raws raw tokens) tail other = true →
    closed (raws raw tokens) = true ∨ fits other = true →
    tokens.all (linkable kind raw leaks) = true →
    ∀ l, parse l (raws raw tokens ++ other) = parse l (raws raw tokens) ++ parse l other ∧
      (parse l (raws raw tokens)).all (linkable kind raw leaks) = true

variable {Token Links : Type} (r : Reader Token Links)

/-- A fresh parse: the tokens and the dictionary. -/
def Reader.lex (src : Text) : List Token × Links := (r.parse (r.defs src) src, r.defs src)

/-- Whatever follows, the two parts can be read alone. `prior` are the tokens before
the cut and `own` are their definitions. `known` are the dictionaries for which
this holds: all, or only the current one if there are anchors. -/
def Cut (known : Links → Prop) (isSealed : Bool) (before tail : Text)
    (prior : Links → List Token) (own : Links) : Prop :=
  ∀ other, follows r.letter before tail other = true → Local isSealed other →
    (∀ l, known l → r.parse l (before ++ other) = prior l ++ r.parse l other) ∧
    r.defs (before ++ other) = r.merge own (r.defs other)

theorem start (known : Links → Prop) (tail : Text) :
    Cut r known true [] tail (fun _ => []) r.empty :=
  fun _ _ _ => ⟨fun _ _ => rfl, (r.empty_merge _).symm⟩

variable {r} {known : Links → Prop} {isSealed : Bool} {before tail : Text}
  {prior : Links → List Token} {own : Links}

theorem extend (cut : Cut r known isSealed before tail prior own) (chunk : Text) :
    Cut r known isSealed before (tail ++ chunk) prior own :=
  fun other h => cut other (follows_shorter _ _ chunk other h)

theorem follows_self (letter : Text → Bool) (fixed tail : Text) :
    follows letter fixed tail tail = true := by
  simp [follows]

/-- The same cut before other text. -/
theorem swap (cut : Cut r known isSealed before tail prior own) (other : Text)
    (h : tail <+: other) : Cut r known isSealed before other prior own := by
  obtain ⟨chunk, rfl⟩ := h
  exact extend cut chunk

/-- Reading only the tail gives the tokens of the whole input. -/
theorem read (cut : Cut r known isSealed before tail prior own) (free : Local isSealed tail)
    (all : known (r.merge own (r.defs tail))) :
    let links := r.merge own (r.defs tail)
    r.lex (before ++ tail) = (prior links ++ r.parse links tail, links) := by
  obtain ⟨tokens, same⟩ := cut tail (follows_self _ _ _) free
  simp only [Reader.lex, same, tokens _ all]

/-- The cut moves behind some of the tokens that the tail shows. Afterwards it holds
for all dictionaries if the tokens are `linkable`, and else for the current one. -/
theorem advance {links : Links} {first rest : List Token}
    (cut : Cut r known isSealed before (raws r.raw first ++ tail) prior own)
    (free : Local isSealed (raws r.raw first ++ tail)) (now : known links)
    (shown : r.parse links (raws r.raw first ++ tail) = first ++ rest)
    (stop : splits r.kind r.raw r.leaks r.defines r.fenced first (rest.head?.map r.kind) tail = true)
    (next : Local (sealing isSealed (raws r.raw first)) tail) :
    let own' := r.merge own (r.defs (raws r.raw first))
    let isSealed' := sealing isSealed (raws r.raw first)
    Cut r (· = links) isSealed' (before ++ raws r.raw first) tail
      (fun _ => prior links ++ first) own' ∧
    (first.all (linkable r.kind r.raw r.leaks) = true →
      Cut r known isSealed' (before ++ raws r.raw first) tail
        (fun l => prior l ++ r.parse l (raws r.raw first)) own' ∧
      r.parse links (raws r.raw first) = first ∧
      ∀ l, (r.parse l (raws r.raw first)).all (linkable r.kind r.raw r.leaks) = true) ∧
    rest = r.parse links tail := by
  have shape := stop
  simp only [splits, Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at shape
  obtain ⟨⟨⟨line, long⟩, _⟩, _⟩ := shape
  have parts (other : Text) (h : follows r.letter (before ++ raws r.raw first) tail other = true)
      (lbl : Local (sealing isSealed (raws r.raw first)) other) :=
    And.intro (r.keep links first rest tail other shown stop (follows_first _ _ _ _ long h)
      (local_closed lbl))
      (cut (raws r.raw first ++ other)
        (follows_join _ _ _ _ line (follows_first _ _ _ _ long h)) (local_join line free lbl))
  have alone := (r.keep links first rest tail tail shown stop (follows_self _ _ _)
    (local_closed next)).1
  refine ⟨fun other h lbl => ?_, fun safe => ⟨fun other h lbl => ?_, ?_, fun l => ?_⟩, ?_⟩
  · obtain ⟨⟨here, same⟩, whole, all⟩ := parts other h lbl
    rw [append_assoc, all, same, r.merge_assoc]
    refine ⟨?_, rfl⟩
    rintro l rfl
    rw [whole l now, here, append_assoc]
  · obtain ⟨⟨_, same⟩, whole, all⟩ := parts other h lbl
    rw [append_assoc, all, same, r.merge_assoc]
    refine ⟨fun l ok => ?_, rfl⟩
    rw [whole l ok, (r.join links first rest tail other shown stop (follows_first _ _ _ _ long h)
      (local_closed lbl) safe l).1, append_assoc]
  · have both := r.join links first rest tail tail shown stop (follows_self _ _ _)
      (local_closed next) safe links
    exact append_cancel_right (both.1.symm.trans alone)
  · exact (r.join links first rest tail tail shown stop (follows_self _ _ _)
      (local_closed next) safe l).2
  · exact append_cancel_left (shown.symm.trans alone)

/-- What the text after the cut says about a label that is open before it. -/
inductive Label where
  /-- It has no bracket. -/
  | silent
  /-- It has none, and ends with a backslash. -/
  | escaped
  /-- Its first bracket is the last unit, and it is a closing one. A colon can follow. -/
  | closing
  /-- Its first bracket is an opening one, or no colon follows it. -/
  | free
  /-- Its first bracket is the end of a definition. -/
  | taken
  deriving DecidableEq

def Label.read : Label → UInt16 → Label
  | .silent, u => if u = 92 then .escaped else if u = 91 then .free else if u = 93 then .closing else .silent
  | .escaped, _ => .silent
  | .closing, u => if u = 58 then .taken else .free
  | label, _ => label

/-- So a stream does not read the old text again. -/
theorem fits_read (tail : Text) : fits tail = decide (tail.foldl Label.read .silent ≠ .taken) := by
  have free (text : Text) : text.foldl Label.read .free = .free := by
    induction text with
    | nil => rfl
    | cons u text ih => exact ih
  have taken (text : Text) : text.foldl Label.read .taken = .taken := by
    induction text with
    | nil => rfl
    | cons u text ih => exact ih
  fun_induction fits tail with
  | case1 => rfl
  | case2 u =>
    simp only [foldl_cons, foldl_nil, Label.read]
    split
    · rfl
    · split
      · rfl
      · split <;> rfl
  | case3 v rest ih => exact ih
  | case4 v rest =>
    change true = decide (rest.foldl Label.read .free ≠ .taken)
    rw [free]; rfl
  | case5 v rest no₁ no₂ =>
    change _ = decide (rest.foldl Label.read (if v = 58 then .taken else .free) ≠ .taken)
    by_cases colon : v = 58
    · rw [colon, ite_eq_left rfl, taken]; rfl
    · rw [ite_eq_right colon, free]; simpa using colon
  | case6 u v rest no₁ no₂ no₃ ih =>
    rw [foldl_cons, Label.read, ite_eq_right no₁, ite_eq_right no₂, ite_eq_right no₃]
    exact ih

/-- What a stream remembers about labels. -/
structure Labels where
  label : Label
  isSealed : Bool

def Labels.next (s : Labels) (chunk : Text) : Labels := ⟨chunk.foldl Label.read s.label, s.isSealed⟩

def Labels.first (isSealed : Bool) (tail : Text) : Labels := ⟨tail.foldl Label.read .silent, isSealed⟩

/-- One of the two reasons why no label reaches across the cut. -/
def Labels.clear (s : Labels) : Bool := s.label ≠ .taken || s.isSealed

def Labels.Valid (s : Labels) (tail : Text) : Prop := s.label = tail.foldl Label.read .silent

theorem Labels.first_valid (isSealed : Bool) (tail : Text) : (Labels.first isSealed tail).Valid tail := rfl

theorem Labels.next_valid {s : Labels} {tail : Text} (valid : s.Valid tail) (chunk : Text) :
    (s.next chunk).Valid (tail ++ chunk) := by
  simp only [Labels.Valid, Labels.next, foldl_append]
  rw [valid]

theorem Labels.free {s : Labels} {tail : Text} (valid : s.Valid tail) (clear : s.clear = true) :
    Local s.isSealed tail := by
  simp only [Labels.clear, Bool.or_eq_true] at clear
  rw [Labels.Valid] at valid
  rw [Local, fits_read, ← valid]
  exact clear.symm

end Incremental.Cut
