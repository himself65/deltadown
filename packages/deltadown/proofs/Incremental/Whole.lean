import Incremental.Cut
import Incremental.FenceEnd
import Incremental.HtmlOpener
import Incremental.Plain
import Incremental.Tilde
import Incremental.Heading
import Incremental.RawHtml
import Incremental.Relink
import Incremental.Retry

/-!
# One theorem for the whole stream

The other files each study one fast path. Here all paths share one cursor and
one invariant, and `every_prefix` is about the complete stream: any list of
paths, tried in any order, with appends, replacements, resets and exceptions.

A path has one obligation, `Sound`: if it accepts a write on a valid cursor,
the new cursor is valid for the longer input. It may always decline, because
the last resort reads everything again. Eight paths meet the obligation here.
Six append to one open block, and for them `Grows` is enough: it does not
mention the rest of the document. The seventh reads the text after the last cut, and
the eighth does so while a definition can still change. All others are the parameter
`rest`. Complete.lean fills it with the paths of the other files.

What a cut is and why it can move is in Cut.lean. A cut also stays if the text
after it changes the dictionary or is replaced. Then the tokens before it are
linked again (Relink.lean) and `reread` reads the new text. What we assume about
Marked is the structure `Grammar`: two laws about blocks that have ended, two
about jobs, and one for each open block. They speak about complete inputs. They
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
  /-- The text jobs in a token, for a changed dictionary. -/
  jobs : Relink.Jobs toReader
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
  /-- The text after the cut can define links. The stream is in recovery. -/
  | pending (src : Text) (tokens : List Token)
  /-- It defines nothing. These are its tokens. -/
  | tail (src : Text) (tokens : List Token)
  | block (state : Block)

structure Cursor (Token Links : Type) where
  /-- The tokens before the cut. -/
  tokens : List Token
  links : Links
  /-- The definitions before the cut. -/
  own : Links
  labels : Cut.Labels
  /-- The tokens before the cut can be linked again. -/
  wide : Bool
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
    | .pending _ tokens => tokens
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

/-- With another dictionary the tokens before the cut are linked again. -/
def Relinks (prior : Links → List Token) : Prop :=
  ∀ old new out, g.jobs.relink old new (prior old) = some out → out = prior new

/-- Every label has the same target in both. A definition that comes again changes nothing. -/
def Same (a b : Links) : Prop := ∀ k, (g.jobs.dict a).lookup k = (g.jobs.dict b).lookup k

/-- The dictionaries for which the cut is known to be safe. -/
def Cursor.known (c : Cursor Token Links) (l : Links) : Prop := c.wide = true ∨ Same g l c.links

/-- What holds at the cut, for the text after it. -/
structure Base (c : Cursor Token Links) (before tail : Text) (prior : Links → List Token) : Prop where
  cut : Cut.Cut g.toReader (c.known g) c.labels.isSealed before tail prior c.own
  tokens : c.tokens = prior c.links
  relinks : c.wide = true → Relinks g prior
  labels : c.labels.Valid tail
  free : Cut.Local c.labels.isSealed tail
  links : c.links = g.merge c.own (g.defs tail)

/-- The cursor describes exactly this input. -/
def Inv (src : Text) (c : Cursor Token Links) : Prop :=
  ∃ before tail prior, src = before ++ tail ∧ Base g c before tail prior ∧ match c.live with
    | .pending text tokens => text = tail ∧ tokens = g.parse c.links tail
    | .tail text tokens => text = tail ∧ tokens = g.parse c.links tail ∧ g.defs tail = g.empty
    | .block b => Open g tail b

/-- A valid cursor shows a fresh parse. -/
theorem view_correct (src : Text) (c : Cursor Token Links) (valid : Inv g src c) :
    view g c = g.lex src := by
  obtain ⟨tokens, links, own, labels, wide, live⟩ := c
  obtain ⟨before, tail, prior, rfl, base, shown⟩ := valid
  have same := base.links
  have first := base.tokens
  dsimp only at same first
  have whole := Cut.read base.cut base.free (.inr fun _ => by rw [same])
  dsimp only at whole
  rw [← same, ← first] at whole
  rw [whole]
  cases live with
  | pending => simp [view, shown.2]
  | tail => simp [view, shown.2.1]
  | block b => simp [view, (open_correct g shown links).1]

/-- A path knows the text so far, the cursor and the new text. -/
abbrev Path (Token Links : Type) :=
  Text → Cursor Token Links → Text → Option (Cursor Token Links)

