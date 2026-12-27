import Std

/-!
# A paragraph of links and linked images

The caller isolates a paragraph and recognizes its complete entries, a
possible incomplete final entry and the following block boundary. This
model reassembles normalized UTF-16 units. It does not verify the regular
expressions, block recognition or the local parsing law for Marked.
-/
namespace Incremental.LinkRun

abbrev Text := List UInt16

inductive Gap where
  | space | line | pipe
  deriving DecidableEq

def Gap.raw : Gap → Text
  | .space => [32]
  | .line => [10]
  | .pipe => [32, 124, 32]

inductive Entry where
  | link (label href : Text)
  | image (label href : Text)
  | badge (label imageHref linkHref : Text)

private def markup (label href : Text) : Text := [91] ++ label ++ [93, 40] ++ href ++ [41]

def Entry.raw : Entry → Text
  | .link label url => markup label url
  | .image label url => 33 :: markup label url
  | .badge label inner url => markup (33 :: markup label inner) url

/-- URLs appear in source order, image before enclosing link. -/
def Entry.urls : Entry → List Text
  | .link _ url | .image _ url => [url]
  | .badge _ inner url => [inner, url]

inductive Token where
  | text (value : Text)
  | image (alt href : Text)
  | link (child : Token) (href : Text)

def Token.raw : Token → Text
  | .text value => value
  | .image alt url => 33 :: markup alt url
  | .link child url => markup child.raw url

def Token.urls : Token → List Text
  | .text _ => []
  | .image _ url => [url]
  | .link child url => child.urls ++ [url]

def Entry.emit : Entry → Token
  | .link label url => .link (.text label) url
  | .image label url => .image label url
  | .badge label inner url => .link (.image label inner) url

theorem nested (entry : Entry) :
    entry.emit.raw = entry.raw ∧ entry.emit.urls = entry.urls := by
  cases entry <;> exact ⟨rfl, rfl⟩

inductive Run where
  | last (entry : Entry)
  | more (entry : Entry) (gap : Gap) (rest : Run)

def Run.body : Run → Text
  | .last e => e.raw
  | .more e gap rest => e.raw ++ gap.raw ++ rest.body

def Run.urls : Run → List Text
  | .last e => e.urls
  | .more e _ rest => e.urls ++ rest.urls

def Run.tokens : Run → List Token
  | .last e => [e.emit]
  | .more e gap rest => e.emit :: .text gap.raw :: rest.tokens

theorem partition (r : Run) :
    r.tokens.flatMap Token.raw = r.body ∧ r.tokens.flatMap Token.urls = r.urls := by
  induction r with
  | last e => simp [Run.tokens, Run.body, Run.urls, (nested e).1, (nested e).2]
  | more e gap rest ih =>
    simp [Run.tokens, Run.body, Run.urls, Token.raw, Token.urls, (nested e).1, (nested e).2,
      ih.1, ih.2]

inductive Tail where
  | done
  | pending (gap : Gap) (fragment : Text)

def Tail.raw : Tail → Text
  | .done => []
  | .pending gap fragment => gap.raw ++ fragment

-- A bare final LF belongs to the paragraph raw, outside the inline text.
-- The first two units of a pipe separator are still a provisional tail.
def Tail.valid : Tail → Bool
  | .done => true
  | .pending gap fragment =>
    !fragment.contains 10 && !fragment.contains 60 &&
    ((fragment.isEmpty && gap != .line) || fragment == [33] ||
     (gap == .space && fragment == [124]) || [91].isPrefixOf fragment ||
      [33, 91].isPrefixOf fragment)

variable (allowed : Entry → Prop)

def Run.valid : Run → Prop
  | .last e => allowed e
  | .more e _ rest => allowed e ∧ rest.valid

/-- Separation is assumed only before a *complete* entry. An unfinished
span can coalesce with the preceding gap in the reference text token. -/
structure LocalLaw (lex : Text → List Token) : Prop where
  empty : lex [] = []
  last : ∀ e : Entry, ∀ t : Tail, allowed e → t.valid →
    lex (e.raw ++ t.raw) = e.emit :: lex t.raw
  step : ∀ e : Entry, ∀ g : Gap, ∀ rest : Run, ∀ t : Tail,
    allowed e → rest.valid allowed → t.valid →
    lex (e.raw ++ g.raw ++ rest.body ++ t.raw) =
      e.emit :: .text g.raw :: lex (rest.body ++ t.raw)

def render (lex : Text → List Token) (r : Run) (t : Tail) : List Token :=
  r.tokens ++ match t with
    | .done => []
    | .pending gap fragment => lex (gap.raw ++ fragment)

theorem splice (lex : Text → List Token) (law : LocalLaw allowed lex)
    (r : Run) (t : Tail) (ok : r.valid allowed) (tail : t.valid) :
    render lex r t = lex (r.body ++ t.raw) := by
  induction r with
  | last e =>
    rw [Run.body, law.last e t ok tail]
    cases t <;> simp [render, Run.tokens, Tail.raw, law.empty]
  | more e gap rest ih =>
    change allowed e ∧ rest.valid allowed at ok
    rw [Run.body, law.step e gap rest t ok.1 ok.2 tail, ← ih ok.2]
    simp [render, Run.tokens]

def join (r : Run) (gap : Gap) (suffix : Run) : Run :=
  match r with
  | .last e => .more e gap suffix
  | .more e g rest => .more e g (join rest gap suffix)

private theorem join_fields (r : Run) (gap : Gap) (suffix : Run) :
    (join r gap suffix).body = r.body ++ gap.raw ++ suffix.body ∧
    (join r gap suffix).tokens = r.tokens ++ (.text gap.raw :: suffix.tokens) := by
  induction r with
  | last e => simp [join, Run.tokens, Run.body]
  | more e g rest ih => simp [join, Run.tokens, Run.body, ih.1, ih.2]

/-- The cursor excludes both the incomplete entry and its separator.
Replace those provisional spans with a freshly completed continuation. -/
theorem reuse_prefix (lex : Text → List Token) (r : Run) (old : Tail) (gap : Gap)
    (suffix : Run) (fresh : Tail) :
    (render lex r old).take r.tokens.length ++ (.text gap.raw :: render lex suffix fresh) =
      render lex (join r gap suffix) fresh ∧
    (join r gap suffix).body.take r.body.length = r.body := by
  obtain ⟨body, tokens⟩ := join_fields r gap suffix
  simp [render, tokens, body]

inductive Ending where
  | eof | terminal | gap (rest : Text)

def Ending.raw : Ending → Text
  | .eof => []
  | .terminal => [10]
  | .gap rest => [10, 10] ++ rest

structure Frame where
  raw : Text
  text : Text
  space : Text
  rest : Text

def frame (body : Text) : Ending → Frame
  | .eof => ⟨body, body, [], []⟩
  | .terminal => ⟨body ++ [10], body, [], []⟩
  | .gap rest => ⟨body, body, [10, 10], rest⟩

theorem frame_correct (r : Run) (t : Tail) (ending : Ending) :
    let f := frame (r.body ++ t.raw) ending
    f.raw ++ f.space ++ f.rest = r.body ++ t.raw ++ ending.raw ∧
    f.text = r.tokens.flatMap Token.raw ++ t.raw := by
  cases ending <;> simp [frame, Ending.raw, (partition r).1]

end Incremental.LinkRun
