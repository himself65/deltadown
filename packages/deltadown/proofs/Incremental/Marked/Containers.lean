import Incremental.Marked.Items

/-!
# Lists and block quotes

Both read their lines first and then lex what is inside with the lexer of the next
level. `Lexer` has the functions of that level. Here we assume nothing about them.

Each item is read as if no other item had drawn on the allowance that they share. The tokens
say which items do that (`Info.drawn`), and `Shared` has the lexer that really shares it.
-/
namespace Incremental.Marked
open List

/-- The state of Lexer.ts that a tokenizer can see. -/
structure Context where
  /-- Text at this level makes paragraphs. In a list item it makes text tokens. -/
  top : Bool := true
  /-- `inBlockquote` -/
  inQuote : Bool := false
  /-- `lineColumn`: the column in the document for what is left of the text. -/
  column : Option (Nat → Int) := none

structure Lexer where
  /-- `blockTokens`, which goes on after these tokens. -/
  run : Context → List Token → Text → List Token × Links
  list : Context → Option Token → Text → Option (Token × Links)
  quote : Context → Text → Option (Token × Links)
  /-- `canContinue`, and what can still be lexed ahead after it. -/
  ahead : (inQuote : Bool) → Option (Nat → Int) → Text → Nat → Bool × Nat

def Context.columnAt (context : Context) (left : Nat) : Int :=
  match context.column with
  | some column => column left
  | none => 0

mutual
/-- A lazy line can continue the last paragraph in this token. -/
def Token.isOpen : Token → Bool
  | .node raw info children => match info with
    | .item .. => endsInParagraph false children
    | .paragraph .. | .textBlock .. | .definition .. => raw.getLast? != some 10
    | .list .. | .quote .. => raw.getLast? != some 10 && endsInParagraph false children
    | _ => false

/-- `endsInParagraph`. Space without an LF does not count. -/
def endsInParagraph (isOpen : Bool) : List Token → Bool
  | [] => isOpen
  | t :: tokens => endsInParagraph (match t.info with
      | .space => isOpen && !t.raw.contains 10
      | _ => t.isOpen) tokens
end

/-- Read lines until `step` does not accept one. -/
def scanLines {σ : Type} (step : σ → Text → σ × Bool) (s : σ) (src : Text) : σ × Text :=
  if src = [] then (s, [])
  else
    let (s, more) := step s (line src)
    if _h : more && rest src ≠ [] then scanLines step s (next src)
    else (s, if more then [] else src)
termination_by src.length
decreasing_by
  simp only [Bool.and_eq_true, decide_eq_true_eq] at _h
  exact next_length _h.2

/-- Skip blank lines. -/
def skipBlank (src : Text) : Text :=
  (scanLines (fun (_ : Unit) l => ((), blank l)) () src).2

/-! ## Lists -/

/-- The last unit of the marker. All items of a list have the same one. -/
def markOf (s : Text) : Option UInt16 := (s.drop (indent s))[bullet (s.drop (indent s)) - 1]?

/-- `itemRegex`, and the line is not a rule -/
def itemStart (mark : Option UInt16) (s : Text) : Bool :=
  listStart 3 s && markOf s == mark && !hr 3 s

structure Item where
  raw : Text
  text : Text
  shape : Shape
  /-- The places of its lines in the document, if its children need them. -/
  columns : Option (List Nat)
  /-- It has drawn on what all items share. -/
  drawn : Bool := false

/-- The line with the marker: where the text of the item starts, and the loop before the
next line. `parent` is the column of the line in the document. -/
def openItem {β : Type} (context : Context) (parent : Int) (l : Text) (count : β) : Shape × Loop β :=
  let marker := indent l + bullet (l.drop (indent l))
  let first := expandIndent (parent + marker).toNat (l.drop marker)
  let isBlank := blank first
  let pad := if isBlank || 4 < indent first then 1 else indent first
  let shape : Shape := { width := marker + pad, parent }
  let text := first.drop pad
  let text := if isBlank then first
    else if context.top && !context.inQuote && text.contains 9
      then expandMarkerTabs text.length shape.width text else text
  (shape, { contents := if isBlank then [] else text, line := text, blank := isBlank, count })

