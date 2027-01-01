import Incremental.LastItem
import Incremental.Quick
import Incremental.QuoteLines
import Incremental.Siblings
import Incremental.Whole

/-!
# Lists and quotes

A quote and an item contain blocks. Marked removes the markers or the
indentation and reads the rest as an input of its own, with a grammar that can
differ from that of the document. So a faster way to read the inside, which is
`Reads` for the inner grammar, is one for the outside as well. The inside can
be a stream, one growing line or another list, so this covers every depth.

A list is a sequence of rows and one mode. `Laws` says how Marked finds the
rows. Complete rows do not depend on the text after them, except for the mode,
and `Siblings.resume_correct` puts both parts together.
-/
namespace Incremental.Lists
open List
open Whole (Text Grammar Reads)
open Siblings (Row)
open Quick (prose)

/-- What Marked makes of a text that starts with a list. -/
structure Found (Token Links : Type) where
  start : Option Nat
  rows : List Row
  ending : Text
  rest : Links → List Token

/-- The spaces and line feeds after an item. A single one belongs to the list. -/
def tailRaw (spaces : Text) : Text := if spaces.length = 1 then spaces else []

/-- The text of a task can start somewhere in here. -/
def boxes : Text → Bool
  | [] => false
  | u :: rest => LastItem.boxed (u :: rest) || boxes rest

/-- An anchor in the first part could still be open in the second one. Some versions of Marked look
for the box of a task in all texts of the list, so only one of the two parts may have such a text. -/
def apart (kept more : Text) : Bool := Checkpoint.safe kept && !(boxes kept && boxes more)

structure Laws {Token Links : Type} (g : Grammar Token Links) (Item : Type) where
  /-- How Marked reads the inside of a quote and of an item. -/
  quoted : Grammar Token Links
  inner : Grammar Token Links
  quote : Text → Text → List Token → Token
  list : Siblings.Block Item → Token
  space : Text → Token
  emit : Links → Bool → Row → Item
  promote : Item → Item
  /-- The rows of a list at the start of the text. -/
  find : Text → Option (Found Token Links)
  /-- The text of the item with this raw. -/
  text : Text → Text
  /-- A blank line in this text of an item separates two of its blocks. -/
  gap : Text → Bool
  /-- The item with this mode, raw, text and inside. -/
  item : Bool → Text → Text → List Token → Item
  /-- Every line of a quote has a marker. Marked reads the text after the markers. -/
  quotes : ∀ links raw mode text, raw ≠ [] → QuoteLines.scan .first raw = some (mode, text) →
    quoted.defs text = quoted.empty →
    g.parse links raw = [quote raw text (quoted.parse links text)] ∧ g.defs raw = g.empty
  shown : ∀ links src l, find src = some l →
    g.parse links src = list (Siblings.render (emit links) l.start l.rows l.ending) :: l.rest links
  /-- The rows are the start of the text. -/
  partition : ∀ src l, find src = some l → Siblings.raw l.rows <+: src
  /-- In a loose list the texts of an item are paragraphs. -/
  promotes : ∀ links, Siblings.PromotionLaw (emit links) promote
  /-- If one of these texts starts with an item, the other one starts with an item of the same list. -/
  twin : Text → Text → Bool
  /-- Complete rows stay, and the text after them is a list like without them. A task can take
  its box from another item, and an anchor can end in a later one. So only one part has boxes,
  and there are no anchors in the first one. -/
  split : ∀ kept old before tail more after, find (Siblings.raw kept ++ tail) = some before →
    before.rows = kept ++ old → kept ≠ [] → old ≠ [] → twin tail more = true →
    apart (Siblings.raw kept) more = true → find more = some after →
    before.start.isSome = after.start.isSome →
    g.defs (Siblings.raw kept ++ tail) = g.empty →
    g.defs more = g.empty →
    find (Siblings.raw kept ++ more) = some { after with
      start := before.start, rows := kept ++ after.rows } ∧
    g.defs (Siblings.raw kept ++ more) = g.empty
  /-- More text in the last item. Its text grows by the new lines without their indentation. -/
  grow : ∀ links src before kept row delta out, find src = some before → before.rows = kept ++ [row] →
    LastItem.grows row.raw = true → 9 ∉ delta →
    ItemBody.project (LastItem.width row.raw) 0 (ItemBody.trim delta).body = some out →
    LastItem.isRule (row.raw ++ delta) = false → LastItem.boxed (text row.raw ++ out) = false →
    LastItem.quiet row.raw (text row.raw ++ out) = true →
    inner.defs (text row.raw ++ out) = inner.empty →
    let more := ItemBody.trim delta
    let after : Row := ⟨row.raw ++ more.body, gap (text row.raw ++ out)⟩
    find (row.raw ++ delta) = some { start := LastItem.number row.raw, rows := [after]
                                     ending := tailRaw more.spaces
                                     rest := fun _ => if more.spaces.length > 1 then [space more.spaces] else [] } ∧
    (∀ loose, emit links loose after =
      item loose after.raw (text row.raw ++ out) (inner.parse links (text row.raw ++ out))) ∧
    g.defs (row.raw ++ delta) = g.empty
  /-- An item with one line ends before a sibling with the same bullet and a word. -/
  next : ∀ links bullet text line after, BlockCuts.bullet bullet = true →
    prose g.unicode text = true → text.any (fun u => u == 10 || u == 60) = false →
    text.head?.any BlockCuts.space = false → text.getLast?.any BlockCuts.space = false →
    LastItem.boxed text = false → inner.defs text = inner.empty → Quick.word g.unicode line = true →
    line.all (fun u => !(u == 10 || u == 60 || u == 91)) = true →
    find ([bullet, 32] ++ line) = some after →
    find ([bullet, 32] ++ text ++ [10] ++ ([bullet, 32] ++ line)) = some { after with
      rows := ⟨[bullet, 32] ++ text ++ [10], false⟩ :: after.rows } ∧
    (∀ loose, emit links loose ⟨[bullet, 32] ++ text ++ [10], false⟩ =
      item loose ([bullet, 32] ++ text ++ [10]) text (inner.parse links text)) ∧
    g.defs ([bullet, 32] ++ text ++ [10] ++ ([bullet, 32] ++ line)) = g.empty

