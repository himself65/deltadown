import Incremental.Rich

/-!
# Simple inline phrases between Unicode words

Inputs are UTF-16 units. This executable subset covers BMP Han, Kana, Hangul
and a small Latin alphabet. It does not model arbitrary Unicode properties,
grapheme boundaries or Marked's delimiter algorithm. A rejected whole line
falls back to the reference. Its local law on accepted boundaries is assumed.
-/
namespace Incremental.Phrases
abbrev Text := List UInt16

inductive Kind where
  | text | strong | em | del | code | link (href : Text)
  deriving DecidableEq

structure Span where
  kind : Kind
  body : Text
  deriving DecidableEq

def opening : Kind → Text
  | .text => []
  | .strong => [42, 42]
  | .em => [42]
  | .del => [126, 126]
  | .code => [96]
  | .link _ => [91]

def closing : Kind → Text
  | .link href => [93, 40] ++ href ++ [41]
  | other => opening other

def Span.raw (s : Span) := opening s.kind ++ s.body ++ closing s.kind

/-- Neither the delimiters nor a link destination belong to the body. -/
theorem body_owned (s : Span) :
    (s.raw.drop (opening s.kind).length).take s.body.length = s.body ∧
    s.raw.drop ((opening s.kind).length + s.body.length) = closing s.kind := by
  simp [Span.raw, List.append_assoc]

private def eastAsian (u : UInt16) : Bool :=
  (0x4e00 <= u && u <= 0x9fff) || (0x3041 <= u && u <= 0x3096) ||
  (0x30a1 <= u && u <= 0x30fa) || (0xac00 <= u && u <= 0xd7a3)

private def boundary (u : UInt16) : Bool :=
  eastAsian u || [32, 0xff0c, 0x3002, 0xff1f, 0xff01, 0x3001, 0xff1a, 0xff1b].contains u

private def ascii (u : UInt16) : Bool :=
  (65 <= u && u <= 90) || (97 <= u && u <= 122) || (48 <= u && u <= 57)

private def word (u : UInt16) := ascii u || eastAsian u || u == 0xe9
private def words (u : UInt16) := word u || u == 32
private def joined (u : UInt16) := words u || u == 45
private def ordinary (u : UInt16) := word u || boundary u
private def code (u : UInt16) := words u || u == 45 || u == 215
private def path (u : UInt16) := ascii u || u == 47 || u == 45

private def destination (href : Text) : Bool :=
  let base := href.takeWhile path
  let query := href.drop base.length
  base.head? == some 47 && (query.isEmpty || (query.head? == some 63 &&
    match (query.drop 1).splitOn 61 with
    | [key, value] => !key.isEmpty && key.all ascii && !value.isEmpty && value.all ascii
    | _ => false))

private def phrase (body : Text) : Bool :=
  !body.isEmpty && body.all words && (body.splitOn 32).all (fun w => !w.isEmpty)

private def canPreview : Kind → Bool
  | .strong | .em | .del | .code => true
  | _ => false

/-- A provisional ending after ordinary text on the same line. It must
stay in the preceding text token. Links have a separate, narrower rule. -/
def preview (left : Text) (k : Kind) (body : Text) : Option Span :=
  if canPreview k && left.all ordinary && left.getLast?.any boundary && body.all joined then
    some ⟨.text, left ++ opening k ++ body⟩
  else none

/-- The entire original suffix is available for the next write. -/
theorem preview_raw {left body : Text} {k : Kind} {s : Span}
    (ok : preview left k body = some s) (more : Text) :
    s.kind = .text ∧ s.raw ++ more = left ++ opening k ++ (body ++ more) := by
  unfold preview at ok
  split at ok
  · cases ok
    simp [Span.raw, opening, closing]
  · contradiction

/-- With no body yet, one or two stars after ordinary text can go
straight into the literal. The next write recovers the entire source. -/
theorem bare_stars (left more : Text) (k : Kind)
    (stars : k = .em ∨ k = .strong)
    (plain : left.all ordinary = true) (edge : left.getLast?.any boundary = true) :
    let s : Span := ⟨.text, left ++ opening k⟩
    preview left k [] = some s ∧ s.raw ++ more = left ++ (opening k ++ more) := by
  rcases stars with rfl | rfl <;>
    simp [preview, canPreview, plain, edge, Span.raw, opening, closing, List.append_assoc]

