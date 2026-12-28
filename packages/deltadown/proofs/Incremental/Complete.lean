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
  lines : Lists.Lines g lists parts
  blocks : Blocks.Laws g parts lists
  tags : Edits.Laws g

/-- What the stream remembers about the old text, and where it looks for a cut. The
insides of quotes and items have readers of their own, such as another stream. -/
structure Cursors {Token Links Row Item : Type} {g : Grammar Token Links}
    (p : Laws g Row Item) where
  finders : Quick.Finders
  count : Text → Nat
  rows : Text → Option (Lists.Rows Token Links)
  last : Text → Option Lists.Last
  /-- The starts of an open line in an item in which the stream looked for a cut. -/
  texts : Text → List Text
  pieces : Text → List Blocks.Piece × Blocks.End
  tag : Text → Option Edits.Line
  quoted : List (Quick Token Links)
  inner : List (Quick Token Links)

variable {Token Links Row Item : Type} [DecidableEq Links]
variable {g : Grammar Token Links} (p : Laws g Row Item) (c : Cursors p)

structure Cursors.Right : Prop where
  finders : c.finders.Right g p.parts
  rows : ∀ src r, c.rows src = some r → r.Valid g p.lists src
  quoted : ∀ q ∈ c.quoted, Reads p.lists.quoted q
  inner : ∀ q ∈ c.inner, Reads p.lists.inner q

/-- Every reader of the text after the last cut. -/
def readers : List (Quick Token Links) :=
  Quick.readers g p.parts c.finders ++
  c.quoted.map (Lists.growQuote g p.lists) ++
  (Lists.growLine g p.lists p.parts p.lines c.texts :: c.inner).flatMap (fun q =>
    [Lists.growItem g p.lists c.rows c.last q, Lists.nextItem g p.lists c.rows c.last q]) ++
  [Lists.resumeList g p.lists c.rows, Blocks.simple g p.parts p.lists p.blocks c.pieces,
    Blocks.resumeTasks g p.lists c.rows]

theorem readers_read (right : c.Right) : ∀ q ∈ readers p c, Reads g q := by
  intro q known
  simp only [readers, mem_append, mem_map, mem_flatMap, mem_cons, not_mem_nil, or_false] at known
  rcases known with ((known | ⟨q, known, rfl⟩) | ⟨q, known, rfl | rfl⟩) | rfl | rfl | rfl
  · exact Quick.readers_read g p.parts c.finders right.finders q known
  · exact Lists.growQuote_reads g p.lists q (right.quoted q known)
  all_goals try
    have reads : Reads p.lists.inner q := by
      rcases known with rfl | known
      · exact Lists.growLine_reads g p.lists p.parts p.lines _
      · exact right.inner q known
  · exact Lists.growItem_reads g p.lists c.rows c.last q right.rows reads
  · exact Lists.nextItem_reads g p.lists c.rows c.last q right.rows reads
  · exact Lists.resumeList_reads g p.lists c.rows right.rows
  · exact Blocks.simple_reads g p.parts p.lists p.blocks c.pieces
  · exact Blocks.resumeTasks_reads g p.parts p.lists p.blocks c.rows right.rows

def settle : Text → Cursor Token Links → Cursor Token Links :=
  Whole.settled g c.count c.finders.block fun _ cursor => cursor

/-- One call to write, update or reset, which can throw. -/
def step : Retry.State (Cache Token Links) → Retry.Call (Cache Token Links) →
    Retry.State (Cache Token Links) :=
  Whole.step g (settle p c) (Whole.paths g ((readers p c).map (Whole.reading g)))
    [Edits.editTag g p.tags c.tag]

def start : Retry.State (Cache Token Links) := Retry.reset (Whole.parse g (settle p c))

/-- After every prefix of the calls, the stream shows what Marked reads in everything it
was given: the tokens and the links. -/
theorem every_prefix (right : c.Right) (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (healthy : ((calls.take n).foldl (step p c) (start p c)).failed = false) :
    Whole.view g ((calls.take n).foldl (step p c) (start p c)).cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) := by
  refine Whole.every_prefix g c.count c.finders.block _ _ _ right.finders.block
    (fun _ _ valid => valid) ?_ ?_ calls n _ rfl healthy
  · intro path known
    obtain ⟨q, member, rfl⟩ := mem_map.mp known
    exact Whole.reading_sound g q (readers_read p c right q member)
  · intro q known
    rw [mem_singleton.mp known]
    exact Edits.editTag_swaps g p.tags c.tag

end Incremental.Complete
