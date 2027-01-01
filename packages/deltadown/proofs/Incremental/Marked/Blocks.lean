import Incremental.Marked.Containers

/-!
# The block lexer

`blockTokens` in Lexer.ts tries the tokenizers in a fixed order, and the first
one that matches makes a token. Some tokens go into the one before them. The
lexer for what is inside of lists and quotes is one level below, and `blocks` has
enough levels for the whole text.
-/
namespace Incremental.Marked
open List

/-- One token of the source. -/
structure Step where
  token : Token
  /-- How many units it reads. -/
  size : Nat
  /-- It takes the place of the token before it. -/
  amends : Bool := false
  defs : Links := []

def Token.isParagraph (t : Token) : Bool := match t.info with | .paragraph .. => true | _ => false
def Token.isText (t : Token) : Bool := match t.info with | .textBlock .. => true | _ => false
def Token.isDefinition (t : Token) : Bool := match t.info with | .definition .. => true | _ => false

/-- `#appendRaw`, and a new line in the text. -/
def Token.append (t : Token) (raw text : Text) : Token :=
  match t with
  | .node old info children =>
    let raw := old ++ (if old.getLast? == some 10 then [] else [10]) ++ raw
    let info := match info with
      | .paragraph body _ => .paragraph (body ++ 10 :: text) (body ++ 10 :: text)
      | .textBlock body _ => .textBlock (body ++ 10 :: text) (body ++ 10 :: text)
      | info => info
    .node raw info children

section
variable (unicode : Unicode) (lexer : Lexer) (context : Context) (last : Option Token) (src : Text)

/-- A token that stands alone. -/
def single (raw : Text) (info : Info) (children : List Token := []) : Step :=
  { token := .node raw info children, size := raw.length }

def spaceStep : Option Step :=
  let raw := space src
  if raw.isEmpty then none
  else match last with
    | some (.node old info children) =>
      if raw.length == 1
      then some { token := .node (old ++ raw) info children, size := 1, amends := true }
      else some (single raw .space)
    | none => some (single raw .space)

def codeStep : Option Step :=
  if last.any (fun t => t.isParagraph || t.isText || t.isDefinition) || !codeLine src then none
  else
    let raw := codeRaw src
    some (single raw (.code (removeIndent true 0 raw) none))

/-- `indentCodeCompensation` for the text of a fence -/
def dedentFence (canExpand : Bool) (fence : Fence) (text : Text) : Text :=
  let width := fenceIndent fence.raw
  if width == 0 then text
  else unlines ((lines text).map fun l =>
    let pad := (l.takeWhile spaceTab).take 3
    let tab := pad.idxOf 9
    if tab < pad.length && tab < width && canExpand then spaces (4 - width) ++ l.drop (tab + 1)
    else if tab < pad.length && tab < width && fence.run.head? == some 126 then l
    else l.drop (min pad.length width))

def fenceStep : Option Step :=
  (fence src).map fun f =>
    let text := dedentFence (context.top && !context.inQuote) f (f.body.getD [])
    let text := if f.body.isSome && (text.isEmpty || text.getLast? == some 10)
      then text ++ [10] else text
    single f.raw (.code text (some (unescape (trimEnd spaceTab (trimStart spaceTab f.info)))))

def headingStep : Option Step :=
  (heading src).map fun (depth, text) => single (line src) (.heading depth text)

def hrStep : Option Step := if hr 3 src then some (single (line src) .hr) else none

def quoteStep : Option Step :=
  (quoteToken lexer context src).map fun (token, defs) => { token, size := token.raw.length, defs }

def listStep : Option Step :=
  (listToken lexer context last src).map fun (token, defs) =>
    { token, size := token.raw.length, defs }

def htmlStep : Option Step :=
  (html src).bind fun (text, name) =>
    if last.any (fun t => t.isParagraph || t.isText || t.isDefinition) &&
      !htmlStart 3 true true src then none
    else
      let raw := trimBlankLines text
      some (single raw (.html (if raw.length == text.length then raw else raw ++ [10])
        ([units "pre", units "script", units "style"].contains name)))

def definitionStep : Option Step :=
  (definitionToken unicode src).map fun token =>
    match last, token.info with
    | some t, .definition label href title =>
      if t.isParagraph || t.isText then
        { token := t.append token.raw (stripLines true token.raw), size := token.raw.length, amends := true }
      else { token, size := token.raw.length, defs := [(label, ⟨href, title⟩)] }
    | none, .definition label href title =>
      { token, size := token.raw.length, defs := [(label, ⟨href, title⟩)] }
    | _, _ => { token, size := token.raw.length }

/-- `isLazyDelimiter` for the line after the one at the start of `s` -/
def Context.isLazy (context : Context) (s : Text) : Bool :=
  context.column.any fun column => column (next s).length == -1

def align (cell : Text) : Align :=
  let cell := trimEnd spaceTab (trimStart spaceTab cell)
  match cell.head? == some 58, cell.getLast? == some 58 with
  | false, true => .right
  | true, true => .center
  | true, false => .left
  | false, false => .none

