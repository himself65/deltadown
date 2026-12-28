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
the last resort reads everything again. Six paths meet the obligation here:
appends to an open code fence, to an open raw HTML block, to an HTML block that
ends at a blank line, to one line of plain or ASCII text and to a heading with
plain text. All others are the parameter `rest`. The README lists them as not
connected yet.

What we assume about Marked is the structure `Grammar`. Its six laws speak
about one complete input. They do not mention chunks, cursors or old results.
-/
namespace Incremental.Whole
open List

abbrev Text := List UInt16

/-- An unindented opening line with its LF. -/
def FenceOpener (marker : UInt16) (width : Nat) (header : Text) : Prop :=
  (marker = 96 ∨ marker = 126) ∧ 3 ≤ width ∧ ∃ info : Text,
    header = replicate width marker ++ info ++ [10] ∧ info.head? ≠ some marker ∧
    10 ∉ info ∧ (marker = 96 → 96 ∉ info)

/-- A list also takes an indented block after a blank line. The runtime makes
no cut there, so only the first block of the input can be indented. -/
def Flush (before body : Text) : Prop := before = [] ∨ body.head? ≠ some 32

theorem flush_append (before body chunk : Text) (h : Flush before body) (some : body ≠ []) :
    Flush before (body ++ chunk) := by
  rcases h with first | flush
  · exact Or.inl first
  · right
    cases body with
    | nil => contradiction
    | cons => exact flush

structure Grammar (Token Links : Type) where
  /-- A fresh parse of normalized input: the tokens and the link dictionary. -/
  lex : Text → List Token × Links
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
  /-- The tokens and links of this prefix are final, and no label can reach
  across its end. boundaries.ts and references.ts decide this. -/
  Cut : Text → List Token → Links → Prop
  /-- A fence without a closing line runs to the end of the input. -/
  fence : ∀ before tokens links marker width header body, Cut before tokens links →
    FenceOpener marker width header → FenceEnd.closes marker width body = false →
    lex (before ++ (header ++ body)) =
      (tokens ++ [code header (header ++ body) (Fence.parseOpen header body).text], links)
  /-- So does a raw HTML block without an end tag and two final blank lines. -/
  rawHtml : ∀ before tokens links body, Cut before tokens links →
    Flush before body → RawHtml.Opener body → RawHtml.isOpen body = true →
    lex (before ++ body) = (tokens ++ [html body], links)
  /-- All other tags start a block that runs up to a blank line. -/
  htmlGap : ∀ before tokens links body, Cut before tokens links →
    Flush before body → HtmlOpener.opener body = true → ¬ HtmlGap.Gap body →
    lex (before ++ body) = (tokens ++ [html body], links)
  /-- A line of plain text is one paragraph. -/
  plainLine : ∀ before tokens links body, Cut before tokens links →
    Plain.line unicode body = true → lex (before ++ body) = (tokens ++ [plain body], links)
  /-- So is a line of ASCII text in which no marker can close another. -/
  asciiLine : ∀ before tokens links body, Cut before tokens links →
    Tilde.valid body = true → lex (before ++ body) = (tokens ++ [plain body], links)
  /-- A marker and plain text are one heading. Spaces at the end are not in its text. -/
  headingLine : ∀ before tokens links marker body, Cut before tokens links →
    Heading.title unicode marker body = true → lex (before ++ (marker ++ body)) =
      (tokens ++ [heading marker (marker ++ body) (ListTail.full body).body], links)

/-- The part of a cursor after the last cut. -/
inductive Live (Token : Type) where
  | closed (tokens : List Token)
  | fence (marker : UInt16) (width : Nat) (header : Text) (state : Fence.Guarded)
  | rawHtml (state : RawHtml.State)
  | htmlGap (state : HtmlGap.State)
  | plain (state : Plain.State)
  | ascii (raw : Text) (state : Tilde.Cursor)
  | heading (marker : Text) (state : Heading.State)

structure Cursor (Token Links : Type) where
  tokens : List Token
  links : Links
  live : Live Token

variable {Token Links : Type} (g : Grammar Token Links)

/-- What the stream shows for a cursor. -/
def view (c : Cursor Token Links) : List Token × Links :=
  (c.tokens ++ match c.live with
    | .closed tokens => tokens
    | .fence _ _ header s => [g.code header s.token.raw s.token.text]
    | .rawHtml s => [g.html s.raw]
    | .htmlGap s => [g.html s.raw]
    | .plain s => [g.plain s.raw]
    | .ascii raw _ => [g.plain raw]
    | .heading marker s =>
      let shown := ListTail.heading marker s.tail
      [g.heading marker shown.1 shown.2], c.links)