/-- The only obligation of a path. -/
def Sound (p : Path Token Links) : Prop :=
  ∀ src c chunk next, Inv g src c → p src c chunk = some next → Inv g (src ++ chunk) next

/-- Additional runtime guards need no proof. -/
theorem guarded (p : Path Token Links) (sound : Sound g p)
    (guard : Cursor Token Links → Text → Bool) :
    Sound g fun src c chunk => if guard c chunk then p src c chunk else none := by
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
def within (p : Append) : Path Token Links := fun _ c chunk =>
  match c.live with
  | .block b =>
    let labels := c.labels.next chunk
    if labels.clear then (p b chunk).map fun next => { c with labels, live := .block next }
    else none
  | _ => none

/-- The cut stays if the new text defines nothing. -/
theorem Base.append {g : Grammar Token Links} {c : Cursor Token Links} {before tail : Text}
    {prior : Links → List Token} (base : Base g c before tail prior) (chunk : Text)
    (clear : (c.labels.next chunk).clear = true) (old : g.defs tail = g.empty)
    (none : g.defs (tail ++ chunk) = g.empty) (live : Live Token) :
    Base g { c with labels := c.labels.next chunk, live } before (tail ++ chunk) prior where
  cut := Cut.extend base.cut chunk
  tokens := base.tokens
  relinks := base.relinks
  labels := Cut.Labels.next_valid base.labels chunk
  free := Cut.Labels.free (Cut.Labels.next_valid base.labels chunk) clear
  links := by rw [none, ← old]; exact base.links

theorem within_sound (p : Append) (grows : Grows g p) :
    Sound g (within (Token := Token) (Links := Links) p) := by
  rintro src c chunk next ⟨before, tail, prior, rfl, base, shown⟩ accepted
  unfold within at accepted
  split at accepted
  · rename_i b live
    rw [live] at shown
    dsimp only at accepted shown
    split at accepted
    · rename_i clear
      obtain ⟨after, hit, rfl⟩ := Option.map_eq_some_iff.mp accepted
      have isOpen := grows tail b chunk after shown hit
      exact ⟨before, tail ++ chunk, prior, by simp, base.append chunk clear
        (open_correct g shown c.links).2.1 (open_correct g isOpen c.links).2.1 _, isOpen⟩
    · contradiction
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

/-- The text after the cut and its tokens, if it defines nothing. -/
def Cursor.old (c : Cursor Token Links) : Option (Text × List Token) :=
  match c.live with
  | .pending _ _ => none
  | .tail old tokens => some (old, tokens)
  | .block b => some ((b.shown g).1, [(b.shown g).2])

omit [DecidableEq Links] in
theorem old_correct {src : Text} {c : Cursor Token Links} (valid : Inv g src c)
    {old : Text} {tokens : List Token} (hit : c.old g = some (old, tokens)) :
    ∃ before prior, src = before ++ old ∧ Base g c before old prior ∧
      tokens = g.parse c.links old ∧ g.defs old = g.empty := by
  obtain ⟨before, tail, prior, rfl, base, shown⟩ := valid
  unfold Cursor.old at hit
  split at hit <;> rename_i live <;> rw [live] at shown
  · contradiction
  · cases hit
    obtain ⟨rfl, same, none⟩ := shown
    exact ⟨before, prior, rfl, base, same, none⟩
  · cases hit
    obtain ⟨same, none, raw⟩ := open_correct g shown c.links
    rw [raw]
    exact ⟨before, prior, rfl, base, same.symm, none⟩

/-- Every such reader is a path of the stream. -/
def reading (q : Quick Token Links) : Path Token Links := fun _ c chunk =>
  let labels := c.labels.next chunk
  if labels.clear then (c.old g).bind fun (old, tokens) =>
    (q c.links old tokens chunk).map fun out =>
      { c with labels, live := .tail (old ++ chunk) out }
  else none

omit [DecidableEq Links] in
theorem reading_sound (q : Quick Token Links) (reads : Reads g q) : Sound g (reading g q) := by
  intro src c chunk next valid accepted
  unfold reading at accepted
  dsimp only at accepted
  split at accepted
  · rename_i clear
    obtain ⟨⟨old, tokens⟩, known, hit⟩ := Option.bind_eq_some_iff.mp accepted
    obtain ⟨before, prior, rfl, base, rfl, none⟩ := old_correct g valid known
    obtain ⟨out, found, rfl⟩ := Option.map_eq_some_iff.mp hit
    obtain ⟨shown, still⟩ := reads c.links old chunk out none found
    exact ⟨before, old ++ chunk, prior, by simp, base.append chunk clear none still _,
      rfl, shown, still⟩
  · contradiction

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