/-- The two lines are the start of a table here. -/
def tableAt (s : Text) : Option (List Text × List Text) :=
  (tableHeader s).bind fun header => if context.isLazy s then none else tableColumns header

def tableStep : Option Step :=
  (tableAt context src).map fun (heads, aligns) =>
    let second := next src
    let body := tableRows (next second)
    let raw := trimEnd (· == 10) (line src ++ 10 :: line second ++ (rest second).take 1 ++ body)
    let rows := if body.all cellPad then []
      else
        let pad := trimEnd spaceTab body
        lines (if pad.getLast? == some 10 then pad.dropLast else body)
    let aligns := aligns.map align
    let cells (header : Bool) (texts : List Text) := Token.node [] .row
      ((texts.zip aligns).map fun (text, align) => .node [] (.cell text header align) [])
    single raw (.table aligns)
      (cells true heads :: rows.map fun row => cells false (rowCells heads.length row))

/-- A table starts in the text of a setext heading. `src` is the text from the same line on. -/
def tableInside : Nat → (text : Text) → (src : Text) → Bool
  | 0, _, _ => false
  | n + 1, text, src =>
    if rest text = [] then false
    else match tableHeader text with
      | some header =>
        if context.isLazy src then tableInside n (next text) (next src)
        else (tableColumns header).isSome
      | none => tableInside n (next text) (next src)

def setextStep : Option Step :=
  (setext (last.any (·.isDefinition)) src).bind fun (text, below) =>
    if text.any (fun u => u == 58 || u == 124) && tableInside context text.length text src then none
    else
      let depth := if (below.drop (indent below)).head? == some 61 then 1 else 2
      some (single (text ++ 10 :: below) (.heading depth (stripAfterLf false (trim text))))

def paragraphStep : Option Step :=
  if !context.top then none
  else
    let raw := paragraph false (tableHeader src).isNone src
    if raw.isEmpty then none
    else
      let text := if !raw.contains 10 && raw.head?.any (32 < ·) then raw else stripLines true raw
      match last with
      | some t => if t.isParagraph
          then some { token := t.append raw text, size := raw.length, amends := true }
          else some (single raw (.paragraph text text))
      | none => some (single raw (.paragraph text text))

/-- `textIndentedContinuation` -/
def indentedLines (s : Text) : Text :=
  match s with
  | [] => []
  | u :: after =>
    if codeStart after && !blank (line after) then u :: line after ++ indentedLines (rest after) else []
termination_by s.length
decreasing_by
  have := rest_length after
  simp only [length_cons]
  omega

def textStep : Option Step :=
  let first := line src
  if first.isEmpty then none
  else
    let more := indentedLines (rest src)
    let raw := first ++ more
    -- The last line can start a table.
    let start := (raw.reverse.dropWhile (· != 10)).length - 1
    let raw := if !more.isEmpty && (tableAt context (src.drop (start + 1))).isSome
      then raw.take start else raw
    let text := if !more.isEmpty || context.isLazy src ||
        (last.any (·.isText) && (context.inQuote || codeLine raw)) then stripLines true raw else raw
    match last with
    | some t => if t.isText
        then some { token := t.append raw text, size := raw.length, amends := true }
        else some (single raw (.textBlock text text))
    | none => some (single raw (.textBlock text text))

/-- The first tokenizer that matches. -/
def step : Option Step :=
  spaceStep last src <|> codeStep last src <|> fenceStep context src <|> headingStep src <|>
  hrStep src <|> quoteStep lexer context src <|> listStep lexer context last src <|>
  htmlStep last src <|> definitionStep unicode last src <|> tableStep context src <|>
  setextStep context last src <|> paragraphStep context last src <|> textStep context last src
end

/-- The tokens of the text, from `last` on, and the definitions in them. -/
def run (unicode : Unicode) (lexer : Lexer) (context : Context) (last : Option Token) (src : Text) :
    List Token × Links :=
  if _h : src = [] then (last.toList, [])
  else match step unicode lexer context last src with
    | none => (last.toList, [])
    | some s =>
      let (tokens, defs) := run unicode lexer context (some s.token) (src.drop (s.size - 1 + 1))
      (if s.amends then tokens else last.toList ++ tokens, s.defs ++ defs)
termination_by src.length
decreasing_by
  have := length_pos_iff.mpr _h
  simp only [length_drop]
  omega

/-- The lexer with `n` levels of containers. -/
def level (unicode : Unicode) : Nat → Lexer
  | 0 => { run := fun _ tokens _ => (tokens, []), list := fun _ _ _ => none, quote := fun _ _ => none }
  | n + 1 =>
    let inner := level unicode n
    { run := fun context tokens src =>
        let (more, defs) := run unicode inner context tokens.getLast? src
        (tokens.dropLast ++ more, defs)
      list := listToken inner
      quote := quoteToken inner }

/-- The blocks of a text in this context, with their jobs, and its definitions. -/
def blocks (context : Context) (unicode : Unicode) (src : Text) : List Token × Links :=
  run unicode (level unicode src.length) context none src

end Incremental.Marked