/-- The cursor describes exactly this input. -/
def Inv (src : Text) (c : Cursor Token Links) : Prop :=
  match c.live with
  | .closed _ => view g c = g.lex src
  | .fence marker width header s => ∃ before body,
      src = before ++ (header ++ body) ∧ g.Cut before c.tokens c.links ∧
      FenceOpener marker width header ∧ FenceEnd.closes marker width body = false ∧
      Fence.trailing marker body < width ∧ s = Fence.whole marker header body
  | .rawHtml s => ∃ before body,
      src = before ++ body ∧ g.Cut before c.tokens c.links ∧
      Flush before body ∧ RawHtml.Opener body ∧ RawHtml.isOpen body = true ∧
      s = RawHtml.full body
  | .htmlGap s => ∃ before body,
      src = before ++ body ∧ g.Cut before c.tokens c.links ∧
      Flush before body ∧ HtmlOpener.opener body = true ∧ HtmlGap.full body = some s
  | .plain s => ∃ before body,
      src = before ++ body ∧ g.Cut before c.tokens c.links ∧
      Plain.line g.unicode body = true ∧ s = Plain.full body
  | .ascii raw s => ∃ before,
      src = before ++ raw ∧ g.Cut before c.tokens c.links ∧
      Tilde.valid raw = true ∧ s = Tilde.cursor raw
  | .heading marker s => ∃ before body,
      src = before ++ (marker ++ body) ∧ g.Cut before c.tokens c.links ∧
      Heading.title g.unicode marker body = true ∧ s = Heading.full marker body

/-- A valid cursor shows a fresh parse. -/
theorem view_correct (src : Text) (c : Cursor Token Links) (valid : Inv g src c) :
    view g c = g.lex src := by
  obtain ⟨tokens, links, live⟩ := c
  cases live with
  | closed => exact valid
  | fence marker width header s =>
    obtain ⟨before, body, rfl, cut, opener, isOpen, _, rfl⟩ := valid
    exact (g.fence before tokens links marker width header body cut opener isOpen).symm
  | rawHtml s =>
    obtain ⟨before, body, rfl, cut, flush, opener, isOpen, rfl⟩ := valid
    exact (g.rawHtml before tokens links body cut flush opener isOpen).symm
  | htmlGap s =>
    obtain ⟨before, body, rfl, cut, flush, opener, state⟩ := valid
    obtain ⟨clean, rfl⟩ :=
      (HtmlGap.full_open body (HtmlOpener.opener_angle body opener) s).mp state
    exact (g.htmlGap before tokens links body cut flush opener clean).symm
  | plain s =>
    obtain ⟨before, body, rfl, cut, isLine, rfl⟩ := valid
    exact (g.plainLine before tokens links body cut isLine).symm
  | ascii raw s =>
    obtain ⟨before, rfl, cut, isLine, rfl⟩ := valid
    exact (g.asciiLine before tokens links raw cut isLine).symm
  | heading marker s =>
    obtain ⟨before, body, rfl, cut, isTitle, rfl⟩ := valid
    simp only [view, Heading.shown]
    exact (g.headingLine before tokens links marker body cut isTitle).symm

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

def fencePath : Path Token Links := fun c chunk =>
  match c.live with
  | .fence marker width header s => (Fence.guardedWrite marker width s chunk).map fun next =>
      { c with live := .fence marker width header next }
  | _ => none

def rawHtmlPath : Path Token Links := fun c chunk =>
  match c.live with
  | .rawHtml s => (RawHtml.write s chunk).map fun next => { c with live := .rawHtml next }
  | _ => none

def htmlGapPath : Path Token Links := fun c chunk =>
  match c.live with
  | .htmlGap s => (HtmlGap.write (some s) chunk).map fun next => { c with live := .htmlGap next }
  | _ => none

def plainPath (unicode : Plain.Unicode) : Path Token Links := fun c chunk =>
  match c.live with
  | .plain s => (Plain.write unicode s chunk).map fun next => { c with live := .plain next }
  | _ => none

def asciiPath : Path Token Links := fun c chunk =>
  match c.live with
  | .ascii raw s => (Tilde.step s chunk).map fun next =>
      { c with live := .ascii (raw ++ chunk) next }
  | _ => none

def headingPath (unicode : Plain.Unicode) : Path Token Links := fun c chunk =>
  match c.live with
  | .heading marker s => (Heading.write unicode s chunk).map fun next =>
      { c with live := .heading marker next }
  | _ => none

