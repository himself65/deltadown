import Incremental.Edits
import Incremental.Tag

/-!
# Replacing the body of the last closed literal tag

The caller supplies a fixed block context, raw and masked prefix, fresh marker,
recognized opening with projected attributes, and exact closing delimiter.
The masked paragraph parser returns the earlier blocks and inline siblings
as an opaque value. The final marker must be a separate HTML leaf.
The TypeScript guards establish this layout and rule out other changes
to the paragraph, reference dictionary or enclosing block structure.
-/
namespace Incremental.TagEdit
open Tag (Text)

structure Frame where
  before : Text
  lead : Text
  maskedLead : Text
  marker : Text
  opening : Text
  afterLt : Text
  name : String
  fields : Tag.Fields

def Frame.close (f : Frame) : Text := 60 :: f.afterLt

def Frame.input (f : Frame) (body : Text) : Text :=
  f.before ++ f.lead ++ f.opening ++ body ++ f.close

structure Leaf where
  name : String
  fields : Tag.Fields
  raw : Text
  text : Text
  done : Bool
  deriving DecidableEq

structure Snapshot (α : Type) where
  prior : α
  paragraph : Text
  tag : Leaf
  deriving DecidableEq

variable {α : Type} (parse : Text → α) (f : Frame)

/-- The literal scanner stops at the first closing delimiter. No unit
of the body can start it, even if other units match part of its tail. -/
theorem first_close (body : Text) (safe : 60 ∉ body) :
    Tag.split f.close (body ++ f.close) = ⟨body, [], some []⟩ := by
  induction body with
  | nil =>
    simp only [Frame.close, List.nil_append]
    rw [Tag.split, ite_eq_left (List.prefix_refl _)]
    simp
  | cons u body ih =>
    simp only [List.mem_cons, not_or] at safe
    have miss : ¬ f.close <+: u :: (body ++ f.close) := by
      simp [Frame.close, safe.1]
    have past : ¬ u :: (body ++ f.close) <+: f.close := by
      simp [Frame.close, Ne.symm safe.1]
    rw [List.cons_append, Tag.split, ite_eq_right miss, ite_eq_right past, ih safe.2]

/-- Each earlier tag closes before any following text, even another
tag of the same name whose body is being replaced. -/
theorem earlier_close (body rest : Text) (safe : 60 ∉ body) :
    Tag.split f.close (body ++ f.close ++ rest) = ⟨body, [], some rest⟩ := by
  have done := first_close f body safe
  rw [Tag.closed_stable _ _ _ (by simp [done]), done]
  simp

def masked (body : Text) : Text :=
  f.maskedLead ++ f.marker ++ (Tag.split f.close (body ++ f.close)).rest.getD []

theorem same_layout (old body : Text) (was : 60 ∉ old) (safe : 60 ∉ body) :
    masked f old = masked f body := by
  simp [masked, first_close f old was, first_close f body safe]

/-- A fresh parse runs the literal scanner and parses the masked job. -/
def full (body : Text) : Snapshot α :=
  let cut := Tag.split f.close (body ++ f.close)
  let raw := cut.raw f.opening f.close
  ⟨parse (masked f body), f.lead ++ raw, ⟨f.name, f.fields, raw, cut.text, cut.rest.isSome⟩⟩

/-- Offsets are computed in the caller's raw UTF-16 source. Earlier CRLFs
can change its length relative to the lexer's normalized document. Only
the final single-line paragraph needs equal raw and normalized lengths. -/
def replace (s : Snapshot α) (input : Text) : Snapshot α :=
  let size := f.before.length + s.paragraph.length
  let offset := size - s.paragraph.length
  let start := size - f.close.length - s.tag.text.length
  let pos := s.paragraph.length - s.tag.raw.length
  let raw := input.drop offset
  let text := (raw.take (raw.length - f.close.length)).drop (start - offset)
  ⟨s.prior, raw, { s.tag with raw := raw.drop pos, text }⟩

