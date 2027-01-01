import Incremental.Marked.Kinds
import Incremental.Marked.SameStep

/-!
# One step before a cut, and its token

A token can take several steps, like a paragraph with an LF below it. For each step
this gives the token it goes into, the tokens above and below it, and where it stands.
-/
namespace Incremental.Marked
open List
open Cut (raws)

section
variable {unicode : Unicode} {lexer : Lexer} {context : Context} {X Z : Text} {last : Option Token}

theorem Rows.later {q b : Text} (rows : Rows (q ++ b)) : Rows b := by
  by_cases more : b = []
  · subst more; exact .nil
  · rw [rows_iff] at rows ⊢
    right
    have := rows.resolve_left (by simp [more])
    rwa [last_append q more] at this

theorem raws_append (xs ys : List Token) :
    raws Token.raw (xs ++ ys) = raws Token.raw xs ++ raws Token.raw ys := by
  simp [raws]

theorem raws_last (last : Option Token) : raws Token.raw last.toList = rawOf last := by
  cases last <;> simp [raws, rawOf]

/-- The tokens of some steps hold the text that the steps read. -/
theorem made_raws {steps : List Step} {b : Text} (ready : Ready last (b ++ Z))
    (reads : Reads unicode lexer context Z last steps b) :
    raws Token.raw (made last steps) = rawOf last ++ b := by
  induction steps generalizing last b with
  | nil =>
    obtain rfl : b = [] := reads
    simp [made, before, final, raws_last]
  | cons s steps ih =>
    obtain ⟨more, h, fits, reads⟩ := reads
    have took := step_took ready (by simp [more]) h
    have next := took.ready
    rw [drop_append_of_le_length fits] at next
    rw [made_cons, raws_append, ih next reads, show rawOf (some s.token) = s.token.raw from rfl,
      took.rawOf, take_append_of_le_length fits, append_assoc, take_append_drop, ← append_assoc]
    congr 1
    cases s.amends with
    | true => rfl
    | false => simp [raws_last]

/-- The token before the steps stays the first one, maybe with more text. -/
theorem made_first {t : Token} {steps : List Step} {b : Text} (ready : Ready (some t) (b ++ Z))
    (reads : Reads unicode lexer context Z (some t) steps b) :
    ∃ t' below, made (some t) steps = t' :: below ∧ t.raw <+: t'.raw ∧ t'.kind = t.kind ∧
      t'.isDefinition = t.isDefinition := by
  induction steps generalizing t b with
  | nil => exact ⟨t, [], rfl, prefix_rfl, rfl, rfl⟩
  | cons s steps ih =>
    obtain ⟨more, h, fits, reads⟩ := reads
    have took := step_took ready (by simp [more]) h
    have next := took.ready
    rw [drop_append_of_le_length fits] at next
    rw [made_cons]
    cases amends : s.amends with
    | false => exact ⟨t, _, rfl, prefix_rfl, rfl, rfl⟩
    | true =>
      obtain ⟨u, same, raw, kind, defines⟩ := took.amended amends
      cases same
      obtain ⟨t', below, eq, pre, k, d⟩ := ih next reads
      exact ⟨t', below, by simpa using eq, (raw ▸ prefix_append _ _ : t.raw <+: s.token.raw).trans pre,
        k.trans kind, d.trans defines⟩

/-- The step `s` reads the start of `b`, and `X` is the text behind the cut. It goes into the
token `t`, and `q` is all text above it. -/
structure Point (unicode : Unicode) (lexer : Lexer) (context : Context) (tokens : List Token) (X : Text)
    (last : Option Token) (q b : Text) (s : Step) (later : List Step) (above : List Token) (t : Token)
    (below : List Token) : Prop where
  more : b ≠ []
  step : step unicode lexer context last (b ++ X) = some s
  short : s.size ≤ b.length
  ready : Ready last (b ++ X)
  reads : Reads unicode lexer context X (some s.token) later (b.drop s.size)
  split : tokens = above ++ t :: below
  made : made (some s.token) later = t :: below
  start : raws Token.raw above ++ (if s.amends then rawOf last else []) = q
  kind : t.kind = s.token.kind
  defines : t.isDefinition = s.token.isDefinition
  part : ∃ m, t.raw = s.token.raw ++ m ∧ b.drop s.size = m ++ raws Token.raw below
  whole : q ++ b = raws Token.raw tokens
  first : last = none → above = [] ∧ q = []
  prior : ∃ p, q = p ++ rawOf last