theorem fence_sound : Sound g (fencePath (Token := Token) (Links := Links)) := by
  rintro src ⟨tokens, links, live⟩ chunk next valid accepted
  cases live with
  | closed | rawHtml | htmlGap | plain | ascii | heading => contradiction
  | fence marker width header s =>
    obtain ⟨before, body, rfl, cut, opener, isOpen, short, rfl⟩ := valid
    simp only [fencePath, Fence.guardedWrite, Fence.whole, Option.map_map,
      Option.map_eq_some_iff, Function.comp_apply] at accepted
    obtain ⟨count, hit, rfl⟩ := accepted
    have still := FenceEnd.keeps_open marker width body chunk count short isOpen hit
    have tail : count = Fence.trailing marker (body ++ chunk) ∧ count < width :=
      FenceEnd.scan_count marker width body chunk count short hit
    refine ⟨before, body ++ chunk, by simp, cut, opener, still, tail.1 ▸ tail.2, ?_⟩
    rw [Fence.write_correct, tail.1]
    rfl

theorem rawHtml_sound : Sound g (rawHtmlPath (Token := Token) (Links := Links)) := by
  rintro src ⟨tokens, links, live⟩ chunk next valid accepted
  cases live with
  | closed | fence | htmlGap | plain | ascii | heading => contradiction
  | rawHtml s =>
    obtain ⟨before, body, rfl, cut, flush, opener, isOpen, rfl⟩ := valid
    simp only [rawHtmlPath, RawHtml.write_correct body chunk isOpen] at accepted
    split at accepted
    · rename_i still
      cases Option.some.inj accepted
      have filled : body ≠ [] := by
        obtain ⟨_, _, _, _, _, _, _, rfl⟩ := opener
        simp
      exact ⟨before, body ++ chunk, by simp, cut, flush_append before body chunk flush filled,
        RawHtml.opener_append body chunk opener, still, rfl⟩
    · contradiction