theorem replace_correct (old body : Text) (was : 60 ∉ old) (safe : 60 ∉ body) :
    replace f (full parse f old) (f.input body) = full parse f body := by
  have start : f.before.length + (f.lead ++ (f.opening ++ old ++ f.close)).length -
      f.close.length - old.length - f.before.length = (f.lead ++ f.opening).length := by
    simp only [List.length_append]
    omega
  have raw : (f.input body).drop f.before.length =
      f.lead ++ (f.opening ++ body ++ f.close) := by
    simp [Frame.input, List.append_assoc]
  simp only [replace, full, same_layout f old body was safe, first_close f old was,
    first_close f body safe, Tag.Cut.raw, Option.isSome_some, ite_true,
    Nat.add_sub_cancel, start, raw]
  simp only [List.length_append, Nat.add_sub_cancel, List.drop_left]
  simp [← List.append_assoc, ← Nat.add_assoc]

theorem raw_correct (old body : Text) (was : 60 ∉ old) (safe : 60 ∉ body) :
    let s := replace f (full parse f old) (f.input body)
    f.before ++ s.paragraph = f.input body ∧
    f.lead ++ s.tag.raw = s.paragraph ∧ s.tag.text = body ∧ s.tag.done = true := by
  rw [replace_correct parse f old body was safe]
  simp [full, first_close f body safe, Tag.Cut.raw, Frame.input, List.append_assoc]

/-- The facts retained between successful edits of a fixed frame. The
caller still checks the prefix, closing delimiter and new literal body.
This invariant is discarded if the frame changes. -/
abbrev Checked (s : Snapshot α) (close : Text) : Prop :=
  close = f.close ∧ Edits.literal s.tag.text = true ∧
  s.tag.raw = f.opening ++ s.tag.text ++ close ∧ s.tag.done = true ∧
  s = full parse f s.tag.text

private theorem no_lt {body : Text} (safe : Edits.literal body = true) : 60 ∉ body := by
  intro hit
  simp [Edits.literal] at safe
  exact (safe.1 60 hit).1 rfl

/-- The same checked closer is valid for the next edit. No check of an
old body or earlier siblings is needed after a successful replacement. -/
theorem checked_replace {s : Snapshot α} {close body : Text}
    (prior : Checked parse f s close) (safe : Edits.literal body = true) :
    Checked parse f (replace f s (f.input body)) close := by
  obtain ⟨delimiter, literal, _, _, fresh⟩ := prior
  have clean := no_lt safe
  have step : replace f s (f.input body) = full parse f body :=
    (congrArg (fun t => replace f t (f.input body)) fresh).trans
      (replace_correct parse f _ body (no_lt literal) clean)
  rw [step, delimiter]
  simp [Checked, full, first_close f body clean, Tag.Cut.raw, safe]

/-- At every edit count, including zero, the reference reads the latest
whole snapshot. A shorter replacement can delete arbitrary old units. -/
theorem every_prefix (old : Text) (edits : List Text) (n : Nat)
    (was : 60 ∉ old) (safe : ∀ body ∈ edits, 60 ∉ body) :
    ((edits.take n).map f.input).foldl (replace f) (full parse f old) =
      full parse f ((edits.take n).foldl (fun _ body => body) old) := by
  induction edits generalizing old n with
  | nil => simp
  | cons body edits ih =>
    cases n with
    | zero => simp
    | succ n =>
      have clean := safe body (by simp)
      rw [List.take_succ_cons, List.map_cons, List.foldl_cons, List.foldl_cons,
        replace_correct parse f old body was clean]
      exact ih body n clean (fun b h => safe b (List.mem_cons_of_mem _ h))

/-- Reuse any cached initial run of siblings. The final tag must be
rendered again. This assumes independent rendering of individual tokens
and excludes cache key selection and JavaScript object identity. -/
theorem render_correct {β : Type} (siblings : Text → List β)
    (draw : β → Text) (drawTag : Leaf → Text) (n : Nat)
    (old body : Text) (was : 60 ∉ old) (safe : 60 ∉ body) :
    let prior := full siblings f old
    let s := replace f prior (f.input body)
    let fresh := full siblings f body
    (prior.prior.take n).flatMap draw ++ (s.prior.drop n).flatMap draw ++ drawTag s.tag =
      fresh.prior.flatMap draw ++ drawTag fresh.tag := by
  dsimp only
  rw [replace_correct siblings f old body was safe]
  have eq : (full siblings f old).prior = (full siblings f body).prior :=
    congrArg siblings (same_layout f old body was safe)
  rw [eq, ← List.flatMap_append, List.take_append_drop]

end Incremental.TagEdit
