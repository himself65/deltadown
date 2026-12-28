import Incremental.Cut
import Incremental.FenceEnd
import Incremental.HtmlOpener
import Incremental.Plain
import Incremental.Tilde
import Incremental.Heading
import Incremental.RawHtml
import Incremental.Retry

/-!
# One theorem for the whole stream

The other files each study one fast path. Here all paths share one cursor and
one invariant, and `every_prefix` is about the complete stream: any list of
paths, tried in any order, with appends, replacements, resets and exceptions.

A path has one obligation, `Sound`: if it accepts a write on a valid cursor,
the new cursor is valid for the longer input. It may always decline, because
the last resort reads everything again. Seven paths meet the obligation here.
Six append to one open block, and for them `Grows` is enough: it does not
mention the rest of the document. The seventh reads the text after the last cut.
All others are the parameter `rest`. The README lists them as not connected yet.

What a cut is and why it can move is in Cut.lean. What we assume about Marked is
the structure `Grammar`: one law about blocks that have ended, one about
definitions, and one for each open block. They speak about complete inputs. They
do not mention chunks, cursors or old results.
-/
namespace Incremental.Whole
open List

abbrev Text := List UInt16

/-- An unindented opening line with its LF. -/
def FenceOpener (marker : UInt16) (width : Nat) (header : Text) : Prop :=
  (marker = 96 ∨ marker = 126) ∧ 3 ≤ width ∧ ∃ info : Text,
    header = replicate width marker ++ info ++ [10] ∧ info.head? ≠ some marker ∧
    10 ∉ info ∧ (marker = 96 → 96 ∉ info)

/-- What we assume about Marked. Each block law is about an input that is only
this block. -/
structure Grammar (Token Links : Type) extends Cut.Reader Token Links where
  /-- The code token with this opening line, raw and text. -/
  code : Text → Text → Text → Token
  /-- The HTML token with this raw, which is its text as well. -/
  html : Text → Token
  /-- The paragraph with this raw and one text token. -/
  plain : Text → Token
  /-- The heading with this marker, raw and one text token. -/
  heading : Text → Text → Text → Token
  /-- Which code points are letters, marks and numbers. -/
  unicode : Plain.Unicode
  /-- A fence without a closing line runs to the end of the input. -/
  fence : ∀ links marker width header body, FenceOpener marker width header →
    FenceEnd.closes marker width body = false →
    parse links (header ++ body) =
      [code header (header ++ body) (Fence.parseOpen header body).text] ∧
    defs (header ++ body) = empty
  /-- So does a raw HTML block without an end tag and two final blank lines. -/
  rawHtml : ∀ links body, RawHtml.Opener body → RawHtml.isOpen body = true →
    parse links body = [html body] ∧ defs body = empty
  /-- All other tags start a block that runs up to a blank line. -/
  htmlGap : ∀ links body, HtmlOpener.opener body = true → ¬ HtmlGap.Gap body →
    parse links body = [html body] ∧ defs body = empty
  /-- A line of plain text is one paragraph. -/
  plainLine : ∀ links body, Plain.line unicode body = true →
    parse links body = [plain body] ∧ defs body = empty
  /-- So is a line of ASCII text in which no marker can close another. -/
  asciiLine : ∀ links body, Tilde.valid body = true →
    parse links body = [plain body] ∧ defs body = empty
  /-- A marker and plain text are one heading. Spaces at the end are not in its text. -/
  headingLine : ∀ links marker body, Heading.title unicode marker body = true →
    parse links (marker ++ body) =
      [heading marker (marker ++ body) (ListTail.full body).body] ∧
    defs (marker ++ body) = empty

/-- The block after the last cut. -/
inductive Block where
  | fence (marker : UInt16) (width : Nat) (header : Text) (state : Fence.Guarded)
  | rawHtml (state : RawHtml.State)
  | htmlGap (state : HtmlGap.State)
  | plain (state : Plain.State)
  | ascii (raw : Text) (state : Tilde.Cursor)
  | heading (marker : Text) (state : Heading.State)