/-- Even part of a closing run invalidates the literal preview. -/
theorem preview_reopen (left body more : Text) (k : Kind) {u : UInt16}
    (mark : u ∈ closing k) : preview left k (body ++ u :: more) = none := by
  cases k <;> simp [closing, opening] at mark
  all_goals try subst u
  all_goals simp [preview, canPreview, joined, words, word, ascii, eastAsian]

/-- Normalize hyphens only for checking the words in formatted text. -/
def wordSeparators (body : Text) : Text :=
  body.map (fun u => if u == 45 then 32 else u)

def eligible (left rest : Text) (s : Span) : Bool :=
  match s.kind with
  | .text => !s.body.isEmpty && s.body.all ordinary
  | k =>
    (left.isEmpty || left.getLast?.any boundary) &&
    (rest.isEmpty || rest.head?.any boundary) &&
    match k with
    | .code => s.body.head?.any word && s.body.getLast?.any word && s.body.all code
    | .link href => phrase s.body && destination href
    | _ => phrase (wordSeparators s.body)

/-- A leading, repeated or trailing separator would give an empty word. -/
theorem joined_words {left rest : Text} {s : Span}
    (kind : s.kind = .strong ∨ s.kind = .em ∨ s.kind = .del)
    (ok : eligible left rest s = true) :
    ∀ w ∈ (wordSeparators s.body).splitOn 32, w ≠ [] := by
  rcases kind with k | k | k <;> simp [eligible, k, phrase] at ok
  all_goals exact ok.2.2

-- Proposal alone is insufficient. The raw check below checks the exact
-- delimiter, label punctuation and destination against the original units.
private def propose (src : Text) : Span :=
  match src with
  | 42 :: 42 :: xs => ⟨.strong, xs.takeWhile joined⟩
  | 42 :: xs => ⟨.em, xs.takeWhile joined⟩
  | 126 :: 126 :: xs => ⟨.del, xs.takeWhile joined⟩
  | 96 :: xs => ⟨.code, xs.takeWhile code⟩
  | 91 :: xs =>
    let label := xs.takeWhile words
    let href := (xs.drop (label.length + 2)).takeWhile (· != 41)
    ⟨.link href, label⟩
  | _ => ⟨.text, src.takeWhile ordinary⟩

def next (left src : Text) : Option Span :=
  let s := propose src
  if s.raw <+: src ∧ eligible left (src.drop s.raw.length) s then some s else none

theorem guarded {left src : Text} {s : Span} (accepted : next left src = some s) :
    ∃ rest, src = opening s.kind ++ s.body ++ closing s.kind ++ rest ∧
      eligible left rest s = true := by
  unfold next at accepted
  dsimp only at accepted
  split at accepted
  · rename_i valid
    have ok : s.raw <+: src ∧ eligible left (src.drop s.raw.length) s := by
      rwa [← Option.some.inj accepted]
    obtain ⟨⟨rest, eq⟩, allowed⟩ := ok
    rw [← eq, List.drop_left] at allowed
    exact ⟨rest, eq.symm, allowed⟩
  · contradiction

def parse := Rich.scan Span.raw next []

theorem partition {src : Text} {ts : List Span} (accepted : parse src = some ts) :
    ts.flatMap Span.raw = src ∧ ∀ s ∈ ts, s.raw ≠ [] :=
  Rich.exact_raw Span.raw next accepted

theorem resolve_correct (reference : Text → Text → List Span)
    (law : Rich.LocalLaw Span.raw next reference) (src : Text) :
    Rich.resolve Span.raw next reference [] src = reference [] src :=
  Rich.resolve_correct Span.raw next reference law [] src

/-- A complete inline job with a leading double star and zero or one
closing star. A single closer pairs only with the second opening star. -/
def leading (src : Text) : Option (List Span) :=
  let body := (src.drop 2).takeWhile words
  if phrase body then
    if src = [42, 42] ++ body then some [⟨.text, src⟩]
    else if src = [42, 42] ++ body ++ [42] then some [⟨.text, [42]⟩, ⟨.em, body⟩]
    else none
  else none

