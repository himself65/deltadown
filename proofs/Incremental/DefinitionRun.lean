import Incremental.Affected
import Incremental.Checkpoint

/-!
# Saving a run of definitions without leaving recovery

The input is a normalized active tail and its top-level tokens. Marked
supplies the token kinds, normalized tags, hrefs and titles. Assume a
valid incoming boundary and that an exact LF-terminated definition with
no escape or ambiguous angle destination can change on append only by
acquiring a title. After the LF a new title must satisfy Checkpoint.title.
The parser must give the same suffix definitions after a stable split.
Rebinding inline jobs or replaying the document is still required.
-/
namespace Incremental.DefinitionRun

open List
open Checkpoint (Text title indented indented_label)
open Affected (Dict Target)

structure Block where
  raw : Text
  binding : Option (Text × Target) -- none denotes a non-definition

def eligible (b : Block) (src : Text) : Bool :=
  let rest := src.drop b.raw.length
  b.binding.isSome && b.raw.isPrefixOf src && b.raw.getLast? == some 10 &&
    !b.raw.contains 92 && (!b.raw.contains 60 || b.raw.filter (fun u => u == 60 || u == 62) == [60, 62]) &&
    (rest.head? == some 91 || indented rest)

def scan : List Block → Text → List Block × Text
  | [], src => ([], src)
  | b :: bs, src =>
    if eligible b src then
      let next := scan bs (src.drop b.raw.length)
      (b :: next.1, next.2)
    else ([], src)

/-- At each step a fresh label excludes even a future multiline title. -/
theorem no_title (b : Block) (src more : Text) (ok : eligible b src = true) :
    title (src.drop b.raw.length ++ more) = false := by
  rcases Bool.or_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).2 with first | spaces
  · obtain ⟨rest, eq⟩ := head?_eq_some_iff.mp (beq_iff_eq.mp first)
    rw [eq]
    rfl
  · exact indented_label _ _ spaces

/-- Every consumed token contributes its exact raw even on duplicate
tags. One failed check stops the run, leaving that token in the tail. -/
theorem partition (blocks : List Block) (src : Text) :
    (scan blocks src).1 <+: blocks ∧
    (scan blocks src).1.flatMap Block.raw ++ (scan blocks src).2 = src := by
  induction blocks generalizing src with
  | nil => exact ⟨prefix_rfl, rfl⟩
  | cons b bs ih =>
    rw [scan]
    split
    · rename_i ok
      simp only [eligible, Bool.and_eq_true] at ok
      have exactRaw := isPrefixOf_iff_prefix.mp ok.1.1.1.1.2
      obtain ⟨tokens, raw⟩ := ih (src.drop b.raw.length)
      refine ⟨?_, ?_⟩
      · obtain ⟨tail, eq⟩ := tokens
        exact ⟨tail, congrArg (b :: ·) eq⟩
      simp only [flatMap_cons, append_assoc, raw]
      obtain ⟨rest, rfl⟩ := exactRaw
      rw [drop_left]
    · exact ⟨nil_prefix, rfl⟩

-- The dictionary is an immutable association list, in encounter order.
def insertFirst (links : Dict) (entry : Text × Target) : Dict :=
  if (links.lookup entry.1).isSome then links else links ++ [entry]

private theorem insert_lookup (links : Dict) (entry : Text × Target) (tag : Text) :
    (insertFirst links entry).lookup tag = (links ++ [entry]).lookup tag := by
  obtain ⟨key, value⟩ := entry
  unfold insertFirst
  split
  · rename_i hit
    obtain ⟨old, someOld⟩ := Option.isSome_iff_exists.mp hit
    by_cases eq : tag = key
    · subst tag
      rw [lookup_append, someOld]
      rfl
    · simp [lookup_append, lookup_cons, beq_eq_false_iff_ne.mpr eq]
  · rfl

/-- Incremental insertion agrees with the first occurrence in the
entire history. No uniqueness hypothesis is needed on either input. -/
theorem first_wins (inherited additions : Dict) (tag : Text) :
    (additions.foldl insertFirst inherited).lookup tag = (inherited ++ additions).lookup tag := by
  induction additions generalizing inherited with
  | nil => simp
  | cons entry rest ih =>
    rw [foldl_cons, ih, lookup_append, insert_lookup, ← lookup_append, append_assoc,
      singleton_append]

def seed (inherited : Dict) (saved : List Block) : Dict :=
  (saved.filterMap Block.binding).foldl insertFirst inherited

/-- Only saved definitions advance the seed. Any future suffix can
replace its old values, including by adding or removing a title. -/
theorem suffix_links (inherited suffix : Dict) (blocks : List Block) (src tag : Text) :
    (suffix.foldl insertFirst (seed inherited (scan blocks src).1)).lookup tag =
      (inherited ++ (scan blocks src).1.filterMap Block.binding ++ suffix).lookup tag := by
  rw [first_wins, lookup_append, seed, first_wins, ← lookup_append]

end Incremental.DefinitionRun