/-- If every step stays the same before other text, then the steps read the same. -/
theorem reads_same {tokens : List Token} {steps : List Step}
    (plain : context.column = none) (rows : Rows (raws Token.raw tokens)) (x : Start X) (full : X ≠ [])
    (z : Start Z) (reads : Reads unicode lexer context X none steps (raws Token.raw tokens))
    (all : made none steps = tokens)
    (kept : ∀ last q b s later above t below,
      Point unicode lexer context tokens X last q b s later above t below →
      blank (line (b ++ X)) = false → Kept unicode lexer context last b X Z s) :
    Reads unicode lexer context Z none steps (raws Token.raw tokens) := by
  have go : ∀ (steps : List Step) (last : Option Token) (ts : List Token) (q b : Text),
      tokens = ts ++ made last steps → raws Token.raw ts ++ rawOf last = q → q ++ b = raws Token.raw tokens →
      (last = none → ts = [] ∧ q = []) → Ready last (b ++ X) →
      Reads unicode lexer context X last steps b → Reads unicode lexer context Z last steps b := by
    intro steps
    induction steps with
    | nil => intro last ts q b _ _ _ _ _ reads; exact reads
    | cons s steps ih =>
      intro last ts q b split start whole first ready reads
      obtain ⟨more, h, fits, reads⟩ := reads
      have took := step_took ready (by simp [more]) h
      have next := took.ready
      rw [drop_append_of_le_length fits] at next
      obtain ⟨t, below, eq, ⟨m, raw⟩, kind, defines⟩ := made_first next reads
      have sum := made_raws next reads
      rw [eq, raws_first, show rawOf (some s.token) = s.token.raw from rfl, ← raw, append_assoc] at sum
      have point : Point unicode lexer context tokens X last q b s steps
          (ts ++ if s.amends then [] else last.toList) t below := by
        refine ⟨more, h, fits, ready, reads, ?_, eq, ?_, kind, defines, ⟨m, raw.symm, ?_⟩, whole, ?_,
          ⟨_, start.symm⟩⟩
        · rw [split, made_cons, eq, append_assoc]
        · rw [raws_append, ← start, append_assoc]
          congr 1
          cases s.amends with
          | true => simp [raws]
          | false => simp [raws_last]
        · exact (append_cancel_left sum).symm
        · intro none
          obtain ⟨one, two⟩ := first none
          subst none
          exact ⟨by rw [one]; cases s.amends <;> rfl, two⟩
      have rowsB : Rows b := Rows.later (q := q) (by rw [whole]; exact rows)
      refine ⟨more, step_same plain rowsB more x full z h fits (kept _ _ _ _ _ _ _ _ point), fits, ?_⟩
      refine ih (some s.token) _ (q ++ b.take s.size) (b.drop s.size) (by rw [point.split, ← eq]) ?_
        (by rw [append_assoc, take_append_drop, whole]) (by simp) next reads
      have := took.rawOf
      rw [take_append_of_le_length fits] at this
      rw [show rawOf (some s.token) = s.token.raw from rfl, this, ← append_assoc, point.start]
  exact go steps none [] [] _ (by simp [all]) (by simp [raws, rawOf]) (by simp) (fun _ => ⟨rfl, rfl⟩)
    (fun _ h => by simp at h) reads

/-! ## Labels -/

open LabelEnd (Body)
open Cut (settled closed fits)