theorem htmlGap_sound : Sound g (htmlGapPath (Token := Token) (Links := Links)) := by
  rintro src ⟨tokens, links, live⟩ chunk next valid accepted
  cases live with
  | closed | fence | rawHtml | plain | ascii | heading => contradiction
  | htmlGap s =>
    obtain ⟨before, body, rfl, cut, flush, opener, state⟩ := valid
    simp only [htmlGapPath, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    rw [← state, HtmlGap.write_correct body chunk (HtmlOpener.opener_angle body opener)] at hit
    have filled : body ≠ [] := ne_nil_of_mem (HtmlOpener.opener_angle body opener)
    exact ⟨before, body ++ chunk, by simp, cut, flush_append before body chunk flush filled,
      HtmlOpener.opener_append body chunk opener, hit⟩

theorem plain_sound : Sound g (plainPath (Token := Token) (Links := Links) g.unicode) := by
  rintro src ⟨tokens, links, live⟩ chunk next valid accepted
  cases live with
  | closed | fence | rawHtml | htmlGap | ascii | heading => contradiction
  | plain s =>
    obtain ⟨before, body, rfl, cut, isLine, rfl⟩ := valid
    simp only [plainPath, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    obtain ⟨still, rfl⟩ := Plain.write_correct g.unicode body chunk after isLine hit
    exact ⟨before, body ++ chunk, by simp, cut, still, rfl⟩

theorem ascii_sound : Sound g (asciiPath (Token := Token) (Links := Links)) := by
  rintro src ⟨tokens, links, live⟩ chunk next valid accepted
  cases live with
  | closed | fence | rawHtml | htmlGap | plain | heading => contradiction
  | ascii raw s =>
    obtain ⟨before, rfl, cut, isLine, rfl⟩ := valid
    simp only [asciiPath, Tilde.step_exact raw chunk isLine, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    split at hit
    · rename_i still
      exact ⟨before, by simp, cut, still, (Option.some.inj hit).symm⟩
    · contradiction

theorem heading_sound : Sound g (headingPath (Token := Token) (Links := Links) g.unicode) := by
  rintro src ⟨tokens, links, live⟩ chunk next valid accepted
  cases live with
  | closed | fence | rawHtml | htmlGap | plain | ascii => contradiction
  | heading marker s =>
    obtain ⟨before, body, rfl, cut, isTitle, rfl⟩ := valid
    simp only [headingPath, Option.map_eq_some_iff] at accepted
    obtain ⟨after, hit, rfl⟩ := accepted
    obtain ⟨still, rfl⟩ := Heading.write_correct g.unicode marker body chunk after isTitle hit
    exact ⟨before, body ++ chunk, by simp, cut, still, rfl⟩

/-- A fence can be opened at a cut if no complete run follows the first line. -/
theorem open_fence (before : Text) (tokens : List Token) (links : Links) (marker : UInt16)
    (width : Nat) (header body : Text) (cut : g.Cut before tokens links)
    (opener : FenceOpener marker width header) (clean : ¬ replicate width marker <:+: body) :
    Inv g (before ++ (header ++ body))
      ⟨tokens, links, .fence marker width header (Fence.whole marker header body)⟩ :=
  ⟨before, body, rfl, cut, opener, FenceEnd.clean_open marker width body clean,
    FenceEnd.clean_short marker width body clean, rfl⟩

theorem open_rawHtml (before : Text) (tokens : List Token) (links : Links) (body : Text)
    (cut : g.Cut before tokens links) (flush : Flush before body) (opener : RawHtml.Opener body)
    (isOpen : RawHtml.isOpen body = true) :
    Inv g (before ++ body) ⟨tokens, links, .rawHtml (RawHtml.full body)⟩ :=
  ⟨before, body, rfl, cut, flush, opener, isOpen, rfl⟩

theorem open_htmlGap (before : Text) (tokens : List Token) (links : Links) (body : Text)
    (cut : g.Cut before tokens links) (flush : Flush before body)
    (opener : HtmlOpener.opener body = true)
    (clean : ¬ HtmlGap.Gap body) :
    Inv g (before ++ body) ⟨tokens, links, .htmlGap ⟨body, body, HtmlGap.pending body⟩⟩ :=
  ⟨before, body, rfl, cut, flush, opener,
    (HtmlGap.full_open body (HtmlOpener.opener_angle body opener) _).mpr ⟨clean, rfl⟩⟩

theorem open_plain (before : Text) (tokens : List Token) (links : Links) (body : Text)
    (cut : g.Cut before tokens links) (isLine : Plain.line g.unicode body = true) :
    Inv g (before ++ body) ⟨tokens, links, .plain (Plain.full body)⟩ :=
  ⟨before, body, rfl, cut, isLine, rfl⟩

theorem open_ascii (before : Text) (tokens : List Token) (links : Links) (body : Text)
    (cut : g.Cut before tokens links) (isLine : Tilde.valid body = true) :
    Inv g (before ++ body) ⟨tokens, links, .ascii body (Tilde.cursor body)⟩ :=
  ⟨before, rfl, cut, isLine, rfl⟩

theorem open_heading (before : Text) (tokens : List Token) (links : Links) (marker body : Text)
    (cut : g.Cut before tokens links) (isTitle : Heading.title g.unicode marker body = true) :
    Inv g (before ++ (marker ++ body))
      ⟨tokens, links, .heading marker (Heading.full marker body)⟩ :=
  ⟨before, body, rfl, cut, isTitle, rfl⟩

/-- The last resort reads everything and starts without an open block. -/
def fresh (src : Text) : Cursor Token Links := ⟨(g.lex src).1, (g.lex src).2, .closed []⟩

theorem fresh_valid (src : Text) : Inv g src (fresh g src) := by
  simp [Inv, view, fresh]

/-- Looking for a cut and an open block after a write. It may not change what is shown. -/
def Settles (settle : Text → Cursor Token Links → Cursor Token Links) : Prop :=
  ∀ src c, Inv g src c → Inv g src (settle src c)

section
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

/-- The six connected paths, before any others. What is still open is
visible in the premises: `Settles` and `Sound` for each path in `rest`. -/
theorem every_prefix (settle : Text → Cursor Token Links → Cursor Token Links)
    (rest : List (Path Token Links)) (settles : Settles g settle)
    (sound : ∀ p ∈ rest, Sound g p)
    (calls : List (Retry.Call (Cache Token Links))) (n : Nat)
    (s : Retry.State (Cache Token Links))
    (run : s = (calls.take n).foldl
      (Retry.step (parse g settle)
        (extend g settle
          (fencePath :: rawHtmlPath :: htmlGapPath :: plainPath g.unicode ::
            asciiPath :: headingPath g.unicode :: rest)))
      (Retry.reset (parse g settle))) (healthy : s.failed = false) :
    view g s.cache.2 =
      g.lex (Normalize.whole ((calls.take n).foldl Retry.consume [])) := by
  refine stream_correct g settle _ settles ?_ calls n s run healthy
  intro p known
  simp only [mem_cons] at known
  rcases known with rfl | rfl | rfl | rfl | rfl | rfl | other
  · exact fence_sound g
  · exact rawHtml_sound g
  · exact htmlGap_sound g
  · exact plain_sound g
  · exact ascii_sound g
  · exact heading_sound g
  · exact sound p other

end Incremental.Whole
