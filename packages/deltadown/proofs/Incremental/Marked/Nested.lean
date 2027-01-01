import Incremental.Marked.Beside
import Incremental.Marked.Inner
import Incremental.Marked.Point

/-!
# What a container asks the lexer

A list or a quote only gives texts from inside of it to the lexer of the next level. So two
lexers that agree about these texts make the same token.
-/
namespace Incremental.Marked
open List
open Cut (Quiet raws)

/-- Both lexers read this text in the same way. -/
structure Alike (L L' : Lexer) (text : Text) : Prop where
  run : ∀ context tokens, L.run context tokens text = L'.run context tokens text
  list : ∀ context last, L.list context last text = L'.list context last text
  quote : ∀ context, L.quote context text = L'.quote context text

/-- They agree about all texts from inside of this one. -/
def Agree (L L' : Lexer) (src : Text) : Prop := ∀ text, Less src text → Alike L L' text

theorem Agree.part {L L' : Lexer} {src s : Text} (h : Agree L L' src) (sub : Inner src s) : Agree L L' s :=
  fun text less => h text (sub.less less)

/-! ## Lists -/

theorem trimEnd_inner (p : UInt16 → Bool) (s : Text) : Inner s (trimEnd p s) := by
  obtain ⟨b, split, _⟩ := trimEnd_split p s
  exact .part ⟨[], b, by simpa using split.symm⟩

theorem trimStart_inner (p : UInt16 → Bool) (s : Text) : Inner s (trimStart p s) :=
  .part (dropWhile_suffix _).isInfix

theorem drop_inner (k : Nat) (s : Text) : Inner s (s.drop k) := .part (drop_suffix _ _).isInfix

/-- The loop only asks whether the last paragraph of the text so far is open. -/
theorem next_same {shape : Shape} {opens opens' : Option (Nat → Int) → Text → Bool} (ahead : Nat)
    {s : Loop} (l : Text) (h : ∀ column, opens column (trimEnd blankUnit s.contents) =
      opens' column (trimEnd blankUnit s.contents)) :
    Loop.next shape opens ahead s l = Loop.next shape opens' ahead s l := by
  unfold Loop.next
  dsimp only
  simp only [h]

theorem keep_inner (shape : Shape) (s : Loop) (scan : Scan) (indented row : Bool) (l : Text) :
    Inner l (shape.keep s scan indented row l).1 := by
  have flat := (expandIndent_fade 0 l).inner
  have pad {n : Nat} {t : Text} (h : Inner l t) : Inner l (spaces n ++ t) := h.trans (.pad blank_spaces _)
  unfold Shape.keep
  dsimp only
  split
  · exact trimStart_inner _ _
  · split
    · exact pad (flat.trans (drop_inner _ _))
    · dsimp only
      split
      · exact pad flat
      · split
        · exact pad (trimStart_inner _ _)
        · exact .refl _

theorem next_less {shape : Shape} {opens : Option (Nat → Int) → Text → Bool} {ahead : Nat} {s : Loop}
    {done : Text} (l : Text) (less : Less done s.contents) :
    Less (done ++ 10 :: l) (Loop.next shape opens ahead s l).1.contents := by
  have same : Less (done ++ 10 :: l) s.contents := (Inner.part infix_append_left).less less
  have flat := (expandIndent_fade 0 l).inner
  unfold Loop.next
  dsimp only
  repeat' split
  all_goals first
    | exact same
    | exact less.lines (flat.trans (drop_inner _ _))
    | exact less.lines (keep_inner _ _ _ _ _ _)

theorem scan_same {shape : Shape} {opens opens' : Option (Nat → Int) → Text → Bool} {ahead : Nat}
    {src : Text} (same : ∀ text, Less src text → ∀ column, opens column text = opens' column text)
    (s : Loop) (done more : Text) (inside : done <+: src) (whole : more ≠ [] → src = done ++ 10 :: more)
    (less : Less done s.contents) :
    scanLines (Loop.next shape opens ahead) s more = scanLines (Loop.next shape opens' ahead) s more ∧
      Less src (scanLines (Loop.next shape opens ahead) s more).1.contents := by
  generalize size : more.length = n
  induction n using Nat.strongRecOn generalizing s done more with
  | ind n ih =>
    have here : Less src s.contents := (Inner.part inside.isInfix).less less
    have step := next_same (shape := shape) ahead (s := s) (line more)
      fun column => same _ (here.trans (trimEnd_inner _ _)) column
    rw [scanLines, scanLines, ← step]
    by_cases none : more = []
    · simp only [none, ↓reduceIte]
      exact ⟨trivial, here⟩
    · simp only [none, ↓reduceIte]
      have whole := whole none
      have split := line_rest more
      have next := next_less (shape := shape) (opens := opens) (ahead := ahead) (line more) less
      have inside' : done ++ 10 :: line more <+: src := ⟨rest more, by rw [whole]; simp [split]⟩
      generalize Loop.next shape opens ahead s (line more) = out at next ⊢
      obtain ⟨t, go⟩ := out
      dsimp only at next ⊢
      split
      · rename_i going
        simp only [Bool.and_eq_true, decide_eq_true_eq] at going
        have lf := next_eq going.2
        refine ih _ (by have := next_length going.2; omega) t (done ++ 10 :: line more) (Marked.next more)
          inside' (fun _ => ?_) next rfl
        rw [whole, append_assoc, cons_append, ← lf, split]
      · exact ⟨rfl, (Inner.part inside'.isInfix).less next⟩

theorem openItem_less {context : Context} {parent : Int} {l : Text}
    (mark : bullet (l.drop (indent l)) ≠ 0) : Less l (openItem context parent l).2.contents := by
  obtain ⟨u, first, seen⟩ := bullet_visible mark
  unfold openItem
  dsimp only
  generalize size : indent l + bullet (l.drop (indent l)) = marker
  have member : u ∈ l.take marker := by
    have at' : l[indent l]? = some u := by rw [← first, head?_drop]
    obtain ⟨short, hit⟩ := List.getElem?_eq_some_iff.mp at'
    exact mem_take_iff_getElem.mpr ⟨indent l, by omega, hit⟩
  have part {t : Text} (h : Inner (l.drop marker) t) : Less l t := by
    have := h.marker member seen
    rwa [take_append_drop] at this
  have first := (expandIndent_fade (parent + marker).toNat (l.drop marker)).inner
  have cut {k : Nat} := part (first.trans (drop_inner k _))
  have none : Less l [] := part ⟨Nat.zero_le _, fun _ => by decide⟩
  repeat' split
  all_goals first
    | exact none
    | exact cut
    | exact cut.trans (expandMarkerTabs_fade _ _ _).inner

section
variable {L L' : Lexer} {context : Context} {src : Text}

theorem readItem_same (agree : Agree L L' src) (mark : bullet ((line src).drop (indent (line src))) ≠ 0) :
    readItem L context src = readItem L' context src ∧ Less src (readItem L context src).1.text := by
  have less := openItem_less (context := context) (parent := context.columnAt src.length) mark
  have inside : line src <+: src := line_prefix src
  unfold readItem
  generalize openItem context (context.columnAt src.length) (line src) = open' at less ⊢
  obtain ⟨shape, start⟩ := open'
  dsimp only at less ⊢
  have scan := scan_same (shape := shape) (ahead := context.ahead) (src := src)
    (opens := fun column text => endsInParagraph false
      (L.run { context with top := false, column, ahead := context.ahead + 1 } [] text).1)
    (opens' := fun column text => endsInParagraph false
      (L'.run { context with top := false, column, ahead := context.ahead + 1 } [] text).1)
    (fun text less column => by rw [(agree text less).run]) start (line src) (next src) inside
    (fun more => by
      have : rest src ≠ [] := fun none => more (by rw [next, none]; rfl)
      rw [← next_eq this, line_rest]) less
  split
  · exact ⟨rfl, (Inner.part inside.isInfix).less less⟩
  · rw [← scan.1]
    exact ⟨rfl, scan.2⟩

theorem itemStart_bullet {mark : Option UInt16} (h : itemStart mark src = true) :
    bullet ((line src).drop (indent (line src))) ≠ 0 := by
  simp only [itemStart, Bool.and_eq_true] at h
  have start := h.1.1
  rw [← listStart_self] at start
  simp only [listStart, within, Bool.and_eq_true, bne_iff_ne] at start
  exact start.2.1

theorem readItems_same (mark : Option UInt16) (agree : Agree L L' src) :
    readItems L context mark src = readItems L' context mark src ∧
      ∀ item ∈ (readItems L context mark src).1, Less src item.text := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing src with
  | ind n ih =>
    rw [readItems, readItems]
    by_cases some : src ≠ [] ∧ itemStart mark src = true
    · simp only [some, ne_eq, not_false_eq_true, and_self, ↓reduceDIte]
      obtain ⟨same, less⟩ := readItem_same (context := context) agree (itemStart_bullet some.2)
      rw [← same]
      have short := readItem_length L context some.1
      obtain ⟨c, split, _⟩ := readItem_past L context src
      have sub : Inner src (readItem L context src).2 := by
        conv => lhs; rw [split]
        exact .part infix_append_right
      obtain ⟨more, all⟩ := ih _ (by omega) (agree.part sub) rfl
      rw [← more]
      refine ⟨rfl, fun item member => ?_⟩
      rcases mem_cons.mp member with rfl | member
      · exact less
      · exact sub.less (all item member)
    · simp [some]

theorem listToken_same (agree : Agree L L' src) (last : Option Token) :
    listToken L context last src = listToken L' context last src := by
  obtain ⟨same, less⟩ := readItems_same (context := context) (markOf src) agree
  unfold listToken
  rw [← same]
  generalize readItems L context (markOf src) src = out at less
  obtain ⟨items, after⟩ := out
  dsimp only at less ⊢
  split
  · rfl
  · split
    · rfl
    · rename_i final found
      have parts : ∀ item ∈ items.dropLast ++ [{ final with
          raw := trimEnd blankUnit final.raw, text := trimEnd blankUnit final.text }],
          Alike L L' item.text := by
        intro item member
        rcases mem_append.mp member with member | member
        · exact agree _ (less item (dropLast_subset _ member))
        · obtain rfl := mem_singleton.mp member
          exact agree _ ((less final (mem_of_getLast? found)).trans (trimEnd_inner _ _))
      have results := map_congr_left (f := fun item : Item =>
        let column := item.columns.map fun rows => item.shape.columns rows item.text.length
        let (tokens, defs) := L.run { context with top := false, column } [] item.text
        (if item.raw.contains 9
          then restoreTabs (lines item.raw) item.shape.width item.text 0 tokens else tokens, defs))
        (g := fun item : Item =>
        let column := item.columns.map fun rows => item.shape.columns rows item.text.length
        let (tokens, defs) := L'.run { context with top := false, column } [] item.text
        (if item.raw.contains 9
          then restoreTabs (lines item.raw) item.shape.width item.text 0 tokens else tokens, defs))
        fun item member => congrArg (fun out : List Token × Links => (if item.raw.contains 9
          then restoreTabs (lines item.raw) item.shape.width item.text 0 out.1 else out.1, out.2))
          ((parts item member).run _ [])
      rw [results]

end

/-! ## Rows -/

/-- Each of these rows comes from one of the lines. -/
inductive Rowwise : List Text → List Text → Prop
  | nil : Rowwise [] []
  | cons {l r : Text} {source rows : List Text} (one : Inner l r) (more : Rowwise source rows) :
      Rowwise (l :: source) (r :: rows)

/-- The visible units of some lines. -/
def weights (rows : List Text) : Nat := (rows.map weight).sum

@[simp] theorem weights_nil : weights [] = 0 := rfl

@[simp] theorem weights_cons (l : Text) (rows : List Text) : weights (l :: rows) = weight l + weights rows := by
  simp [weights]

@[simp] theorem weights_append (a b : List Text) : weights (a ++ b) = weights a + weights b := by
  simp [weights]

theorem weights_take (rows : List Text) {m n : Nat} (h : m ≤ n) : weights (rows.take m) ≤ weights (rows.take n) := by
  have split : rows.take n = rows.take m ++ (rows.take n).drop m := by
    conv => lhs; rw [← take_append_drop m (rows.take n), take_take, Nat.min_eq_left h]
  rw [split, weights_append]; omega

theorem weight_unlines (rows : List Text) : weight (unlines rows) = weights rows := by
  induction rows with
  | nil => rfl
  | cons l rows ih =>
    by_cases more : rows = []
    · subst more; simp [unlines]
    · rw [unlines_cons l more, weight_append, weight_lf, ih, weights_cons]

theorem quiet_unlines {rows : List Text} (h : ∀ l ∈ rows, Quiet l) : Quiet (unlines rows) := by
  induction rows with
  | nil => exact quiet_nil
  | cons l rows ih =>
    have rest := ih fun l member => h l (mem_cons_of_mem _ member)
    by_cases more : rows = []
    · subst more; simpa [unlines] using h l (by simp)
    · rw [unlines_cons l more]; exact quiet_lf (h l (by simp)) rest

theorem quiet_lines {rows : List Text} (h : Quiet (unlines rows)) : ∀ l ∈ rows, Quiet l := by
  induction rows with
  | nil => simp
  | cons l rows ih =>
    intro r member
    by_cases more : rows = []
    · subst more
      obtain rfl := mem_singleton.mp member
      simpa [unlines] using h
    · rw [unlines_cons l more] at h
      rcases mem_cons.mp member with rfl | member
      · exact quiet_sub h infix_append_left
      · exact ih (quiet_sub h ((suffix_cons 10 _).isInfix.trans infix_append_right)) r member

section
variable {source rows : List Text}

theorem Rowwise.refl (rows : List Text) : Rowwise rows rows := by
  induction rows with
  | nil => exact .nil
  | cons l rows ih => exact .cons (.refl l) ih

theorem Rowwise.weights (h : Rowwise source rows) : weights rows ≤ weights source := by
  induction h with
  | nil => exact Nat.le_refl _
  | cons one _ ih => have := one.1; simp only [weights_cons]; omega

theorem Rowwise.quiet (h : Rowwise source rows) (clean : ∀ l ∈ source, Quiet l) : ∀ r ∈ rows, Quiet r := by
  induction h with
  | nil => simp
  | @cons l r source rows one _ ih =>
    intro t member
    rcases mem_cons.mp member with rfl | member
    · exact one.2 (clean l (by simp))
    · exact ih (fun l m => clean l (mem_cons_of_mem _ m)) t member

theorem Rowwise.length (h : Rowwise source rows) : rows.length = source.length := by
  induction h with
  | nil => rfl
  | cons _ _ ih => simp [ih]

theorem Rowwise.take (h : Rowwise source rows) (k : Nat) : Rowwise (source.take k) (rows.take k) := by
  induction h generalizing k with
  | nil => simpa using Rowwise.nil
  | cons one _ ih =>
    cases k with
    | zero => exact .nil
    | succ k => exact .cons one (ih k)

end

/-! ## Quotes -/

theorem quiet_clean {a b : Text} (clean : 93 ∉ a) (quiet : Quiet b) : Quiet (a ++ b) :=
  quiet_join (fun found => clean (found.subset (by simp))) quiet (.inl fun last => clean (mem_of_getLast? last))

/-- What `expandBlockquoteTabs` knows about the start of a line: each marker in the new start
is a marker in the line. -/
structure Starts (l : Text) (i depth start : Nat) (marked : Text) : Prop where
  order : start ≤ i
  clean : 93 ∉ marked
  light : weight marked ≤ weight (l.take start)

theorem quotePrefix_starts (fence : Text) (fenceDepth : Nat) (l : Text) (n i column content depth start : Nat)
    (marked : Text) (h : Starts l i depth start marked) :
    let out := quotePrefix fence fenceDepth l n i column content depth start marked
    Starts l out.1 out.2.2.2.1 out.2.2.2.2.1 out.2.2.2.2.2 := by
  induction n generalizing i column content depth start marked with
  | zero => exact ⟨h.order, h.clean, h.light⟩
  | succ n ih =>
    unfold quotePrefix
    split
    · exact ⟨h.order, h.clean, h.light⟩
    · split
      · exact ⟨h.order, h.clean, h.light⟩
      · rename_i u here
        split
        · exact ih _ _ _ _ _ _ ⟨by have := h.order; omega, h.clean, h.light⟩
        · split
          · rename_i mark
            simp only [Bool.and_eq_true, beq_iff_eq] at mark
            obtain ⟨rfl, _⟩ := mark
            refine ih _ _ _ _ _ _ ⟨Nat.le_refl _, ?_, ?_⟩
            · simp only [spaces, mem_append, mem_replicate, mem_singleton]
              rintro ((no | ⟨_, no⟩) | no)
              · exact h.clean no
              · contradiction
              · contradiction
            · obtain ⟨short, hit⟩ := List.getElem?_eq_some_iff.mp here
              have more : l.take (i + 1) = l.take i ++ [62] := by rw [take_succ_eq_append_getElem short, hit]
              have := h.light
              have : weight (l.take start) ≤ weight (l.take i) := weight_sub (take_sublist_take_left h.order)
              rw [more]
              simp only [weight_append, weight_blank blank_spaces]
              omega
          · exact ⟨h.order, h.clean, h.light⟩

theorem Starts.inner {l marked : Text} {i depth start k pad : Nat} (h : Starts l i depth start marked)
    (le : start ≤ k) : Inner l (marked ++ spaces pad ++ l.drop k) := by
  refine ⟨?_, fun q => quiet_clean ?_ (quiet_sub q (drop_suffix _ _).isInfix)⟩
  · have one := h.light
    have two : weight (l.drop k) ≤ weight (l.drop start) := by
      have : l.drop k = (l.drop start).drop (k - start) := by rw [drop_drop]; congr 1; omega
      rw [this]; exact weight_sub (drop_sublist _ _)
    have whole := congrArg weight (take_append_drop start l)
    simp only [weight_append] at whole ⊢
    rw [weight_blank blank_spaces]
    omega
  · simp only [spaces, mem_append, mem_replicate]
    rintro (no | ⟨_, no⟩)
    · exact h.clean no
    · contradiction

theorem expandQuoteTabs_rowwise (fence : Text) (fenceDepth : Nat) (rows : List Text) :
    Rowwise rows (expandQuoteTabs fence fenceDepth rows) := by
  induction rows generalizing fence fenceDepth with
  | nil => exact .nil
  | cons l rows ih =>
    unfold expandQuoteTabs
    have starts := quotePrefix_starts fence fenceDepth l l.length 0 0 0 0 0 []
      ⟨Nat.le_refl _, by simp, by simp⟩
    generalize quotePrefix fence fenceDepth l l.length 0 0 0 0 0 [] = out at starts
    obtain ⟨i, column, content, depth, start, marked⟩ := out
    dsimp only at starts ⊢
    have expanded : Inner l (if (depth == 0) = true then l
        else marked ++ spaces (column - marked.length) ++ l.drop i) := by
      split
      · exact .refl _
      · exact starts.inner starts.order
    generalize (if (depth == 0) = true then l
      else marked ++ spaces (column - marked.length) ++ l.drop i) = row at expanded ⊢
    generalize (if (depth != fenceDepth) = true then [] else fence) = fence'
    split
    · split
      · refine .cons ?_ (ih _ _)
        split
        · exact starts.inner (Nat.le_succ _)
        · have := starts.inner (k := start) (pad := 0) (Nat.le_refl _)
          simpa [spaces] using this
      · exact .cons expanded (ih _ _)
    · split
      · exact .refl _
      · exact .cons expanded (ih _ _)

/-- The line of a marker with at most three spaces before it. -/
theorem quoteStart_lead {l : Text} : quoteStart 3 l = true ↔ ∃ n t, n ≤ 3 ∧ l = spaces n ++ 62 :: t := by
  constructor
  · intro h
    simp only [quoteStart, within, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at h
    obtain ⟨near, first⟩ := h
    have pad : l.takeWhile (· == 32) = replicate (indent l) 32 :=
      eq_replicate_iff.mpr ⟨rfl, fun v m => by simpa using all_eq_true.mp all_takeWhile v m⟩
    have whole := drop_prefix (takeWhile_prefix (l := l) (· == 32))
    obtain ⟨t, rest⟩ := head?_eq_some_iff.mp first
    exact ⟨indent l, t, near, by rw [← rest, spaces, ← pad]; exact whole.symm⟩
  · rintro ⟨n, t, near, rfl⟩
    have lead : Lead n 62 (spaces n ++ 62 :: t) := ⟨near, ⟨t, rfl⟩, by decide⟩
    obtain ⟨_, rest⟩ := lead.pad.2
    rw [quoteStart, lead.within near, rest]
    rfl

theorem quotePrefix_grows (fence : Text) (fenceDepth : Nat) (l : Text) (n i column content depth start : Nat)
    (marked : Text) :
    let out := quotePrefix fence fenceDepth l n i column content depth start marked
    marked <+: out.2.2.2.2.2 ∧ depth ≤ out.2.2.2.1 := by
  induction n generalizing i column content depth start marked with
  | zero => exact ⟨prefix_rfl, Nat.le_refl _⟩
  | succ n ih =>
    have mark (content : Nat) :
        let out := quotePrefix fence fenceDepth l n (i + 1) (column + 1) content (depth + 1) (i + 1)
          (marked ++ spaces (column - marked.length) ++ [62])
        marked <+: out.2.2.2.2.2 ∧ depth ≤ out.2.2.2.1 := by
      obtain ⟨pre, more⟩ := ih (i + 1) (column + 1) content (depth + 1) (i + 1)
        (marked ++ spaces (column - marked.length) ++ [62])
      refine ⟨IsPrefix.trans ?_ pre, by omega⟩
      rw [append_assoc]; exact prefix_append _ _
    unfold quotePrefix
    split
    · exact ⟨prefix_rfl, Nat.le_refl _⟩
    · split
      · exact ⟨prefix_rfl, Nat.le_refl _⟩
      · split
        · exact ih ..
        · split
          · exact mark _
          · exact ⟨prefix_rfl, Nat.le_refl _⟩

/-- The first marker stays where it is. -/
theorem quotePrefix_first {n : Nat} {t : Text} (near : n ≤ 3) :
    let l := spaces n ++ 62 :: t
    let out := quotePrefix [] 0 l l.length 0 0 0 0 0 []
    spaces n ++ [62] <+: out.2.2.2.2.2 ∧ 0 < out.2.2.2.1 := by
  have skip (l : Text) (pad : ∀ i, i < n → l[i]? = some 32) (fuel i : Nat) (le : i ≤ n) :
      quotePrefix [] 0 l (fuel + (n - i)) i i 0 0 0 [] = quotePrefix [] 0 l fuel n n 0 0 0 [] := by
    generalize size : n - i = k
    induction k generalizing i with
    | zero => obtain rfl : i = n := by omega
              rfl
    | succ k ih =>
      have := ih (i + 1) (by omega) (by omega)
      rw [← this, show fuel + (k + 1) = (fuel + k) + 1 by omega]
      conv => lhs; unfold quotePrefix
      rw [pad i (by omega)]
      simp [show ¬ 4 ≤ i by omega, show spaceTab 32 = true by decide]
  have size : (spaces n).length = n := length_replicate
  have pad : ∀ i, i < n → (spaces n ++ 62 :: t)[i]? = some 32 := fun i short => by
    rw [getElem?_append_left (by omega)]; simp [spaces, short]
  have mark : (spaces n ++ 62 :: t)[n]? = some 62 := by
    rw [getElem?_append_right (by omega), size, Nat.sub_self]; rfl
  dsimp only
  have fuel : (spaces n ++ 62 :: t).length = (t.length + 1) + (n - 0) := by simp [size]; omega
  rw [fuel, skip _ pad _ 0 (Nat.zero_le _)]
  unfold quotePrefix
  rw [mark]
  simp only [show ¬ 0 + 4 ≤ n by omega, ↓reduceIte, show spaceTab 62 = false by decide, Bool.false_eq_true,
    isEmpty_nil, Bool.true_or, Bool.and_true, beq_self_eq_true, length_nil, Nat.sub_zero, nil_append]
  obtain ⟨pre, more⟩ := quotePrefix_grows [] 0 (spaces n ++ 62 :: t) t.length (n + 1) (n + 1)
    (n + 1 + if (spaces n ++ 62 :: t)[n + 1]?.any spaceTab = true then 1 else 0) (0 + 1) (n + 1)
    (spaces n ++ [62])
  exact ⟨pre, by omega⟩

theorem expandQuoteTabs_first {l : Text} (rows : List Text) (quote : quoteStart 3 l = true) :
    ∃ r more, expandQuoteTabs [] 0 (l :: rows) = r :: more ∧ quoteStart 3 r = true := by
  obtain ⟨n, t, near, rfl⟩ := quoteStart_lead.mp quote
  obtain ⟨pre, deep⟩ := quotePrefix_first (t := t) near
  unfold expandQuoteTabs
  generalize quotePrefix [] 0 (spaces n ++ 62 :: t) (spaces n ++ 62 :: t).length 0 0 0 0 0 [] = out at pre deep
  obtain ⟨i, column, content, depth, start, marked⟩ := out
  dsimp only at pre deep ⊢
  have some : (depth == 0) = false := by simpa using Nat.ne_of_gt deep
  have other : (depth != 0) = true := by simpa using Nat.ne_of_gt deep
  simp only [some, other, Bool.false_eq_true, ↓reduceIte, isEmpty_nil, Bool.not_true]
  split
  · exact ⟨_, _, rfl, quote⟩
  · refine ⟨_, _, rfl, quoteStart_lead.mpr ?_⟩
    obtain ⟨m, rfl⟩ := pre
    exact ⟨n, _, near, by simp only [append_assoc, cons_append, nil_append]; rfl⟩

theorem strip_inner (q : QuoteInput) (s : Quote) (isFirst : Bool) (offset : Nat) (l : Text) :
    Inner l (q.strip s isFirst offset l).1 ∧
      (quoteStart 3 l = true → Less l (q.strip s isFirst offset l).1) := by
  by_cases quote : quoteStart 3 l = true
  · suffices less : Less l (q.strip s isFirst offset l).1 from ⟨less.inner, fun _ => less⟩
    obtain ⟨n, t, near, rfl⟩ := quoteStart_lead.mp quote
    have place : (spaces n ++ 62 :: t).idxOf 62 = n := by
      have size : (spaces n).length = n := length_replicate
      rw [idxOf_append, ite_eq_right (by simp [spaces]), size]; simp
    have body : (spaces n ++ 62 :: t).drop (n + 1) = t := by
      have : spaces n ++ 62 :: t = (spaces n ++ [62]) ++ t := by simp
      rw [this, drop_left' (by simp [spaces])]
    have less {r : Text} (h : Inner t r) : Less (spaces n ++ 62 :: t) r := by
      have := h.marker (m := spaces n ++ [62]) (u := 62) (by simp) (by decide)
      simpa using this
    unfold QuoteInput.strip
    simp only [quote, ↓reduceIte, place, body]
    have row (column : Nat) (c : Bool) : Inner t (if c = true then expandIndent column t else t) := by
      split
      · exact (expandIndent_fade _ _).inner
      · exact .refl _
    split
    · exact less ((row _ _).trans (drop_inner _ _))
    · exact less (row _ _)
  · refine ⟨?_, fun h => absurd h quote⟩
    unfold QuoteInput.strip
    simp only [quote, Bool.false_eq_true, ↓reduceIte]
    split
    · exact (trimStart_inner _ _).trans (.pad blank_spaces _)
    · split
      · exact trimStart_inner _ _
      · exact .refl _

theorem stripAll_rowwise (q : QuoteInput) (isFirst : Bool) {source rows : List Text} (h : Rowwise source rows)
    (offset : Nat) (s : Quote) : Rowwise source (q.stripAll isFirst source rows offset s).1 := by
  induction h generalizing isFirst offset s with
  | nil => exact .nil
  | cons one _ ih => exact .cons (one.trans (strip_inner ..).1) (ih _ _ _)

/-- The first marker makes the text lighter. -/
theorem stripAll_light (q : QuoteInput) (isFirst : Bool) {l r : Text} {source rows : List Text}
    (h : Rowwise (l :: source) (r :: rows)) (quote : quoteStart 3 r = true) (offset : Nat) (s : Quote) :
    weights (q.stripAll isFirst (l :: source) (r :: rows) offset s).1 < weights (l :: source) := by
  cases h with
  | cons one more =>
    have first := (one.less ((strip_inner q s isFirst offset r).2 quote)).1
    have rest := fun offset s => (stripAll_rowwise q false more offset s).weights
    have rest := rest (offset + l.length + 1) { s with
      inside := s.inside + (q.strip s isFirst offset r).1.length + 1
      columns := match (q.strip s isFirst offset r).2 with
        | some column => (s.inside, column) :: s.columns
        | none => s.columns }
    simp only [weights_cons]
    have same : (q.stripAll isFirst (l :: source) (r :: rows) offset s).1 =
        (q.strip s isFirst offset r).1 :: (q.stripAll false source rows (offset + l.length + 1) { s with
          inside := s.inside + (q.strip s isFirst offset r).1.length + 1
          columns := match (q.strip s isFirst offset r).2 with
            | some column => (s.inside, column) :: s.columns
            | none => s.columns }).1 := rfl
    rw [same, weights_cons]
    omega

/-! ## The loop of a quote -/

/-- Space tokens only hold white space. -/
def Pale (t : Token) : Prop := t.info = .space → ∀ u ∈ t.raw, blankUnit u = true

/-- What a quote needs to know about the tokens of the lexer inside. -/
structure Good (L : Lexer) : Prop where
  light : ∀ context tokens text, weight (raws Token.raw (L.run context tokens text).1) ≤
    weight (raws Token.raw tokens) + weight text
  quiet : ∀ context tokens text, (∀ t ∈ tokens, Quiet t.raw) → Quiet text →
    ∀ t ∈ (L.run context tokens text).1, Quiet t.raw
  pale : ∀ context tokens text, (∀ t ∈ tokens, Pale t) → ∀ t ∈ (L.run context tokens text).1, Pale t
  list : ∀ context last text t defs, L.list context last text = some (t, defs) →
    t.raw <+: text ∧ Pale t
  quote : ∀ context text t defs, L.quote context text = some (t, defs) → t.raw <+: text ∧ Pale t

/-- What the loop knows between two chunks. -/
structure Fits (q : QuoteInput) (s : Quote) : Prop where
  first : s.start = 0 → s.tokens = [] ∧ s.replay = none
  light : 0 < s.start →
    weight (raws Token.raw s.tokens) + weight (rawOf s.replay) < weights (q.lines.take s.start)
  quiet : (∀ l ∈ q.lines, Quiet l) → (∀ t ∈ s.tokens, Quiet t.raw) ∧ Quiet (rawOf s.replay)
  pale : ∀ t ∈ s.tokens, Pale t
  gap : ∀ u ∈ s.trailing, blankUnit u = true

/-- The part of a replayed token that is new lies in the lines that it has read. -/
theorem weight_rows {tail : Text} {rows : List Text} (pre : tail <+: 10 :: unlines rows) :
    weight tail ≤ weights (rows.take (tail.count 10)) := by
  induction rows generalizing tail with
  | nil =>
    have : weight tail ≤ weight [10] := weight_sub (by simpa [unlines] using pre.sublist)
    simpa using this
  | cons l rows ih =>
    cases tail with
    | nil => simp
    | cons u tail =>
      obtain ⟨rfl, inside⟩ := cons_prefix_cons.mp pre
      have some : ∃ k, (10 :: tail).count 10 = k + 1 ∧ k = tail.count 10 := ⟨_, by simp, rfl⟩
      obtain ⟨k, count, eq⟩ := some
      rw [count, take_succ_cons, weights_cons, weight_lf]
      by_cases more : rows = []
      · subst more
        have : weight tail ≤ weight l := weight_sub (by simpa [unlines] using inside.sublist)
        omega
      · rw [unlines_cons l more] at inside
        rcases prefix_or_prefix_of_prefix inside (prefix_append l _) with short | ⟨tail', rfl⟩
        · have := weight_sub short.sublist; omega
        · have := ih ((prefix_append_right_inj l).mp inside)
          have : weights (rows.take (tail'.count 10)) ≤ weights (rows.take k) :=
            weights_take _ (by rw [eq, count_append]; omega)
          rw [weight_append]; omega

theorem raws_split {front : List Token} {t : Token} (last : front.getLast? = some t) :
    weight (raws Token.raw front.dropLast) + weight t.raw = weight (raws Token.raw front) := by
  obtain ⟨ts, rfl⟩ := getLast?_eq_some_iff.mp last
  rw [dropLast_concat, raws_append, weight_append]
  simp [raws]

def Token.isList (t : Token) : Bool := match t.info with | .list .. => true | _ => false

/-- The step after the lexer has read a list or a quote again, with more lines. -/
def QuoteInput.again (q : QuoteInput) (s : Quote) (old : Token) (source rows : List Text)
    (result : Option (Token × Links)) : Quote × Bool :=
  let before := old.raw ++ s.trailing
  let whole := before ++ 10 :: unlines rows
  match result with
  | none => (s, false)
  | some (t, defs) =>
    let count := (t.raw.drop before.length).count 10
    let count := if !old.isList && whole.drop t.raw.length == [10] then rows.length else count
    let used := source.take count
    let parts := match old.isList, old.info, t.info with
      | false, .quote inner, .quote fresh =>
        let last := s.text.getLast?.getD []
        s.text.dropLast ++ [last.take (last.length - s.trailing.length - inner.length) ++ fresh]
      | _, _, _ => s.text ++ (used.zip rows).map fun (l, row) => if quoteStart 3 l then row else l
    let s := { s with
      tokens := s.tokens ++ [t], defs := s.defs ++ defs, text := parts, replay := none
      start := s.start + used.length
      offset := s.offset + (used.map (·.length + 1)).sum }
    (s, s.start < q.lines.length && (q.lines[s.start]?).any (quoteStart 3))

/-- The step after the lexer has read a chunk. -/
def QuoteInput.after (q : QuoteInput) (s : Quote) (size offset : Nat) (rows : List Text)
    (out : List Token × Links) : Quote × Bool :=
  let s := { s with
    tokens := out.1, defs := s.defs ++ out.2, text := s.text ++ [unlines rows]
    start := s.start + size, offset }
  let gap := (out.1.reverse.takeWhile fun t => t.info == .space).reverse
  let s := { s with trailing := (gap.map Token.raw).flatten }
  if q.lines.length ≤ s.start then (s, false)
  else
    let front := out.1.take (out.1.length - gap.length)
    match front.getLast? with
    | none => (s, true)
    | some t => match t.info with
      | .code .. | .heading .. | .hr | .html .. | .table _ => (s, false)
      | .list .. => if endsInParagraph false t.children then ({ s with tokens := front.dropLast, replay := some t }, true)
          else (s, false)
      | .quote _ => ({ s with tokens := front.dropLast, replay := some t }, true)
      | _ => (s, true)

theorem quoteStep_eq (q : QuoteInput) (L : Lexer) (s : Quote) : q.step L s =
    let own := q.lines.drop s.start
    let size := if s.replay.isSome then own.length else chunkSize own
    let source := own.take size
    let given := if q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote
      then expandQuoteTabs [] 0 source else source
    let (rows, offset, s) := q.stripAll true source given s.offset s
    let context := { q.context with inQuote := true, column := q.column s }
    match s.replay with
    | some old =>
      let whole := old.raw ++ s.trailing ++ 10 :: unlines rows
      q.again s old source rows
        (if old.isList then L.list context s.tokens.getLast? whole else L.quote context whole)
    | none => q.after s size offset rows (L.run { context with top := true } s.tokens (unlines rows)) := rfl

section
variable {q : QuoteInput} {s : Quote}

theorem after_fits {size offset : Nat} {rows : List Text} {out : List Token × Links}
    (noReplay : s.replay = none) (pos : 0 < s.start + size)
    (light : weight (raws Token.raw out.1) < weights (q.lines.take (s.start + size)))
    (quiet : (∀ l ∈ q.lines, Quiet l) → ∀ t ∈ out.1, Quiet t.raw) (pale : ∀ t ∈ out.1, Pale t) :
    Fits q (q.after s size offset rows out).1 := by
  obtain ⟨tokens, defs⟩ := out
  dsimp only at light quiet pale
  have gap : ∀ u ∈ (((tokens.reverse.takeWhile fun t => t.info == .space).reverse).map Token.raw).flatten,
      blankUnit u = true := by
    intro u member
    obtain ⟨raw, inside, here⟩ := mem_flatten.mp member
    obtain ⟨t, isGap, rfl⟩ := mem_map.mp inside
    have isGap := mem_reverse.mp isGap
    exact pale t (mem_reverse.mp ((takeWhile_sublist _).subset isGap))
      (by simpa using all_eq_true.mp all_takeWhile t isGap) u here
  have whole : Fits q { s with
      tokens, defs := s.defs ++ defs, text := s.text ++ [unlines rows], start := s.start + size, offset
      trailing := (((tokens.reverse.takeWhile fun t => t.info == .space).reverse).map Token.raw).flatten } := by
    refine ⟨fun start => by dsimp only at start; omega, fun _ => ?_, fun h => ⟨quiet h, ?_⟩, pale, gap⟩
    · simp only [noReplay, rawOf, Option.elim, weight_nil, Nat.add_zero]; exact light
    · simp only [noReplay, rawOf, Option.elim]; exact quiet_nil
  have part (k : Nat) (t : Token) (last : (tokens.take k).getLast? = some t) : Fits q { s with
      tokens := (tokens.take k).dropLast
      replay := some t
      defs := s.defs ++ defs, text := s.text ++ [unlines rows], start := s.start + size, offset
      trailing := (((tokens.reverse.takeWhile fun t => t.info == .space).reverse).map Token.raw).flatten } := by
    refine ⟨fun start => by dsimp only at start; omega, fun _ => ?_, fun h => ⟨fun u member => ?_, ?_⟩,
      fun u member => pale u (take_subset _ _ (dropLast_subset _ member)), gap⟩
    · have := raws_split last
      have : weight (raws Token.raw (tokens.take k)) ≤ weight (raws Token.raw tokens) := by
        conv => rhs; rw [← take_append_drop k tokens, raws_append, weight_append]
        omega
      simp only [rawOf, Option.elim]
      omega
    · exact quiet h u (take_subset _ _ (dropLast_subset _ member))
    · exact quiet h t (take_subset _ _ (mem_of_getLast? last))
  unfold QuoteInput.after
  dsimp only
  split
  · exact whole
  · split
    · exact whole
    · rename_i t last
      repeat' split
      all_goals first
        | exact whole
        | exact part _ t last

theorem again_fits {old : Token} {source rows : List Text} {result : Option (Token × Links)} (fits : Fits q s)
    (here : s.replay = some old) (inside : source <+: q.lines.drop s.start) (rowwise : Rowwise source rows)
    (clean : (∀ l ∈ q.lines, Quiet l) → Quiet (unlines rows))
    (good : ∀ t defs, result = some (t, defs) →
      t.raw <+: old.raw ++ s.trailing ++ 10 :: unlines rows ∧ Pale t) :
    Fits q (q.again s old source rows result).1 := by
  have start : 0 < s.start := by
    rcases Nat.eq_zero_or_pos s.start with none | pos
    · rw [(fits.first none).2] at here; contradiction
    · exact pos
  have light := fits.light start
  have quiet := fits.quiet
  rw [here] at light quiet
  simp only [rawOf, Option.elim] at light quiet
  have gap := weight_blank fits.gap
  cases result with
  | none => exact fits
  | some out =>
    obtain ⟨t, defs⟩ := out
    obtain ⟨pre, pale⟩ := good t defs rfl
    have rowsLight (k : Nat) (most : (t.raw.drop (old.raw ++ s.trailing).length).count 10 ≤ k ∨ k = rows.length) :
        weight t.raw ≤ weight old.raw + weights (source.take k) := by
      have bound := (rowwise.take k).weights
      rcases prefix_or_prefix_of_prefix pre (prefix_append (old.raw ++ s.trailing) _) with short | ⟨tail, eq⟩
      · have := weight_sub short.sublist
        rw [weight_append] at this; omega
      · rw [← eq, drop_left] at most
        rw [← eq] at pre ⊢
        have new := weight_rows ((prefix_append_right_inj _).mp pre)
        have : weights (rows.take (tail.count 10)) ≤ weights (rows.take k) := by
          rcases most with le | rfl
          · exact weights_take _ le
          · rw [take_length]
            conv => rhs; rw [← take_append_drop (tail.count 10) rows, weights_append]
            omega
        simp only [weight_append] at this ⊢
        omega
    have next (k : Nat) (most : (t.raw.drop (old.raw ++ s.trailing).length).count 10 ≤ k ∨ k = rows.length)
        (text : List Text) (offset : Nat) : Fits q { s with
          tokens := s.tokens ++ [t], defs := s.defs ++ defs, text, replay := none
          start := s.start + (source.take k).length, offset } := by
      have used := (take_prefix k source).trans inside
      refine ⟨fun none => by dsimp only at none; omega, fun _ => ?_, fun h => ⟨fun u member => ?_, quiet_nil⟩,
        fun u member => ?_, fits.gap⟩
      · dsimp only
        have := rowsLight k most
        rw [take_add, ← prefix_iff_eq_take.mp used, weights_append, raws_append, weight_append]
        have one : raws Token.raw [t] = t.raw := by simp [raws]
        simp only [one, rawOf, Option.elim, weight_nil]
        omega
      · rcases mem_append.mp member with member | member
        · exact (quiet h).1 u member
        · obtain rfl := mem_singleton.mp member
          refine quiet_sub (quiet_lf (quiet_join (quiet h).2 (fun found => ?_) (.inr fun first => ?_))
            (clean h)) pre.isInfix
          · exact absurd (fits.gap 93 (found.subset (by simp))) (by decide)
          · exact absurd (fits.gap 58 (mem_of_head? first)) (by decide)
      · rcases mem_append.mp member with member | member
        · exact fits.pale u member
        · obtain rfl := mem_singleton.mp member; exact pale
    unfold QuoteInput.again
    dsimp only
    refine next _ ?_ _ _
    split
    · exact .inr rfl
    · exact .inl (Nat.le_refl _)

/-- One chunk only asks for texts from inside of the quote. -/
theorem quoteStep_same {L L' : Lexer} (good : Good L) (agree : Agree L L' (unlines q.lines))
    (fits : Fits q s) (opens : ∃ l rows, q.lines = l :: rows ∧ quoteStart 3 l = true) :
    q.step L s = q.step L' s ∧ Fits q (q.step L s).1 := by
  rw [quoteStep_eq, quoteStep_eq]
  dsimp only
  generalize hsize : (if s.replay.isSome = true then (q.lines.drop s.start).length
    else chunkSize (q.lines.drop s.start)) = size
  generalize hsource : (q.lines.drop s.start).take size = source
  have rowwise : Rowwise source (if (q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote) = true
      then expandQuoteTabs [] 0 source else source) := by
    split
    · exact expandQuoteTabs_rowwise ..
    · exact .refl _
  have used : q.lines.take (s.start + size) = q.lines.take s.start ++ source := by rw [take_add, hsource]
  have total : weights (q.lines.take (s.start + size)) ≤ weights q.lines := by
    conv => rhs; rw [← take_append_drop (s.start + size) q.lines, weights_append]
    omega
  have out := stripAll_rowwise q true rowwise s.offset s
  have light : weight (raws Token.raw s.tokens) + weight (rawOf s.replay) +
      weights (q.stripAll true source (if (q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote) = true
        then expandQuoteTabs [] 0 source else source) s.offset s).1 < weights (q.lines.take (s.start + size)) ∧
      0 < s.start + size := by
    rw [used, weights_append]
    by_cases start : s.start = 0
    · obtain ⟨noTokens, noReplay⟩ := fits.first start
      obtain ⟨l, rows, first, quote⟩ := opens
      rw [start, drop_zero, first] at hsize hsource
      rw [noReplay] at hsize
      have pos := chunkSize_pos rows quote
      obtain ⟨k, rfl⟩ : ∃ k, size = k + 1 := ⟨size - 1, by simp at hsize; omega⟩
      rw [take_succ_cons] at hsource
      subst hsource
      refine ⟨?_, by omega⟩
      have row : ∃ r more, (if (q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote) = true
          then expandQuoteTabs [] 0 (l :: rows.take k) else l :: rows.take k) = r :: more ∧
          quoteStart 3 r = true := by
        split
        · exact expandQuoteTabs_first _ quote
        · exact ⟨_, _, rfl, quote⟩
      obtain ⟨r, more, eq, quote'⟩ := row
      rw [eq] at rowwise ⊢
      have := stripAll_light q true rowwise quote' s.offset s
      simp only [noTokens, noReplay, rawOf, Option.elim, raws, map_nil, flatten_nil, weight_nil]
      omega
    · have := fits.light (by omega)
      have := out.weights
      exact ⟨by omega, by omega⟩
  have clean (h : ∀ l ∈ q.lines, Quiet l) := quiet_unlines (out.quiet fun l member =>
    h l (drop_subset _ _ (take_subset _ _ (hsource ▸ member))))
  have inside : source <+: q.lines.drop s.start := hsource ▸ take_prefix _ _
  obtain ⟨count, units, columns, eq⟩ := stripAll_rest q true source
    (if (q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote) = true
      then expandQuoteTabs [] 0 source else source) s.offset s
  generalize q.stripAll true source (if (q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote) = true
    then expandQuoteTabs [] 0 source else source) s.offset s = stripped at out light clean count eq ⊢
  obtain ⟨rows, offset, s'⟩ := stripped
  dsimp only at out light clean count eq ⊢
  subst count eq
  have fits' : Fits q { s with inside := units, columns } := ⟨fits.first, fits.light, fits.quiet, fits.pale, fits.gap⟩
  generalize hs' : ({ s with inside := units, columns } : Quote) = s' at fits' ⊢
  have sameReplay : s.replay = s'.replay := by subst hs'; rfl
  have sameTokens : s.tokens = s'.tokens := by subst hs'; rfl
  have sameStart : s.start = s'.start := by subst hs'; rfl
  rw [sameReplay, sameTokens, sameStart] at light
  rw [sameStart] at total inside
  have gap := weight_blank fits'.gap
  cases hr : s'.replay with
  | some old =>
    have quiet := fits'.quiet
    rw [hr] at light quiet
    simp only [rawOf, Option.elim] at light quiet
    have whole : Less (unlines q.lines) (old.raw ++ s'.trailing ++ 10 :: unlines rows) := by
      refine ⟨?_, fun h => ?_⟩
      · simp only [weight_append, weight_lf, weight_unlines]; omega
      · have h := quiet_lines h
        refine quiet_lf (quiet_join (quiet h).2 (fun found => ?_) (.inr fun first => ?_)) (clean h)
        · exact absurd (fits'.gap 93 (found.subset (by simp))) (by decide)
        · exact absurd (fits'.gap 58 (mem_of_head? first)) (by decide)
    have alike := agree _ whole
    refine ⟨congrArg (q.again s' old source rows) ?_, again_fits fits' hr inside out clean fun t defs h => ?_⟩
    · split
      · exact alike.list _ _
      · exact alike.quote _
    · split at h
      · exact good.list _ _ _ _ _ h
      · exact good.quote _ _ _ _ h
  | none =>
    rw [hr] at light
    simp only [rawOf, Option.elim, weight_nil, Nat.add_zero] at light
    have less : Less (unlines q.lines) (unlines rows) :=
      ⟨by rw [weight_unlines, weight_unlines]; omega, fun h => clean (quiet_lines h)⟩
    refine ⟨congrArg (q.after s' size _ rows) ((agree _ less).run _ _), after_fits hr light.2 ?_ (fun h => ?_) ?_⟩
    · have := good.light { q.context with inQuote := true, top := true, column := q.column s' } s'.tokens (unlines rows)
      rw [weight_unlines] at this
      exact Nat.lt_of_le_of_lt this light.1
    · exact good.quiet _ _ _ (fits'.quiet h).1 (clean h)
    · exact good.pale _ _ _ fits'.pale

theorem quoteLoop_same {L L' : Lexer} (good : Good L) (agree : Agree L L' (unlines q.lines)) (n : Nat)
    (fits : Fits q s) (opens : ∃ l rows, q.lines = l :: rows ∧ quoteStart 3 l = true) :
    q.loop L n s = q.loop L' n s := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    obtain ⟨same, next⟩ := quoteStep_same good agree fits opens
    unfold QuoteInput.loop
    dsimp only
    rw [← same]
    split
    · exact ih next
    · rfl

end

theorem quoteToken_same {L L' : Lexer} {context : Context} {src : Text} (good : Good L) (agree : Agree L L' src) :
    quoteToken L context src = quoteToken L' context src := by
  unfold quoteToken
  dsimp only
  split
  · rfl
  · rename_i some
    have some : quoteSource true src ≠ [] := by simpa using some
    obtain ⟨quote, opening, _⟩ := quoteSource_body some
    have sub : Inner src (trimEnd (· == 10) (quoteSource true src)) :=
      (Inner.part (quoteSource_prefix true src).isInfix).trans (trimEnd_inner _ _)
    have opens : ∃ l rows, lines (trimEnd (· == 10) (quoteSource true src)) = l :: rows ∧
        quoteStart 3 l = true := by
      obtain ⟨rows, eq⟩ := lines_first (trimEnd (· == 10) (quoteSource true src))
      exact ⟨_, rows, eq, by rw [← opening, quoteStart_line_self, quote]⟩
    have same := quoteLoop_same (q := { context, size := src.length
                                        lines := lines (trimEnd (· == 10) (quoteSource true src))
                                        tabs := (quoteSource true src).contains 9 }) (s := {}) good
      (by rw [unlines_lines]; exact agree.part sub)
      (2 * (lines (trimEnd (· == 10) (quoteSource true src))).length)
      ⟨fun _ => ⟨rfl, rfl⟩, fun pos => by simp at pos, fun _ => ⟨by simp, quiet_nil⟩, by simp, by simp⟩ opens
    rw [same]

end Incremental.Marked
