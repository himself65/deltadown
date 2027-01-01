import Incremental.Blocks
import Incremental.Edits

/-!
# The whole stream with every path

`Whole.every_prefix` takes the paths of other files as premises. Here all of them are
connected, so nothing is left to assume about the stream. What remains are the laws
about how Marked reads complete inputs, in `Laws`, and that each cursor describes the
old text, in `Cursors.Right`.

The order of the paths and the choice between them do not matter: each one gives
what Marked gives, or declines.
-/
namespace Incremental.Complete
open List
open Whole (Text Grammar Quick Reads Cursor Cache)

/-- All assumptions about Marked. -/
structure Laws {Token Links : Type} (g : Grammar Token Links) (Row Item : Type) where
  parts : Quick.Parts g Row
  lists : Lists.Laws g Item
  blocks : Blocks.Laws g parts lists
  tags : Edits.Laws g

/-- What the stream remembers about the old text, and where it looks for a cut. The
insides of quotes and items have readers of their own, such as another stream. -/
structure Cursors {Token Links Row Item : Type} {g : Grammar Token Links}
    (p : Laws g Row Item) where
  finders : Quick.Finders
  /-- How many tokens can stay before the cut, and how many if other definitions follow. -/
  count : Cursor Token Links → Nat
  relinkable : Cursor Token Links → Nat
  /-- The last item and the rows above it. -/
  rows : Text → Option (Lists.Rows Token Links)
  /-- The item from which a list is read again before this new text, and the rows above it. -/
  restart : Text → Text → Option (Lists.Rows Token Links)
  pieces : Text → Option (List Blocks.Piece × Blocks.End)
  tag : Text → Option Edits.Line
  quoted : List (Quick Token Links)
  inner : List (Quick Token Links)

variable {Token Links Row Item : Type} [DecidableEq Links]
variable {g : Grammar Token Links} (p : Laws g Row Item) (c : Cursors p)

structure Cursors.Right : Prop where
  finders : c.finders.Right g p.parts
  rows : ∀ src r, c.rows src = some r → r.Valid g p.lists src
  restart : ∀ src chunk r, c.restart src chunk = some r → r.Valid g p.lists src
  quoted : ∀ q ∈ c.quoted, Reads p.lists.quoted q
  inner : ∀ q ∈ c.inner, Reads p.lists.inner q

/-- The readers of the text after the last cut. -/
def direct : List (Quick Token Links) :=
  Quick.readers g p.parts c.finders ++
  c.quoted.map (Lists.growQuote g p.lists) ++
  c.inner.flatMap (fun q =>
    [Lists.growItem g p.lists c.rows q, Lists.nextItem g p.lists c.rows q]) ++
  [Lists.resumeList g p.lists c.restart, Blocks.simple g p.parts p.lists p.blocks c.pieces,
    Blocks.pipe g, Blocks.resumeTasks g p.lists c.restart]

theorem direct_read (right : c.Right) : ∀ q ∈ direct p c, Reads g q := by
  intro q known
  simp only [direct, mem_append, mem_map, mem_flatMap, mem_cons, not_mem_nil, or_false] at known
  rcases known with ((known | ⟨q, known, rfl⟩) | ⟨q, known, rfl | rfl⟩) | rfl | rfl | rfl | rfl
  · exact Quick.readers_read g p.parts c.finders right.finders q known
  · exact Lists.growQuote_reads g p.lists q (right.quoted q known)
  · exact Lists.growItem_reads g p.lists c.rows q right.rows (right.inner q known)
  · exact Lists.nextItem_reads g p.lists c.rows q right.rows (right.inner q known)
  · exact Lists.resumeList_reads g p.lists c.restart right.restart
  · exact Blocks.simple_reads g p.parts p.lists p.blocks c.pieces
  · exact Blocks.pipe_reads g p.parts p.lists p.blocks
  · exact Blocks.resumeTasks_reads g p.parts p.lists p.blocks c.restart right.restart

/-- Each of them also reads the text below blank lines at the start. -/
def readers : List (Quick Token Links) := direct p c ++ (direct p c).map Quick.below