variable {Token Links Item : Type} [DecidableEq Links]
variable (g : Grammar Token Links) (p : Laws g Item)

/-- A reader for the inside of a block, or no new text at all. -/
def inside (inner : Grammar Token Links) (q : Whole.Quick Token Links) (links : Links)
    (old more : Text) : Option (List Token) :=
  if inner.defs old = inner.empty ∧ old <+: more then
    if old = more then some (inner.parse links old)
    else q links old (inner.parse links old) (more.drop old.length)
  else none

theorem inside_correct (inner : Grammar Token Links) (q : Whole.Quick Token Links)
    (reads : Reads inner q) (links : Links) (old more : Text) (out : List Token)
    (found : inside inner q links old more = some out) :
    out = inner.parse links more ∧ inner.defs more = inner.empty := by
  unfold inside at found
  split at found
  · rename_i ok
    obtain ⟨none, delta, rfl⟩ := ok
    split at found
    · rename_i same
      rw [← same]
      exact ⟨(Option.some.inj found).symm, none⟩
    · rw [drop_left] at found
      exact reads links old delta out none found
  · contradiction

/-! ## A stream inside a block -/

/-- Tokens that were read without definitions get their links from this dictionary. -/
def linked (links : Links) (tokens : List Token) : Option (List Token) :=
  if links = g.empty then some tokens
  else if tokens.all (Cut.linkable g.kind g.raw g.leaks) = true then g.jobs.relink g.empty links tokens
  else none

theorem linked_correct {links : Links} {src : Text} {out : List Token}
    (found : linked g links (g.parse g.empty src) = some out) : out = g.parse links src := by
  unfold linked at found
  split at found
  · rename_i none
    rw [none]; exact (Option.some.inj found).symm
  · split at found
    · rename_i all
      exact Relink.relink_correct g.jobs _ _ src out all found
    · contradiction

/-- The inside of a block is a stream of its own. It does not know the definitions of the
document. `history` are the writes that it got. -/
def streamed (settle : Text → Whole.Cursor Token Links → Whole.Cursor Token Links)
    (paths : List (Whole.Path Token Links)) (history : Text → List Text) :
    Whole.Quick Token Links := fun links old _ chunk =>
  let calls := (history old ++ [chunk]).map fun text =>
    (Retry.Call.append text none : Retry.Call (Whole.Cache Token Links))
  let s := calls.foldl (Whole.step g settle paths [])
    (Retry.reset (Whole.parse g settle))
  if s.failed = false ∧ g.defs (old ++ chunk) = g.empty ∧ Normalize.cr ∉ old ++ chunk then
    linked g links (Whole.view g s.cache.2).1
  else none