/-- One item and the text after it. -/
def readItem (lexer : Lexer) (context : Context) (src : Text) : Item × Text :=
  let (shape, start) := openItem context (context.columnAt src.length) (line src) ({} : Allowance)
  let (s, after) := if start.blank && blank (line (next src)) then (start, skipBlank (next src))
    else scanLines (Loop.next shape (Allowance.opens (lexer.ahead context.inQuote))) start (next src)
  let columns := if !s.rows.isEmpty || s.ended || hasTabbedTable s.contents then some s.rows else none
  ({ raw := src.take (src.length - after.length), text := s.contents, shape, columns
     drawn := s.count.spare != ({} : Allowance).spare }, after)

theorem scanLines_length {σ : Type} (step : σ → Text → σ × Bool) (s : σ) (src : Text) :
    (scanLines step s src).2.length ≤ src.length := by
  fun_induction scanLines step s src with
  | case1 => simp
  | case2 s src _ t more eq h ih =>
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    exact Nat.le_trans ih (Nat.le_of_lt (next_length h.2))
  | case3 => split <;> simp

theorem next_lt {s : Text} (h : s ≠ []) : (next s).length < s.length := by
  have := rest_length s
  have := length_pos_iff.mpr h
  simp only [next, length_drop]
  omega

theorem readItem_length (lexer : Lexer) (context : Context) {src : Text} (h : src ≠ []) :
    (readItem lexer context src).2.length < src.length := by
  have := next_lt h
  simp only [readItem]
  split
  · exact Nat.lt_of_le_of_lt (scanLines_length ..) this
  · exact Nat.lt_of_le_of_lt (scanLines_length ..) this

/-- All items with the same marker. -/
def readItems (lexer : Lexer) (context : Context) (mark : Option UInt16) (src : Text) :
    List Item × Text :=
  if _h : src ≠ [] ∧ itemStart mark src = true then
    let item := readItem lexer context src
    let (items, after) := readItems lexer context mark item.2
    (item.1 :: items, after)
  else ([], src)
termination_by src.length
decreasing_by exact readItem_length lexer context _h.1

/-- `doubleBlankLine` -/
def doubleBlank (raw : Text) : Bool := 2 ≤ (raw.drop (trimEnd blankUnit raw).length).count 10

/-- `dedentColumns` -/
def dedent (width : Nat) : (column : Nat) → Text → Text
  | _, [] => []
  | column, u :: s =>
    if !spaceTab u then u :: s
    else
      let size := if u == 9 then 4 - column % 4 else 1
      if width < column + size then
        if column < width then spaces (column + size - width) ++ s else u :: s
      else dedent width (column + size) s

/-- `indentCodeCompensation`: the indentation of a fence. -/
def fenceIndent (raw : Text) : Nat :=
  let n := indent raw
  let s := raw.drop n
  if n ≤ 3 && ((units "```").isPrefixOf s || (units "~~~").isPrefixOf s) then n else 0

/-- The code in a fence gets the tabs of the document back. -/
def restoreTabs (rows : List Text) (width : Nat) : (text : Text) → (start : Nat) →
    List Token → List Token
  | _, _, [] => []
  | text, start, t :: tokens =>
    if !t.raw.isPrefixOf text then t :: tokens
    else
      let all := lines t.raw
      let own := if all.getLast?.any (·.isEmpty) then all.dropLast else all
      let t' := match t, fenceOpen (own.headD []) with
        | .node raw (.code _ (some lang)) children, some run =>
          let last := if closing run (own.getLast?.getD []) then 1 else 0
          let content := (rows.drop (start + 1)).take (own.length - last - 1)
          if content.any (·.contains 9) then
            let restored := unlines (content.map (dedent (width + fenceIndent raw) 0))
            let restored := if restored.getLast?.all (· == 10) then restored ++ [10] else restored
            .node raw (.code restored (some lang)) children
          else t
        | _, _ => t
      t' :: restoreTabs rows width (text.drop t.raw.length) (start + t.raw.count 10) tokens