/-! ## Another text after the cut -/

/-- Keep the cut and read this text after it. If it changes the dictionary, the
tokens before the cut are linked again. -/
def reread (c : Cursor Token Links) (tail : Text) : Option (Cursor Token Links) :=
  let links := g.merge c.own (g.defs tail)
  let next (tokens : List Token) : Cursor Token Links :=
    { c with
      tokens, links
      labels := Cut.Labels.first c.labels.isSealed tail
      live := .pending tail (g.parse links tail) }
  if Cut.Local c.labels.isSealed tail then
    if Affected.changed (g.jobs.dict links) (g.jobs.dict c.links) = [] then some (next c.tokens)
    else if c.wide then (g.jobs.relink c.links links c.tokens).map next
    else none
  else none

omit [DecidableEq Links] in
theorem reread_correct {c next : Cursor Token Links} {before old tail : Text}
    {prior : Links → List Token} (base : Base g c before old prior)
    (follows : Cut.follows g.letter before old tail = true) (hit : reread g c tail = some next) :
    Inv g (before ++ tail) next := by
  have longer (other : Text) (h : Cut.follows g.letter before tail other = true) :=
    Cut.follows_trans before old tail other follows h
  unfold reread at hit
  dsimp only at hit
  split at hit
  · rename_i free
    split at hit
    · rename_i none
      cases hit
      have same : Same g (g.merge c.own (g.defs tail)) c.links := fun k =>
        Classical.byContradiction fun other => by
          have := (Affected.changed_iff _ _ k).mpr other
          rw [none] at this; contradiction
      refine ⟨before, tail, prior, rfl, ⟨?_, ?_, base.relinks, Cut.Labels.first_valid _ _, free,
        rfl⟩, rfl, rfl⟩
      · intro other h lbl
        obtain ⟨tokens, defs⟩ := base.cut other (longer other h) lbl
        exact ⟨fun l known => tokens l (known.imp id fun h k => (h k).trans (same k)), defs⟩
      · obtain ⟨tokens, _⟩ := base.cut tail follows free
        have read := tokens _ (.inr same)
        rw [g.jobs.targets _ _ same, g.jobs.targets _ _ same, tokens _ (.inr fun _ => rfl)] at read
        exact base.tokens.trans (append_cancel_right read)
    · split at hit
      · rename_i wide
        obtain ⟨tokens, found, rfl⟩ := Option.map_eq_some_iff.mp hit
        rw [base.tokens] at found
        refine ⟨before, tail, prior, rfl, ⟨?_, base.relinks wide _ _ _ found, base.relinks,
          Cut.Labels.first_valid _ _, free, rfl⟩, rfl, rfl⟩
        intro other h lbl
        obtain ⟨tokens, defs⟩ := base.cut other (longer other h) lbl
        exact ⟨fun l _ => tokens l (.inl wide), defs⟩
      · contradiction
  · contradiction

/-- The text after the cut, in every state. -/
def Cursor.text (c : Cursor Token Links) : Text :=
  match c.live with
  | .pending src _ => src
  | .tail src _ => src
  | .block b => (b.shown g).1

omit [DecidableEq Links] in
theorem text_correct {src : Text} {c : Cursor Token Links} (valid : Inv g src c) :
    ∃ before prior, src = before ++ c.text g ∧ Base g c before (c.text g) prior := by
  obtain ⟨before, tail, prior, rfl, base, shown⟩ := valid
  have same : c.text g = tail := by
    unfold Cursor.text
    split <;> rename_i live <;> rw [live] at shown
    · exact shown.1
    · exact shown.1
    · exact (open_correct g shown c.links).2.2
  rw [same]
  exact ⟨before, prior, rfl, base⟩

/-- Recovery: Marked reads the text after the last cut again, with all definitions. -/
def again : Path Token Links := fun _ c chunk => reread g c (c.text g ++ chunk)

omit [DecidableEq Links] in
theorem again_sound : Sound g (again g) := by
  intro src c chunk next valid hit
  obtain ⟨before, prior, same, base⟩ := text_correct g valid
  rw [same, append_assoc]
  exact reread_correct g base (by simp [Cut.follows]) hit

/-- The last resort reads everything and starts without a cut. -/
def fresh (src : Text) : Cursor Token Links :=
  ⟨[], g.defs src, g.empty, Cut.Labels.first true src, true, .pending src (g.parse (g.defs src) src)⟩