/-- The part of a cursor after the last cut. -/
inductive Live (Token : Type) where
  /-- Everything was read again, and there is no cut. -/
  | closed (tokens : List Token)
  /-- These are the tokens of this tail alone. -/
  | tail (src : Text) (tokens : List Token)
  | block (state : Block)

structure Cursor (Token Links : Type) where
  tokens : List Token
  links : Links
  labels : Cut.Labels
  live : Live Token

variable {Token Links : Type} (g : Grammar Token Links)

/-- The raw of an open block and the token that it shows. -/
def Block.shown : Block → Text × Token
  | .fence _ _ header s => (s.token.raw, g.code header s.token.raw s.token.text)
  | .rawHtml s => (s.raw, g.html s.raw)
  | .htmlGap s => (s.raw, g.html s.raw)
  | .plain s => (s.raw, g.plain s.raw)
  | .ascii raw _ => (raw, g.plain raw)
  | .heading marker s =>
    let shown := ListTail.heading marker s.tail
    (shown.1, g.heading marker shown.1 shown.2)

/-- What the stream shows for a cursor. -/
def view (c : Cursor Token Links) : List Token × Links :=
  (c.tokens ++ match c.live with
    | .closed tokens => tokens
    | .tail _ tokens => tokens
    | .block b => [(b.shown g).2], c.links)

/-- The block is open and its state describes exactly this text. -/
def Open (body : Text) : Block → Prop
  | .fence marker width header s => ∃ inner, body = header ++ inner ∧
      FenceOpener marker width header ∧ FenceEnd.closes marker width inner = false ∧
      Fence.trailing marker inner < width ∧ s = Fence.whole marker header inner
  | .rawHtml s => RawHtml.Opener body ∧ RawHtml.isOpen body = true ∧ s = RawHtml.full body
  | .htmlGap s => HtmlOpener.opener body = true ∧ HtmlGap.full body = some s
  | .plain s => Plain.line g.unicode body = true ∧ s = Plain.full body
  | .ascii raw s => raw = body ∧ Tilde.valid raw = true ∧ s = Tilde.cursor raw
  | .heading marker s => ∃ text, body = marker ++ text ∧
      Heading.title g.unicode marker text = true ∧ s = Heading.full marker text

/-- An open block shows what Marked reads in its text alone. -/
theorem open_correct {body : Text} {b : Block} (isOpen : Open g body b) (links : Links) :
    g.parse links body = [(b.shown g).2] ∧ g.defs body = g.empty ∧ (b.shown g).1 = body := by
  cases b with
  | fence marker width header s =>
    obtain ⟨inner, rfl, opener, still, _, rfl⟩ := isOpen
    obtain ⟨tokens, none⟩ := g.fence links marker width header inner opener still
    exact ⟨tokens, none, rfl⟩
  | rawHtml s =>
    obtain ⟨opener, still, rfl⟩ := isOpen
    obtain ⟨tokens, none⟩ := g.rawHtml links body opener still
    exact ⟨tokens, none, rfl⟩
  | htmlGap s =>
    obtain ⟨opener, state⟩ := isOpen
    obtain ⟨clean, rfl⟩ :=
      (HtmlGap.full_open body (HtmlOpener.opener_angle body opener) s).mp state
    obtain ⟨tokens, none⟩ := g.htmlGap links body opener clean
    exact ⟨tokens, none, rfl⟩
  | plain s =>
    obtain ⟨isLine, rfl⟩ := isOpen
    obtain ⟨tokens, none⟩ := g.plainLine links body isLine
    exact ⟨tokens, none, rfl⟩
  | ascii raw s =>
    obtain ⟨rfl, isLine, rfl⟩ := isOpen
    obtain ⟨tokens, none⟩ := g.asciiLine links raw isLine
    exact ⟨tokens, none, rfl⟩
  | heading marker s =>
    obtain ⟨text, rfl, isTitle, rfl⟩ := isOpen
    obtain ⟨tokens, none⟩ := g.headingLine links marker text isTitle
    simp only [Block.shown, Heading.shown]
    exact ⟨tokens, none, trivial⟩