/-- `gfmTaskMarker` at this place -/
def taskMarker : Text → Bool
  | 91 :: u :: 93 :: _ => BlockCuts.taskUnit u
  | _ => false

/-- The marker that is first in the text. -/
def findTask : Text → Option Text
  | [] => none
  | u :: s => if taskMarker (u :: s) then some ((u :: s).take 3) else findTask s

/-- `listReplaceTask`: the text without its marker. -/
def dropTask (s : Text) : Text :=
  if taskMarker s && (s.drop 3).head?.any spaceTab then (s.drop 3).dropWhile spaceTab else s

/-- `listIsTask` -/
def isTask (s : Text) : Bool :=
  taskMarker s && (s.drop 3).head?.any spaceTab && (dropTask s).head?.any fun u => !white u

/-- In a loose list text is a paragraph. -/
def promote (loose : Bool) (t : Token) : Token :=
  match t with
  | .node raw (.textBlock text job) children =>
    if loose then .node raw (.paragraph text job) children else t
  | _ => t

/-- The second pass over an item: its checkbox and its type. -/
def itemToken (loose : Bool) (item : Item) (tokens : List Token) : Token :=
  let plain := .node item.raw (.item item.text false none loose item.drawn) (tokens.map (promote loose))
  if !isTask item.text then plain
  else
    let text := dropTask item.text
    match tokens with
    | .node raw info [] :: tokens =>
      let body := match info with
        | .paragraph body _ => some body
        | .textBlock body _ => some body
        | _ => none
      match body, findTask item.raw with
      | some body, some marker =>
        let isChecked := marker[1]?.any fun u => u == 120 || u == 88
        let box := marker ++ [32]
        let checkbox := Token.node box (.checkbox isChecked) []
        let raw := dropTask raw
        let body := dropTask body
        let children := if loose
          then .node (box ++ raw) (.paragraph (box ++ body) body) [checkbox] :: tokens
          else
            let first := match info with
              | .paragraph .. => Info.paragraph body body
              | _ => .textBlock body body
            checkbox :: .node raw first [] :: tokens
        .node item.raw (.item text true (some isChecked) loose item.drawn) (children.map (promote loose))
      | some body, none =>
        let first := match info with
          | .paragraph .. => Info.paragraph (dropTask body) (dropTask body)
          | _ => .textBlock (dropTask body) (dropTask body)
        .node item.raw (.item text true none loose item.drawn)
          ((.node (dropTask raw) first [] :: tokens).map (promote loose))
      | none, _ => plain
    | _ => plain

/-- The last item of a list does not have the blank lines below it. -/
def Item.trimmed (item : Item) : Item :=
  { item with raw := trimEnd blankUnit item.raw, text := trimEnd blankUnit item.text }

/-- Where the lexer of the next level reads the text of an item. -/
def Item.inside (item : Item) (context : Context) : Context :=
  { context with
    top := false
    column := item.columns.map fun rows => item.shape.columns rows item.text.length }

/-- What is in an item, after it is lexed. -/
def Item.restored (item : Item) (out : List Token × Links) : List Token × Links :=
  (if item.raw.contains 9
    then restoreTabs (lines item.raw) item.shape.width item.text 0 out.1 else out.1, out.2)

/-- A blank line separates two blocks. -/
def Token.isGap (t : Token) : Bool := t.info == .space && 2 ≤ t.raw.count 10

/-- The number of the first item. -/
def numberOf (src : Text) : Option Nat :=
  let marker := src.drop (indent src)
  if bullet marker == 1 then none
  else some ((marker.takeWhile digit).foldl (fun n u => 10 * n + (u.toNat - 48)) 0)

/-- The list with these items, and what is in each of them. -/
def listOf (src raw : Text) (all : List Item) (results : List (List Token × Links)) : Token × Links :=
  let loose := all.dropLast.any (doubleBlank ·.raw) || results.any (·.1.any Token.isGap)
  (.node raw (.list (numberOf src) loose)
    ((all.zip results).map fun (item, tokens, _) => itemToken loose item tokens), (results.map (·.2)).flatten)