omit [DecidableEq Links] in
theorem fresh_valid (src : Text) : Inv g src (fresh g src) :=
  ⟨[], src, fun _ => [], rfl, ⟨Cut.start g.toReader _ src, rfl,
    fun _ _ _ _ h => by simpa [Relink.Jobs.relink] using h.symm,
    Cut.Labels.first_valid true src, .inl rfl, (g.empty_merge _).symm⟩, rfl, rfl⟩

/-- Looking for a cut and an open block after a write. It may not change what is shown. -/
def Settles (settle : Text → Cursor Token Links → Cursor Token Links) : Prop :=
  ∀ src c, Inv g src c → Inv g src (settle src c)

/-- Recovery ends when the text after the cut defines nothing. -/
def relax (_ : Text) (c : Cursor Token Links) : Cursor Token Links :=
  match c.live with
  | .pending src tokens => if g.defs src = g.empty then { c with live := .tail src tokens } else c
  | _ => c

theorem relax_settles : Settles g (relax g) := by
  rintro src c valid
  unfold relax
  split
  · rename_i live
    split
    · rename_i none
      obtain ⟨before, tail, prior, rfl, base, shown⟩ := valid
      rw [live] at shown
      obtain ⟨rfl, same⟩ := shown
      exact ⟨before, _, prior, rfl, ⟨base.cut, base.tokens, base.relinks, base.labels, base.free,
        base.links⟩, rfl, same, none⟩
    · exact valid
  · exact valid

/-- Move the cut behind the first `count` tokens after it, if the rules allow it. -/
def moveCut (count : Cursor Token Links → Nat) (_ : Text) (c : Cursor Token Links) : Cursor Token Links :=
  let move (src : Text) (shown : List Token) :=
    let first : List Token := shown.take (count c)
    let rest : List Token := shown.drop (count c)
    let raw := Cut.raws g.raw first
    let tail : Text := src.drop raw.length
    let isSealed := Cut.sealing c.labels.isSealed raw
    if raw <+: src ∧ Cut.splits g.kind g.raw g.leaks g.defines g.fenced first (rest.head?.map g.kind) tail = true ∧
        Cut.Local isSealed tail then
      { c with
        tokens := c.tokens ++ first
        own := g.merge c.own (g.defs raw)
        labels := Cut.Labels.first isSealed tail
        wide := c.wide && first.all (Cut.linkable g.kind g.raw g.leaks)
        live := .pending tail rest }
    else c
  match c.live with
  | .pending src shown | .tail src shown => move src shown
  | .block _ => c

omit [DecidableEq Links] in
theorem moveCut_settles (count : Cursor Token Links → Nat) : Settles g (moveCut g count) := by
  rintro src c ⟨before, tail, prior, rfl, base, shown⟩
  have stay : Inv g (before ++ tail) c := ⟨before, tail, prior, rfl, base, shown⟩
  have move (text : Text) (tokens : List Token) (same : text = tail)
      (read : tokens = g.parse c.links tail) :
      let first := tokens.take (count c)
      let rest := tokens.drop (count c)
      let raw := Cut.raws g.raw first
      let next := text.drop raw.length
      let isSealed := Cut.sealing c.labels.isSealed raw
      raw <+: text ∧ Cut.splits g.kind g.raw g.leaks g.defines g.fenced first (rest.head?.map g.kind) next = true ∧
        Cut.Local isSealed next →
      Inv g (before ++ tail) { c with
        tokens := c.tokens ++ first
        own := g.merge c.own (g.defs raw)
        labels := Cut.Labels.first isSealed next
        wide := c.wide && first.all (Cut.linkable g.kind g.raw g.leaks)
        live := .pending next rest } := by
    subst same
    have parts := (take_append_drop (count c) tokens).symm
    dsimp only
    generalize take (count c) tokens = first at *
    generalize drop (count c) tokens = rest at *
    rintro ⟨⟨after, rfl⟩, stop, free⟩
    simp only [drop_left] at stop free ⊢
    have shown := read.symm.trans parts
    obtain ⟨narrow, wide, same⟩ := Cut.advance base.cut base.free (.inr fun _ => rfl) shown stop free
    have defs := (g.keep c.links first rest after after shown stop (Cut.follows_self _ _ _)
      (Cut.local_closed free)).2
    have links : c.links = g.merge (g.merge c.own (g.defs (Cut.raws g.raw first))) (g.defs after) := by
      rw [g.merge_assoc, ← defs]; exact base.links
    cases all : c.wide && first.all (Cut.linkable g.kind g.raw g.leaks) with
    | false =>
      refine ⟨before ++ Cut.raws g.raw first, after, fun _ => prior c.links ++ first, by simp,
        ⟨?_, ?_, ?_, Cut.Labels.first_valid _ _, free, links⟩, rfl, same⟩
      · intro other h lbl
        obtain ⟨tokens, defs⟩ := narrow other h lbl
        refine ⟨fun l known => ?_, defs⟩
        have same := g.jobs.targets _ _ (known.resolve_left (by simp))
        rw [same, same]
        exact tokens _ rfl
      · dsimp only; rw [base.tokens]
      · simp
    | true =>
      simp only [Bool.and_eq_true] at all
      obtain ⟨cut, alone, linkable⟩ := wide all.2
      refine ⟨before ++ Cut.raws g.raw first, after,
        fun l => prior l ++ g.parse l (Cut.raws g.raw first), by simp, ⟨?_, ?_, ?_,
        Cut.Labels.first_valid _ _, free, links⟩, rfl, same⟩
      · intro other h lbl
        obtain ⟨tokens, defs⟩ := cut other h lbl
        exact ⟨fun l _ => tokens l (.inl all.1), defs⟩
      · dsimp only; rw [base.tokens, alone]
      · intro _ old new out h
        obtain ⟨x, y, hx, hy, rfl⟩ := Relink.relink_append g.jobs old new _ _ out h
        rw [base.relinks all.1 old new x hx, Relink.relink_correct g.jobs old new _ y (linkable old) hy]
  unfold moveCut
  dsimp only
  split <;> rename_i live <;> rw [live] at shown
  · split
    · rename_i ok; exact move _ _ shown.1 shown.2 ok
    · exact stay
  · split
    · rename_i ok; exact move _ _ shown.1 shown.2.1 ok
    · exact stay
  · exact stay