/-- The cursor describes exactly this input. -/
def Inv (src : Text) (c : Cursor Token Links) : Prop :=
  match c.live with
  | .closed _ => view g c = g.lex src
  | .tail tail tokens => ∃ before, src = before ++ tail ∧
      Cut.Cut g.toReader c.labels.isSealed before tail c.tokens c.links ∧
      c.labels.Valid g.toReader src c.links ∧ c.labels.known = true ∧
      g.defs tail = g.empty ∧ tokens = g.parse c.links tail
  | .block b => ∃ before body, src = before ++ body ∧
      Cut.Cut g.toReader c.labels.isSealed before body c.tokens c.links ∧
      c.labels.Valid g.toReader src c.links ∧ c.labels.known = true ∧ Open g body b

/-- A valid cursor shows a fresh parse. -/
theorem view_correct (src : Text) (c : Cursor Token Links) (valid : Inv g src c) :
    view g c = g.lex src := by
  obtain ⟨tokens, links, labels, live⟩ := c
  cases live with
  | closed => exact valid
  | tail tail shown =>
    obtain ⟨before, rfl, cut, seen, known, none, same⟩ := valid
    dsimp only at same
    subst same
    exact (Cut.read cut (Cut.Labels.free seen known none)).symm
  | block b =>
    obtain ⟨before, body, rfl, cut, seen, known, isOpen⟩ := valid
    obtain ⟨shown, none, _⟩ := open_correct g isOpen links
    simp only at cut seen known
    rw [Cut.read cut (Cut.Labels.free seen known none), shown]
    rfl

abbrev Path (Token Links : Type) := Cursor Token Links → Text → Option (Cursor Token Links)

/-- The only obligation of a path. -/
def Sound (p : Path Token Links) : Prop :=
  ∀ src c chunk next, Inv g src c → p c chunk = some next → Inv g (src ++ chunk) next

/-- Additional runtime guards need no proof. -/
theorem guarded (p : Path Token Links) (sound : Sound g p)
    (guard : Cursor Token Links → Text → Bool) :
    Sound g fun c chunk => if guard c chunk then p c chunk else none := by
  intro src c chunk next valid accepted
  dsimp only at accepted
  split at accepted
  · exact sound src c chunk next valid accepted
  · contradiction

/-- A path that only looks at the open block. -/
abbrev Append := Block → Text → Option Block

/-- Its obligation does not mention the rest of the document. -/
def Grows (p : Append) : Prop :=
  ∀ body b chunk next, Open g body b → p b chunk = some next → Open g (body ++ chunk) next

/-- Such a path can run after every cut if no label reaches across. -/
def within (p : Append) : Path Token Links := fun c chunk =>
  match c.live with
  | .block b =>
    let labels := c.labels.next chunk
    if labels.known then (p b chunk).map fun next => { c with labels, live := .block next }
    else none
  | _ => none

theorem within_sound (p : Append) (grows : Grows g p) :
    Sound g (within (Token := Token) (Links := Links) p) := by
  rintro src ⟨tokens, links, labels, live⟩ chunk next valid accepted
  cases live with
  | closed | tail => contradiction
  | block b =>
    obtain ⟨before, body, rfl, cut, seen, _, isOpen⟩ := valid
    dsimp only [within] at accepted
    split at accepted
    · rename_i known
      obtain ⟨after, hit, rfl⟩ := Option.map_eq_some_iff.mp accepted
      exact ⟨before, body ++ chunk, by simp, Cut.extend cut chunk,
        Cut.Labels.next_valid seen chunk, known, grows body b chunk after isOpen hit⟩
    · contradiction

def fenceAppend : Append
  | .fence marker width header s, chunk =>
    (Fence.guardedWrite marker width s chunk).map (.fence marker width header)
  | _, _ => none

def rawHtmlAppend : Append
  | .rawHtml s, chunk => (RawHtml.write s chunk).map .rawHtml
  | _, _ => none

def htmlGapAppend : Append
  | .htmlGap s, chunk => (HtmlGap.write (some s) chunk).map .htmlGap
  | _, _ => none

