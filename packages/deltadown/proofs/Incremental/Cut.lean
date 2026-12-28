import Incremental.Interrupt
import Incremental.Lookback

/-!
# What a cut is

A cut splits the input into `before` and `tail`. It is safe if Marked reads
the tail on its own like it reads it in the document, for every text that can
still follow. `Cut` says this as an equation about complete inputs, so there is
nothing to believe about a cut: it has to be proved. The two proofs here are the
start of the input and `advance`, which moves a cut to a later block.

A label can start before the cut and end after it, and a definition can change
every earlier link. So a cut only speaks about text where this cannot happen:
the input has no `]:`, or no label is open at the cut and the tail defines
nothing. `Labels` keeps the evidence.
-/
namespace Incremental.Cut
open List

abbrev Text := List UInt16

/-- No label ends here, so there is no definition. -/
def Quiet (src : Text) : Prop := ¬ [93, 58] <:+: src

instance (src : Text) : Decidable (Quiet src) := by unfold Quiet; infer_instance

/-- The kinds of blocks that the rules of boundaries.ts tell apart. -/
inductive Kind where
  | list (ordered : Bool) | heading | hr | fence | code | table | paragraph | other
  deriving DecidableEq

def blank (raw : Text) : Bool := raw.all BlockCuts.space

/-- No label is open at the end: there is no `[` after the last `]`. An escaped
`]` closes nothing. -/
def closed (before : Text) : Bool :=
  match before.reverse.dropWhile fun u => u != 91 && u != 93 with
  | [] => true
  | u :: rest => u == 93 && rest.head? != some 92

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

theorem ends_append (tokens : List Token) (tail more : Text)
    (h : ends kind raw leaks tokens tail = true) :
    ends kind raw leaks tokens (tail ++ more) = true := by
  simp only [ends, Bool.and_eq_true] at h ⊢
  refine ⟨h.1, ?_⟩
  have next := h.2
  by_cases list : inList kind raw tokens = true
  · rw [ite_eq_left list] at next ⊢
    exact BlockCuts.afterList_append tail more next
  · rw [ite_eq_right list] at next ⊢
    cases tail with
    | nil => simp [BlockCuts.boundary] at next
    | cons => exact next

theorem ends_filled (tokens : List Token) (tail : Text)
    (h : ends kind raw leaks tokens tail = true) : tail ≠ [] := by
  rintro rfl
  simp [ends, BlockCuts.afterList, BlockCuts.boundary] at h

/-- The last block, for the rules about an interruption. -/
def above (tokens : List Token) : Interrupt.Above :=
  match tokens.reverse.dropWhile fun t => blank (raw t) && kind t == .other with
  | [] => .other
  | t :: _ => if blank (raw t) then .other else match kind t with
    | .list _ => .list
    | .heading => .heading
    | .hr => .hr
    | .fence | .code => .code
    | .table => .table
    | .paragraph => .paragraph
    | .other => .other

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
  (Interrupt.accept (above kind raw tokens) (next == some .table) (raws raw tokens) tail ||
    otherList kind raw tokens next tail)
end

/-- Marked, seen from outside. `defs` is the dictionary of a complete input and
`parse` gives its tokens for a known dictionary. -/
structure Reader (Token Links : Type) where
  parse : Links → Text → List Token
  defs : Text → Links
  empty : Links
  kind : Token → Kind
  raw : Token → Text
  /-- An anchor in the token can still be open at its end. It changes later links. -/
  leaks : Token → Bool
  /-- A definition needs a `]:`. -/
  quiet : ∀ src, Quiet src → defs src = empty
  /-- If the first tokens of an input end like this, they stay the same for every
  other text that starts with the same unit and does not continue them. A label
  could still reach across, so the text has no `]:`, or no label is open. -/
  split : ∀ tokens rest tail other, Quiet (raws raw tokens) →
    defs (raws raw tokens ++ tail) = empty →
    parse empty (raws raw tokens ++ tail) = tokens ++ rest →
    ends kind raw leaks tokens tail = true → ends kind raw leaks tokens other = true →
    tail.head? = other.head? →
    Quiet (raws raw tokens ++ other) ∨
      (closed (raws raw tokens) = true ∧ defs other = empty) →
    parse empty (raws raw tokens ++ other) = tokens ++ parse empty other ∧
      defs (raws raw tokens ++ other) = empty
  /-- A block that interrupts the one above it still does so in a longer input. -/
  interrupt : ∀ tokens rest tail more, Quiet (raws raw tokens) →
    defs (raws raw tokens ++ tail) = empty →
    parse empty (raws raw tokens ++ tail) = tokens ++ rest →
    stops kind raw leaks tokens (rest.head?.map kind) tail = true →
    Quiet (raws raw tokens ++ (tail ++ more)) ∨
      (closed (raws raw tokens) = true ∧ defs (tail ++ more) = empty) →
    parse empty (raws raw tokens ++ (tail ++ more)) = tokens ++ parse empty (tail ++ more) ∧
      defs (raws raw tokens ++ (tail ++ more)) = empty