/-- How many tokens Marked made of the text after the cut. -/
def Live.count : Live Token → Nat
  | .pending _ shown | .tail _ shown => shown.length
  | .block _ => 0

/-- Move the cut as far as it goes. A cut can allow one more: a list only ends before another list
if it is the first block after the last cut. -/
def moveCuts (count : Cursor Token Links → Nat) : Nat → Text → Cursor Token Links → Cursor Token Links
  | 0, _, c => c
  | n + 1, src, c => if count c = 0 then c else moveCuts count n src (moveCut g count src c)

omit [DecidableEq Links] in
theorem moveCuts_settles (count : Cursor Token Links → Nat) : ∀ n, Settles g (moveCuts g count n)
  | 0 => fun _ _ valid => valid
  | n + 1 => fun src c valid => by
    unfold moveCuts
    split
    · exact valid
    · exact moveCuts_settles count n src _ (moveCut_settles g count src c valid)

/-- The same tokens without a cut. -/
def rewind (src : Text) (c : Cursor Token Links) : Cursor Token Links :=
  ⟨[], c.links, g.empty, Cut.Labels.first true src, true, .pending src (view g c).1⟩

omit [DecidableEq Links] in
theorem rewind_valid {src : Text} {c : Cursor Token Links} (valid : Inv g src c) :
    Inv g src (rewind g src c) := by
  have shown := view_correct g src c valid
  have links : c.links = g.defs src := congrArg Prod.snd shown
  have same : rewind g src c = fresh g src := by rw [rewind, shown, links]; rfl
  rw [same]
  exact fresh_valid g src

/-- Recovery from a cut further up. An anchor above the last cut can stand in the way of other
definitions, and then the lexer goes on at a cut above the anchor. -/
def earlier (count : Cursor Token Links → Nat) : Path Token Links := fun src c chunk =>
  let all := rewind g src c
  again g src (moveCuts g count all.live.count src all) chunk

omit [DecidableEq Links] in
theorem earlier_sound (count : Cursor Token Links → Nat) : Sound g (earlier g count) :=
  fun src _ chunk next valid hit =>
    again_sound g src _ chunk next (moveCuts_settles g count _ src _ (rewind_valid g valid)) hit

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
  rintro src c ⟨before, tail, prior, rfl, base, shown⟩
  unfold enter
  split
  · rename_i live
    rw [live] at shown
    obtain ⟨rfl, same, none⟩ := shown
    split
    · rename_i b found
      exact ⟨before, _, prior, rfl, ⟨base.cut, base.tokens, base.relinks, base.labels, base.free,
        base.links⟩, right _ b found⟩
    · exact ⟨before, _, prior, rfl, base, by rw [live]; exact ⟨rfl, same, none⟩⟩
  · exact ⟨before, tail, prior, rfl, base, shown⟩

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

