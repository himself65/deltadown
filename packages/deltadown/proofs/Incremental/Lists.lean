import Incremental.ItemBody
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

/-- The marker of an item and the spaces after it: `- `, `12. ` or ` *   `. -/
def marker (m : Text) : Bool :=
  let line := m.dropWhile (· == 32)
  let digits := line.takeWhile BlockCuts.digit
  let body := line.dropWhile BlockCuts.digit
  decide ((m.takeWhile (· == 32)).length ≤ 3) && match body with
  | u :: spaces => (if digits.isEmpty then BlockCuts.bullet u else
      BlockCuts.stop u && decide (digits.length ≤ 9)) &&
      decide (1 ≤ spaces.length ∧ spaces.length ≤ 4) && spaces.all (· == 32)
  | [] => false

/-- The spaces and line feeds after an item. A single one belongs to the list. -/
def tailRaw (spaces : Text) : Text := if spaces.length = 1 then spaces else []

/-- The first line is a rule together with the marker, or can still become one. A rule has
at least three markers. Or the text can start a task. -/
def undecided (text : Text) : Bool :=
  let line := text.takeWhile (· != 10)
  let marks := line.filter (· != 32)
  marks.all (fun u => u == 42 || u == 95 || u == 45) &&
      (line.length == text.length || decide (2 ≤ marks.length)) ||
    match text with
    | 91 :: rest => match rest with
      | [] => true
      | u :: rest => BlockCuts.taskUnit u && match rest with
        | [] | [93] | 93 :: 32 :: _ | 93 :: 9 :: _ => true
        | _ => false
    | _ => false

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
  /-- A blank line in this item separates two of its blocks. -/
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
  /-- Complete rows stay, and the text after them is a list like without them. Tasks and
  anchors are not local, so there is none. -/
  split : ∀ kept old before tail more after, find (Siblings.raw kept ++ tail) = some before →
    before.rows = kept ++ old → old ≠ [] → tail <+: more →
    Siblings.clear (Siblings.raw kept ++ more) = true → find more = some after →
    before.start.isSome = after.start.isSome →
    Siblings.compatible kept (Siblings.loose before.rows) (Siblings.loose after.rows) = true →
    g.defs (Siblings.raw kept ++ tail) = g.empty →
    g.defs more = g.empty →
    find (Siblings.raw kept ++ more) = some { after with
      start := before.start, rows := kept ++ after.rows } ∧
    g.defs (Siblings.raw kept ++ more) = g.empty
  /-- One item: Marked removes the indentation and reads the inside. It expands some tabs. -/
  body : ∀ links mark src s, marker mark = true → 9 ∉ src → ItemBody.full mark.length src = some s →
    src.head?.any (fun u => !BlockCuts.space u) = true → undecided s.text = false →
    inner.defs s.text = inner.empty →
    (∃ l, find (mark ++ src) = some l ∧ l.rows = [⟨mark ++ s.outer.body, gap s.text⟩] ∧
      l.ending = tailRaw s.outer.spaces ∧
      l.rest = fun _ => if s.outer.spaces.length > 1 then [space s.outer.spaces] else []) ∧
    (∀ loose, emit links loose ⟨mark ++ s.outer.body, gap s.text⟩ =
      item loose (mark ++ s.outer.body) s.text (inner.parse links s.text)) ∧
    g.defs (mark ++ src) = g.empty
  /-- An item with one line ends before a sibling with the same bullet and a word. -/
  next : ∀ links bullet text line after, BlockCuts.bullet bullet = true →
    prose g.unicode text = true → text.any (fun u => u == 10 || u == 60) = false →
    text.head?.any BlockCuts.space = false → text.getLast?.any BlockCuts.space = false →
    undecided text = false → inner.defs text = inner.empty → Quick.word g.unicode line = true →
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

/-- The inside of a block is a stream of its own. `history` are the writes that it got. -/
def streamed (settle : Text → Whole.Cursor Token Links → Whole.Cursor Token Links)
    (paths : List (Whole.Path Token Links)) (history : Text → List Text) :
    Whole.Quick Token Links := fun links old _ chunk =>
  let calls := (history old ++ [chunk]).map fun text =>
    (Retry.Call.append text none : Retry.Call (Whole.Cache Token Links))
  let s := calls.foldl (Whole.step g settle paths [])
    (Retry.reset (Whole.parse g settle))
  if s.failed = false ∧ links = g.empty ∧ g.defs (old ++ chunk) = g.empty ∧
      Normalize.cr ∉ old ++ chunk then
    some (Whole.view g s.cache.2).1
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
    obtain ⟨healthy, rfl, none, normal⟩ := ok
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
    refine ⟨?_, none⟩
    rw [← Option.some.inj found, whole, Cut.Reader.lex, none]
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