/-- A list cannot start here. -/
def noList (last : Option Token) (src : Text) : Bool :=
  let inText := last.any fun t => match t.info with
    | .textBlock .. | .definition .. => true
    | _ => false
  !listStart 3 src || (inText && !listInterrupts src)

/-- `list` -/
def listToken (lexer : Lexer) (context : Context) (last : Option Token) (src : Text) :
    Option (Token × Links) :=
  if noList last src then none
  else
    let (items, after) := readItems lexer context (markOf src) src
    items.getLast?.map fun final =>
      let all := items.dropLast ++ [final.trimmed]
      listOf src (trimEnd blankUnit (src.take (src.length - after.length))) all
        (all.map fun item => item.restored (lexer.run (item.inside context) [] item.text))

/-! ## Block quotes -/

/-- One line of the rule `blockquote` with the lazy lines after it. Code cannot go on, and
Marked looks for it only in the first line. -/
def quoteLine (first : Bool) (s : Text) : Text :=
  let marker := indent s + 1
  let marker := if (s.drop marker).head? == some 32 then marker + 1 else marker
  let inside := s.drop marker
  let body := if blank (line inside) || (first && (spaces 4).isPrefixOf inside) then line inside
    else paragraph true false inside
  let whole := s.take marker ++ body
  whole ++ (s.drop whole.length).take 1

/-- The match of the rule `blockquote` -/
def quoteSource (first : Bool) (s : Text) : Text :=
  if _h : quoteStart 3 s = true ∧ quoteLine first s ≠ [] ∧ s ≠ [] then
    quoteLine first s ++ quoteSource false (s.drop (quoteLine first s).length)
  else []
termination_by s.length
decreasing_by
  have := length_pos_iff.mpr _h.2.1
  have := length_pos_iff.mpr _h.2.2
  simp only [length_drop]
  omega

/-- The loop over the start of a line in `expandBlockquoteTabs`. -/
def quotePrefix (fence : Text) (fenceDepth : Nat) (l : Text) : Nat → (i column content depth start : Nat) →
    (marked : Text) → Nat × Nat × Nat × Nat × Nat × Text
  | 0, i, column, content, depth, start, marked => (i, column, content, depth, start, marked)
  | n + 1, i, column, content, depth, start, marked =>
    if content + 4 ≤ column then (i, column, content, depth, start, marked)
    else match l[i]? with
      | none => (i, column, content, depth, start, marked)
      | some u =>
        if spaceTab u then
          quotePrefix fence fenceDepth l n (i + 1) (column + if u == 32 then 1 else 4 - column % 4)
            content depth start marked
        else if u == 62 && (fence.isEmpty || depth < fenceDepth) then
          let marked := marked ++ spaces (column - marked.length) ++ [62]
          let more := if l[i + 1]?.any spaceTab then 1 else 0
          quotePrefix fence fenceDepth l n (i + 1) (column + 1) (column + 1 + more) (depth + 1)
            (i + 1) marked
        else (i, column, content, depth, start, marked)

/-- `expandBlockquoteTabs` -/
def expandQuoteTabs (fence : Text) (fenceDepth : Nat) : List Text → List Text
  | [] => []
  | l :: rows =>
    let (i, column, content, depth, start, marked) := quotePrefix fence fenceDepth l l.length 0 0 0 0 0 []
    let fence := if depth != fenceDepth then [] else fence
    let expanded := if depth == 0 then l else marked ++ spaces (column - marked.length) ++ l.drop i
    let text := expanded.drop content
    if !fence.isEmpty then
      if !closing fence text then
        let (marked, start) := if l[start]? == some 9 && marked.length % 4 != 3
          then (marked ++ spaces (4 - marked.length % 4), start + 1) else (marked, start)
        (marked ++ l.drop start) :: expandQuoteTabs fence fenceDepth rows
      else expanded :: expandQuoteTabs [] fenceDepth rows
    else if listStart 3 text then l :: rows
    else expanded :: expandQuoteTabs ((fenceOpen text).getD []) depth rows