/-! ## Replacing the end -/

/-- A reader for text that replaces the text after the cut. It knows the old text,
the old tokens and the new text. -/
def Swaps (q : Quick Token Links) : Prop :=
  ∀ links old text out, g.defs old = g.empty → q links old (g.parse links old) text = some out →
    out = g.parse links text ∧ g.defs text = g.empty

/-- Such a reader also reads a text that goes on with the old one. -/
def growing (q : Quick Token Links) : Quick Token Links := fun links old tokens chunk => q links old tokens (old ++ chunk)

omit [DecidableEq Links] in
theorem growing_reads (q : Quick Token Links) (swaps : Swaps g q) : Reads g (growing q) :=
  fun links old chunk => swaps links old (old ++ chunk)

/-- A reader for more text also reads the text after a cut alone. The old one does not matter. -/
def anew (q : Quick Token Links) : Quick Token Links := fun links _ _ text => q links [] (g.parse links []) text

omit [DecidableEq Links] in
theorem anew_swaps (q : Quick Token Links) (reads : Reads g q) (nothing : g.defs [] = g.empty) : Swaps g (anew g q) :=
  fun links _ text out _ => reads links [] text out nothing

/-- Show the tokens of this reader for the new text. -/
def swapping (q : Quick Token Links) (c : Cursor Token Links) (text : Text) :
    Option (Cursor Token Links) :=
  if Cut.Local c.labels.isSealed text then (c.old g).bind fun (old, tokens) =>
    (q c.links old tokens text).map fun out =>
      { c with labels := Cut.Labels.first c.labels.isSealed text, live := .tail text out }
  else none

/-- preservesCut: the input keeps the text before the cut, and what follows cannot change it. This gives
that text and the new one after it, which is normalized on its own. `raw` is the old input before
normalization, and `src` after it. -/
def keeps (raw src : Text) (c : Cursor Token Links) (input : Text) : Option (Text × Text) :=
  let old := c.text g
  let start := raw.take (raw.length - old.length)
  let before := src.take (src.length - old.length)
  let text := Normalize.whole (input.drop start.length)
  if Normalize.whole start = before ∧ Normalize.endsCR start = false ∧ start <+: input ∧
      Cut.follows g.letter before old text = true then some (before, text) else none

/-- replace: one of these readers or Marked reads the text after the cut, if the cut can stay. -/
def edit (swaps : List (Quick Token Links)) (raw src : Text) (c : Cursor Token Links)
    (input : Text) : Option (Text × Cursor Token Links) :=
  (keeps g raw src c input).bind fun (before, text) =>
    ((swaps.findSome? fun q => swapping g q c text).or (reread g c text)).map (before ++ text, ·)

omit [DecidableEq Links] in
theorem swapping_correct (q : Quick Token Links) (right : Swaps g q) {src : Text}
    {c next : Cursor Token Links} {before text : Text} (valid : Inv g src c)
    (same : src = before ++ c.text g)
    (follows : Cut.follows g.letter before (c.text g) text = true)
    (hit : swapping g q c text = some next) : Inv g (before ++ text) next := by
  unfold swapping at hit
  split at hit
  · rename_i free
    obtain ⟨⟨old, tokens⟩, known, hit⟩ := Option.bind_eq_some_iff.mp hit
    obtain ⟨out, found, rfl⟩ := Option.map_eq_some_iff.mp hit
    obtain ⟨start, prior, eq, base, rfl, none⟩ := old_correct g valid known
    have whole : c.text g = old := by
      unfold Cursor.old at known
      unfold Cursor.text
      split at known <;> rename_i live <;> simp_all
    obtain rfl : start = before := by
      rw [same, whole] at eq
      exact (append_cancel_right eq).symm
    rw [whole] at follows
    obtain ⟨shown, still⟩ := right c.links old text out none found
    refine ⟨start, text, prior, rfl, ⟨?_, base.tokens, base.relinks, Cut.Labels.first_valid _ _,
      free, ?_⟩, rfl, shown, still⟩
    · exact fun other h lbl => base.cut other (Cut.follows_trans _ _ _ _ follows h) lbl
    · rw [still, ← none]; exact base.links
  · contradiction

