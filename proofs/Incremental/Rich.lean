import Incremental.Paragraph

/-!
# A complete scan of independent inline spans

`read` inspects the units to the left and the remaining input. Each successful
step proposes one token. The scanner checks progress and the entire raw
prefix before it advances. A failed step anywhere rejects the whole scan.

The structural results require no assumptions on `read`. Agreement with a
reference lexer additionally requires a local law about accepted token
boundaries. Executable examples below use a restricted ASCII grammar.
-/
namespace Incremental.Rich

abbrev Text := List UInt16
variable {α : Type}
variable (raw : α → Text) (read : Text → Text → Option α)

/-- The left context is fixed for each individual decision. -/
def scan (left src : Text) : Option (List α) :=
  if _nonempty : src ≠ [] then
    match read left src with
    | none => none
    | some t =>
      if _ok : raw t ≠ [] ∧ raw t <+: src then
        (scan (left ++ raw t) (src.drop (raw t).length)).map (t :: ·)
      else none
  else some []
termination_by src.length
decreasing_by
  rw [List.length_drop]
  have := List.length_pos_iff.mpr _ok.1
  have := List.length_pos_iff.mpr _nonempty
  omega

private theorem empty_iff {left src : Text} :
    scan raw read left src = some [] ↔ src = [] := by
  rw [scan]
  split
  · split
    · simp [*]
    · split <;> simp [*]
  · simp_all

private theorem step {left src : Text} {t : α} {ts : List α}
    (accepted : scan raw read left src = some (t :: ts)) :
    ∃ rest, src = raw t ++ rest ∧ raw t ≠ [] ∧ read left src = some t ∧
      scan raw read (left ++ raw t) rest = some ts := by
  rw [scan] at accepted
  split at accepted
  · split at accepted
    · contradiction
    · rename_i token success
      split at accepted
      · rename_i ok
        obtain ⟨rest, eq⟩ := ok.2
        rw [← eq, List.drop_left] at accepted
        obtain ⟨_, result, equal⟩ := Option.map_eq_some_iff.mp accepted
        obtain ⟨rfl, rfl⟩ := List.cons.inj equal
        exact ⟨rest, eq.symm, ok.1, success, result⟩
      · contradiction
  · simp at accepted

/-- A successful scan partitions the entire source into nonempty raws. -/
theorem exact_raw {left src : Text} {ts : List α}
    (accepted : scan raw read left src = some ts) :
    ts.flatMap raw = src ∧ ∀ t ∈ ts, raw t ≠ [] := by
  induction ts generalizing left src with
  | nil => simp [(empty_iff raw read).mp accepted]
  | cons t ts ih =>
    obtain ⟨rest, rfl, progress, _, tail⟩ := step raw read accepted
    obtain ⟨eq, valid⟩ := ih tail
    simp [eq, progress]
    exact valid

/-- Every earlier successful decision still holds with the given suffix.
This excludes, for example, extending a final text token with more text. -/
def Stable (left src suffix : Text) : Prop :=
  ∀ prior remaining t, src = prior ++ remaining →
    read (left ++ prior) remaining = some t →
    read (left ++ prior) (remaining ++ suffix) = some t

/-- At a stable cut, a successful suffix is concatenated and a rejected
suffix rejects the whole input. In either case the first part is consumed
exactly once. -/
theorem append {left src suffix : Text} {ts : List α}
    (accepted : scan raw read left src = some ts)
    (stable : Stable read left src suffix) :
    scan raw read left (src ++ suffix) =
      (scan raw read (left ++ src) suffix).map (ts ++ ·) := by
  induction ts generalizing left src with
  | nil =>
    rw [(empty_iff raw read).mp accepted]
    simp
  | cons t ts ih =>
    obtain ⟨rest, rfl, progress, matched, tail⟩ := step raw read accepted
    have again : read left (raw t ++ rest ++ suffix) = some t := by
      simpa using stable [] (raw t ++ rest) t (by simp) (by simpa)
    have next : Stable read (left ++ raw t) rest suffix := by
      intro prior remaining u eq accept
      simpa [List.append_assoc] using stable (raw t ++ prior) remaining u (by simp [eq])
        (by simpa [List.append_assoc] using accept)
    rw [scan, dite_eq_left (by simp [progress]), again]
    simp [progress, List.append_assoc, ih tail next, Function.comp_def]