/-- The last bracket opens something, or it has a backslash. -/
def Hangs (s : Text) : Prop :=
  ∃ u r, s.reverse.dropWhile (fun u => u != 91 && u != 93) = u :: r ∧ (u = 91 ∨ r.head? = some 92)

theorem hangs_body {f r : Text} (h : Hangs f) (body : Body r) : Hangs (f ++ r) := by
  induction body generalizing f with
  | empty => simpa using h
  | @plain u rest no₁ no₂ _ _ ih =>
    rw [show f ++ u :: rest = (f ++ [u]) ++ rest by simp]
    refine ih ?_
    obtain ⟨v, r, eq, hit⟩ := h
    exact ⟨v, r, by rw [reverse_append]; simpa [no₁, no₂] using eq, hit⟩
  | @escaped w rest _ ih =>
    rw [show f ++ 92 :: w :: rest = (f ++ [92, w]) ++ rest by simp]
    refine ih ?_
    obtain ⟨v, r, eq, hit⟩ := h
    by_cases bracket : w = 91 ∨ w = 93
    · exact ⟨w, 92 :: f.reverse, by rw [reverse_append]; rcases bracket with rfl | rfl <;> simp,
        .inr rfl⟩
    · have no : w ≠ 91 ∧ w ≠ 93 := ⟨fun h => bracket (.inl h), fun h => bracket (.inr h)⟩
      exact ⟨v, r, by rw [reverse_append]; simpa [no.1, no.2] using eq, hit⟩

/-- No label reaches from `b` into the text behind the cut. -/
theorem shut_of_closed {q b : Text} (h : closed (q ++ b) = true ∨ fits Z = true) : Shut b Z := by
  intro p r eq body
  refine h.resolve_left fun h => ?_
  obtain ⟨u, rest, found, hit⟩ := hangs_body (f := q ++ p ++ [91]) ⟨91, _, by rw [reverse_append]; rfl,
    .inl rfl⟩ body
  rw [show q ++ b = q ++ p ++ [91] ++ r by rw [eq]; simp] at h
  unfold Cut.closed at h
  rw [found] at h
  simp only [Bool.and_eq_true, beq_iff_eq, bne_iff_ne] at h
  rcases hit with rfl | slash
  · exact absurd h.1 (by decide)
  · exact h.2 slash

theorem settled_drop {fenced : Token → Nat} {left : Text} {xs ys : List Token}
    (h : settled Token.kind Token.raw Token.isDefinition fenced left (xs ++ ys) X = true) :
    settled Token.kind Token.raw Token.isDefinition fenced (left ++ raws Token.raw xs) ys X = true := by
  induction xs generalizing left with
  | nil => simpa [raws] using h
  | cons t xs ih =>
    have := ih (settled_first h).2
    rwa [append_assoc, ← raws_first] at this

section
variable {tokens rest : List Token} {q b : Text} {s : Step} {later : List Step} {above below : List Token}
  {t : Token} {fenced : Token → Nat}

/-- A step that is no gap starts at the start of a line. -/
theorem Point.line_start (point : Point unicode lexer context tokens X last q b s later above t below)
    (text : blank (line (b ++ X)) = false) : q = [] ∨ q.getLast? = some 10 := by
  cases h : last with
  | none => exact .inl (point.first h).2
  | some u =>
    right
    have lf := point.ready.lf text h
    obtain ⟨p, eq⟩ := point.prior
    rw [eq, h, show rawOf (some u) = u.raw from rfl, last_append p (by rintro none; simp [none] at lf), lf]

theorem Point.size (point : Point unicode lexer context tokens X last q b s later above t below) :
    (raws Token.raw above).length ≤ q.length ∧
      q.length + s.size ≤ (raws Token.raw above).length + t.raw.length := by
  obtain ⟨m, raw, _⟩ := point.part
  have took := step_took point.ready (by simp [point.more]) point.step
  have one := congrArg length point.start
  have two := congrArg length took.rawOf
  rw [take_append_of_le_length point.short] at two
  rw [raw]
  simp only [length_append, length_take] at one two ⊢
  have := point.short
  omega