/-- By the theorem about the whole stream it is a reader like any other. -/
theorem streamed_reads (settle : Text → Whole.Cursor Token Links → Whole.Cursor Token Links)
    (paths : List (Whole.Path Token Links)) (history : Text → List Text)
    (settles : Whole.Settles g settle) (sound : ∀ q ∈ paths, Whole.Sound g q)
    (complete : ∀ old, (history old).flatten = old) :
    Reads g (streamed g settle paths history) := by
  intro links old chunk out _ found
  unfold streamed at found
  dsimp only at found
  split at found
  · rename_i ok
    obtain ⟨healthy, none, normal⟩ := ok
    have consumed (texts : List Text) (src : Text) :
        (texts.map fun text =>
          (Retry.Call.append text .none : Retry.Call (Whole.Cache Token Links))).foldl
            Retry.consume src = src ++ texts.flatten := by
      induction texts generalizing src with
      | nil => simp
      | cons text rest ih => simp [Retry.consume, ih]
    have whole := Whole.stream_correct g settle paths [] settles sound (by simp) _
      ((history old ++ [chunk]).map fun text => Retry.Call.append text .none).length _ rfl
      (by rw [take_length]; exact healthy)
    rw [take_length, consumed] at whole
    simp only [flatten_append, complete, nil_append, flatten_cons, flatten_nil, append_nil] at whole
    rw [Normalize.unchanged _ normal] at whole
    rw [whole, Cut.Reader.lex, none] at found
    exact ⟨linked_correct g found, none⟩
  · contradiction

/-! ## Quotes -/

def growQuote (q : Whole.Quick Token Links) : Whole.Quick Token Links := fun links old _ chunk =>
  if old = [] then none else match QuoteLines.scan .first old, QuoteLines.scan .first (old ++ chunk) with
  | some (_, before), some (_, text) =>
    (inside p.quoted q links before text).map fun tokens => [p.quote (old ++ chunk) text tokens]
  | _, _ => none

theorem growQuote_reads (q : Whole.Quick Token Links) (reads : Reads p.quoted q) :
    Reads g (growQuote g p q) := by
  intro links old chunk out _ found
  unfold growQuote at found
  split at found
  · contradiction
  rename_i more
  split at found
  · rename_i mode text _ scanned
    obtain ⟨tokens, read, rfl⟩ := Option.map_eq_some_iff.mp found
    obtain ⟨rfl, none⟩ := inside_correct p.quoted q reads links _ _ _ read
    obtain ⟨shown, nothing⟩ := p.quotes links _ mode text (by simp [more]) scanned none
    exact ⟨shown.symm, nothing⟩
  · contradiction

/-! ## Lists -/

/-- Complete rows and the text after them. A cursor of an open list knows this. -/
structure Rows (Token Links : Type) where
  kept : List Row
  old : List Row
  tail : Text
  before : Found Token Links

def Rows.Valid (r : Rows Token Links) (src : Text) : Prop :=
  src = Siblings.raw r.kept ++ r.tail ∧ p.find src = some r.before ∧
    r.before.rows = r.kept ++ r.old ∧ r.old ≠ []

/-- Put the complete rows back in front of the list that starts with `more`, if they do not
change its mode. -/
def join (links : Links) (r : Rows Token Links) (more : Text) (after : Found Token Links)
    (block : Siblings.Block Item) : Option (List Token) :=
  if r.kept = [] then some (p.list block :: after.rest links)
  else if p.twin r.tail more = true ∧ apart (Siblings.raw r.kept) more = true ∧
      r.before.start.isSome = after.start.isSome ∧
      Siblings.loose r.before.rows = Siblings.loose (r.kept ++ after.rows) then
    let prior := Siblings.render (p.emit links) r.before.start r.before.rows r.before.ending
    some (p.list (Siblings.splice p.promote r.kept prior block) :: after.rest links)
  else none