theorem readers_read (right : c.Right) : ∀ q ∈ readers p c, Reads g q := by
  intro q known
  rcases mem_append.mp known with known | known
  · exact direct_read p c right q known
  · obtain ⟨q, member, rfl⟩ := mem_map.mp known
    exact Quick.below_reads g p.parts q (direct_read p c right q member)

def settle : Text → Cursor Token Links → Cursor Token Links :=
  Whole.settled g c.count c.finders.block fun _ cursor => cursor

def paths : List (Whole.Path Token Links) :=
  Whole.paths g ((readers p c).map (Whole.reading g)) ++ [Whole.earlier g c.relinkable]

theorem paths_sound (right : c.Right) : ∀ q ∈ paths p c, Whole.Sound g q := by
  intro path known
  rcases mem_append.mp known with known | last
  · refine Whole.paths_sound g _ (fun path known => ?_) path known
    obtain ⟨q, member, rfl⟩ := mem_map.mp known
    exact Whole.reading_sound g q (readers_read p c right q member)
  · rw [mem_singleton.mp last]
    exact Whole.earlier_sound g _

/-- This stream as a reader for the inside of a quote or an item. `history` are its writes. -/
def inside (history : Text → List Text) : Quick Token Links := Lists.streamed g (settle p c) (paths p c) history

theorem inside_reads (right : c.Right) (history : Text → List Text) (complete : ∀ old, (history old).flatten = old) :
    Reads g (inside p c history) :=
  Lists.streamed_reads g _ _ _ (Whole.settled_settles g _ _ _ right.finders.block fun _ _ valid => valid)
    (paths_sound p c right) complete

/-- One call to write, update or reset, which can throw. -/
def step : Retry.State (Cache Token Links) → Retry.Call (Cache Token Links) →
    Retry.State (Cache Token Links) :=
  Whole.step g (settle p c) (paths p c) [Edits.editTag g p.tags c.tag]

def start : Retry.State (Cache Token Links) := Retry.reset (Whole.parse g (settle p c))

/-- After every prefix of the calls, the stream shows what Marked reads in everything it
was given: the tokens and the links. -/
theorem every_prefix (right : c.Right) (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (healthy : ((calls.take n).foldl (step p c) (start p c)).failed = false) :
    Whole.view g ((calls.take n).foldl (step p c) (start p c)).cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) := by
  refine Whole.stream_correct g _ _ _ (Whole.settled_settles g _ _ _ right.finders.block fun _ _ valid => valid)
    (paths_sound p c right) ?_ calls n _ rfl healthy
  intro q known
  rw [mem_singleton.mp known]
  exact Edits.editTag_swaps g p.tags c.tag

/-- Marked gives each item an allowance to read ahead, and all items of a document share
another one. `Grammar` is about texts in which no item draws on the shared one, so there
Marked is `g.lex`. In any other text an item can depend on the lists far above it. -/
structure Limited (marked : Text → List Token × Links) (alone : Text → Prop) : Prop where
  fair : ∀ src, alone src → marked src = g.lex src

/-- What the stream gives back. If an item needs the shared allowance, the lexer throws
and Marked reads the complete text. -/
def shown (marked : Text → List Token × Links) (src : Text)
    (s : Retry.State (Cache Token Links)) : List Token × Links :=
  if s.failed then marked src else Whole.view g s.cache.2

/-- The same theorem for Marked with its limits. It assumes that a write which draws on the
shared allowance throws. After that, every write starts again from the complete text. -/
theorem every_limited_prefix (right : c.Right) (marked : Text → List Token × Links)
    (alone : Text → Prop) (limited : Limited (g := g) marked alone)
    (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (notices : ((calls.take n).foldl (step p c) (start p c)).failed = false →
      alone (Normalize.whole ((calls.take n).foldl Retry.consume []))) :
    let src := Normalize.whole ((calls.take n).foldl Retry.consume [])
    shown (g := g) marked src ((calls.take n).foldl (step p c) (start p c)) = marked src := by
  dsimp only
  unfold shown
  split
  · rfl
  · rename_i healthy
    have healthy := Bool.eq_false_iff.mpr healthy
    rw [every_prefix p c right calls n healthy, limited.fair _ (notices healthy)]

end Incremental.Complete
