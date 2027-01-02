import Incremental.Affected
import Incremental.Cut

/-!
# Links that change in finished blocks

Marked reads blocks first and their text afterwards. Each text is a job of its
own, and only jobs look at the dictionary. `Jobs` says this about complete
inputs. `rebind` in src/references.ts visits the jobs of the old tokens and
repeats the affected ones. `relink_correct` shows that this gives the tokens for
the new dictionary.
-/
namespace Incremental.Relink
open List
open Rebind (Forest shape resolve)
open Affected (Dict)

abbrev Text := List UInt16

structure Jobs {Token Links : Type} (r : Cut.Reader Token Links) where
  dict : Links → Dict
  /-- The jobs of a token with their results. It is none for tasks, for anchors and
  for kinds that the visitor does not know. -/
  read : Token → Option (Forest (List Token))
  /-- The same token with other results. -/
  build : Token → Forest (List Token) → Token
  project : Dict → Text → List Token
  reads : Text → Text → Prop
  visible : Affected.Visible reads
  isLocal : Affected.Local project reads
  /-- Only the targets of the labels matter, also for tasks and behind an anchor. -/
  targets : ∀ old new, (∀ k, (dict old).lookup k = (dict new).lookup k) →
    ∀ src, r.parse old src = r.parse new src
  /-- What a token holds is the result of its jobs. -/
  cached : ∀ links src t jobs, (r.parse links src).all (Cut.linkable r.kind r.raw r.leaks) = true →
    t ∈ r.parse links src → read t = some jobs →
    jobs = resolve project (dict links) (shape jobs)
  /-- Another dictionary changes only these results. -/
  rebuild : ∀ old new src, (r.parse old src).all (Cut.linkable r.kind r.raw r.leaks) = true →
    (∀ t ∈ r.parse old src, (read t).isSome) →
    r.parse new src = (r.parse old src).map fun t => match read t with
      | some jobs => build t (resolve project (dict new) (shape jobs))
      | none => t

variable {Token Links : Type} {r : Cut.Reader Token Links} (j : Jobs r)

/-- Repeat the jobs that a changed label can affect. -/
def Jobs.token (old new : Links) (t : Token) : Option Token :=
  (j.read t).map fun jobs => j.build t (jobs.map fun b =>
    Affected.replay j.project (j.dict old) (j.dict new) b.inlineInput)

def Jobs.relink (old new : Links) (tokens : List Token) : Option (List Token) :=
  tokens.mapM (j.token old new)

theorem relink_append (old new : Links) (a b out : List Token)
    (h : j.relink old new (a ++ b) = some out) :
    ∃ x y, j.relink old new a = some x ∧ j.relink old new b = some y ∧ out = x ++ y := by
  simp only [Jobs.relink, mapM_append, Option.bind_eq_bind, Option.bind_eq_some_iff,
    Option.pure_def, Option.some.injEq] at h
  obtain ⟨x, hx, y, hy, rfl⟩ := h
  exact ⟨x, y, hx, hy, rfl⟩

theorem relink_correct (old new : Links) (src : Text) (out : List Token)
    (safe : (r.parse old src).all (Cut.linkable r.kind r.raw r.leaks) = true)
    (h : j.relink old new (r.parse old src) = some out) : out = r.parse new src := by
  have each (tokens out : List Token) (sub : ∀ t ∈ tokens, t ∈ r.parse old src)
      (h : j.relink old new tokens = some out) :
      (∀ t ∈ tokens, (j.read t).isSome) ∧ out = tokens.map fun t => match j.read t with
        | some jobs => j.build t (resolve j.project (j.dict new) (shape jobs))
        | none => t := by
    induction tokens generalizing out with
    | nil => simpa [Jobs.relink] using h.symm
    | cons t tokens ih =>
      obtain ⟨x, y, first, rest, rfl⟩ := relink_append j old new [t] tokens out h
      obtain ⟨all, rfl⟩ := ih y (fun u m => sub u (mem_cons_of_mem _ m)) rest
      cases known : j.read t with
      | none => simp [Jobs.relink, Jobs.token, known] at first
      | some jobs =>
        simp only [Jobs.relink, Jobs.token, known, mapM_cons, mapM_nil, Option.map_some,
          Option.bind_eq_bind, Option.bind_some, Option.pure_def, Option.some.injEq] at first
        subst first
        have same := j.cached old src t jobs safe (sub t mem_cons_self) known
        refine ⟨by simpa [known] using all, ?_⟩
        simp only [map_cons, known, singleton_append, cons.injEq, and_true]
        conv => lhs; rw [same]
        rw [Affected.forest_correct j.project j.reads j.visible j.isLocal]
  obtain ⟨all, rfl⟩ := each _ out (fun _ m => m) h
  exact (j.rebuild old new src safe all).symm

end Incremental.Relink