omit [DecidableEq Links] in
theorem join_correct (links : Links) (r : Rows Token Links) (src more : Text)
    (after : Found Token Links) (block : Siblings.Block Item) (out : List Token)
    (valid : r.Valid g p src) (none : g.defs src = g.empty) (found : p.find more = some after)
    (still : g.defs more = g.empty)
    (same : block = Siblings.render (p.emit links) after.start after.rows after.ending)
    (hit : join g p links r more after block = some out) :
    out = g.parse links (Siblings.raw r.kept ++ more) ∧
      g.defs (Siblings.raw r.kept ++ more) = g.empty := by
  obtain ⟨rfl, before, rows, some⟩ := valid
  subst same
  unfold join at hit
  split at hit
  · rename_i empty
    rw [empty]
    exact ⟨by rw [← Option.some.inj hit]; exact (p.shown links more after found).symm, still⟩
  · rename_i above
    split at hit
    · rename_i ok
      obtain ⟨twin, apart, order, mode⟩ := ok
      obtain ⟨whole, nothing⟩ := p.split r.kept r.old r.before r.tail more after before rows above some
        twin apart found order none still
      rw [rows] at mode
      dsimp only at hit
      rw [rows, Siblings.splice_correct (p.emit links) p.promote (p.promotes links) _ _ _ _ _ _ _ mode] at hit
      exact ⟨by rw [← Option.some.inj hit]; exact (p.shown links _ _ whole).symm, nothing⟩
    · contradiction

/-- resumeList in src/list.ts and editSibling in src/item-tail.ts: Marked reads the list again from a
later item. Which one it is depends on the new text, because the last line can become a rule. -/
def editList (rows : Text → Text → Option (Rows Token Links)) : Whole.Quick Token Links :=
  fun links old _ text => match rows old text with
    | some r =>
      let kept := Siblings.raw r.kept
      let more := text.drop kept.length
      if kept <+: text ∧ g.defs more = g.empty then match p.find more with
        | some after => join g p links r more after
            (Siblings.render (p.emit links) after.start after.rows after.ending)
        | none => none
      else none
    | none => none

theorem editList_swaps (rows : Text → Text → Option (Rows Token Links))
    (right : ∀ src text r, rows src text = some r → r.Valid g p src) : Whole.Swaps g (editList g p rows) := by
  intro links old text out none hit
  unfold editList at hit
  split at hit
  · rename_i r known
    dsimp only at hit
    split at hit
    · rename_i ok
      obtain ⟨⟨more, rfl⟩, still⟩ := ok
      rw [drop_left] at hit still
      split at hit
      · rename_i after found
        exact join_correct g p links r old more after _ out (right _ _ _ known) none found still rfl hit
      · contradiction
    · contradiction
  · contradiction

/-- The same for a text that goes on with the old one. -/
def resumeList (rows : Text → Text → Option (Rows Token Links)) : Whole.Quick Token Links :=
  Whole.growing (editList g p rows)

theorem resumeList_reads (rows : Text → Text → Option (Rows Token Links))
    (right : ∀ src text r, rows src text = some r → r.Valid g p src) : Reads g (resumeList g p rows) :=
  Whole.growing_reads g _ (editList_swaps g p rows right)

/-- extendItemBody and extendList: only the text of the last item is read, and it goes on where
it was. -/
def growItem (rows : Text → Option (Rows Token Links)) (q : Whole.Quick Token Links) :
    Whole.Quick Token Links := fun links old _ chunk =>
  match rows old with
  | some r => match r.old with
    | [row] =>
      let delta := r.tail.drop row.raw.length ++ chunk
      let more := ItemBody.trim delta
      match ItemBody.project (LastItem.width row.raw) 0 more.body with
      | some out =>
        let raw := row.raw ++ more.body
        let text := p.text row.raw ++ out
        if r.tail = row.raw ++ r.tail.drop row.raw.length ∧ LastItem.grows row.raw = true ∧ 9 ∉ delta ∧
            LastItem.isRule (row.raw ++ delta) = false ∧ LastItem.boxed text = false ∧
            LastItem.quiet row.raw text = true then
          (inside p.inner q links (p.text row.raw) text).bind fun tokens =>
            let after : Found Token Links :=
              { start := LastItem.number row.raw, rows := [⟨raw, p.gap text⟩], ending := tailRaw more.spaces
                rest := fun _ => if more.spaces.length > 1 then [p.space more.spaces] else [] }
            let loose := Siblings.loose after.rows
            join g p links r (row.raw ++ delta) after
              ⟨after.start, raw ++ after.ending, loose, [p.item loose raw text tokens]⟩
        else none
      | none => none
    | _ => none
  | none => none

