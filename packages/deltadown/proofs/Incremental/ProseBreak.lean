import Incremental.Continuation

/-!
# Hard breaks inside a provisional literal suffix

The caller checks the literal alphabet and excludes URLs and inline
syntax. Continuation checks the line starts and withholds a terminal LF.
Consequently each visible LF is followed immediately by a letter. No
indentation can enter the break token. An optional stable inline prefix
is outside this suffix. All the source remains pending for later syntax.
-/
namespace Incremental.ProseBreak

open Continuation (Text view)

inductive Token where
  | text (raw : Text)
  | br (raw : Text)
  deriving DecidableEq

def Token.raw : Token → Text
  | .text raw | .br raw => raw

structure State where
  done : List Token
  last : Text
  deriving DecidableEq

private def emit (t : Text) : List Token := if t.isEmpty then [] else [.text t]

def tokens (s : State) := s.done ++ emit s.last

private def spaces (t : Text) := (t.reverse.takeWhile (· == 32)).reverse
private def body (t : Text) := (t.reverse.dropWhile (· == 32)).reverse

private def step (s : State) (u : UInt16) : State :=
  if u == 10 && (spaces s.last).length >= 2 then
    ⟨s.done ++ emit (body s.last) ++ [.br (spaces s.last ++ [10])], []⟩
  else ⟨s.done, s.last ++ [u]⟩

def scan (src : Text) : State := src.foldl step ⟨[], []⟩

private theorem split_spaces (t : Text) : body t ++ spaces t = t := by
  rw [body, spaces, ← List.reverse_append, List.takeWhile_append_dropWhile, List.reverse_reverse]

@[simp] private theorem emit_raw (t : Text) : (emit t).flatMap Token.raw = t := by
  cases t <;> simp [emit, Token.raw]

private theorem step_raw (s : State) (u : UInt16) :
    (tokens (step s u)).flatMap Token.raw = (tokens s).flatMap Token.raw ++ [u] := by
  unfold step
  split
  · rename_i hard
    simp at hard
    have eq := hard.1
    subst u
    simp [tokens, Token.raw]
    rw [← List.append_assoc, split_spaces]
  · simp [tokens]

private theorem snoc {motive : Text → Prop} (src : Text) (nil : motive [])
    (append_singleton : ∀ xs u, motive xs → motive (xs ++ [u])) : motive src := by
  suffices h : ∀ xs : Text, motive xs.reverse by simpa using h src.reverse
  intro xs
  induction xs with
  | nil => exact nil
  | cons u xs ih => simpa using append_singleton _ u ih

/-- The projection preserves the whole pending suffix for a future
fallback, including every space that became part of a break. -/
theorem raw_correct (src : Text) : (tokens (scan src)).flatMap Token.raw = src := by
  induction src using snoc with
  | nil => rfl
  | append_singleton xs u ih =>
    rw [show scan (xs ++ [u]) = step (scan xs) u by simp [scan], step_raw, ih]

private def prepend (prior : List Token) (s : State) : State := ⟨prior ++ s.done, s.last⟩

private theorem prepend_fold (prior : List Token) (s : State) (xs : Text) :
    xs.foldl step (prepend prior s) = prepend prior (xs.foldl step s) := by
  induction xs generalizing s with
  | nil => rfl
  | cons u xs ih =>
    have commute : step (prepend prior s) u = prepend prior (step s u) := by
      simp [step, prepend]
      split <;> simp
    rw [List.foldl_cons, commute, ih, List.foldl_cons]

-- Even after a soft LF, scanning just the final text emits no break.
private theorem replay (src : Text) :
    scan (scan src).last = ⟨[], (scan src).last⟩ := by
  induction src using snoc with
  | nil => rfl
  | append_singleton xs u ih =>
    have next : scan (xs ++ [u]) = step (scan xs) u := by simp [scan]
    rw [next, step]
    split
    · rfl
    · rename_i soft
      change scan ((scan xs).last ++ [u]) = _
      rw [show scan ((scan xs).last ++ [u]) = step (scan (scan xs).last) u by simp [scan], ih]
      simp [step, soft]

/-- No token before the last text needs replay. If that text consists
entirely of spaces it can disappear into the first new hard break. -/
theorem replace_last (src delta : Text) :
    (scan src).done ++ tokens (scan ((scan src).last ++ delta)) =
      tokens (scan (src ++ delta)) := by
  have app (xs : Text) : scan (xs ++ delta) = delta.foldl step (scan xs) := by
    simp [scan]
  rw [app, app, replay]
  conv =>
    rhs
    rw [show scan src = prepend (scan src).done ⟨[], (scan src).last⟩ by simp [prepend],
      prepend_fold]
  simp [tokens, prepend]

/-- Restore a pending LF only when a nonempty chunk arrives. A new
terminal LF stays out of the visible text until the next continuation. -/
def delta (raw chunk : Text) : Text :=
  if chunk = [] then []
  else (if (view raw).afterLF then [10] else []) ++ (view chunk).text

theorem write_correct (raw chunk : Text) :
    let s := scan (view raw).text
    s.done ++ tokens (scan (s.last ++ delta raw chunk)) =
      tokens (scan (view (raw ++ chunk)).text) := by
  have eq : (view (raw ++ chunk)).text = (view raw).text ++ delta raw chunk := by
    rw [show view (raw ++ chunk) = HeldLine.write (view raw) chunk from
      (HeldLine.write_correct raw chunk).symm, HeldLine.write, delta]
    split
    · simp
    · exact List.append_assoc _ _ _
  rw [eq]
  exact replace_last _ _

end Incremental.ProseBreak