def plainAppend (unicode : Plain.Unicode) : Append
  | .plain s, chunk => (Plain.write unicode s chunk).map .plain
  | _, _ => none

def asciiAppend : Append
  | .ascii raw s, chunk => (Tilde.step s chunk).map (.ascii (raw ++ chunk))
  | _, _ => none

def headingAppend (unicode : Plain.Unicode) : Append
  | .heading marker s, chunk => (Heading.write unicode s chunk).map (.heading marker)
  | _, _ => none

theorem fence_grows : Grows g fenceAppend := by
  rintro body b chunk next isOpen accepted
  cases b with
  | rawHtml | htmlGap | plain | ascii | heading => contradiction
  | fence marker width header s =>
    obtain ⟨inner, rfl, opener, still, short, rfl⟩ := isOpen
    simp only [fenceAppend, Fence.guardedWrite, Fence.whole, Option.map_map,
      Option.map_eq_some_iff, Function.comp_apply] at accepted
    obtain ⟨count, hit, rfl⟩ := accepted
    have after := FenceEnd.keeps_open marker width inner chunk count short still hit
    have tail : count = Fence.trailing marker (inner ++ chunk) ∧ count < width :=
      FenceEnd.scan_count marker width inner chunk count short hit
    refine ⟨inner ++ chunk, by simp, opener, after, tail.1 ▸ tail.2, ?_⟩
    rw [Fence.write_correct, tail.1]
    rfl

theorem rawHtml_grows : Grows g rawHtmlAppend := by
  rintro body b chunk next isOpen accepted
  cases b with
  | fence | htmlGap | plain | ascii | heading => contradiction
  | rawHtml s =>
    obtain ⟨opener, still, rfl⟩ := isOpen
    simp only [rawHtmlAppend, RawHtml.write_correct body chunk still] at accepted
    split at accepted
    · rename_i after
      cases Option.some.inj accepted
      exact ⟨RawHtml.opener_append body chunk opener, after, rfl⟩
    · contradiction

