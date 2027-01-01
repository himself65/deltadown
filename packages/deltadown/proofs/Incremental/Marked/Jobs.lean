import Incremental.Marked.Ascii
import Incremental.Marked.Local
import Incremental.Marked.Reader
import Incremental.Marked.Neat
import Incremental.Relink

/-!
# The model obeys the laws for a changed dictionary

Blocks do not depend on the links. Each text in them is a job, and a job only looks up
labels that stand in its text. So `Relink.Jobs`, which the theorem about links in finished
blocks assumes about Marked, holds for the model.
-/
namespace Incremental.Marked
open List
open Rebind (Forest shape resolve)

/-! ## The tree of jobs -/

mutual
/-- A checkbox stands before a text. Then the stream reads the block again. -/
def Token.hasTask : Token → Bool
  | .node _ info children => match info.job with
    | some _ => children.any Token.isCheckbox
    | none => anyTask children

def anyTask : List Token → Bool
  | [] => false
  | t :: tokens => t.hasTask || anyTask tokens
end

mutual
/-- The jobs in a token with their results, before `more`. A token without text has an
empty job. -/
def jobs : Token → Forest (List Token) → Forest (List Token)
  | .node raw info children, more => match info.job with
    | some job => .cons ⟨raw, job⟩ children .nil more
    | none => .cons ⟨raw, []⟩ [] (jobsAll children) more

def jobsAll : List Token → Forest (List Token)
  | [] => .nil
  | t :: tokens => jobs t (jobsAll tokens)
end

mutual
/-- The jobs that `blocks` leaves in a token. -/
def source : Token → Forest Unit → Forest Unit
  | .node raw info children, more => match info.job with
    | some job => .cons ⟨raw, job⟩ () .nil more
    | none => .cons ⟨raw, []⟩ () (sourceAll children) more

def sourceAll : List Token → Forest Unit
  | [] => .nil
  | t :: tokens => source t (sourceAll tokens)
end

mutual
/-- The same token with the results in this tree. -/
def put : Token → Forest (List Token) → Token
  | .node raw info children, .cons _ value inner _ => match info.job with
    | some _ => .node raw info value
    | none => .node raw info (putAll children inner)
  | t, .nil => t

def putAll : List Token → Forest (List Token) → List Token
  | [], _ => []
  | t :: tokens, .cons b value inner more => put t (.cons b value inner .nil) :: putAll tokens more
  | tokens, .nil => tokens
end

theorem inline_nil (unicode : Unicode) (links : Links) : inline unicode links [] = [] := rfl

section
variable {unicode : Unicode} (links fresh : Links)

/-- Without a checkbox only the result of its job is in a token with text. -/
theorem children_nil {raw : Text} {info : Info} {children : List Token} {job : Text} {found : List Token}
    (neat : Neat (.node raw info children)) (here : info.job = some job)
    (none : (children ++ found).any Token.isCheckbox = false) : children = [] := by
  obtain ⟨own, _⟩ := neat
  cases children with
  | nil => rfl
  | cons c children =>
    have := own (by simp [here]) c mem_cons_self
    simp [this] at none

mutual
theorem jobs_fill : (t : Token) → (neat : Neat t) → (free : (fill (inline unicode links) t).hasTask = false) →
    (more : Forest Unit) →
    jobs (fill (inline unicode links) t) (resolve (inline unicode) links more) =
      resolve (inline unicode) links (source t more)
  | .node raw info children, neat, free, more => by
    cases here : info.job with
    | some job =>
      have same : fill (inline unicode links) (.node raw info children) =
          .node raw info (children ++ inline unicode links job) := by rw [fill, here]
      rw [same] at free ⊢
      rw [Token.hasTask, here] at free
      rw [children_nil neat here free, nil_append, jobs, here, source, here]
      rfl
    | none =>
      have same : fill (inline unicode links) (.node raw info children) =
          .node raw info (children.map (fill (inline unicode links))) := by rw [fill, here, fillAll_eq]
      rw [same] at free ⊢
      rw [Token.hasTask, here] at free
      obtain ⟨_, inner⟩ := neat
      rw [jobs, here, source, here]
      dsimp only
      rw [jobsAll_fill children inner free]
      rfl

theorem jobsAll_fill : (tokens : List Token) → (neat : ∀ t ∈ tokens, Neat t) →
    (free : anyTask (tokens.map (fill (inline unicode links))) = false) →
    jobsAll (tokens.map (fill (inline unicode links))) = resolve (inline unicode) links (sourceAll tokens)
  | [], _, _ => rfl
  | t :: tokens, neat, free => by
    rw [map_cons, anyTask, Bool.or_eq_false_iff] at free
    rw [map_cons, jobsAll, jobsAll_fill tokens (fun t h => neat t (mem_cons_of_mem _ h)) free.2, sourceAll,
      jobs_fill t (neat t mem_cons_self) free.1]
end