omit [DecidableEq Links] in
theorem edit_correct (swaps : List (Quick Token Links)) (right : ∀ q ∈ swaps, Swaps g q)
    {raw src : Text} {c : Cursor Token Links} {input : Text} {next : Text × Cursor Token Links}
    (valid : Inv g src c) (hit : edit g swaps raw src c input = some next) :
    next.1 = Normalize.whole input ∧ Inv g next.1 next.2 := by
  obtain ⟨⟨before, text⟩, kept, hit⟩ := Option.bind_eq_some_iff.mp hit
  unfold keeps at kept
  dsimp only at kept
  split at kept
  · rename_i ok
    obtain ⟨whole, last, starts, follows⟩ := ok
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj (Option.some.inj kept)
    clear kept
    obtain ⟨before, prior, same, base⟩ := text_correct g valid
    have cut : src.take (src.length - (c.text g).length) = before := by
      conv => lhs; rw [same]
      simp
    rw [cut] at whole follows hit
    generalize raw.take (raw.length - (c.text g).length) = start at *
    obtain ⟨rest, rfl⟩ := starts
    rw [drop_left] at follows hit
    obtain ⟨cursor, found, rfl⟩ := Option.map_eq_some_iff.mp hit
    have norm : before ++ Normalize.whole rest = Normalize.whole (start ++ rest) := by
      rw [Normalize.whole_append, last, whole]
      cases rest <;> simp [Normalize.strip]
    refine ⟨norm, ?_⟩
    dsimp only
    rcases Option.or_eq_some_iff.mp found with hit | ⟨_, hit⟩
    · obtain ⟨q, known, hit⟩ := exists_of_findSome?_eq_some hit
      exact swapping_correct g q (right q known) valid same follows hit
    · exact reread_correct g base follows hit
  · contradiction

section
variable (settle : Text → Cursor Token Links → Cursor Token Links)
variable (paths : List (Path Token Links)) (swaps : List (Quick Token Links))

abbrev Cache (Token Links : Type) := Text × Cursor Token Links

def parse (src : Text) : Cache Token Links := (src, settle src (fresh g src))

/-- The first path that accepts wins. If none does, read everything. -/
def extend (s : Cache Token Links) (chunk : Text) : Cache Token Links :=
  let src := s.1 ++ chunk
  (src, settle src ((paths.findSome? fun p => p s.1 s.2 chunk).getD (fresh g src)))

/-- One call. A replacement keeps the cut if it can, and else starts again. -/
def step (s : Retry.State (Cache Token Links)) (call : Retry.Call (Cache Token Links)) :
    Retry.State (Cache Token Links) :=
  let other := Retry.step (parse g settle) (extend g settle paths) s call
  match call with
  | .snapshot input failure =>
    if s.source <+: input ∨ s.failed = true then other
    else match edit g swaps s.source s.cache.1 s.cache.2 input with
      | some next => match failure with
        | some stale => ⟨input, Normalize.endsCR input, true, stale⟩
        | none => ⟨input, Normalize.endsCR input, false, (next.1, settle next.1 next.2)⟩
      | none => other
  | _ => other

def Good (src : Text) (s : Cache Token Links) : Prop := s.1 = src ∧ Inv g src s.2

omit [DecidableEq Links] in
theorem parse_good (settles : Settles g settle) (src : Text) :
    Good g src (parse g settle src) := ⟨rfl, settles _ _ (fresh_valid g src)⟩

omit [DecidableEq Links] in
theorem extend_good (settles : Settles g settle) (sound : ∀ p ∈ paths, Sound g p)
    {src : Text} {s : Cache Token Links} (good : Good g src s) (chunk : Text) :
    Good g (src ++ chunk) (extend g settle paths s chunk) := by
  obtain ⟨rfl, valid⟩ := good
  refine ⟨rfl, settles _ _ ?_⟩
  cases found : paths.findSome? (fun p => p s.1 s.2 chunk) with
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

omit [DecidableEq Links] in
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

omit [DecidableEq Links] sound in
theorem reset_valid : Valid g [] (Retry.reset (parse g settle)) := by
  simpa [Valid, Retry.reset, Normalize.whole, Normalize.endsCR] using
    parse_good g settle settles []

omit [DecidableEq Links] in
private theorem plain_valid {src : Text} {s : Retry.State (Cache Token Links)}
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

variable (right : ∀ q ∈ swaps, Swaps g q)
include right

