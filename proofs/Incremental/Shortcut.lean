import Incremental.Affected

/-!
# Single shortcut references followed by plain prose

The caller has already established an independent paragraph inline job.
A bracketed ASCII label and a literal punctuation suffix admit one lookup.
We assume Marked's case folding agrees with Affected.fold on these labels,
that no other inline syntax or external anchor state applies, and that the
dictionary records first definitions. Block stability, including whether
a colon actually starts a definition, is checked outside this model.
-/
namespace Incremental.Shortcut

open Rebind (Text)
open Affected (Dict Target changed changed_iff)

private def alnum (u : UInt16) : Bool :=
  (48 ≤ u && u ≤ 57) || (65 ≤ u && u ≤ 90) || (97 ≤ u && u ≤ 122)

private def labelOK (needWord : Bool) : Text → Bool
  | [] => !needWord
  | u :: rest => if alnum u then labelOK false rest
    else !needWord && (u == 32 || u == 45) && labelOK true rest

private def plain (xs : Text) : Bool :=
  !xs.any (fun u => ([10, 13, 92, 96, 42, 95, 91, 126, 60, 64, 38] : Text).contains u) &&
    decide (¬ [58, 47, 47] <:+: xs) && decide (¬ [119, 119, 119, 46] <:+: Affected.fold xs)

private def suffixOK : Text → Bool
  | p :: 32 :: rest => ([44, 58, 59, 46, 33, 63] : Text).contains p && plain rest
  | _ => false

structure Job where
  label : Text
  suffix : Text

def Job.key (j : Job) := Affected.fold j.label
def Job.mark (j : Job) := 91 :: (j.label ++ [93])
def Job.raw (j : Job) := j.mark ++ j.suffix

def parse : Text → Option Job
  | 91 :: rest =>
    let label := rest.takeWhile (· != 93)
    match rest.dropWhile (· != 93) with
    | 93 :: suffix => if labelOK true label && suffixOK suffix then some ⟨label, suffix⟩ else none
    | _ => none
  | _ => none

theorem parse_sound (src : Text) (j : Job) (hit : parse src = some j) :
    j.raw = src ∧ labelOK true j.label = true ∧ suffixOK j.suffix = true := by
  cases src with
  | nil => contradiction
  | cons u rest =>
    by_cases opening : u = 91
    · subst u
      have parts := List.takeWhile_append_dropWhile (l := rest) (p := (· != 93))
      rw [parse] at hit
      split at hit
      · rename_i suffix eq
        dsimp only at hit
        split at hit
        · rename_i ok
          cases hit
          rw [eq] at parts
          exact ⟨by simpa [Job.raw, Job.mark] using parts, Bool.and_eq_true_iff.mp ok⟩
        · contradiction
      · contradiction
    · simp [parse, opening] at hit

-- A missing escaped field is observable, even though both forms render identically.
structure Literal where
  text : Text
  escaped : Option Bool
  deriving DecidableEq

inductive Span where
  | text (value : Literal)
  | link (raw href : Text) (title : Option Text) (child : Literal)
  deriving DecidableEq

def Span.raw : Span → Text
  | .text t => t.text
  | .link raw .. => raw

def title (t : Target) := if t.title = some [] then none else t.title

def link (j : Job) (t : Target) : Span :=
  .link j.mark t.href (title t) ⟨j.label, some false⟩

-- Marked emits a literal '[' on a failed lookup, then merges the rest
-- of the text into it. A link instead receives a new text sibling.
private def appendLiteral (head : Span) (rest : Text) : List Span :=
  match head with
  | .text t => [.text { t with text := t.text ++ rest }]
  | .link .. => [head, .text ⟨rest, some false⟩]

def reference (j : Job) (d : Dict) : List Span :=
  match d.lookup j.key with
  | none => appendLiteral (.text ⟨[91], none⟩) (j.label ++ [93] ++ j.suffix)
  | some t => appendLiteral (link j t) j.suffix

def direct (j : Job) (d : Dict) : List Span :=
  match d.lookup j.key with
  | none => [.text ⟨j.raw, none⟩]
  | some t => [link j t, .text ⟨j.suffix, some false⟩]

theorem direct_correct (j : Job) (d : Dict) : direct j d = reference j d := by
  unfold direct reference
  cases d.lookup j.key <;> rfl

theorem raw_correct (src : Text) (j : Job) (hit : parse src = some j) (d : Dict) :
    (direct j d).flatMap Span.raw = src := by
  rw [← (parse_sound src j hit).1]
  unfold direct
  cases d.lookup j.key <;> simp [Span.raw, link, Job.raw]

def rebind (j : Job) (old fresh : Dict) (cached : List Span) : List Span :=
  if j.key ∈ changed old fresh then direct j fresh else cached

theorem rebind_correct (j : Job) (old fresh : Dict) :
    rebind j old fresh (reference j old) = reference j fresh := by
  unfold rebind
  split
  · exact direct_correct j fresh
  · rename_i unchanged
    have same : old.lookup j.key = fresh.lookup j.key := by
      apply Classical.byContradiction
      intro h
      exact unchanged ((changed_iff old fresh j.key).mpr h)
    simp only [reference, same]

/-- An absent and an empty title both yield a null link title. When
the destinations also agree the old paragraph can be retained. -/
theorem same_link (j : Job) (a b : Dict) (x y : Target)
    (prior : a.lookup j.key = some x) (next : b.lookup j.key = some y)
    (href : x.href = y.href) (name : title x = title y) :
    direct j a = direct j b := by
  simp [direct, prior, next, link, href, name]

/-- Updating a title, revoking a definition and then restoring it all
produce the same result as resolving directly against the final links. -/
theorem compose (j : Job) (a b c : Dict) :
    rebind j b c (rebind j a b (reference j a)) = rebind j a c (reference j a) := by
  rw [rebind_correct, rebind_correct, rebind_correct]

end Incremental.Shortcut
