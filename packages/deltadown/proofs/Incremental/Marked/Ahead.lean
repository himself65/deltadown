import Incremental.Marked.Leaves

/-!
# A lexer that counts what it lexes ahead

`canContinue` lexes the text of an item before all of its lines are known. An item can use its
own part for that, and then the part that all items of a document share. The lexer that lexes
ahead counts the texts of the lists and quotes in it. If nothing is left it stops with an error,
and the paragraph counts as open.

So that lexer has a state and can fail. It is the same as the lexer in `Blocks` except for that.
A `Counter` says what the state is. `lexAhead` is `canContinue`, and the lexer in `Shared` counts
what is left of the shared part.
-/
namespace Incremental.Marked
open List

/-- How a lexer counts what it lexes ahead, with a count of the type `β`. -/
structure Counter (β : Type) where
  opens : (inQuote : Bool) → CanContinue β
  /-- The next item starts with this. -/
  close : β → β
  /-- `spendLookahead`, which has no result if nothing is left. -/
  spend : Nat → β → Option β
  /-- This lexer lexes ahead itself, and only its last block counts. -/
  ahead : Bool

/-- A result and the next count, if there is no error. -/
abbrev Counts (β : Type) := StateT β Option

/-- The functions of the next level, as in `Lexer`. -/
structure Counted (β : Type) where
  run : Context → List Token → Text → Counts β (List Token × Links)
  list : Context → Option Token → Text → Counts β (Option (Token × Links))
  quote : Context → Text → Counts β (Option (Token × Links))

namespace Counter
variable {β : Type} (c : Counter β)

/-- One item and the text after it, like `readItem`. -/
def item (context : Context) (src : Text) (count : β) : (Item × Text) × β :=
  let (shape, start) := openItem context (context.columnAt src.length) (line src) count
  let (s, after) := if start.blank && blank (line (next src)) then (start, skipBlank (next src))
    else scanLines (Loop.next shape (c.opens context.inQuote)) start (next src)
  let columns := if !s.rows.isEmpty || s.ended || hasTabbedTable s.contents then some s.rows else none
  (({ raw := src.take (src.length - after.length), text := s.contents, shape, columns }, after), c.close s.count)

theorem item_length (context : Context) {src : Text} (h : src ≠ []) (count : β) :
    (c.item context src count).1.2.length < src.length := by
  have := next_lt h
  simp only [item]
  split
  · exact Nat.lt_of_le_of_lt (scanLines_length ..) this
  · exact Nat.lt_of_le_of_lt (scanLines_length ..) this

/-- All items with the same marker. -/
def items (context : Context) (mark : Option UInt16) (src : Text) (count : β) : (List Item × Text) × β :=
  if _h : src ≠ [] ∧ itemStart mark src = true then
    let item := c.item context src count
    let (out, count) := items context mark item.1.2 item.2
    ((item.1.1 :: out.1, out.2), count)
  else (([], src), count)
termination_by src.length
decreasing_by exact c.item_length context _h.1 count

/-- `list`. Only the last item counts ahead, and only if no other block follows. -/
def list (lexer : Counted β) (context : Context) (last : Option Token) (src : Text) :
    Counts β (Option (Token × Links)) :=
  if noList last src then pure none
  else do
    let (items, after) ← fun count => some (c.items context (markOf src) src count)
    let raw := trimEnd blankUnit (src.take (src.length - after.length))
    let read (item : Item) := lexer.run (item.inside context) [] item.text
    match items.getLast? with
    | none => pure none
    | some final =>
      if !c.ahead then do
        let all := items.dropLast ++ [final.trimmed]
        let results ← all.mapM fun item => do pure (item.restored (← read item))
        pure (some (listOf src raw all results))
      else do
        let tokens ← if !after.isEmpty then pure []
          else do
            fun count => (c.spend final.trimmed.text.length count).map fun count => ((), count)
            pure (← read final.trimmed).1
        pure (some (.node raw (.list none false)
          [.node final.trimmed.raw (.item final.trimmed.text false none false) tokens], []))

/-- One chunk of a quote, like `QuoteInput.step`. -/
def chunk (lexer : Counted β) (q : QuoteInput) (s : Quote) : Counts β (Quote × Bool) :=
  let (size, source, rows, offset, s) := q.chunk s
  match s.replay with
  | some old => do
    let whole := old.raw ++ s.trailing ++ 10 :: unlines rows
    let result ← if old.isList then lexer.list (q.inside s) s.tokens.getLast? whole
      else lexer.quote (q.inside s) whole
    pure (q.again s old source rows result)
  | none => do
    let out ← lexer.run { q.inside s with top := true } s.tokens (unlines rows)
    pure (q.after s size offset rows out)