/-- Put the complete rows back in front of the list that starts with `more`. -/
def join (links : Links) (r : Rows Token Links) (more : Text) (after : Found Token Links)
    (block : Siblings.Block Item) : Option (List Token) :=
  if r.kept = [] then some (p.list block :: after.rest links)
  else if r.tail <+: more then
    (Siblings.resume p.promote (Siblings.raw r.kept ++ more) (Siblings.raw r.kept).length r.kept
      (Siblings.render (p.emit links) r.before.start r.before.rows r.before.ending) block).map
        fun block => p.list block :: after.rest links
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
  · split at hit
    · rename_i grows
      obtain ⟨block, resumed, rfl⟩ := Option.map_eq_some_iff.mp hit
      obtain ⟨tail, partition⟩ := p.partition more after found
      have result := Siblings.resume_correct (p.emit links) p.promote (p.promotes links)
        r.before.start after.start r.kept r.old after.rows r.before.ending after.ending tail
      dsimp only at result
      rw [Siblings.rewind_correct] at result
      have source : Siblings.raw (r.kept ++ after.rows) ++ tail = Siblings.raw r.kept ++ more := by
        rw [← partition]
        simp [Siblings.raw]
      rw [source, ← rows, resumed] at result
      split at result
      · rename_i ok
        simp only [Bool.and_eq_true, beq_iff_eq] at ok
        obtain ⟨whole, nothing⟩ := p.split r.kept r.old r.before r.tail more after before rows some
          grows ok.1.1 found ok.1.2 (by simpa [Siblings.render] using ok.2) none still
        exact ⟨by rw [Option.some.inj result]; exact (p.shown links _ _ whole).symm, nothing⟩
      · contradiction
    · contradiction

/-- resumeList in src/list.ts: Marked reads the list again from a later item. -/
def resumeList (rows : Text → Option (Rows Token Links)) : Whole.Quick Token Links :=
  fun links old _ chunk => match rows old with
    | some r =>
      let more := r.tail ++ chunk
      if g.defs more = g.empty then match p.find more with
        | some after => join g p links r more after
            (Siblings.render (p.emit links) after.start after.rows after.ending)
        | none => none
      else none
    | none => none

theorem resumeList_reads (rows : Text → Option (Rows Token Links))
    (right : ∀ src r, rows src = some r → r.Valid g p src) : Reads g (resumeList g p rows) := by
  intro links old chunk out none hit
  unfold resumeList at hit
  split at hit
  · rename_i r known
    have valid := right _ _ known
    dsimp only at hit
    split at hit
    · rename_i still
      split at hit
      · rename_i after found
        have result := join_correct g p links r old _ after _ out valid none found still rfl hit
        rw [valid.1]
        simpa only [append_assoc] using result
      · contradiction
    · contradiction
  · contradiction

/-- The last item, which can still grow. -/
structure Last where
  mark : Text
  src : Text

/-- extendItemBody and extendList: only the inside of the last item is read. -/
def growItem (rows : Text → Option (Rows Token Links)) (last : Text → Option Last)
    (q : Whole.Quick Token Links) : Whole.Quick Token Links := fun links old _ chunk =>
  match rows old, last old with
  | some r, some i =>
    if r.tail = i.mark ++ i.src ∧ marker i.mark = true ∧ 9 ∉ i.src ++ chunk ∧
        (i.src ++ chunk).head?.any (fun u => !BlockCuts.space u) = true then
      match ItemBody.full i.mark.length i.src, ItemBody.full i.mark.length (i.src ++ chunk),
        p.find (i.mark ++ (i.src ++ chunk)) with
      | some before, some s, some after =>
        if undecided s.text = false then
          (inside p.inner q links before.text s.text).bind fun tokens =>
            let raw := i.mark ++ s.outer.body
            let loose := Siblings.loose [⟨raw, p.gap s.text⟩]
            join g p links r (i.mark ++ (i.src ++ chunk)) after
              ⟨after.start, raw ++ tailRaw s.outer.spaces, loose, [p.item loose raw s.text tokens]⟩
        else none
      | _, _, _ => none
    else none
  | _, _ => none

theorem growItem_reads (rows : Text → Option (Rows Token Links)) (last : Text → Option Last)
    (q : Whole.Quick Token Links) (right : ∀ src r, rows src = some r → r.Valid g p src)
    (reads : Reads p.inner q) : Reads g (growItem g p rows last q) := by
  intro links old chunk out none hit
  unfold growItem at hit
  split at hit
  · rename_i r i known _
    have valid := right _ _ known
    split at hit
    · rename_i ok
      obtain ⟨tail, mark, tab, first⟩ := ok
      split at hit
      · rename_i before s after _ projected found
        split at hit
        · rename_i settled
          obtain ⟨tokens, read, hit⟩ := Option.bind_eq_some_iff.mp hit
          obtain ⟨rfl, nothing⟩ := inside_correct p.inner q reads links _ _ _ read
          obtain ⟨⟨l, same, row, ending, _⟩, item, still⟩ :=
            p.body links i.mark (i.src ++ chunk) s mark tab projected first settled nothing
          obtain rfl : after = l := Option.some.inj (found.symm.trans same)
          have result := join_correct g p links r old _ after _ out valid none found still
            (by rw [row, ending]; simp [Siblings.render, Siblings.raw, item]) hit
          rw [valid.1, tail]
          simpa only [append_assoc] using result
        · contradiction
      · contradiction
    · contradiction
  · contradiction