theorem htmlGap_grows : Grows g htmlGapAppend := by
  rintro body b chunk next isOpen accepted
  cases b with
  | fence | rawHtml | plain | ascii | heading => contradiction
  | htmlGap s =>
    obtain ⟨opener, state⟩ := isOpen
    simp only [htmlGapAppend, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    rw [← state, HtmlGap.write_correct body chunk (HtmlOpener.opener_angle body opener)] at hit
    exact ⟨HtmlOpener.opener_append body chunk opener, hit⟩

theorem plain_grows : Grows g (plainAppend g.unicode) := by
  rintro body b chunk next isOpen accepted
  cases b with
  | fence | rawHtml | htmlGap | ascii | heading => contradiction
  | plain s =>
    obtain ⟨isLine, rfl⟩ := isOpen
    simp only [plainAppend, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    exact Plain.write_correct g.unicode body chunk after isLine hit

theorem ascii_grows : Grows g asciiAppend := by
  rintro body b chunk next isOpen accepted
  cases b with
  | fence | rawHtml | htmlGap | plain | heading => contradiction
  | ascii raw s =>
    obtain ⟨rfl, isLine, rfl⟩ := isOpen
    simp only [asciiAppend, Tilde.step_exact raw chunk isLine, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    split at hit
    · rename_i still
      exact ⟨rfl, still, (Option.some.inj hit).symm⟩
    · contradiction

theorem heading_grows : Grows g (headingAppend g.unicode) := by
  rintro body b chunk next isOpen accepted
  cases b with
  | fence | rawHtml | htmlGap | plain | ascii => contradiction
  | heading marker s =>
    obtain ⟨text, rfl, isTitle, rfl⟩ := isOpen
    simp only [headingAppend, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    obtain ⟨still, rfl⟩ := Heading.write_correct g.unicode marker text chunk after isTitle hit
    exact ⟨text ++ chunk, by simp, still, rfl⟩

variable [DecidableEq Links]

/-- A faster way to read the text after the last cut. It knows the old text, the
tokens of the old text and the new text. What a runtime cursor caches is a
function of the old text. -/
abbrev Quick (Token Links : Type) := Links → Text → List Token → Text → Option (List Token)

/-- Its obligation: the same tokens as Marked. The rest of the document is absent. -/
def Reads (q : Quick Token Links) : Prop :=
  ∀ links old chunk out, g.defs old = g.empty → q links old (g.parse links old) chunk = some out →
    out = g.parse links (old ++ chunk) ∧ g.defs (old ++ chunk) = g.empty

/-- Every such reader is a path of the stream. -/
def reading (q : Quick Token Links) : Path Token Links := fun c chunk =>
  let labels := c.labels.next chunk
  let read (old : Text) (tokens : List Token) :=
    if labels.known then (q c.links old tokens chunk).map fun out =>
      { c with labels, live := .tail (old ++ chunk) out }
    else none
  match c.live with
  | .closed _ => none
  | .tail old tokens => read old tokens
  | .block b => read (b.shown g).1 [(b.shown g).2]

omit [DecidableEq Links] in
theorem reading_sound (q : Quick Token Links) (reads : Reads g q) : Sound g (reading g q) := by
  rintro src ⟨tokens, links, labels, live⟩ chunk next valid accepted
  have all (before old : Text) (same : src = before ++ old)
      (cut : Cut.Cut g.toReader labels.isSealed before old tokens links)
      (seen : labels.Valid g.toReader src links) (none : g.defs old = g.empty)
      (hit : (if (labels.next chunk).known then (q links old (g.parse links old) chunk).map fun out =>
          (⟨tokens, links, labels.next chunk, .tail (old ++ chunk) out⟩ : Cursor Token Links)
        else .none) = some next) : Inv g (src ++ chunk) next := by
    split at hit
    · rename_i known
      obtain ⟨out, found, rfl⟩ := Option.map_eq_some_iff.mp hit
      obtain ⟨shown, still⟩ := reads links old chunk out none found
      exact ⟨before, by simp [same], Cut.extend cut chunk, Cut.Labels.next_valid seen chunk,
        known, still, shown⟩
    · contradiction
  cases live with
  | closed => contradiction
  | tail old shown =>
    obtain ⟨before, same, cut, seen, _, none, tokens⟩ := valid
    dsimp only at tokens
    subst tokens
    exact all before old same cut seen none accepted
  | block b =>
    obtain ⟨before, body, same, cut, seen, _, isOpen⟩ := valid
    obtain ⟨shown, none, raw⟩ := open_correct g isOpen links
    dsimp only [reading] at accepted
    rw [raw, ← shown] at accepted
    exact all before body same cut seen none accepted

/-- Give the text after the last cut to Marked, without the text before it. -/
def readTail : Quick Token Links := fun links old _ chunk =>
  if g.defs (old ++ chunk) = g.empty then some (g.parse links (old ++ chunk)) else none

theorem tail_reads : Reads g (readTail g) := by
  intro links old chunk out _ found
  unfold readTail at found
  split at found
  · rename_i none
    exact ⟨(Option.some.inj found).symm, none⟩
  · contradiction

/-- The last resort reads everything and starts without a cut. -/
def fresh (src : Text) : Cursor Token Links :=
  ⟨(g.lex src).1, (g.lex src).2, Cut.Labels.first src, .closed []⟩

omit [DecidableEq Links] in
theorem fresh_valid (src : Text) : Inv g src (fresh g src) := by
  simp [Inv, view, fresh]

/-- Looking for a cut and an open block after a write. It may not change what is shown. -/
def Settles (settle : Text → Cursor Token Links → Cursor Token Links) : Prop :=
  ∀ src c, Inv g src c → Inv g src (settle src c)

/-- A document without definitions is itself a tail. -/
def begin (src : Text) (c : Cursor Token Links) : Cursor Token Links :=
  match c.live with
  | .closed _ =>
    if g.defs src = g.empty then
      ⟨[], g.empty, Cut.Labels.first src, .tail src (g.parse g.empty src)⟩ else c
  | _ => c

theorem begin_settles : Settles g (begin g) := by
  rintro src ⟨tokens, links, labels, live⟩ valid
  cases live with
  | tail | block => exact valid
  | closed =>
    dsimp only [begin]
    split
    · rename_i none
      exact ⟨[], rfl, Cut.start g.toReader src, Cut.Labels.first_valid src,
        by simp [Cut.Labels.known, Cut.Labels.first], none, rfl⟩
    · exact valid

/-- Move the cut behind the first `count` tokens of the tail, if the rules allow it. -/
def moveCut (count : Text → Nat) (_ : Text) (c : Cursor Token Links) : Cursor Token Links :=
  match c.live with
  | .tail src shown =>
    let first : List Token := shown.take (count src)
    let rest : List Token := shown.drop (count src)
    let length := (Cut.raws g.raw first).length
    let labels : Cut.Labels := { c.labels with
      isSealed := c.labels.isSealed && Cut.closed (Cut.raws g.raw first) }
    let tail : Text := src.drop length
    if c.links = g.empty ∧ Cut.raws g.raw first <+: src ∧ Cut.Quiet (Cut.raws g.raw first) ∧
        (Cut.ends g.kind g.raw g.leaks first tail ||
          Cut.stops g.kind g.raw g.leaks first (rest.head?.map g.kind) tail) = true ∧ labels.known = true ∧ g.defs tail = g.empty then
      ⟨c.tokens ++ first, c.links, labels, .tail tail rest⟩
    else c
  | _ => c

theorem moveCut_settles (count : Text → Nat) : Settles g (moveCut g count) := by
  rintro src ⟨tokens, links, labels, live⟩ valid
  cases live with
  | closed | block => exact valid
  | tail old shown =>
    dsimp only [moveCut]
    split
    · rename_i ok
      obtain ⟨rfl, starts, quiet, stop, known, none⟩ := ok
      obtain ⟨before, rfl, cut, seen, _, whole, same⟩ := valid
      dsimp only at same
      subst same
      have shown := (take_append_drop (count old) (g.parse g.empty old)).symm
      generalize take (count old) (g.parse g.empty old) = first at *
      generalize drop (count old) (g.parse g.empty old) = rest at *
      obtain ⟨tail, rfl⟩ := starts
      simp only [drop_left] at stop none ⊢
      have next := Cut.advance cut whole quiet shown stop
      refine ⟨before ++ Cut.raws g.raw first, by simp, next, by simpa [Cut.Labels.Valid] using seen,
        known, none, ?_⟩
      refine Cut.advance_rest whole quiet shown stop ?_
      simp only [Cut.Labels.known, Bool.or_eq_true, Bool.and_eq_true] at known
      rcases known with quiet | ⟨_, isClosed⟩
      · exact Or.inl fun found => (seen.1 quiet).2 (infix_append_of_infix_right found)
      · exact Or.inr ⟨isClosed, none⟩
    · exact valid

/-- Recognize the only block of the tail. `find` can use any test, but the block
has to be open. -/
def enter (find : Text → Option Block) (_ : Text) (c : Cursor Token Links) : Cursor Token Links :=
  match c.live with
  | .tail src _ => match find src with
    | some b => { c with live := .block b }
    | none => c
  | _ => c

omit [DecidableEq Links] in
theorem enter_settles (find : Text → Option Block)
    (right : ∀ src b, find src = some b → Open g src b) : Settles g (enter find) := by
  rintro src ⟨tokens, links, labels, live⟩ valid
  cases live with
  | closed | block => exact valid
  | tail old shown =>
    dsimp only [enter]
    split
    · rename_i b found
      obtain ⟨before, same, cut, seen, known, _⟩ := valid
      exact ⟨before, old, same, cut, seen, known, right old b found⟩
    · exact valid

omit [DecidableEq Links] in
/-- A fence is open if no complete run follows the first line. -/
theorem open_fence (marker : UInt16) (width : Nat) (header body : Text)
    (opener : FenceOpener marker width header) (clean : ¬ replicate width marker <:+: body) :
    Open g (header ++ body) (.fence marker width header (Fence.whole marker header body)) :=
  ⟨body, rfl, opener, FenceEnd.clean_open marker width body clean,
    FenceEnd.clean_short marker width body clean, rfl⟩

omit [DecidableEq Links] in
theorem open_htmlGap (body : Text) (opener : HtmlOpener.opener body = true)
    (clean : ¬ HtmlGap.Gap body) :
    Open g body (.htmlGap ⟨body, body, HtmlGap.pending body⟩) :=
  ⟨opener, (HtmlGap.full_open body (HtmlOpener.opener_angle body opener) _).mpr ⟨clean, rfl⟩⟩

section
omit [DecidableEq Links]
variable (settle : Text → Cursor Token Links → Cursor Token Links)
variable (paths : List (Path Token Links))

abbrev Cache (Token Links : Type) := Text × Cursor Token Links

def parse (src : Text) : Cache Token Links := (src, settle src (fresh g src))

/-- The first path that accepts wins. If none does, read everything. -/
def extend (s : Cache Token Links) (chunk : Text) : Cache Token Links :=
  let src := s.1 ++ chunk
  (src, settle src ((paths.findSome? fun p => p s.2 chunk).getD (fresh g src)))

def Good (src : Text) (s : Cache Token Links) : Prop := s.1 = src ∧ Inv g src s.2

theorem parse_good (settles : Settles g settle) (src : Text) :
    Good g src (parse g settle src) := ⟨rfl, settles _ _ (fresh_valid g src)⟩

theorem extend_good (settles : Settles g settle) (sound : ∀ p ∈ paths, Sound g p)
    {src : Text} {s : Cache Token Links} (good : Good g src s) (chunk : Text) :
    Good g (src ++ chunk) (extend g settle paths s chunk) := by
  obtain ⟨rfl, valid⟩ := good
  refine ⟨rfl, settles _ _ ?_⟩
  cases found : paths.findSome? (fun p => p s.2 chunk) with
  | none => exact fresh_valid g _
  | some next =>
    obtain ⟨p, known, hit⟩ := exists_of_findSome?_eq_some found
    exact sound p known _ _ _ _ valid hit

/-- The raw source and the split CRLF are always current. After an exception
the cache can hold anything until the next successful call. -/
def Valid (src : Text) (s : Retry.State (Cache Token Links)) : Prop :=
  s.source = src ∧ s.previousCR = Normalize.endsCR src ∧
  (s.failed = false → Good g (Normalize.whole src) s.cache)

variable (settles : Settles g settle) (sound : ∀ p ∈ paths, Sound g p)
include settles sound

private theorem write_valid {src : Text} {s : Retry.State (Cache Token Links)}
    (valid : Valid g src s) (chunk : Text) (failure : Option (Cache Token Links)) :
    Valid g (src ++ chunk)
      (Retry.write (parse g settle) (extend g settle paths) s chunk failure) := by
  obtain ⟨rfl, carry, good⟩ := valid
  by_cases retry : s.failed
  · cases failure <;>
      simp [Retry.write, Retry.replay s retry, Normalize.reference, retry, Valid,
        parse_good g settle settles]
  have healthy := Bool.eq_false_iff.mpr retry
  obtain ⟨cr, norm⟩ := Retry.delta_correct s chunk healthy carry
  unfold Retry.write
  dsimp only
  split
  · rename_i empty
    simp at empty
    simp [Valid, cr, ← norm, empty.1, good empty.2]
  · cases failure with
    | some stale => simp [Valid, cr]
    | none =>
      have next := extend_good g settle paths settles sound (good healthy) (Retry.input s chunk).text
      rw [norm] at next
      simpa [Valid, cr, healthy] using next

omit sound in
private theorem reset_valid : Valid g [] (Retry.reset (parse g settle)) := by
  simpa [Valid, Retry.reset, Normalize.whole, Normalize.endsCR] using
    parse_good g settle settles []

private theorem step_valid {src : Text} {s : Retry.State (Cache Token Links)}
    (valid : Valid g src s) (call : Retry.Call (Cache Token Links)) :
    Valid g (Retry.consume src call)
      (Retry.step (parse g settle) (extend g settle paths) s call) := by
  cases call with
  | clear => exact reset_valid g settle settles
  | append chunk failure => exact write_valid g settle paths settles sound valid chunk failure
  | snapshot input failure =>
    simp only [Retry.step, Retry.update, Retry.consume]
    split
    · rename_i appends
      have exactSource : src ++ input.drop s.source.length = input := by
        rw [← valid.1]
        exact prefix_iff_eq_append.mp appends
      simpa only [exactSource] using write_valid g settle paths settles sound valid
        (input.drop s.source.length) failure
    · simpa using write_valid g settle paths settles sound
        (reset_valid g settle settles) input failure

/-- After every call that did not throw, the stream shows a fresh parse of
everything it was given. -/
theorem stream_correct (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (s : Retry.State (Cache Token Links))
    (run : s = (calls.take n).foldl (Retry.step (parse g settle) (extend g settle paths))
      (Retry.reset (parse g settle))) (healthy : s.failed = false) :
    view g s.cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) := by
  subst run
  generalize calls.take n = steps at *
  have all (src : Text) (s : Retry.State (Cache Token Links)) (valid : Valid g src s) :
      Valid g (steps.foldl Retry.consume src)
        (steps.foldl (Retry.step (parse g settle) (extend g settle paths)) s) := by
    clear healthy
    induction steps generalizing src s with
    | nil => exact valid
    | cons call rest ih => exact ih _ _ (step_valid g settle paths settles sound valid call)
  exact view_correct g _ _ ((all [] _ (reset_valid g settle settles)).2.2 healthy).2

end

/-- The connected paths and all others. Marked reads the tail only if they decline. -/
def paths (rest : List (Path Token Links)) : List (Path Token Links) :=
  within fenceAppend :: within rawHtmlAppend :: within htmlGapAppend ::
    within (plainAppend g.unicode) :: within asciiAppend :: within (headingAppend g.unicode) ::
    (rest ++ [reading g (readTail g)])

/-- Start at the beginning, move the cut and look for an open block, then
anything else. -/
def settled (count : Text → Nat) (find : Text → Option Block)
    (more : Text → Cursor Token Links → Cursor Token Links)
    (src : Text) (c : Cursor Token Links) : Cursor Token Links :=
  more src (enter find src (moveCut g count src (begin g src c)))

/-- What is still open is visible in the premises: `Settles` for `more`, which
stands for the other rules for cuts, and `Sound` for each path in `rest`. -/
theorem every_prefix (count : Text → Nat) (find : Text → Option Block)
    (more : Text → Cursor Token Links → Cursor Token Links) (rest : List (Path Token Links))
    (right : ∀ src b, find src = some b → Open g src b) (settles : Settles g more)
    (sound : ∀ p ∈ rest, Sound g p)
    (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (s : Retry.State (Cache Token Links))
    (run : s = (calls.take n).foldl
      (Retry.step (parse g (settled g count find more))
        (extend g (settled g count find more) (paths g rest)))
      (Retry.reset (parse g (settled g count find more)))) (healthy : s.failed = false) :
    view g s.cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) := by
  refine stream_correct g _ _ ?_ ?_ calls n s run healthy
  · intro src c valid
    exact settles src _ (enter_settles g find right src _
      (moveCut_settles g count src _ (begin_settles g src c valid)))
  · intro p known
    simp only [paths, mem_cons, mem_append, not_mem_nil, or_false] at known
    rcases known with rfl | rfl | rfl | rfl | rfl | rfl | other | rfl
    · exact within_sound g _ (fence_grows g)
    · exact within_sound g _ (rawHtml_grows g)
    · exact within_sound g _ (htmlGap_grows g)
    · exact within_sound g _ (plain_grows g)
    · exact within_sound g _ (ascii_grows g)
    · exact within_sound g _ (heading_grows g)
    · exact sound p other
    · exact reading_sound g _ (tail_reads g)

end Incremental.Whole