theorem rest_raws (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest) :
    raws Token.raw rest = X := by
  have := run_raws (unicode := unicode) (lexer := lexer) (context := context) (last := none)
    (src := raws Token.raw tokens ++ X) fun _ h => by simp at h
  rw [shown] at this
  have : raws Token.raw (tokens ++ rest) = raws Token.raw tokens ++ X := by simpa [raws, rawOf] using this
  rw [raws_append] at this
  exact append_cancel_left this

/-- The places of the token and of all tokens below it. -/
theorem Point.places (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (ts₀ : List Token) (t' : Token) (ts₁ : List Token) (split : t :: below = ts₀ ++ t' :: ts₁) :
    Placed (raws Token.raw above ++ raws Token.raw ts₀) t' (raws Token.raw ts₁ ++ X) := by
  have := laid (unicode := unicode) (lexer := lexer) (context := context) (ts₀ := above ++ ts₀) (t := t')
    (ts₁ := ts₁ ++ rest) (src := raws Token.raw tokens ++ X) (by rw [shown, point.split, split]; simp)
  rwa [raws_append, raws_append, rest_raws shown] at this

/-- If the block here is no definition, then no later text makes one of its first lines. -/
theorem Point.undefined (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (labels : settled Token.kind Token.raw Token.isDefinition fenced [] tokens X = true)
    (kind : t.kind ≠ .fence ∧ t.kind ≠ .code ∧ ∀ ordered, t.kind ≠ .list ordered)
    (plain : t.isDefinition = false) (text : blank (line (b ++ X)) = false) : Undefined X b := by
  obtain ⟨inside, far⟩ := point.size
  have took := step_took point.ready (by simp [point.more]) point.step
  refine undefined_of_settled (fenced := fenced) (left := raws Token.raw above) (above := q) (t := t)
    (ts := below) ?_ (point.line_start text) inside (fun n c eq => ?_) kind plain
    (point.places shown) ?_
  · rw [point.whole, point.split, raws_append, raws_first, append_assoc]
  · -- The step reads more than the spaces.
    suffices n < s.size by omega
    refine Nat.lt_of_not_le fun few => ?_
    have pos := took.pos
    have left : (b ++ X).drop s.size = spaces (n - s.size) ++ 91 :: (c ++ X) := by
      rw [eq, append_assoc, drop_append_of_le_length (by simpa [spaces] using few)]
      simp [spaces]
    have read : (b ++ X).take s.size = spaces s.size := by
      rw [eq, append_assoc, take_append_of_le_length (by simpa [spaces] using few)]
      simp [spaces, take_replicate, Nat.min_eq_left few]
    rcases took.ended with isBlank | lf
    · rw [left] at isBlank
      have : (91 : UInt16) ∈ line (spaces (n - s.size) ++ 91 :: (c ++ X)) := by
        unfold line
        rw [takeWhile_append_of_pos (by intro u m; rw [eq_of_mem_replicate m]; decide)]
        simp
      have := all_eq_true.mp isBlank 91 this
      simp [spaceTab, HtmlGap.horizontal] at this
    · rw [took.rawOf, read, last_append _ (by simp [spaces]; omega), getLast?_eq_some_iff] at lf
      obtain ⟨r, eq⟩ := lf
      have : (10 : UInt16) ∈ spaces s.size := by rw [eq]; simp
      exact absurd (eq_of_mem_replicate this) (by decide)
  · have := settled_drop (left := []) (xs := above) (ys := t :: below) (by rw [← point.split]; exact labels)
    simpa using this
end

/-! ## Definitions -/

theorem destination_last {s target after : Text} (h : destination s = some (target, after)) :
    ∃ t u, target = t ++ [u] ∧ u ≠ 10 := by
  unfold destination at h
  split at h
  · simp only [Option.map_eq_some_iff, Prod.mk.injEq] at h
    obtain ⟨_, _, rfl, _⟩ := h
    exact ⟨_, 62, rfl, by decide⟩
  · dsimp only at h
    split at h
    · contradiction
    · rename_i more
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, _⟩ := h
      have more : s.takeWhile bareUnit ≠ [] := by simpa using more
      refine ⟨_, _, (dropLast_concat_getLast more).symm, ?_⟩
      intro lf
      have := all_eq_true.mp (all_takeWhile (p := bareUnit) (l := s)) _ (getLast_mem more)
      rw [lf] at this
      exact absurd this (by decide)

/-- A definition without a title ends before its LF. -/
theorem definition_end {s : Text} {d : Definition} (h : definition s = some d) (none : d.title = none) :
    d.raw.getLast? ≠ some 10 := by
  obtain ⟨n, after, after', left, _, whole, _, _, hit, _, _, raw, rest⟩ := definition_parts h
  have eq : left = Marked.rest after' := by
    rcases rest with ⟨_, _, _, eq⟩ | ⟨text, some, _⟩
    · exact eq
    · rw [none] at some; contradiction
  obtain ⟨p, skip⟩ := skipLine_suffix after
  obtain ⟨t, u, target, other⟩ := destination_last hit
  have parts : s = (spaces n ++ 91 :: (d.label ++ 93 :: 58 :: p) ++ t ++ [u] ++ line after') ++ left := by
    rw [whole, ← skip, destination_suffix hit, target, eq]
    conv => lhs; rw [← line_rest after']
    simp
  have own : d.raw = spaces n ++ 91 :: (d.label ++ 93 :: 58 :: p) ++ t ++ [u] ++ line after' := by
    rw [raw]
    conv => lhs; rw [parts]
    rw [length_append, Nat.add_sub_cancel, take_left]
  rw [own]
  by_cases more : line after' = []
  · rw [more, append_nil, last_append _ (by simp)]; simpa using other
  · rw [last_append _ more]
    intro lf
    have := all_eq_true.mp (all_takeWhile (p := (· != 10)) (l := after')) 10 (mem_of_getLast? lf)
    exact absurd this (by decide)

/-- A definition has its label in its raw. -/
theorem definition_own {s : Text} {d : Definition} (h : definition s = some d) :
    ∃ p r, d.raw = p ++ 93 :: 58 :: r := by
  obtain ⟨n, after, after', left, _, whole, _, _, hit, sub, _, raw, _⟩ := definition_parts h
  have less : left.length ≤ after.length := by
    have := (skipLine_suffix after).length_le
    rw [destination_suffix hit, length_append] at this
    have := sub.length_le
    omega
  refine ⟨spaces n ++ 91 :: d.label, after.take (after.length - left.length), ?_⟩
  have split : s = (spaces n ++ 91 :: (d.label ++ [93, 58])) ++ after := by rw [whole]; simp
  have size := congrArg length split
  rw [length_append] at size
  rw [raw, size, Nat.add_sub_assoc less]
  conv => lhs; rw [split, take_length_add_append]
  simp

/-- Only one LF goes into a definition. -/
theorem definition_tail {u t : Token} {later : List Step} {below : List Token} {r m : Text}
    (defines : u.isDefinition = true) (ready : Ready (some u) (10 :: r ++ X)) (shown : ∃ v ∈ X, blankUnit v = false)
    (reads : Reads unicode lexer context X (some u) later (10 :: r))
    (split : made (some u) later = t :: below) (raw : t.raw = u.raw ++ m) :
    (blank (line (r ++ X)) = true ∧ m = []) ∨
      (blank (line (r ++ X)) = false ∧ m = [10] ∧ raws Token.raw below = r) := by
  cases later with
  | nil => exact absurd reads (by simp [Reads])
  | cons s later =>
    obtain ⟨_, h, fits, reads⟩ := reads
    have took := step_took ready (by simp) h
    have next := took.ready
    rw [drop_append_of_le_length fits] at next
    have visible : ∃ v ∈ r ++ X, blankUnit v = false := by
      obtain ⟨v, m, h⟩ := shown; exact ⟨v, by simp [m], h⟩
    rw [made_cons] at split
    rcases step_lf visible h with ⟨isBlank, alone, _⟩ | ⟨isBlank, amends, size⟩
    · refine .inl ⟨isBlank, ?_⟩
      rw [alone] at split
      obtain ⟨rfl, _⟩ : u = t ∧ _ = below := by simpa using split
      exact (append_right_eq_self.mp raw.symm)
    · refine .inr ⟨isBlank, ?_⟩
      obtain ⟨u', same, raw', _, defines'⟩ := took.amended amends
      cases same
      rw [size] at raw' reads next
      rw [amends] at split
      have split : made (some s.token) later = t :: below := by simpa using split
      have sum := made_raws next reads
      have own : s.token = t := by
        cases later with
        | nil => simpa [made, before, final] using (cons.inj split).1
        | cons s₂ later =>
          obtain ⟨more, h₂, _, _⟩ := reads
          have alone : s₂.amends = false := by
            cases a : s₂.amends with
            | false => rfl
            | true =>
              exfalso
              have full : r ++ X ≠ [] := by
                obtain ⟨v, m, _⟩ := visible; exact ne_nil_of_mem m
              obtain ⟨v, eq, ⟨_, _, size, _⟩ | prose⟩ := (step_made full h₂).1 a
              · rw [space_empty isBlank] at size; simp at size
              · cases eq
                rw [defines] at defines'
                rcases prose with p | p
                · rw [paragraph_plain p] at defines'; contradiction
                · rw [text_plain p] at defines'; contradiction
          rw [made_cons, alone] at split
          simpa using (cons.inj split).1
      rw [← own, raw'] at raw
      obtain rfl : m = [10] := by
        have := append_cancel_left raw
        simpa using this.symm
      refine ⟨rfl, ?_⟩
      rw [split, raws_first, own] at sum
      exact append_cancel_left sum

theorem indented_rows {r : Text} (rows : Rows r) (more : r ≠ []) (h : Checkpoint.indented (r ++ X) = true) :
    Checkpoint.indented r = true := by
  have last := rows_last rows more
  match r with
  | [] => exact (more rfl).elim
  | [u] =>
    obtain rfl : u = 10 := by simpa using last
    simp [Checkpoint.indented] at h
  | [u, v] =>
    obtain rfl : v = 10 := by simpa using last
    unfold Checkpoint.indented at h
    split at h <;> simp_all
  | [u, v, w] =>
    obtain rfl : w = 10 := by simpa using last
    unfold Checkpoint.indented at h ⊢
    split at h <;> simp_all
  | u :: v :: w :: y :: r =>
    unfold Checkpoint.indented at h ⊢
    split at h <;> simp_all

theorem title_first {r Y : Text} {u : UInt16} (first : r.head? = some u)
    (other : ([32, 9, 34, 39, 40] : Text).contains u = false) : Checkpoint.title (r ++ Y) = false := by
  cases r with
  | nil => simp at first
  | cons v r =>
    obtain rfl : v = u := by simpa using first
    simp only [contains_eq_mem, mem_cons, not_mem_nil, or_false, decide_eq_false_iff_not, not_or] at other
    rw [cons_append]
    unfold Checkpoint.title
    split <;> simp_all

section
variable {tokens rest : List Token} {q b : Text} {s : Step} {later : List Step} {above below : List Token}
  {t : Token} {fenced : Token → Nat}

/-- A definition before the cut stays the same. After the last one nothing can be a title. -/
theorem Point.defined (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (labels : settled Token.kind Token.raw Token.isDefinition fenced [] tokens X = true)
    (rows : Rows b) (x : Start X) (full : X ≠ []) (text : blank (line (b ++ X)) = false)
    (after : tokens.getLast?.any (·.isDefinition) = true → ¬ [10, 10] <:+ raws Token.raw tokens →
      Checkpoint.title Z = false)
    (h : definitionStep unicode last (b ++ X) = some s) :
    definitionStep unicode last (b ++ Z) = some s := by
  obtain ⟨d, hit, size, kind⟩ := definitionStep_some h
  suffices definition (b ++ Z) = some d by
    rw [← h]
    unfold definitionStep definitionToken
    rw [this, hit]
  have short : d.raw.length ≤ b.length := by rw [← size]; exact point.short
  have visible : ∃ v ∈ X, blankUnit v = false := by
    obtain ⟨u, t, eq, shown⟩ := x.pad full
    exact ⟨u, by rw [eq]; simp, shown⟩
  rcases kind with ⟨alone, defines, raw⟩ | ⟨amends, u, same, prose⟩
  · refine definition_same x full hit short fun none r eq => ?_
    have defines : t.isDefinition = true := point.defines.trans defines
    have left : b.drop s.size = 10 :: r := by rw [eq, size, drop_left]
    obtain ⟨m, own, split⟩ := point.part
    have reads := point.reads
    have took := step_took point.ready (by simp [point.more]) point.step
    have next := took.ready
    rw [drop_append_of_le_length point.short] at next
    rw [left] at split reads next
    have ends := definition_end hit none
    -- What the rules for `]:` say about this definition.
    have clause : [10, 10] <+: raws Token.raw below ++ X ∨
        Cut.untitled t.raw (raws Token.raw below ++ X) = true := by
      have := settled_drop (left := []) (xs := above) (ys := t :: below) (by rw [← point.split]; exact labels)
      rcases (settled_first this).1 with quiet | ⟨_, code⟩ | ⟨_, h⟩ | ⟨no, _⟩
      · obtain ⟨p, r, eq⟩ := definition_own hit
        rw [own, raw, eq, append_assoc] at quiet
        exact (not_quiet _ _ quiet).elim
      · have other : t.kind = .other := by
          unfold Token.isDefinition at defines
          unfold Token.kind Info.kind
          split at defines <;> simp_all
        rcases code with h | h | ⟨_, h⟩ <;> · rw [other] at h; contradiction
      · exact h
      · rw [defines] at no; contradiction
    have single (Y : Text) : Checkpoint.title (10 :: Y) = false := by simp [Checkpoint.title]
    rcases definition_tail (by rw [← point.defines]; exact defines) next visible reads point.made own with
      ⟨isBlank, rfl⟩ | ⟨text, rfl, rest⟩
    · rw [append_nil] at own
      rw [nil_append] at split
      rcases clause with ⟨z, two⟩ | no
      · rw [← split, cons_append] at two
        have two : 10 :: z = r ++ X := by simpa using two
        cases r with
        | nil =>
          exfalso
          obtain ⟨u, t, eq, visible⟩ := x.pad full
          rw [nil_append, eq] at two
          cases i : indent X with
          | zero => rw [i] at two; simp at two; rw [← two.1] at visible; revert visible; decide
          | succ i' => rw [i, replicate_succ, cons_append] at two; simp at two
        | cons u r => obtain ⟨rfl, _⟩ : 10 = u ∧ _ := by simpa using two
                      exact single _
      · exfalso
        unfold Cut.untitled at no
        rw [own, raw] at no
        simp [ends] at no
    · rw [rest] at clause
      have noGap : ¬ [10, 10] <+: r ++ X := by
        rintro ⟨z, two⟩
        rw [← two] at text
        simp [line, blank] at text
      have untitled := clause.resolve_left noGap
      unfold Cut.untitled at untitled
      simp only [Bool.and_eq_true, Bool.or_eq_true, Bool.not_eq_true'] at untitled
      by_cases more : r = []
      · subst more
        have last : below = [] := raws_nil (fun u member => by
          have := run_full (unicode := unicode) (lexer := lexer) (context := context) (last := Option.none)
            (src := raws Token.raw tokens ++ X) (fun _ h => by simp at h) (fun _ h => by simp at h)
          rw [shown, point.split] at this
          exact this u (by simp [member])) rest
        refine after (by rw [point.split, last]; simp [defines]) fun gap => ends ?_
        have some : d.raw ≠ [] := by
          obtain ⟨p, r, eq⟩ := definition_own hit; rw [eq]; simp
        obtain ⟨g, gap⟩ := gap
        have gap : g ++ [10] = q ++ d.raw := by
          refine append_cancel_right (bs := [10]) ?_
          rw [← point.whole, eq] at gap
          simpa using gap
        rw [← last_append q some, ← gap]; simp
      · have rowsR : Rows r := Rows.later (q := d.raw ++ [10]) (by rw [append_assoc]; exact eq ▸ rows)
        rcases untitled.2 with first | indents
        · obtain ⟨u, head⟩ : ∃ u, r.head? = some u := by
            cases r with
            | nil => exact (more rfl).elim
            | cons u r => exact ⟨u, rfl⟩
          exact title_first head (by rw [head?_append, head] at first; simpa using first)
        · exact Checkpoint.indented_label _ _ (indented_rows rowsR more indents)
  · exfalso
    have plain : t.isDefinition = false := by
      obtain ⟨v, eq, _, _, defines⟩ := (step_took point.ready (by simp [point.more]) point.step).amended amends
      rw [same] at eq
      cases eq
      rw [point.defines, defines]
      rcases prose with p | p
      · exact paragraph_plain p
      · exact text_plain p
    have kind : t.kind = .paragraph ∨ t.kind = .text := by
      obtain ⟨v, eq, _, kind, _⟩ := (step_took point.ready (by simp [point.more]) point.step).amended amends
      rw [same] at eq
      cases eq
      rw [point.kind, kind]
      unfold Token.isParagraph Token.isText at prose
      unfold Token.kind Info.kind
      rcases prose with p | p
      · left; split at p <;> simp_all
      · right; split at p <;> simp_all
    have labels := point.undefined shown labels (by rcases kind with h | h <;> simp [h]) plain text
    exact labels.inside hit short

/-- No definition starts at one of the other blocks, whatever follows. -/
theorem Point.labels (point : Point unicode lexer context tokens X last q b s later above t below)
    (shown : (run unicode lexer context none (raws Token.raw tokens ++ X)).1 = tokens ++ rest)
    (labels : settled Token.kind Token.raw Token.isDefinition fenced [] tokens X = true)
    (rows : Rows b) (text : blank (line (b ++ X)) = false)
    (free : closed (raws Token.raw tokens) = true ∨ fits Z = true)
    (h : tableStep context (b ++ X) = some s ∨ setextStep context last (b ++ X) = some s ∨
      paragraphStep context last (b ++ X) = some s ∨ textStep context last (b ++ X) = some s) :
    definition (b ++ Z) = none := by
  obtain ⟨kind, plain⟩ : (s.token.kind ≠ .fence ∧ s.token.kind ≠ .code ∧
      ∀ ordered, s.token.kind ≠ .list ordered) ∧ s.token.isDefinition = false := by
    rcases h with h | h | h | h
    · have := tableStep_kind h; exact ⟨by simp [this.1], this.2.1⟩
    · have := setextStep_kind h; exact ⟨by simp [this.1], this.2.1⟩
    · have := paragraphStep_kind h; exact ⟨by simp [this.1], this.2⟩
    · have := textStep_kind h; exact ⟨by simp [this.1], this.2⟩
  rw [← point.kind] at kind
  rw [← point.defines] at plain
  exact (point.undefined shown labels kind plain text).none rows point.more
    (shut_of_closed (by rw [point.whole]; exact free))

end

end

end Incremental.Marked