/-- The loop of `blockquote` between two chunks of lines. -/
structure Quote where
  tokens : List Token := []
  defs : Links := []
  text : List Text := []
  /-- `lineStart`: how many lines are read. -/
  start : Nat := 0
  /-- `offset`: where the next line starts in the source. -/
  offset : Nat := 0
  /-- `end`: where it starts in the text without markers. -/
  inside : Nat := 0
  /-- The columns of the lines without markers. -/
  columns : List (Nat × Int) := []
  /-- A list or a quote that goes on with the next lines, and the space after it. -/
  replay : Option Token := none
  trailing : Text := []
  /-- An item that the loop has read has drawn on what all items share. -/
  drawn : Bool := false

structure QuoteInput where
  context : Context
  /-- The length of the text from the start of the quote. -/
  size : Nat
  lines : List Text
  tabs : Bool

/-- How a line stands without its marker, and its column. -/
def QuoteInput.strip (q : QuoteInput) (s : Quote) (isFirst : Bool) (offset : Nat) (l : Text) :
    Text × Option Int :=
  let isList := s.replay.any fun t => match t.info with | .list .. => true | _ => false
  let isQuote := s.replay.any fun t => match t.info with | .quote .. => true | _ => false
  if quoteStart 3 l then
    let width := l.idxOf 62 + 1
    let l := l.drop width
    let space := l.head?.any spaceTab
    let column := q.context.columnAt (q.size - offset) + width
    let l := if q.tabs && l.head? == some 9 && !isQuote then expandIndent column.toNat l else l
    (if space then l.drop 1 else l, some (column + if space then 1 else 0))
  else if s.replay.isNone && !isFirst && underline l then (spaces 4 ++ trimStart white l, none)
  else if isList && delimiterRow l then (trimStart white l, none)
  else (l, none)

/-- Strip a chunk of lines. -/
def QuoteInput.stripAll (q : QuoteInput) (isFirst : Bool) :
    (source : List Text) → (rows : List Text) → (offset : Nat) → Quote → List Text × Nat × Quote
  | [], _, offset, s => ([], offset, s)
  | l :: source, rows, offset, s =>
    let (text, column) := q.strip s isFirst offset (rows.headD [])
    let s' := { s with
      inside := s.inside + text.length + 1
      columns := match column with
        | some column => (s.inside, column) :: s.columns
        | none => s.columns }
    let (out, offset, s'') := q.stripAll false source (rows.drop 1) (offset + l.length + 1) s'
    (text :: out, offset, s'')

/-- `state.lineColumn` in a quote -/
def QuoteInput.column (q : QuoteInput) (s : Quote) : Option (Nat → Int) :=
  if q.tabs && q.context.column.isSome then
    some fun left => if left + 1 ≤ s.inside then (s.columns.lookup (s.inside - 1 - left)).getD 0 else 0
  else none

/-- How many lines the next chunk has: text lines, and then lines with a marker. -/
def chunkSize (rows : List Text) : Nat :=
  let text := match rows with
    | [] => []
    | l :: more => if quoteStart 3 l then []
        else l :: more.takeWhile fun l => !quoteStart 3 l && !delimiterRow l
  text.length + ((rows.drop text.length).takeWhile (quoteStart 3)).length

def Token.isList (t : Token) : Bool := match t.info with | .list .. => true | _ => false