/-- Reference states can depend on the consumed source. At each accepted
boundary the reference emits precisely that token, then processes the rest
in the advanced state. Only continuations accepted by the scanner matter. -/
def LocalLaw (reference : Text → Text → List α) : Prop :=
  (∀ left, reference left [] = []) ∧
  ∀ left t rest ts, raw t ≠ [] → read left (raw t ++ rest) = some t →
    scan raw read (left ++ raw t) rest = some ts →
    reference left (raw t ++ rest) = t :: reference (left ++ raw t) rest

variable (reference : Text → Text → List α)

private theorem accepted_correct (law : LocalLaw raw read reference)
    {left src : Text} {ts : List α} (accepted : scan raw read left src = some ts) :
    reference left src = ts := by
  induction ts generalizing left src with
  | nil => rw [(empty_iff raw read).mp accepted, law.1]
  | cons t ts ih =>
    obtain ⟨rest, rfl, progress, matched, tail⟩ := step raw read accepted
    rw [law.2 _ _ _ _ progress matched tail, ih tail]

/-- On failure, submit all of the original input to the reference. -/
def resolve (left src : Text) : List α :=
  (scan raw read left src).getD (reference left src)

theorem resolve_correct (law : LocalLaw raw read reference) (left src : Text) :
    resolve raw read reference left src = reference left src := by
  unfold resolve
  cases h : scan raw read left src with
  | none => rfl
  | some ts => exact (accepted_correct raw read reference law h).symm

/-- Use the scanner only on the pending suffix of an earlier paragraph.
The old provisional tokens are discarded even when the scanner declines. -/
theorem pending_correct (law : LocalLaw raw read reference)
    {fixed pending delta : Text}
    (stable : Paragraph.Stable (reference []) fixed pending)
    (line : 10 ∉ pending ++ delta) (clean : 60 ∉ pending ++ delta) :
    (reference [] (fixed ++ pending)).take (reference [] fixed).length ++
      resolve raw read reference [] (pending ++ delta) =
      reference [] (fixed ++ pending ++ delta) := by
  have single : 10 ∉ pending := fun h => line (List.mem_append.mpr (.inl h))
  have clear : 60 ∉ pending := fun h => clean (List.mem_append.mpr (.inl h))
  rw [stable pending (List.prefix_refl _) single clear, List.take_left,
    resolve_correct raw read reference law, List.append_assoc,
    stable (pending ++ delta) ⟨delta, rfl⟩ line clean]

/-! A concrete, deliberately small instance of the scanner. A line begins
with an ASCII letter. Ordinary text contains only letters, digits and
spaces. Formatted spans contain words separated by single spaces. Link
destinations start with a slash. -/
namespace Simple

structure Span where
  kind : String
  raw : Text
  deriving DecidableEq

private def letter (u : UInt16) : Bool :=
  (65 <= u && u <= 90) || (97 <= u && u <= 122)

private def alnum (u : UInt16) : Bool := letter u || (48 <= u && u <= 57)
private def literal (u : UInt16) : Bool := alnum u || u == 32
private def path (u : UInt16) : Bool := alnum u || u == 47 || u == 45

private def markedSpan (kind : String) (opener closer src : Text) : Option Span := do
  let body := (src.drop opener.length).takeWhile literal
  guard ((body.splitOn 32).all (fun w => !w.isEmpty))
  let tail := src.drop (opener.length + body.length)
  let stop := if kind == "link" then closer ++ ((tail.drop closer.length).takeWhile path) ++ [41]
    else closer
  guard (stop.isPrefixOf tail)
  let rest := tail.drop stop.length
  guard (rest.isEmpty || rest.head? == some 32)
  return ⟨kind, opener ++ body ++ stop⟩

def next (left src : Text) : Option Span := do
  guard (!left.isEmpty || src.head?.any letter)
  let plain := src.takeWhile literal
  if !plain.isEmpty then return ⟨"text", plain⟩
  guard (left.getLast? == some 32)
  match src with
  | 42 :: 42 :: _ => markedSpan "strong" [42, 42] [42, 42] src
  | 42 :: _ => markedSpan "em" [42] [42] src
  | 126 :: 126 :: _ => markedSpan "del" [126, 126] [126, 126] src
  | 96 :: _ => markedSpan "codespan" [96] [96] src
  | 91 :: _ => markedSpan "link" [91] [93, 40, 47] src
  | _ => none