variable {Token Links : Type} (r : Reader Token Links)

/-- A fresh parse: the tokens and the dictionary. -/
def Reader.lex (src : Text) : List Token × Links := (r.parse (r.defs src) src, r.defs src)

/-- No label starts before the tail and ends in it. An equal dictionary is not
enough: Marked adds a definition after a paragraph to that paragraph. -/
def Free (isSealed : Bool) (before tail : Text) (links : Links) : Prop :=
  (links = r.empty ∧ Quiet (before ++ tail)) ∨ (isSealed = true ∧ r.defs tail = r.empty)

/-- Whatever follows this tail, the tokens before it are final and the tail can be
read alone. -/
def Cut (isSealed : Bool) (before tail : Text) (tokens : List Token) (links : Links) : Prop :=
  ∀ more, Free r isSealed before (tail ++ more) links →
    r.parse links (before ++ (tail ++ more)) = tokens ++ r.parse links (tail ++ more) ∧
    r.defs (before ++ (tail ++ more)) = links

theorem start (tail : Text) : Cut r true [] tail [] r.empty := by
  rintro more (⟨-, quiet⟩ | ⟨-, none⟩)
  · exact ⟨rfl, r.quiet _ quiet⟩
  · exact ⟨rfl, none⟩

variable {r}

theorem extend {isSealed : Bool} {before tail : Text} {tokens : List Token} {links : Links}
    (cut : Cut r isSealed before tail tokens links) (chunk : Text) :
    Cut r isSealed before (tail ++ chunk) tokens links := by
  intro more
  simpa using cut (chunk ++ more)

/-- Reading only the tail gives the tokens of the whole input. -/
theorem read {isSealed : Bool} {before tail : Text} {tokens : List Token} {links : Links}
    (cut : Cut r isSealed before tail tokens links) (free : Free r isSealed before tail links) :
    r.lex (before ++ tail) = (tokens ++ r.parse links tail, links) := by
  have whole := cut []
  simp only [append_nil] at whole
  obtain ⟨tokens, same⟩ := whole free
  simp [Reader.lex, same, tokens]

/-- The cut moves behind some of the tokens that the tail shows. -/
theorem advance {isSealed : Bool} {before tail : Text} {tokens first rest : List Token}
    (cut : Cut r isSealed before (raws r.raw first ++ tail) tokens r.empty)
    (none : r.defs (raws r.raw first ++ tail) = r.empty)
    (quiet : Quiet (raws r.raw first))
    (shown : r.parse r.empty (raws r.raw first ++ tail) = first ++ rest)
    (stop : (ends r.kind r.raw r.leaks first tail ||
      stops r.kind r.raw r.leaks first (rest.head?.map r.kind) tail) = true) :
    Cut r (isSealed && closed (raws r.raw first)) (before ++ raws r.raw first) tail
      (tokens ++ first) r.empty := by
  intro more free
  have next : Quiet (raws r.raw first ++ (tail ++ more)) ∨
      (closed (raws r.raw first) = true ∧ r.defs (tail ++ more) = r.empty) →
      r.parse r.empty (raws r.raw first ++ (tail ++ more)) =
        first ++ r.parse r.empty (tail ++ more) ∧
      r.defs (raws r.raw first ++ (tail ++ more)) = r.empty := by
    rcases Bool.or_eq_true_iff.mp stop with stop | stop
    · exact r.split first rest tail (tail ++ more) quiet none shown stop
        (ends_append _ _ _ _ _ _ stop) (by
          cases tail with
          | nil => exact (ends_filled _ _ _ _ _ stop rfl).elim
          | cons => rfl)
    · exact r.interrupt first rest tail more quiet none shown stop
  have old := cut more
  simp only [Free, append_assoc, Bool.and_eq_true] at free old ⊢
  rcases free with ⟨-, clean⟩ | ⟨⟨wasSealed, isClosed⟩, inner⟩
  · obtain ⟨here, -⟩ := next (Or.inl fun found => clean (infix_append_of_infix_right found))
    obtain ⟨whole, same⟩ := old (Or.inl ⟨trivial, clean⟩)
    exact ⟨by rw [whole, here], same⟩
  · obtain ⟨here, still⟩ := next (Or.inr ⟨isClosed, inner⟩)
    obtain ⟨whole, same⟩ := old (Or.inr ⟨wasSealed, still⟩)
    exact ⟨by rw [whole, here], same⟩