mutual
theorem put_fill : (t : Token) → (neat : Neat t) → (free : (fill (inline unicode links) t).hasTask = false) →
    (more : Forest Unit) →
    put (fill (inline unicode links) t) (resolve (inline unicode) fresh (source t more)) =
      fill (inline unicode fresh) t
  | .node raw info children, neat, free, more => by
    cases here : info.job with
    | some job =>
      have same (links : Links) : fill (inline unicode links) (.node raw info children) =
          .node raw info (children ++ inline unicode links job) := by rw [fill, here]
      rw [same] at free ⊢
      rw [Token.hasTask, here] at free
      rw [same, children_nil neat here free, nil_append, nil_append, source, here]
      dsimp only [resolve, Forest.map]
      rw [put, here]
    | none =>
      have same (links : Links) : fill (inline unicode links) (.node raw info children) =
          .node raw info (children.map (fill (inline unicode links))) := by rw [fill, here, fillAll_eq]
      rw [same] at free ⊢
      rw [Token.hasTask, here] at free
      obtain ⟨_, inner⟩ := neat
      rw [same, source, here]
      dsimp only [resolve, Forest.map]
      rw [put, here]
      dsimp only
      exact congrArg _ (putAll_fill children inner free)

theorem putAll_fill : (tokens : List Token) → (neat : ∀ t ∈ tokens, Neat t) →
    (free : anyTask (tokens.map (fill (inline unicode links))) = false) →
    putAll (tokens.map (fill (inline unicode links))) (resolve (inline unicode) fresh (sourceAll tokens)) =
      tokens.map (fill (inline unicode fresh))
  | [], _, _ => by rw [map_nil, putAll]; rfl
  | t :: tokens, neat, free => by
    rw [map_cons, anyTask, Bool.or_eq_false_iff] at free
    have first := put_fill t (neat t mem_cons_self) free.1
    have later := putAll_fill tokens (fun t h => neat t (mem_cons_of_mem _ h)) free.2
    obtain ⟨b, inner, split⟩ : ∃ b inner, ∀ more, source t more = .cons b () inner more := by
      obtain ⟨raw, info, children⟩ := t
      simp only [source]
      split
      · exact ⟨_, _, fun _ => rfl⟩
      · exact ⟨_, _, fun _ => rfl⟩
    have first := first .nil
    rw [split] at first
    rw [map_cons, sourceAll, split, map_cons]
    dsimp only [resolve, Forest.map] at first later ⊢
    rw [putAll, first, later]
end

end

/-! ## The laws -/

theorem shape_resolve {α : Type} (project : Affected.Dict → Text → α) (links : Links) (jobs : Forest Unit) :
    shape (resolve project links jobs) = jobs := by
  induction jobs with
  | nil => rfl
  | cons b value children more one two =>
    unfold shape resolve at *
    simp only [Forest.map, one, two]

/-- What the text can look up. -/
def Looks (unicode : Unicode) (text key : Text) : Prop :=
  91 ∈ text ∧ ∃ label, label <:+: text ∧ key = normalizeLabel unicode label

theorem looks_local (unicode : Unicode) : Affected.Local (inline unicode) (Looks unicode) :=
  fun _ _ _ same => inline_same unicode fun label sub bracket => same _ ⟨bracket, label, sub, rfl⟩

theorem looks_visible {unicode : Unicode} (sound : unicode.Sound) : Affected.Visible (Looks unicode) := by
  rintro text key ⟨bracket, label, sub, rfl⟩
  exact ⟨bracket, normalize_infix sound sub⟩

/-- The laws about jobs, for the model. -/
def linker (context : Context) (plain : context.column = none) {unicode : Unicode} (sound : unicode.Sound)
    (fenced : Token → Nat) : Relink.Jobs (reader context plain unicode fenced) where
  dict := id
  read t := if t.hasTask then none else some (jobs t .nil)
  build := put
  project := inline unicode
  reads := Looks unicode
  visible := looks_visible sound
  isLocal := looks_local unicode
  targets old new same src := by
    have texts : inline unicode old = inline unicode new := funext fun _ => inline_same unicode fun _ _ _ => same _
    show parse context unicode old src = parse context unicode new src
    rw [parse, parse, texts]
  cached links src t found _ member read := by
    obtain ⟨block, inside, rfl⟩ := mem_map.mp member
    split at read
    · contradiction
    · rename_i free
      cases read
      rw [show Forest.nil = resolve (inline unicode) links .nil from rfl,
        jobs_fill links block (blocks_neat context unicode src block inside) (by simpa using free), shape_resolve]
      rfl
  rebuild old new src _ all := by
    show (blocks context unicode src).1.map _ = ((blocks context unicode src).1.map _).map _
    rw [map_map]
    refine map_congr_left fun block inside => ?_
    have known := all _ (mem_map_of_mem inside)
    dsimp only [Function.comp_apply]
    split at known
    · contradiction
    · rename_i free
      have free : (fill (inline unicode old) block).hasTask = false := by simpa using free
      have neat := blocks_neat context unicode src block inside
      rw [ite_eq_right (by simp [free])]
      dsimp only
      rw [show Forest.nil = resolve (inline unicode) old .nil from rfl, jobs_fill old block neat free,
        shape_resolve]
      exact (put_fill old new block neat free .nil).symm

end Incremental.Marked