omit [DecidableEq Links] in
/-- Every call keeps this. It says nothing about the cache after a failure, so any call can fail. -/
theorem step_valid {src : Text} {s : Retry.State (Cache Token Links)}
    (valid : Valid g src s) (call : Retry.Call (Cache Token Links)) :
    Valid g (Retry.consume src call) (step g settle paths swaps s call) := by
  have other := plain_valid g settle paths settles sound valid call
  cases call with
  | append | clear => exact other
  | snapshot input failure =>
    unfold step
    dsimp only
    split
    · exact other
    · rename_i no
      simp only [not_or, Bool.not_eq_true] at no
      split
      · rename_i next hit
        obtain ⟨rfl, _, good⟩ := valid
        obtain ⟨text, valid⟩ := good no.2
        have whole := edit_correct g swaps right (text ▸ valid) hit
        cases failure with
        | some => simp [Valid, Retry.consume]
        | none =>
          refine ⟨rfl, rfl, fun _ => ⟨whole.1, ?_⟩⟩
          have := settles _ _ whole.2
          rw [whole.1] at this ⊢
          exact this
      · exact other

omit [DecidableEq Links] in
/-- After every call that did not throw, the stream shows a fresh parse of
everything it was given. -/
theorem stream_correct (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (s : Retry.State (Cache Token Links))
    (run : s = (calls.take n).foldl (step g settle paths swaps) (Retry.reset (parse g settle))) (healthy : s.failed = false) :
    view g s.cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) := by
  subst run
  generalize calls.take n = steps at *
  have all (src : Text) (s : Retry.State (Cache Token Links)) (valid : Valid g src s) :
      Valid g (steps.foldl Retry.consume src)
        (steps.foldl (step g settle paths swaps) s) := by
    clear healthy
    induction steps generalizing src s with
    | nil => exact valid
    | cons call rest ih => exact ih _ _ (step_valid g settle paths swaps settles sound right valid call)
  exact view_correct g _ _ ((all [] _ (reset_valid g settle settles)).2.2 healthy).2

end

/-- The connected paths, then the readers of the other files. Marked reads the text
after the cut only if they decline. -/
def paths (rest : List (Path Token Links)) : List (Path Token Links) :=
  within fenceAppend :: within rawHtmlAppend :: within htmlGapAppend ::
    within (plainAppend g.unicode) :: within asciiAppend :: within (headingAppend g.unicode) ::
    (rest ++ [reading g (readTail g), again g])

/-- Move the cut, end the recovery and look for an open block, then anything else. -/
def settled (count : Cursor Token Links → Nat) (find : Text → Option Block)
    (more : Text → Cursor Token Links → Cursor Token Links)
    (src : Text) (c : Cursor Token Links) : Cursor Token Links :=
  more src (enter find src (relax g src (moveCuts g count c.live.count src c)))

theorem settled_settles (count : Cursor Token Links → Nat) (find : Text → Option Block)
    (more : Text → Cursor Token Links → Cursor Token Links)
    (right : ∀ src b, find src = some b → Open g src b) (settles : Settles g more) :
    Settles g (settled g count find more) := fun src c valid =>
  settles src _ (enter_settles g find right src _ (relax_settles g src _
    (moveCuts_settles g count c.live.count src c valid)))

theorem paths_sound (rest : List (Path Token Links)) (sound : ∀ p ∈ rest, Sound g p) :
    ∀ p ∈ paths g rest, Sound g p := by
  intro p known
  simp only [paths, mem_cons, mem_append, not_mem_nil, or_false] at known
  rcases known with rfl | rfl | rfl | rfl | rfl | rfl | other | rfl | rfl
  · exact within_sound g _ (fence_grows g)
  · exact within_sound g _ (rawHtml_grows g)
  · exact within_sound g _ (htmlGap_grows g)
  · exact within_sound g _ (plain_grows g)
  · exact within_sound g _ (ascii_grows g)
  · exact within_sound g _ (heading_grows g)
  · exact sound p other
  · exact reading_sound g _ (tail_reads g)
  · exact again_sound g

/-- What is still open is visible in the premises: `Settles` for `more`, `Sound` for each
path in `rest` and `Swaps` for each reader of a replacement. -/
theorem every_prefix (count : Cursor Token Links → Nat) (find : Text → Option Block)
    (more : Text → Cursor Token Links → Cursor Token Links) (rest : List (Path Token Links))
    (swaps : List (Quick Token Links))
    (right : ∀ src b, find src = some b → Open g src b) (settles : Settles g more)
    (sound : ∀ p ∈ rest, Sound g p) (swap : ∀ q ∈ swaps, Swaps g q)
    (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (s : Retry.State (Cache Token Links))
    (run : s = (calls.take n).foldl (step g (settled g count find more) (paths g rest) swaps)
      (Retry.reset (parse g (settled g count find more)))) (healthy : s.failed = false) :
    view g s.cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) :=
  stream_correct g _ _ _ (settled_settles g count find more right settles) (paths_sound g rest sound) swap calls n s
    run healthy

end Incremental.Whole