def loop (lexer : Counted β) (q : QuoteInput) : Nat → Quote → Counts β Quote
  | 0, s => pure s
  | n + 1, s => do
    let (s, more) ← chunk lexer q s
    if more && s.start < q.lines.length then loop lexer q n s else pure s

/-- `blockquote` -/
def quote (lexer : Counted β) (context : Context) (src : Text) : Counts β (Option (Token × Links)) :=
  let source := quoteSource true src
  if source.isEmpty then pure none
  else do
    let rows := lines (trimEnd (· == 10) source)
    let q : QuoteInput := { context, size := src.length, lines := rows, tabs := source.contains 9 }
    fun count => (c.spend source.length count).map fun count => ((), count)
    let s ← loop lexer q (2 * rows.length) {}
    pure (some (.node (src.take (s.offset - 1)) (.quote (unlines s.text)) s.tokens, s.defs))

/-- The token of a container as a step -/
def found (out : Token × Links) : Step := { token := out.1, size := out.1.raw.length, defs := out.2 }

/-- The first tokenizer that matches. -/
def step (unicode : Unicode) (lexer : Counted β) (context : Context) (last : Option Token) (src : Text) :
    Counts β (Option Step) :=
  match spaceStep last src <|> codeStep last src <|> fenceStep context src <|> headingStep src <|>
    hrStep src with
  | some s => pure (some s)
  | none => do
    match ← c.quote lexer context src with
    | some out => pure (some (found out))
    | none =>
      match ← c.list lexer context last src with
      | some out => pure (some (found out))
      | none => pure (htmlStep last src <|> definitionStep unicode last src <|> tableStep context src <|>
          setextStep context last src <|> paragraphStep context last src <|> textStep context last src)

/-- The tokens of the text, from `last` on, and the definitions in them. -/
def run (unicode : Unicode) (lexer : Counted β) (context : Context) (last : Option Token) (src : Text) :
    Counts β (List Token × Links) :=
  if _h : src = [] then pure (last.toList, [])
  else do
    match ← c.step unicode lexer context last src with
    | none => pure (last.toList, [])
    | some s =>
      let (tokens, defs) ← run unicode lexer context (some s.token) (src.drop (s.size - 1 + 1))
      pure (if s.amends then tokens else last.toList ++ tokens, s.defs ++ defs)
termination_by src.length
decreasing_by
  have := length_pos_iff.mpr _h
  simp only [length_drop]
  omega

/-- The lexer with `n` levels of containers. -/
def level (unicode : Unicode) : Nat → Counted β
  | 0 =>
    { run := fun _ tokens _ => pure (tokens, []), list := fun _ _ _ => pure none
      quote := fun _ _ => pure none }
  | n + 1 =>
    let inner := level unicode n
    { run := fun context tokens src => do
        let (more, defs) ← c.run unicode inner context tokens.getLast? src
        pure (tokens.dropLast ++ more, defs)
      list := c.list inner
      quote := c.quote inner }

/-! ## Inside of a lookahead -/

/-- Take something from what is left. Without a number there was not enough before. -/
def take (n : Nat) : Option Nat → Option (Option Nat)
  | some left => if n ≤ left then some (some (left - n)) else none
  | none => none

/-- A lookahead in another one starts no third one. -/
def deep : Counter (Option Nat) where
  opens _ left _ _ _ := (true, left)
  close := id
  spend := take
  ahead := true

/-- `canContinue` with what is left. -/
def canContinue (c : Counter (Option Nat)) (unicode : Unicode) (inQuote : Bool)
    (column : Option (Nat → Int)) (text : Text) (left : Nat) : Bool × Option Nat :=
  match (c.level unicode (text.length + 1)).run { top := false, inQuote, column } [] text
    (some (left - text.length)) with
  | some ((tokens, _), left) => (endsInParagraph false tokens, left)
  | none => (true, none)

/-- The first lookahead shares what is left with the ones in it. -/
def first (unicode : Unicode) : Counter (Option Nat) where
  opens inQuote left _ column text := match left with
    | some n => if text.length ≤ n then canContinue deep unicode inQuote column text n else (true, left)
    | none => (true, none)
  close := id
  spend := take
  ahead := true

end Counter

/-- `canContinue` for an item of the document: whether a lazy line goes on, and what is left. -/
def lexAhead (unicode : Unicode) (inQuote : Bool) (column : Option (Nat → Int)) (text : Text) (left : Nat) :
    Bool × Nat :=
  let (isOpen, left) := (Counter.first unicode).canContinue unicode inQuote column text left
  (isOpen, left.getD 0)

end Incremental.Marked