/-- appendSibling and afterListBreak: the last item ends, and one more starts. -/
def nextItem (rows : Text → Option (Rows Token Links)) (last : Text → Option Last)
    (q : Whole.Quick Token Links) : Whole.Quick Token Links := fun links old _ chunk =>
  match rows old, last old with
  | some r, some ⟨[bullet, 32], src⟩ =>
    let text := (src ++ chunk).takeWhile (· != 10)
    match (src ++ chunk).dropWhile (· != 10) with
    | 10 :: b :: 32 :: line =>
      if b = bullet ∧ r.tail = [bullet, 32] ++ src ∧ BlockCuts.bullet bullet = true ∧
          prose g.unicode text = true ∧ text.any (fun u => u == 10 || u == 60) = false ∧
          text.head?.any BlockCuts.space = false ∧
          text.getLast?.any BlockCuts.space = false ∧ undecided text = false ∧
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
  | _, _ => none

theorem nextItem_reads (rows : Text → Option (Rows Token Links)) (last : Text → Option Last)
    (q : Whole.Quick Token Links) (right : ∀ src r, rows src = some r → r.Valid g p src)
    (reads : Reads p.inner q) : Reads g (nextItem g p rows last q) := by
  intro links old chunk out none hit
  unfold nextItem at hit
  split at hit
  · rename_i r bullet src known _
    have valid := right _ _ known
    dsimp only at hit
    split at hit
    · rename_i b line rest
      split at hit
      · rename_i ok
        obtain ⟨rfl, tail, isBullet, isProse, single, first, solid, settled, word, plain⟩ := ok
        split at hit
        · rename_i after found
          obtain ⟨tokens, read, hit⟩ := Option.bind_eq_some_iff.mp hit
          obtain ⟨rfl, nothing⟩ := inside_correct p.inner q reads links _ _ _ read
          have parts : src ++ chunk =
              (src ++ chunk).takeWhile (· != 10) ++ 10 :: b :: 32 :: line := by
            rw [← rest, takeWhile_append_dropWhile]
          generalize (src ++ chunk).takeWhile (· != 10) = text at *
          obtain ⟨whole, item, still⟩ := p.next links b text line after isBullet isProse single
            first solid settled nothing word plain found
          have result := join_correct g p links r old _ _ _ out valid none whole still
            (by simpa [Siblings.render] using (item _).symm) hit
          rw [valid.1, tail]
          simpa only [append_assoc, parts, cons_append, nil_append] using result
        · contradiction
      · contradiction
    · contradiction
  · contradiction

/-! ## One line inside an item -/

/-- In an item, a line of prose is a text token with the spans of a paragraph. -/
structure Lines {Row : Type} (parts : Quick.Parts g Row) where
  text : Text → List Token → Token
  line : ∀ links raw, prose g.unicode raw = true → 10 ∉ raw → raw.head? ≠ some 32 →
    p.inner.parse links raw = [text raw (parts.inline links raw)] ∧ p.inner.defs raw = p.inner.empty

/-- extendInline in a list: the spans before the last cut in the line stay. -/
def growLine {Row : Type} (parts : Quick.Parts g Row) (l : Lines g p parts)
    (texts : Text → List Text) :
    Whole.Quick Token Links := fun links old _ chunk =>
  let more := old ++ chunk
  if prose g.unicode more = true ∧ 10 ∉ more ∧
      more.head? ≠ some 32 ∧ Quick.text more = more then
    some [l.text more (Quick.resumed g parts links (texts old) more)]
  else none

theorem growLine_reads {Row : Type} (parts : Quick.Parts g Row) (l : Lines g p parts)
    (texts : Text → List Text) : Reads p.inner (growLine g p parts l texts) := by
  intro links old chunk out _ found
  unfold growLine at found
  dsimp only at found
  split at found
  · rename_i ok
    obtain ⟨after, single, start, same⟩ := ok
    obtain ⟨shown, none⟩ := l.line links _ after single start
    refine ⟨?_, none⟩
    rw [shown, ← Option.some.inj found,
      Quick.resumed_correct g parts links, same]
  · contradiction

end Incremental.Lists
