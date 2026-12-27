import Std

/-!
# A stable prefix inside one literal text token

The caller certifies that the old text is literal, the cut is at a visible
word after a space or soft LF, and the prefix remains literal for this write.
This includes the opener, URL, hard-break and entity checks in TypeScript.
The suffix lexer supplies the same pieces as a fresh pass from this word.
Theorems here cover offsets, lossless replay, and Marked's adjacent-text
coalescing. A previously settled list of complete spans is outside the cut.
-/
namespace Incremental.TextHead

abbrev Text := List UInt16

structure Run where
  raw : Text
  text : Text
  escaped : Option Bool
  deriving DecidableEq

inductive Span where
  | text (run : Run)
  | atom (kind : String) (raw : Text)
  deriving DecidableEq

def Span.raw : Span → Text
  | .text run => run.raw
  | .atom _ source => source

structure State where
  head : Text
  pending : Text
  escaped : Option Bool
  deriving DecidableEq

def State.source (s : State) := s.head ++ s.pending

/-- The offset excludes the known head, even in a partially settled token. -/
def advance (s : State) (n : Nat) : State :=
  { s with head := s.head ++ s.pending.take n, pending := s.pending.drop n }

theorem advance_source (s : State) (n : Nat) : (advance s n).source = s.source := by
  simp [State.source, advance]

theorem advance_twice (s : State) (m n : Nat) :
    advance (advance s m) n = advance s (m + n) := by
  simp [advance, List.drop_drop, List.take_add]

/-- A cut at a visible word leaves at least its first unit available. -/
theorem pending_length (s : State) (n : Nat) (visible : n < s.pending.length) :
    (advance s n).pending.length + n = s.pending.length ∧
    (advance s n).pending ≠ [] := by
  simp [advance, List.drop_eq_nil_iff]
  omega

private def join (left right : Run) : Run :=
  { left with raw := left.raw ++ right.raw, text := left.text ++ right.text }

/-- Merge the first text of a re-lexed suffix once. For an email, link or
other non-text opener the old head stays a separate span. -/
def resume (s : State) (suffix : List Span) : List Span :=
  let head := Run.mk s.head s.head s.escaped
  match suffix with
  | .text first :: rest => .text (join head first) :: rest
  | other => .text head :: other

theorem resume_text (s : State) (first : Run) (rest : List Span) :
    resume s (.text first :: rest) =
      .text ⟨s.head ++ first.raw, s.head ++ first.text, s.escaped⟩ :: rest := rfl

theorem replay_source (s : State) (delta : Text) (suffix : List Span)
    (exactRaw : suffix.flatMap Span.raw = s.pending ++ delta) :
    (resume s suffix).flatMap Span.raw = s.source ++ delta := by
  rw [State.source, List.append_assoc, ← exactRaw]
  cases suffix with
  | nil => rfl
  | cons first rest => cases first <;> simp [resume, Span.raw, join]

/-- Reference pass over unmerged pieces. Incoming text extends the run
on the left without taking its place or adding an absent escaped field. -/
private def step (rev : List Span) (token : Span) : List Span :=
  match rev, token with
  | .text prev :: rest, .text next => .text (join prev next) :: rest
  | rev, token => token :: rev

def coalesce (pieces : List Span) := (pieces.foldl step []).reverse

private theorem commute (s : State) (rev : List Span) (x : Span) :
    (resume s (step rev x).reverse).reverse = step (resume s rev.reverse).reverse x := by
  cases rev with
  | nil => cases x <;> rfl
  | cons y ys =>
    cases ys with
    | nil => cases y <;> cases x <;> simp [resume, step, join]
    | cons z zs =>
      cases h : zs.reverse with
      | nil => cases y <;> cases x <;> cases z <;> simp [step, resume, h]
      | cons w ws => cases y <;> cases x <;> cases w <;> simp [step, resume, h]

/-- Starting with the settled literal and coalescing from scratch produces
the same result as resuming after the suffix has already been coalesced. -/
theorem resume_correct (s : State) (pieces : List Span) :
    resume s (coalesce pieces) =
      coalesce (.text ⟨s.head, s.head, s.escaped⟩ :: pieces) := by
  have law (rev : List Span) : (resume s (pieces.foldl step rev).reverse).reverse =
      pieces.foldl step (resume s rev.reverse).reverse := by
    induction pieces generalizing rev with
    | nil => rfl
    | cons x xs ih => rw [List.foldl_cons, ih, commute, List.foldl_cons]
  exact List.reverse_inj.mp (by simpa [coalesce, step, show resume s [] =
    [.text ⟨s.head, s.head, s.escaped⟩] from rfl] using law [])

end Incremental.TextHead
