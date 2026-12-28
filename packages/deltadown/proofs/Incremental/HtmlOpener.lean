import Incremental.HtmlGap

/-!
# How an HTML block that ends at a blank line can start

`opener` spells out the two stock rules on normalized input. A type-6 block
starts with a known name and then a space, a tab, `>` or `/>`. A type-7 block
starts with any complete tag that fills its first line, and that line has its
LF already. Without the LF, more text on the line could undo the block.

The attribute rules are written with splits instead of a matcher, so that they
can be compared with the regular expression. No proof depends on them.
-/
namespace Incremental.HtmlOpener
open List

abbrev Text := List UInt16

def units (s : String) : Text := s.toList.map fun c => c.val.toUInt16

def lower (u : UInt16) : UInt16 := if 65 ≤ u && u ≤ 90 then u + 32 else u

def blockNames : List Text := [
  "address", "article", "aside", "base", "basefont", "blockquote", "body", "caption",
  "center", "col", "colgroup", "dd", "details", "dialog", "dir", "div", "dl", "dt",
  "fieldset", "figcaption", "figure", "footer", "form", "frame", "frameset", "h1", "h2",
  "h3", "h4", "h5", "h6", "head", "header", "hr", "html", "iframe", "legend", "li",
  "link", "main", "menu", "menuitem", "meta", "nav", "noframes", "ol", "optgroup",
  "option", "p", "param", "search", "section", "summary", "table", "tbody", "td",
  "tfoot", "th", "thead", "title", "tr", "track", "ul"].map units

def rawNames : List Text := ["script", "pre", "style", "textarea"].map units

/-- Type 6, after `<` or `</`. -/
def block (rest : Text) : Bool := blockNames.any fun name =>
  name.isPrefixOf (rest.map lower) &&
    ["\t", " ", ">", "/>"].any fun stop => (units stop).isPrefixOf (rest.drop name.length)

def letter (u : UInt16) : Bool := 97 ≤ lower u && lower u ≤ 122
def digit (u : UInt16) : Bool := 48 ≤ u && u ≤ 57
def space (u : UInt16) : Bool := (9 ≤ u && u ≤ 13) || (8192 ≤ u && u ≤ 8202) ||
  [32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279].contains u

/-- Some split of the text satisfies both sides. -/
def split (text : Text) (left right : Text → Bool) : Bool :=
  (range (text.length + 1)).any fun i => left (text.take i) && right (text.drop i)

def pad (text : Text) : Bool := text.all HtmlGap.horizontal

def tagName : Text → Bool
  | [] => false
  | u :: rest => letter u && rest.all fun u => letter u || digit u || u == 45

def quoted (quote : UInt16) (text : Text) : Bool :=
  2 ≤ text.length && text.head? == some quote && text.getLast? == some quote &&
    (text.drop 1).dropLast.all fun u => u != quote && u != 10

def value (text : Text) : Bool := text.isEmpty || split text pad fun rest =>
  rest.head? == some 61 && split (rest.drop 1) pad fun v => quoted 34 v || quoted 39 v ||
    (!v.isEmpty && v.all fun u => !space u && !(units "\"'=<>`").contains u)

def key : Text → Bool
  | [] => false
  | u :: rest => (letter u || u == 58 || u == 95) &&
      rest.all fun u => letter u || digit u || (units "_.:-").contains u

def attr (text : Text) : Bool :=
  split text (fun p => !p.isEmpty && pad p) fun rest => split rest key value

def attributes : Nat → Text → Bool
  | 0, text => text.isEmpty
  | n + 1, text => text.isEmpty || split text attr (attributes n)

/-- A complete tag, after `<` or `</`. -/
def tag (closing : Bool) (text : Text) : Bool :=
  text.getLast? == some 62 &&
    if closing then split text.dropLast tagName pad
    else
      let inner := text.dropLast
      let inner := if inner.getLast? == some 47 then inner.dropLast else inner
      split inner (fun name => tagName name && !rawNames.contains (name.map lower)) fun rest =>
        split rest (attributes rest.length) pad

/-- Type 7, after `<` or `</`. -/
def line (closing : Bool) (rest : Text) : Bool :=
  rest.contains 10 && split (rest.takeWhile (· != 10)) (tag closing) pad

def head (indent : Nat) (closing : Bool) : Text :=
  replicate indent 32 ++ 60 :: if closing then [47] else []

def opener (src : Text) : Bool := (range 4).any fun indent => [false, true].any fun closing =>
  (head indent closing).isPrefixOf src &&
    (block (src.drop (head indent closing).length) ||
      line closing (src.drop (head indent closing).length))

private theorem block_append (rest chunk : Text) (h : block rest = true) :
    block (rest ++ chunk) = true := by
  simp only [block, any_eq_true, Bool.and_eq_true, isPrefixOf_iff_prefix] at *
  obtain ⟨name, known, start, stop, ends, found⟩ := h
  refine ⟨name, known, ?_, stop, ends, ?_⟩
  · rw [map_append]; exact start.trans (prefix_append _ _)
  · rw [drop_append]; exact found.trans (prefix_append _ _)

private theorem first_line (rest chunk : Text) (h : 10 ∈ rest) :
    (rest ++ chunk).takeWhile (· != 10) = rest.takeWhile (· != 10) := by
  induction rest with
  | nil => contradiction
  | cons u us ih =>
    by_cases eq : u = 10
    · simp [eq]
    · have : 10 ∈ us := by simpa [Ne.symm eq] using h
      simp [eq, ih this]

private theorem line_append (closing : Bool) (rest chunk : Text) (h : line closing rest = true) :
    line closing (rest ++ chunk) = true := by
  simp only [line, Bool.and_eq_true, contains_iff_mem] at *
  exact ⟨mem_append_left _ h.1, by rw [first_line rest chunk h.1]; exact h.2⟩

/-- More text never undoes an accepted opening. -/
theorem opener_append (src chunk : Text) (h : opener src = true) :
    opener (src ++ chunk) = true := by
  simp only [opener, any_eq_true, Bool.and_eq_true, Bool.or_eq_true, isPrefixOf_iff_prefix] at *
  obtain ⟨indent, small, closing, known, start, rest⟩ := h
  refine ⟨indent, small, closing, known, start.trans (prefix_append _ _), ?_⟩
  rw [drop_append_of_le_length start.length_le]
  exact rest.imp (block_append _ _) (line_append _ _ _)

theorem opener_angle (src : Text) (h : opener src = true) : 60 ∈ src := by
  simp only [opener, any_eq_true, Bool.and_eq_true, isPrefixOf_iff_prefix] at h
  obtain ⟨_, _, _, _, start, _⟩ := h
  exact start.subset (by simp [head])

end Incremental.HtmlOpener