/-- The step after the lexer has read a list or a quote again, with more lines. The result tells
whether the loop goes on. -/
def QuoteInput.again (q : QuoteInput) (s : Quote) (old : Token) (source rows : List Text)
    (result : Option (Token × Links)) : Quote × Bool :=
  let before := old.raw ++ s.trailing
  let whole := before ++ 10 :: unlines rows
  match result with
  | none => (s, false)
  | some (t, defs) =>
    let count := (t.raw.drop before.length).count 10
    let count := if !old.isList && whole.drop t.raw.length == [10] then rows.length else count
    let used := source.take count
    let parts := match old.isList, old.info, t.info with
      | false, .quote inner _, .quote fresh _ =>
        let last := s.text.getLast?.getD []
        s.text.dropLast ++ [last.take (last.length - s.trailing.length - inner.length) ++ fresh]
      | _, _, _ => s.text ++ (used.zip rows).map fun (l, row) => if quoteStart 3 l then row else l
    let s := { s with
      tokens := s.tokens ++ [t], defs := s.defs ++ defs, text := parts, replay := none
      start := s.start + used.length, drawn := s.drawn || t.drawn
      offset := s.offset + (used.map (·.length + 1)).sum }
    (s, s.start < q.lines.length && (q.lines[s.start]?).any (quoteStart 3))

/-- The step after the lexer has read a chunk. -/
def QuoteInput.after (q : QuoteInput) (s : Quote) (size offset : Nat) (rows : List Text)
    (out : List Token × Links) : Quote × Bool :=
  let s := { s with
    tokens := out.1, defs := s.defs ++ out.2, text := s.text ++ [unlines rows]
    start := s.start + size, offset, drawn := s.drawn || drawnAny out.1 }
  let gap := (out.1.reverse.takeWhile fun t => t.info == .space).reverse
  let s := { s with trailing := (gap.map Token.raw).flatten }
  if q.lines.length ≤ s.start then (s, false)
  else
    let front := out.1.take (out.1.length - gap.length)
    match front.getLast? with
    | none => (s, true)
    | some t => match t.info with
      | .code .. | .heading .. | .hr | .html .. | .table _ => (s, false)
      | .list .. => if endsInParagraph false t.children then ({ s with tokens := front.dropLast, replay := some t }, true)
          else (s, false)
      | .quote .. => ({ s with tokens := front.dropLast, replay := some t }, true)
      | _ => (s, true)

/-- The next lines of a quote: how many there are, their source, their text and its place. -/
def QuoteInput.chunk (q : QuoteInput) (s : Quote) : Nat × List Text × List Text × Nat × Quote :=
  let own := q.lines.drop s.start
  let size := if s.replay.isSome then own.length else chunkSize own
  let source := own.take size
  let given := if q.tabs && s.replay.isNone && q.context.top && !q.context.inQuote
    then expandQuoteTabs [] 0 source else source
  (size, source, q.stripAll true source given s.offset s)

/-- Where the lexer of the next level reads the text of a quote. -/
def QuoteInput.inside (q : QuoteInput) (s : Quote) : Context :=
  { q.context with inQuote := true, column := q.column s }

/-- One chunk -/
def QuoteInput.step (q : QuoteInput) (lexer : Lexer) (s : Quote) : Quote × Bool :=
  let (size, source, rows, offset, s) := q.chunk s
  match s.replay with
  | some old =>
    let whole := old.raw ++ s.trailing ++ 10 :: unlines rows
    q.again s old source rows
      (if old.isList then lexer.list (q.inside s) s.tokens.getLast? whole else lexer.quote (q.inside s) whole)
  | none => q.after s size offset rows (lexer.run { q.inside s with top := true } s.tokens (unlines rows))

def QuoteInput.loop (q : QuoteInput) (lexer : Lexer) : Nat → Quote → Quote
  | 0, s => s
  | n + 1, s =>
    let (s, more) := q.step lexer s
    if more && s.start < q.lines.length then q.loop lexer n s else s

/-- `blockquote` -/
def quoteToken (lexer : Lexer) (context : Context) (src : Text) : Option (Token × Links) :=
  let source := quoteSource true src
  if source.isEmpty then none
  else
    let rows := lines (trimEnd (· == 10) source)
    let q : QuoteInput := { context, size := src.length, lines := rows, tabs := source.contains 9 }
    let s := q.loop lexer (2 * rows.length) {}
    some (.node (src.take (s.offset - 1)) (.quote (unlines s.text) s.drawn) s.tokens, s.defs)

end Incremental.Marked
