import Incremental.Plain

/-!
# Text and lines for the model of Marked

The files in this folder are Marked 18.4.5 with its default options, written in
Lean. Every function has the name of its source or quotes its regular
expression. Text is a list of UTF-16 units in which each line ends with LF, like
the input of `blockTokens` in Lexer.ts.
-/
namespace Incremental.Marked
open List

abbrev Text := List UInt16

/-- `[ \t]` -/
abbrev spaceTab (u : UInt16) : Bool := HtmlGap.horizontal u

/-- `[ \t\n]` -/
def blankUnit (u : UInt16) : Bool := u == 32 || u == 9 || u == 10

/-- `\s` -/
abbrev white (u : UInt16) : Bool := HtmlOpener.space u

/-- `.` matches all other units. -/
def terminator (u : UInt16) : Bool := u == 10 || u == 13 || u == 0x2028 || u == 0x2029

abbrev digit (u : UInt16) : Bool := HtmlOpener.digit u
abbrev letter (u : UInt16) : Bool := HtmlOpener.letter u
abbrev lower (u : UInt16) : UInt16 := HtmlOpener.lower u
abbrev units (text : String) : Text := HtmlOpener.units text

/-- `\w` -/
def wordUnit (u : UInt16) : Bool := letter u || digit u || u == 95

def trimStart (p : UInt16 → Bool) (s : Text) : Text := s.dropWhile p
def trimEnd (p : UInt16 → Bool) (s : Text) : Text := (s.reverse.dropWhile p).reverse

/-- `String.prototype.trim` -/
def trim (s : Text) : Text := trimEnd white (trimStart white s)

/-- The line at the start, without its LF. -/
def line (s : Text) : Text := s.takeWhile (· != 10)

/-- What follows the first line, from its LF on. -/
def rest (s : Text) : Text := s.dropWhile (· != 10)

/-- What follows the LF of the first line. -/
def next (s : Text) : Text := (rest s).drop 1

theorem rest_length (s : Text) : (rest s).length ≤ s.length :=
  (dropWhile_sublist _).length_le

theorem next_length {s : Text} (more : rest s ≠ []) : (next s).length < s.length := by
  have := rest_length s
  have := length_pos_iff.mpr more
  simp only [next, length_drop]
  omega

theorem last_append (s : Text) {t : Text} (more : t ≠ []) : (s ++ t).getLast? = t.getLast? := by
  cases t with
  | nil => contradiction
  | cons u t => simp [getLast?_append, getLast?_cons]

/-- `split('\n')` -/
def lines (s : Text) : List Text := s.splitOn 10

/-- `join('\n')` -/
def unlines (rows : List Text) : Text := [10].intercalate rows

/-- `^[ \t]*$` -/
def blank (s : Text) : Bool := s.all spaceTab

/-- How many spaces start the text. -/
def indent (s : Text) : Nat := (s.takeWhile (· == 32)).length

/-- ` {0,most}` and then `test`, which does not start with a space. -/
def within (most : Nat) (test : Text → Bool) (s : Text) : Bool :=
  indent s ≤ most && test (s.drop (indent s))

/-- `search(/[^ ]/)` -/
def search (s : Text) : Int := if indent s == s.length then -1 else indent s

/-- The first split of the text whose second half starts with `mark`. -/
def find (mark : Text) : Text → Option Nat
  | [] => if mark.isEmpty then some 0 else none
  | u :: rest => if mark.isPrefixOf (u :: rest) then some 0 else (find mark rest).map (· + 1)

def spaces (n : Nat) : Text := replicate n 32

/-- `expandTabs`: a tab ends at the next column that is a multiple of four. Both halves of a
surrogate pair are one column. -/
def expandTabs (column : Nat) : Text → Text
  | [] => []
  | u :: rest =>
    if u == 9 then
      let width := 4 - column % 4
      spaces width ++ expandTabs (column + width) rest
    else u :: expandTabs (if Plain.high u && rest.head?.any Plain.low then column else column + 1) rest

theorem expandTabs_next (column : Nat) {u : UInt16} (tab : (u == 9) = false) (single : Plain.high u = false)
    (rest : Text) : expandTabs column (u :: rest) = u :: expandTabs (column + 1) rest := by
  rw [expandTabs, tab, single]
  rfl

/-- `expandIndent`: only the tabs at the start of a line. -/
def expandIndent (column : Nat) (s : Text) : Text :=
  let pad := s.takeWhile spaceTab
  expandTabs column pad ++ s.drop pad.length

/-- `replace(/^[ \t]+/gm, '')`. Here a line also starts after U+2028 and U+2029. -/
def stripLines : Bool → Text → Text
  | _, [] => []
  | start, u :: rest =>
    if start && spaceTab u then stripLines true rest
    else u :: stripLines (terminator u) rest

/-- `replace(/\n[ \t]+/g, '\n')` -/
def stripAfterLf : Bool → Text → Text
  | _, [] => []
  | start, u :: rest =>
    if start && spaceTab u then stripAfterLf true rest
    else u :: stripAfterLf (u == 10) rest

/-- `^(?: {0,3}\t| {1,4})` -/
def codeIndent (s : Text) : Nat :=
  let n := indent s
  if n ≤ 3 && (s.drop n).head? == some 9 then n + 1 else min n 4

/-- `replace(/^(?: {0,3}\t| {1,4})/gm, '')`. `skip` is what is left of a match. -/
def removeIndent : (start : Bool) → (skip : Nat) → Text → Text
  | _, _, [] => []
  | _, skip + 1, _ :: rest => removeIndent false skip rest
  | true, 0, u :: rest =>
    match codeIndent (u :: rest) with
    | 0 => u :: removeIndent (terminator u) 0 rest
    | n + 1 => removeIndent false n rest
  | false, 0, u :: rest => u :: removeIndent (terminator u) 0 rest

/-- `trimTrailingBlankLines`: one LF at the end stays, more blank lines go. -/
def trimBlankLines (s : Text) : Text :=
  let body := trimEnd blankUnit s
  let tail := s.drop body.length
  if tail.count 10 ≤ 1 then s
  else if body.isEmpty then []
  else body ++ line tail

/-- ASCII punctuation after a backslash: `anyPunctuation`. -/
def punctuation (u : UInt16) : Bool :=
  (33 ≤ u && u ≤ 47) || (58 ≤ u && u ≤ 64) || (91 ≤ u && u ≤ 96) || (123 ≤ u && u ≤ 126)

/-- `replace(anyPunctuation, '$1')` -/
def unescape : Text → Text
  | [] => []
  | [u] => [u]
  | u :: v :: rest =>
    if u == 92 && punctuation v then v :: unescape rest else u :: unescape (v :: rest)

end Incremental.Marked