/-- The first literal retains an opener. Re-reading the whole job can
therefore recover the exact source, including the provisional emphasis. -/
theorem leading_exact {src : Text} {ts : List Span} (ok : leading src = some ts) :
    ts.flatMap Span.raw = src ∧ ∃ tail rest, ts = ⟨.text, 42 :: tail⟩ :: rest := by
  unfold leading at ok
  dsimp only at ok
  split at ok <;> try contradiction
  split at ok
  · rename_i eq
    cases ok
    exact ⟨by simp [Span.raw, opening, closing], by rw [eq]; exact ⟨_, _, rfl⟩⟩
  · split at ok <;> try contradiction
    rename_i eq
    cases ok
    exact ⟨by simpa [Span.raw, opening, closing] using eq.symm, ⟨_, _, rfl⟩⟩

/-- Both unfinished shapes become the same strong span when the missing
stars arrive. The body contains only nonempty, space-separated words. -/
theorem leading_finish {src : Text} {ts : List Span} (ok : leading src = some ts) :
    ∃ body, (∀ w ∈ body.splitOn 32, w ≠ []) ∧
      ((ts = [⟨.text, src⟩] ∧ src ++ [42, 42] = (⟨.strong, body⟩ : Span).raw) ∨
       (ts = [⟨.text, [42]⟩, ⟨.em, body⟩] ∧ src ++ [42] = (⟨.strong, body⟩ : Span).raw)) := by
  unfold leading at ok
  dsimp only at ok
  split at ok <;> try contradiction
  rename_i valid
  simp [phrase] at valid
  refine ⟨_, valid.2, ?_⟩
  split at ok
  · rename_i eq
    cases ok
    exact .inl ⟨rfl, congrArg (· ++ [42, 42]) eq⟩
  · split at ok <;> try contradiction
    rename_i eq
    cases ok
    exact .inr ⟨rfl, by simpa [Span.raw, opening, closing] using congrArg (· ++ [42]) eq⟩

private def leadingVectors (body : Text) : Bool :=
  let openJob := [42, 42] ++ body
  decide (leading openJob = some [⟨.text, openJob⟩]) &&
  decide (leading (openJob ++ [42]) = some [⟨.text, [42]⟩, ⟨.em, body⟩]) &&
  (leading (openJob ++ [42, 42])).isNone

#guard [[65], [0x4e2d, 32, 49], [0xe9], [0x30ab, 0xac00]].all leadingVectors
#guard [[], [32, 65], [65, 32], [65, 32, 32, 66], [65, 64, 66], [91, 65, 93]].all
  (fun body => (leading ([42, 42] ++ body)).isNone)

/-- Only a configured CJK inline job can take this shortcut after text.
The caller supplies the literal prefix up to the first marker. -/
def cjkPartial (cjk : Bool) (left body : Text) : Option (List Span) :=
  if cjk && left.all ordinary && left.getLast?.any boundary && phrase body then
    some [⟨.text, left ++ [42]⟩, ⟨.em, body⟩]
  else none

/-- No delimiter is lost by putting the first star in the preceding
text. A second closer recovers the raw source of a strong span. -/
theorem cjkPartial_exact {cjk : Bool} {left body : Text} {ts : List Span}
    (ok : cjkPartial cjk left body = some ts) :
    cjk = true ∧ ts.flatMap Span.raw = left ++ [42, 42] ++ body ++ [42] ∧
      ts.flatMap Span.raw ++ [42] = left ++ (⟨.strong, body⟩ : Span).raw := by
  unfold cjkPartial at ok
  split at ok <;> try contradiction
  rename_i valid
  cases ok
  simp only [Bool.and_eq_true] at valid
  exact ⟨valid.1.1.1, by simp [Span.raw, opening, closing, List.append_assoc]⟩

#guard (cjkPartial false [0x4e2d] [65]).isNone
#guard (cjkPartial true [65] [65]).isNone
#guard (cjkPartial true [0x4e2d] [65, 32]).isNone

end Incremental.Phrases