/-- The tokens after the new cut are those of the new tail. They need no other pass. -/
theorem advance_rest {tail : Text} {first rest : List Token}
    (none : r.defs (raws r.raw first ++ tail) = r.empty)
    (quiet : Quiet (raws r.raw first))
    (shown : r.parse r.empty (raws r.raw first ++ tail) = first ++ rest)
    (stop : (ends r.kind r.raw r.leaks first tail ||
      stops r.kind r.raw r.leaks first (rest.head?.map r.kind) tail) = true)
    (free : Quiet (raws r.raw first ++ tail) ∨
      (closed (raws r.raw first) = true ∧ r.defs tail = r.empty)) :
    rest = r.parse r.empty tail := by
  have alone : r.parse r.empty (raws r.raw first ++ tail) = first ++ r.parse r.empty tail := by
    rcases Bool.or_eq_true_iff.mp stop with stop | stop
    · exact (r.split first rest tail tail quiet none shown stop stop rfl free).1
    · simpa using (r.interrupt first rest tail [] quiet none shown stop (by simpa using free)).1
  exact append_cancel_left (shown.symm.trans alone)

/-- What a stream remembers about labels. -/
structure Labels where
  quiet : Bool
  last : Text
  isSealed : Bool

/-- The check for a `]:` in new text needs one old unit. -/
def Labels.next (s : Labels) (chunk : Text) : Labels :=
  ⟨s.quiet && decide (Quiet (s.last ++ chunk)), Lookback.keep 1 (s.last ++ chunk), s.isSealed⟩

def Labels.first (src : Text) : Labels := ⟨decide (Quiet src), Lookback.keep 1 src, true⟩

/-- One of the two reasons why no label reaches across the cut. -/
def Labels.known (s : Labels) : Bool := s.quiet || s.isSealed

variable (r) in
def Labels.Valid (s : Labels) (src : Text) (links : Links) : Prop :=
  (s.quiet = true → links = r.empty ∧ Quiet src) ∧ s.last = Lookback.keep 1 src

theorem Labels.first_valid (src : Text) : (Labels.first src).Valid r src r.empty := by
  simp [Labels.first, Labels.Valid]

theorem Labels.next_valid {s : Labels} {src : Text} {links : Links}
    (valid : s.Valid r src links) (chunk : Text) :
    (s.next chunk).Valid r (src ++ chunk) links := by
  obtain ⟨quiet, last⟩ := valid
  constructor
  · intro h
    simp only [Labels.next, Bool.and_eq_true, decide_eq_true_eq] at h
    obtain ⟨none, clean⟩ := quiet h.1
    refine ⟨none, fun found => h.2 ?_⟩
    rw [last]
    exact (Lookback.detect chunk clean 1 (by decide)).mp found
  · simp only [Labels.next, last, Lookback.update]

theorem Labels.free {s : Labels} {before tail : Text} {links : Links}
    (valid : s.Valid r (before ++ tail) links) (known : s.known = true)
    (none : r.defs tail = r.empty) : Free r s.isSealed before tail links := by
  simp only [Labels.known, Bool.or_eq_true] at known
  exact known.imp valid.1 fun h => ⟨h, none⟩

end Incremental.Cut
