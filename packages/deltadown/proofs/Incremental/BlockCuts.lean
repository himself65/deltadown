import Std

/-!
# Stable cuts after a list gap, an ATX heading or a thematic break

The source is normalized. At an exact gap following a list, the caller
establishes that only indentation or a new item can continue that list.
The opener grammar overapproximates Marked by allowing all ECMAScript
whitespace after a marker and by ignoring the existing bullet style.

The single-line model assumes stock Marked already identified a stable
top-level ATX heading or thematic break. The raw is matched at an exact
source offset and contains only a terminal LF. Completed line recognition,
the absence of crossing labels, neutral anchor context and independence
of the suffix lexer are grammar premises. The proofs concern the local
guards and reconstruction after any further extension.
-/
namespace Incremental.BlockCuts

abbrev Text := List UInt16

def space (u : UInt16) : Bool :=
  (9 ≤ u && u ≤ 13) || (8192 ≤ u && u ≤ 8202) ||
    ([32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279] : Text).contains u

/-- `[\t\fxX\p{Z}]`: what can stand in the box of a task. -/
def taskUnit (u : UInt16) : Bool :=
  ([9, 12, 120, 88, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288] : Text).contains u ||
    (8192 ≤ u && u ≤ 8202)

def digit (u : UInt16) : Bool := 48 ≤ u && u ≤ 57
def bullet (u : UInt16) : Bool := u == 42 || u == 43 || u == 45
def stop (u : UInt16) : Bool := u == 46 || u == 41

def boundary : Text → Bool
  | [] => true
  | u :: _ => space u

/-- After one digit, up to eight more can precede the punctuation. -/
def digits (budget : Nat) : Text → Bool
  | [] => true
  | u :: us => (stop u && boundary us) ||
      (digit u && budget != 0 && digits (budget - 1) us)

def continues : Text → Bool
  | [] => false
  | u :: us => space u || (bullet u && boundary us) || (digit u && digits 8 us)

def afterList (tail : Text) : Bool :=
  !tail.isEmpty && !continues (tail.take 12)

/-- A complete opener needs punctuation after the decimal run. The
streaming guard must also keep undecided digit-only prefixes live. -/
inductive Opener : Text → Prop where
  | indent (u : UInt16) (rest : Text) (ws : space u) : Opener (u :: rest)
  | unordered (u : UInt16) (rest : Text) (mark : bullet u) (ends : boundary rest) :
      Opener (u :: rest)
  | ordered (u : UInt16) (ds : Text) (p : UInt16) (rest : Text)
      (first : digit u) (more : ds.all digit) (width : ds.length ≤ 8)
      (punct : stop p) (ends : boundary rest) : Opener (u :: (ds ++ p :: rest))

private theorem digits_complete (ds : Text) (p : UInt16) (rest : Text)
    (more : ds.all digit) (n : Nat) (width : ds.length ≤ n)
    (punct : stop p) (ends : boundary rest) :
    digits n (ds ++ p :: rest) = true := by
  induction ds generalizing n with
  | nil => simp [digits, punct, ends]
  | cons d ds ih =>
    simp only [List.all_cons, Bool.and_eq_true] at more
    rw [List.length_cons] at width
    have pos : n ≠ 0 := by omega
    simp [digits, more.1, pos, ih more.2 (n - 1) (by omega)]

private theorem complete {src : Text} (h : Opener src) : continues src = true := by
  cases h with
  | indent u rest ws => simp [continues, ws]
  | unordered u rest mark ends => simp [continues, mark, ends]
  | ordered u ds p rest first more width punct ends =>
    simp [continues, first, digits_complete ds p rest more 8 width punct ends]

private theorem earlier_boundary (front later : Text) :
    boundary (front ++ later) = true → boundary front = true := by
  cases front <;> simp [boundary]

private theorem earlier_digits (front later : Text) (n : Nat) :
    digits n (front ++ later) = true → digits n front = true := by
  induction front generalizing n with
  | nil => simp [digits]
  | cons u us ih =>
    simp only [List.cons_append, digits, Bool.or_eq_true, Bool.and_eq_true]
    exact fun h => h.imp (And.imp_right (earlier_boundary us later))
      (And.imp_right (ih (n - 1)))