theorem growItem_reads (rows : Text → Option (Rows Token Links)) (q : Whole.Quick Token Links)
    (right : ∀ src r, rows src = some r → r.Valid g p src) (reads : Reads p.inner q) :
    Reads g (growItem g p rows q) := by
  intro links old chunk out none hit
  unfold growItem at hit
  split at hit
  · rename_i r known
    have valid := right _ _ known
    split at hit
    · rename_i row last
      dsimp only at hit
      split at hit
      · rename_i more projected
        split at hit
        · rename_i ok
          obtain ⟨tail, grows, tab, rule, task, quiet⟩ := ok
          obtain ⟨tokens, read, hit⟩ := Option.bind_eq_some_iff.mp hit
          obtain ⟨rfl, nothing⟩ := inside_correct p.inner q reads links _ _ _ read
          obtain ⟨found, item, still⟩ := p.grow links old r.before r.kept row _ more valid.2.1
            (by rw [valid.2.2.1, last]) grows tab projected rule task quiet nothing
          have result := join_correct g p links r old _ _ _ out valid none found still
            (by simp [Siblings.render, Siblings.raw, item]) hit
          rw [valid.1, tail]
          simpa only [append_assoc] using result
        · contradiction
      · contradiction
    · contradiction
  · contradiction

/-- appendSibling and afterListBreak: the last item ends, and one more starts. -/
def nextItem (rows : Text → Option (Rows Token Links)) (q : Whole.Quick Token Links) :
    Whole.Quick Token Links := fun links old _ chunk =>
  match rows old with
  | some r => match r.tail with
    | bullet :: 32 :: src =>
      let text := (src ++ chunk).takeWhile (· != 10)
      match (src ++ chunk).dropWhile (· != 10) with
      | 10 :: b :: 32 :: line =>
        if b = bullet ∧ BlockCuts.bullet bullet = true ∧ prose g.unicode text = true ∧
            text.any (fun u => u == 10 || u == 60) = false ∧ text.head?.any BlockCuts.space = false ∧
            text.getLast?.any BlockCuts.space = false ∧ LastItem.boxed text = false ∧
            Quick.word g.unicode line = true ∧
            line.all (fun u => !(u == 10 || u == 60 || u == 91)) = true then
          match p.find ([bullet, 32] ++ line) with
          | some after =>
            (inside p.inner q links (src.takeWhile (· != 10)) text).bind fun tokens =>
              let raw := [bullet, 32] ++ text ++ [10]
              let all : List Row := ⟨raw, false⟩ :: after.rows
              join g p links r (raw ++ ([bullet, 32] ++ line)) { after with rows := all }
                ⟨after.start, Siblings.raw all ++ after.ending, Siblings.loose all,
                  p.item (Siblings.loose all) raw text tokens ::
                    after.rows.map (p.emit links (Siblings.loose all))⟩
          | none => none
        else none
      | _ => none
    | _ => none
  | none => none

theorem nextItem_reads (rows : Text → Option (Rows Token Links)) (q : Whole.Quick Token Links)
    (right : ∀ src r, rows src = some r → r.Valid g p src) (reads : Reads p.inner q) :
    Reads g (nextItem g p rows q) := by
  intro links old chunk out none hit
  unfold nextItem at hit
  split at hit
  · rename_i r known
    have valid := right _ _ known
    split at hit
    · rename_i bullet src tail
      dsimp only at hit
      split at hit
      · rename_i b line rest
        split at hit
        · rename_i ok
          obtain ⟨rfl, isBullet, isProse, single, first, solid, task, word, plain⟩ := ok
          split at hit
          · rename_i after found
            obtain ⟨tokens, read, hit⟩ := Option.bind_eq_some_iff.mp hit
            obtain ⟨rfl, nothing⟩ := inside_correct p.inner q reads links _ _ _ read
            have parts : src ++ chunk =
                (src ++ chunk).takeWhile (· != 10) ++ 10 :: b :: 32 :: line := by
              rw [← rest, takeWhile_append_dropWhile]
            generalize (src ++ chunk).takeWhile (· != 10) = text at *
            obtain ⟨whole, item, still⟩ := p.next links b text line after isBullet isProse single
              first solid task nothing word plain found
            have result := join_correct g p links r old _ _ _ out valid none whole still
              (by simpa [Siblings.render] using (item _).symm) hit
            rw [valid.1, tail]
            simpa only [append_assoc, parts, cons_append, nil_append] using result
          · contradiction
        · contradiction
      · contradiction
    · contradiction
  · contradiction

end Incremental.Lists