def parse := scan Span.raw next []

theorem partition {src : Text} {ts : List Span} (accepted : parse src = some ts) :
    ts.flatMap Span.raw = src ∧ ∀ t ∈ ts, t.raw ≠ [] :=
  exact_raw Span.raw next accepted

end Simple

/-! Marked drains its inline queue in order. It clears `inRawBlock`
before each call but a delegated job can leave an anchor open. -/
namespace Queue

structure Job (τ : Type) where
  src : Text
  dest : List τ

abbrev Step (σ τ : Type) := σ → Job τ → List τ × σ
variable {σ τ : Type} (prepare : σ → σ)

def run (step : Step σ τ) (s : σ) : List (Job τ) → List (List τ) × σ
  | [] => ([], s)
  | job :: jobs =>
    let (out, next) := step (prepare s) job
    let (rest, last) := run step next jobs
    (out :: rest, last)

variable (eligible : σ → Text → Bool) (localTokens : Text → List τ) (stock : Step σ τ)

def fast (s : σ) (job : Job τ) : List τ × σ :=
  if job.dest.isEmpty && !job.src.isEmpty && eligible s job.src then
    (localTokens job.src, s)
  else stock s job

/-- The caller supplies the syntax and state guard. On eligible nonempty
input with an empty destination, stock must emit the entire local token
list and leave the prepared state intact. -/
def OneJob : Prop :=
  ∀ s src, src ≠ [] → eligible s src = true →
    stock s ⟨src, []⟩ = (localTokens src, s)

theorem run_correct (law : OneJob eligible localTokens stock) (s : σ) (jobs : List (Job τ)) :
    run prepare (fast eligible localTokens stock) s jobs = run prepare stock s jobs := by
  induction jobs generalizing s with
  | nil => rfl
  | cons job jobs ih =>
    have step (state : σ) : fast eligible localTokens stock state job = stock state job := by
      obtain ⟨src, dest⟩ := job
      unfold fast
      split
      · rename_i accepted
        simp at accepted
        obtain ⟨⟨rfl, nonempty⟩, ok⟩ := accepted
        exact (law state src nonempty ok).symm
      · rfl
    simp only [run, step, ih]

/-- When a guarded job is independent of its queue context, a scan with
reference fallback can supply its tokens. The scanner's local law controls
the output, while independence still requires unchanged queue state. -/
theorem run_resolve_correct (stock : Step σ α)
    (law : LocalLaw raw read reference)
    (independent : OneJob eligible (reference []) stock) (s : σ) (jobs : List (Job α)) :
    run prepare (fast eligible (resolve raw read reference []) stock) s jobs =
      run prepare stock s jobs := by
  apply run_correct
  intro state src nonempty ok
  rw [resolve_correct raw read reference law]
  exact independent state src nonempty ok

-- Toy lexer: '<' enters a mode in which 'A' emits 'B'. The second
-- destination is already populated and must keep its initial token.
example :
    let ref : Step Bool UInt16 := fun raw job =>
      (job.dest ++ (if raw then [66] else job.src), raw || job.src == [60])
    run id (fast (fun raw src => !raw && src == [65]) (fun _ => [65]) ref) false
      [⟨[65], []⟩, ⟨[65], [99]⟩, ⟨[60], []⟩, ⟨[65], []⟩] =
      ([[65], [99, 65], [60], [66]], true) := by decide

-- One eligible job for "A *B*" supplies both text and emphasis. A
-- delegated job would instead emit no tokens and set the state.
example :
    let parse := resolve Simple.Span.raw Simple.next (fun _ _ => []) []
    let ref : Step Bool Simple.Span := fun _ _ => ([], true)
    run id (fast (fun state _ => !state) parse ref) false [⟨[65, 32, 42, 66, 42], []⟩] =
      ([[⟨"text", [65, 32]⟩, ⟨"em", [42, 66, 42]⟩]], false) := by decide +kernel

end Queue
end Incremental.Rich