private theorem earlier (front later : Text) (ne : front ≠ []) :
    continues (front ++ later) = true → continues front = true := by
  cases front with
  | nil => contradiction
  | cons u us =>
    simp only [List.cons_append, continues, Bool.or_eq_true, Bool.and_eq_true]
    exact fun h => h.imp (Or.imp_right (And.imp_right (earlier_boundary us later)))
      (And.imp_right (earlier_digits us later 8))

/-- Text that arrives later cannot undo the cut. -/
theorem afterList_append (tail more : Text) (cut : afterList tail = true) :
    afterList (tail ++ more) = true := by
  simp [afterList] at cut ⊢
  refine ⟨fun h => (cut.1 h).elim, Bool.eq_false_iff.mpr fun later => ?_⟩
  rw [List.take_append] at later
  exact Bool.false_ne_true (cut.2.symm.trans (earlier _ _ (by simp [cut.1]) later))

/-- No completion, even one longer than the bounded lookahead, can
produce a list opener once the guard accepts the cut. -/
theorem no_extension (tail more : Text) (cut : afterList tail = true) :
    ¬ Opener (tail ++ more) := by
  simp [afterList] at cut
  intro openLater
  have ne : tail.take 12 ≠ [] := by simp [cut.1]
  have later := earlier (tail.take 12) (tail.drop 12 ++ more) ne
  rw [← List.append_assoc, List.take_append_drop] at later
  exact Bool.false_ne_true (cut.2.symm.trans (later (complete openLater)))

inductive Kind where
  | heading | hr | other
  deriving DecidableEq

/-- Other white space after the hashes is text and makes a paragraph. -/
def atx (raw : Text) : Bool :=
  let hashes := raw.dropWhile (· == 32)
  let n := (hashes.takeWhile (· == 35)).length
  (raw.takeWhile (· == 32)).length ≤ 3 && 1 ≤ n && n ≤ 6 &&
    ((hashes.drop n).head?.any ([9, 10, 32] : Text).contains)

def fixed (kind : Kind) (raw tail : Text) : Bool :=
  (kind == .hr || (kind == .heading && atx raw)) &&
    raw.getLast? == some 10 && !boundary tail

theorem fixed_line (kind : Kind) (raw tail more : Text)
    (cut : fixed kind raw tail = true) :
    raw.getLast? = some 10 ∧ fixed kind raw (tail ++ more) = true ∧
    ∃ u rest, tail ++ more = u :: rest ∧ space u = false := by
  cases tail with
  | nil => simp [fixed, boundary] at cut
  | cons u us =>
    simp [fixed, boundary] at cut
    exact ⟨cut.1.2, by simpa [fixed, boundary] using cut, u, us ++ more, rfl, cut.2⟩

/-- A reference line pass reads up to the first LF. It attaches a
single LF to this block only after seeing a nonspace successor. -/
def scan {α β : Type} (emit : Text → α) (lex : Text → β) (src : Text) :
    Option (Text × α × β) :=
  let line := src.takeWhile (· != 10)
  match src.dropWhile (· != 10) with
  | 10 :: u :: rest =>
    if space u then none else some (line ++ [10], emit line, lex (u :: rest))
  | _ => none

theorem resume_correct {α β : Type} (emit : Text → α) (lex : Text → β)
    (kind : Kind) (line tail more : Text) (one : 10 ∉ line)
    (cut : fixed kind (line ++ [10]) tail = true) :
    scan emit lex (line ++ [10] ++ tail ++ more) =
      some (line ++ [10], emit line, lex (tail ++ more)) := by
  obtain ⟨_, _, u, rest, next, visible⟩ := fixed_line kind _ tail more cut
  have clear : ∀ u ∈ line, (u != 10) = true := by
    simp only [bne_iff_ne]
    rintro _ inside rfl
    exact one inside
  rw [List.append_assoc, next, List.append_assoc]
  unfold scan
  rw [List.takeWhile_append_of_pos clear, List.dropWhile_append_of_pos clear]
  simp [visible]

end Incremental.BlockCuts
