import Incremental.Marked.Stream
import Incremental.Render
import Incremental.Marked.Tables
import Incremental.Marked.Unshared

/-!
# What the stream recalls

`every_prefix_deep` holds for every stream that describes its old text right. Here is one. Each
function looks for something in the old text and checks what it found, so that it is easy to see
that it is right. The final theorem is then about a program, which a test runs next to the lexer.
The program also does what the lexer does if an item draws on the part that all items share.
-/
namespace Incremental.Marked.Recall
open List

/-! ## Open blocks -/

/-- The marker of a code fence, its width, and the first line. -/
def fenceHead (src : Text) : Option (UInt16 × Nat × Text) :=
  let marker := src.head?.getD 0
  let width := (src.takeWhile (· == marker)).length
  let info := line (src.drop width)
  let header := replicate width marker ++ info ++ [10]
  if (marker = 96 ∨ marker = 126) ∧ 3 ≤ width ∧ info.head? ≠ some marker ∧ 10 ∉ info ∧
      (marker = 96 → 96 ∉ info) ∧ header <+: src then
    some (marker, width, header)
  else none

theorem fenceHead_right {src header : Text} {marker : UInt16} {width : Nat}
    (h : fenceHead src = some (marker, width, header)) : Whole.FenceOpener marker width header ∧ header <+: src := by
  unfold fenceHead at h
  dsimp only at h
  split at h
  · rename_i ok
    cases h
    exact ⟨⟨ok.1, ok.2.1, _, rfl, ok.2.2.1, ok.2.2.2.1, ok.2.2.2.2.1⟩, ok.2.2.2.2.2⟩
  · contradiction

def openFence (src : Text) : Option Whole.Block := do
  let (marker, width, header) ← fenceHead src
  let inner := src.drop header.length
  if FenceEnd.closes marker width inner = false ∧ Fence.trailing marker inner < width then
    some (.fence marker width header (Fence.whole marker header inner))
  else none

def openRaw (src : Text) : Option Whole.Block :=
  let pad := (src.takeWhile (· == 32)).length
  let name := (src.drop (pad + 1)).takeWhile fun u => !([62, 32, 9, 10] : Text).contains u
  match src.drop (pad + 1 + name.length) with
  | u :: more =>
    if pad < 4 ∧ name.map RawHtml.lower ∈ RawHtml.names ∧ (u = 62 ∨ u = 32 ∨ u = 9 ∨ u = 10) ∧
        src = replicate pad 32 ++ [60] ++ name ++ u :: more ∧ RawHtml.isOpen src = true then
      some (.rawHtml (RawHtml.full src))
    else none
  | [] => none

def openTag (src : Text) : Option Whole.Block :=
  if HtmlOpener.opener src = true then (HtmlGap.full src).map .htmlGap else none

def openPlain (unicode : Unicode) (src : Text) : Option Whole.Block :=
  if Plain.line unicode.toUnicode src = true then some (.plain (Plain.full src)) else none

def openAscii (src : Text) : Option Whole.Block :=
  if Tilde.valid src = true then some (.ascii src (Tilde.cursor src)) else none

def openHeading (unicode : Unicode) (src : Text) : Option Whole.Block :=
  let hashes := src.takeWhile (· == 35)
  let marker := hashes ++ (src.drop hashes.length).takeWhile HtmlGap.horizontal
  let text := src.drop marker.length
  if src = marker ++ text ∧ Heading.title unicode.toUnicode marker text = true then
    some (.heading marker (Heading.full marker text))
  else none

/-- The open block that is all of this text. -/
def block (unicode : Unicode) (src : Text) : Option Whole.Block :=
  [openFence, openRaw, openTag, openPlain unicode, openAscii, openHeading unicode].findSome? (· src)

section
variable {context : Context} {plain : context.column = none} {unicode : Unicode} {sound : unicode.Sound}
  {fenced : Token → Nat}

theorem block_right {src : Text} {b : Whole.Block} (h : block unicode src = some b) :
    Whole.Open (grammarIn context plain sound fenced) src b := by
  obtain ⟨find, known, h⟩ := exists_of_findSome?_eq_some h
  simp only [mem_cons, not_mem_nil, or_false] at known
  rcases known with rfl | rfl | rfl | rfl | rfl | rfl
  · obtain ⟨⟨marker, width, header⟩, head, h⟩ := Option.bind_eq_some_iff.mp h
    dsimp only at h
    split at h
    · rename_i ok
      cases h
      obtain ⟨opener, inner, rfl⟩ := fenceHead_right head
      rw [drop_left] at ok ⊢
      exact ⟨inner, rfl, opener, ok.1, ok.2, rfl⟩
    · contradiction
  · unfold openRaw at h
    dsimp only at h
    split at h
    · split at h
      · rename_i u more _ ok
        cases h
        exact ⟨⟨_, _, u, more, ok.1, ok.2.1, ok.2.2.1, ok.2.2.2.1⟩, ok.2.2.2.2, rfl⟩
      · contradiction
    · contradiction
  · obtain ⟨ok, h⟩ := Option.ite_none_right_eq_some.mp h
    obtain ⟨s, full, rfl⟩ := Option.map_eq_some_iff.mp h
    exact ⟨ok, full⟩
  · obtain ⟨ok, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h
    exact ⟨ok, rfl⟩
  · obtain ⟨ok, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h
    exact ⟨rfl, ok, rfl⟩
  · unfold openHeading at h
    dsimp only at h
    obtain ⟨ok, h⟩ := Option.ite_none_right_eq_some.mp h
    cases h
    exact ⟨_, ok.1, ok.2, rfl⟩

end

/-! ## Closed fences, and tables -/

/-- The text above the line that closes the fence. Another line of the code can start like it. -/
def above (marker : UInt16) (width : Nat) : Bool → Text → Text
  | _, [] => []
  | start, u :: more =>
    if start && FenceEnd.closer marker width 0 (u :: more) then [] else u :: above marker width (u == 10) more

/-- The closed fence at the start of this text. -/
def ended (src : Text) : Option Quick.Ended := do
  let (marker, width, header) ← fenceHead src
  let e : Quick.Ended := ⟨marker, width, header, above marker width true (src.drop header.length)⟩
  if (e.header ++ e.inner).getLast? = some 10 ∧ FenceEnd.closes e.marker e.width e.inner = false ∧ e.raw <+: src then
    some e
  else none

theorem ended_right {src : Text} {e : Quick.Ended} (h : ended src = some e) : e.Valid src := by
  obtain ⟨⟨marker, width, header⟩, head, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨ok, h⟩ := Option.ite_none_right_eq_some.mp h
  cases h
  exact ⟨(fenceHead_right head).1, ok.1, ok.2.1, ok.2.2⟩

/-- The header, the complete rows and the last line of the table that is all of this text. -/
def grid (src : Text) : Option Quick.Grid :=
  let header := src.take ((line src).length + 1 + (line (next src)).length + 1)
  let body := src.drop header.length
  let pending := (body.reverse.takeWhile (· != 10)).reverse
  let done := body.take (body.length - pending.length)
  if src = header ++ done ++ pending ∧ isHeader header = true ∧ 60 ∉ header ++ done ∧ 13 ∉ done ∧
      (done = [] ∨ done.getLast? = some 10) ∧ Quick.unlabelled (header ++ done) = true ∧
      (done = [] ∨ Pipes.skipProbe done = true ∨ isRows done = true) then
    some ⟨header, done, pending⟩
  else none

/-! ## Lists -/

/-- The first `n` rows of this list, and the text after them. -/
def cutRows (src : Text) (before : Lists.Found Token Links) (n : Nat) : Lists.Rows Token Links :=
  ⟨before.rows.take n, before.rows.drop n, src.drop (Siblings.raw (before.rows.take n)).length, before⟩

/-- All rows of the list but the last one. -/
def rows (context : Context) (unicode : Unicode) (src : Text) : Option (Lists.Rows Token Links) := do
  let before ← findList context unicode src
  if before.rows = [] then none else some (cutRows src before (before.rows.length - 1))

/-- All rows that the new text still has, up to the last one with an item below it. -/
def restart (context : Context) (unicode : Unicode) (src text : Text) : Option (Lists.Rows Token Links) := do
  let before ← findList context unicode src
  let n ← (range before.rows.length).reverse.find? fun n =>
    let kept := Siblings.raw (before.rows.take n)
    let more := text.drop kept.length
    kept.isPrefixOf text && itemStart (markOf more) more
  some (cutRows src before n)

section
variable {context : Context} {plain : context.column = none} {unicode : Unicode} {sound : unicode.Sound}
  {fenced : Token → Nat}

theorem grid_right {src : Text} {t : Quick.Grid} (h : grid src = some t) :
    t.Valid _ (parts context plain sound fenced) src := by
  obtain ⟨ok, h⟩ := Option.ite_none_right_eq_some.mp h
  cases h
  exact ⟨ok.1, ok.2.1, ok.2.2.1, ok.2.2.2.1, ok.2.2.2.2.1, fun links =>
    (rows_law plain links ok.2.1 ok.2.2.1 ok.2.2.2.2.2.1 ok.2.2.2.2.2.2).1⟩

theorem cutRows_right {src : Text} {before : Lists.Found Token Links} {n : Nat}
    (found : findList context unicode src = some before) (more : n < before.rows.length) :
    (cutRows src before n).Valid _ (listLaws context plain sound fenced) src := by
  have start : Siblings.raw (before.rows.take n) <+: src := by
    refine IsPrefix.trans ?_ (list_partition plain found)
    exact ⟨Siblings.raw (before.rows.drop n), by
      rw [Siblings.raw, Siblings.raw, ← flatMap_append, take_append_drop, Siblings.raw]⟩
  refine ⟨(prefix_iff_eq_append.mp start).symm, found, (take_append_drop n before.rows).symm, ?_⟩
  simpa [cutRows, drop_eq_nil_iff] using more

theorem rows_right {src : Text} {r : Lists.Rows Token Links} (h : rows context unicode src = some r) :
    r.Valid _ (listLaws context plain sound fenced) src := by
  obtain ⟨before, found, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨some, h⟩ := Option.ite_none_left_eq_some.mp h
  cases h
  exact cutRows_right found (Nat.sub_one_lt fun none => some (length_eq_zero_iff.mp none))

theorem restart_right {src text : Text} {r : Lists.Rows Token Links}
    (h : restart context unicode src text = some r) : r.Valid _ (listLaws context plain sound fenced) src := by
  obtain ⟨before, found, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨n, known, h⟩ := Option.bind_eq_some_iff.mp h
  cases h
  exact cutRows_right found (mem_range.mp (mem_reverse.mp (mem_of_find?_eq_some known)))

end

/-! ## Simple blocks -/

def taskRow (bullet : UInt16) : Text → Option Tasks.Row
  | b :: 32 :: 91 :: u :: 93 :: 32 :: text =>
    if b != bullet then none
    else if u == 32 then some ⟨.blank, text⟩
    else if u == 120 then some ⟨.lower, text⟩
    else if u == 88 then some ⟨.upper, text⟩
    else none
  | _ => none

/-- The tasks at the start of these lines, and the lines below. There can be a blank line between two. -/
def taskRun (bullet : UInt16) : List Text → Option (List Loose.Followed × Tasks.Row × List Text)
  | [] => none
  | [l] => (taskRow bullet l).map fun row => ([], row, [])
  | l :: m :: more => (taskRow bullet l).map fun row =>
    match taskRun bullet (m :: more), if m.isEmpty then taskRun bullet more else none with
    | some (before, last, below), _ => (⟨row, false⟩ :: before, last, below)
    | none, some (before, last, below) => (⟨row, true⟩ :: before, last, below)
    | none, none => ([], row, m :: more)

/-- What these lines start with if it is a simple block, and the lines below. -/
def pieceAt (lines : List Text) : Blocks.Piece × List Text :=
  let prose := lines.takeWhile (!·.isEmpty)
  match lines with
  | (35 :: title) :: more => (.title (35 :: title), more)
  | (62 :: 32 :: text) :: more => (.quote text, more)
  | (u :: _) :: _ => match taskRun u lines with
    | some (before, last, below) => (.tasks u before last, below)
    | none => (.paragraph (unlines prose), lines.drop prose.length)
  | _ => (.paragraph [], lines)

/-- Tasks of which only the last one is for Marked. Another one can start on the line below them, or
the last line is not literal yet. -/
def pendingAt (lines : List Text) : List Blocks.End :=
  match pieceAt lines with
  | (.tasks bullet before last, below) =>
    let final := match before.getLast? with
      | some p => [.pending bullet before.dropLast p.row ((if p.blank then [10, 10] else [10]) ++ Tasks.line bullet last)]
      | none => []
    if below.isEmpty then final else [.pending bullet before last (10 :: unlines below)]
  | _ => []

/-- Simple blocks with blank lines between them. Marked reads the rest, but not all of it if `reads`
accepts another end. -/
def piecesFrom (valid : Blocks.Piece → Bool) (follows : Blocks.Piece → Text → Bool) (reads : Blocks.End → Bool) :
    Nat → List Text → List Blocks.Piece × Blocks.End
  | 0, lines => ([], .marked (unlines lines))
  | more + 1, lines =>
    let (piece, below) := pieceAt lines
    let other := ([], ((pendingAt lines).find? reads).getD (.marked (unlines lines)))
    if !valid piece then other else match below with
    | [] => ([], .stop piece [])
    | [[]] => ([], .stop piece [10])
    | [[], []] => ([], .stop piece [10, 10])
    | [] :: next =>
      if !follows piece (unlines next) then other else
        let (pieces, ending) := piecesFrom valid follows reads more next
        (piece :: pieces, ending)
    | _ => other

/-! ## The stream -/

mutual
/-- How many labels can end in the code of this block, in lists at any depth. -/
def fenced : Token → Nat
  | .node raw (.code _ (some _)) _ =>
    let found := MarkerOwnership.positions raw
    if 10 ∈ raw ∧ ∀ i ∈ found, raw.idxOf 10 < i then found.length else 0
  | .node _ (.list ..) items => fencedAll items
  | .node _ (.item ..) children => fencedAll children
  | _ => 0

def fencedAll : List Token → Nat
  | [] => 0
  | t :: tokens => fenced t + fencedAll tokens
end

/-- Where the closing line starts in the new text. -/
def closing (old chunk : Text) : Nat :=
  match fenceHead old with
  | some (marker, width, _) => (above marker width (old.getLast? == some 10) chunk).length
  | none => 0

/-- As many tokens as the rules for a cut allow, if the cursor behind them is good. -/
def lastCut (g : Whole.Grammar Token Links) (good : Whole.Cursor Token Links → Bool)
    (c : Whole.Cursor Token Links) : Nat :=
  let shown := match c.live with
    | .pending _ tokens | .tail _ tokens => tokens.length
    | .block _ => 0
  (((range shown).map (· + 1)).reverse.find? fun n =>
    let next := Whole.moveCut g (fun _ => n) [] c
    next.tokens.length != c.tokens.length && good next).getD 0

section
variable {unicode : Unicode} (sound : unicode.Sound)

def memory : Memory where
  finders _ _ := { block := block unicode, start := closing, texts := fun old => [old], ended, grid }
  count context plain := lastCut (grammarIn context plain sound fenced) fun _ => true
  relinkable context plain := lastCut (grammarIn context plain sound fenced) (·.wide)
  rows context _ := rows context unicode
  restart context _ := restart context unicode
  pieces context plain src :=
    let g := grammarIn context plain sound fenced
    let p := laws context plain sound fenced
    let reads (ending : Blocks.End) := (ending.read g p.parts p.lists p.blocks []).isSome
    match piecesFrom (·.valid g p.parts) (fun piece rest => piece.follows g p.parts rest) reads src.length (lines src) with
    | ([], .marked _) => none
    | found => some found
  history _ _ old := [old]

theorem memory_right : (memory sound).Right sound fenced where
  finders _ _ := ⟨fun _ _ => block_right, fun _ _ => ended_right, fun _ _ => grid_right⟩
  rows _ _ _ _ := rows_right
  restart _ _ _ _ _ := restart_right
  history _ _ old := by simp [memory]

/-! ## The stream as a program -/

abbrev State := Retry.State (Whole.Cache Token Links)

def start (depth : Nat) : State :=
  Complete.start (laws {} rfl sound fenced) (cursors sound fenced (memory sound) depth {} rfl)

/-- One call to write, update or reset. If an item draws on the part of the lookahead that all items
share, the lexer throws, and the next call reads the complete text again. -/
def step (depth : Nat) (s : State) (call : Retry.Call (Whole.Cache Token Links)) : State :=
  let next := Complete.step (laws {} rfl sound fenced) (cursors sound fenced (memory sound) depth {} rfl) s call
  { next with failed := next.failed || drawnAny (Whole.view (grammar sound fenced) next.cache.2).1 }

/-- The tokens after a call that returns. If an item draws on that part, Marked reads the complete text. -/
def shown (s : State) : List Token × Links :=
  if s.failed then lexShared unicode (Normalize.whole s.source) else Whole.view (grammar sound fenced) s.cache.2

private theorem shown_correct (depth : Nat) (calls : List (Retry.Call (Whole.Cache Token Links))) :
    let s := calls.foldl (step sound depth) (start sound depth)
    let source := calls.foldl Retry.consume []
    s.source = source ∧ shown sound s = lexShared unicode (Normalize.whole source) := by
  let g := grammar sound fenced
  have right := cursors_right sound fenced (memory_right sound) depth {} rfl
  have all (src : Text) (s : State) (valid : Whole.Valid g src s)
      (own : s.failed = false → drawnAny (Whole.view g s.cache.2).1 = false) :
      Whole.Valid g (calls.foldl Retry.consume src) (calls.foldl (step sound depth) s) ∧
        ((calls.foldl (step sound depth) s).failed = false →
          drawnAny (Whole.view g (calls.foldl (step sound depth) s).cache.2).1 = false) := by
    induction calls generalizing src s with
    | nil => exact ⟨valid, own⟩
    | cons call more ih =>
      have next := Complete.step_valid _ _ right valid call
      refine ih _ _ ⟨next.1, next.2.1, fun healthy => next.2.2 ?_⟩ fun healthy => ?_
      · exact (Bool.or_eq_false_iff.mp healthy).1
      · exact (Bool.or_eq_false_iff.mp healthy).2
  have valid : Whole.Valid g [] (start sound depth) := Complete.start_valid _ _ right
  obtain ⟨⟨source, _, good⟩, own⟩ := all [] (start sound depth) valid fun healthy => by
    rw [Whole.view_correct g _ _ (valid.2.2 healthy).2]
    change drawnAny ((blocks {} unicode []).1.map _) = false
    rw [blocks_nil]
    rfl
  refine ⟨source, ?_⟩
  unfold shown
  split
  · rw [source]
  · rename_i healthy
    have healthy := Bool.eq_false_iff.mpr healthy
    have own := own healthy
    rw [Whole.view_correct g _ _ (good healthy).2] at own ⊢
    exact (shared_lex own).symm

/-- The stream and its last snapshot, which is what `end()` gives. -/
structure Stream where
  state : State
  snapshot : List Token × Links

/-- A call that throws leaves the last snapshot as it is, or an empty one if it replaces the text. -/
def call (depth : Nat) (s : Stream) (call : Retry.Call (Whole.Cache Token Links)) : Stream :=
  let next := step sound depth s.state call
  ⟨next, if !call.throws then shown sound next
    else if s.state.source <+: next.source then s.snapshot else ([], [])⟩

def run (depth : Nat) (calls : List (Retry.Call (Whole.Cache Token Links))) : Stream :=
  calls.foldl (call sound depth) ⟨start sound depth, [], []⟩

private theorem run_state (depth : Nat) (calls : List (Retry.Call (Whole.Cache Token Links))) :
    (run sound depth calls).state = calls.foldl (step sound depth) (start sound depth) := by
  have all (s : Stream) :
      (calls.foldl (call sound depth) s).state = calls.foldl (step sound depth) s.state := by
    induction calls generalizing s with
    | nil => rfl
    | cons _ _ ih => exact ih _
  exact all _

private theorem nothing : ([], []) = lexShared unicode (Normalize.whole []) := by
  have empty : lex unicode [] = [] := by rw [lex, parse, blocks_nil]; rfl
  have none : definitions {} unicode [] = [] := by rw [definitions, blocks_nil]
  rw [show Normalize.whole [] = [] from rfl, shared_lex (by rw [empty]; rfl), empty, none]

/-- Whatever the calls are, and even if some of them throw, the stream shows the tokens and the
definitions that Marked reads in the text of its last snapshot. After a call that returns, this is the
complete text (`Retry.seen_shown`). -/
theorem run_correct (depth : Nat) (calls : List (Retry.Call (Whole.Cache Token Links))) :
    (run sound depth calls).snapshot = lexShared unicode (Normalize.whole (Retry.seen calls).shown) := by
  generalize same : calls.reverse = back
  obtain rfl : back.reverse = calls := by rw [← same, reverse_reverse]
  clear same
  induction back with
  | nil => exact nothing
  | cons last back ih =>
    obtain ⟨before, _⟩ := shown_correct sound depth back.reverse
    obtain ⟨after, right⟩ := shown_correct sound depth (back.reverse ++ [last])
    rw [foldl_append, ← run_state] at after right
    rw [← run_state, ← Retry.seen_source] at before
    rw [foldl_append, ← Retry.seen_source] at after right
    simp only [foldl_cons, foldl_nil] at after right
    rw [reverse_cons, show run sound depth (back.reverse ++ [last]) =
      call sound depth (run sound depth back.reverse) last by simp [run],
      show Retry.seen (back.reverse ++ [last]) = (Retry.seen back.reverse).next last by simp [Retry.seen]]
    unfold call Retry.Seen.next
    dsimp only
    rw [before, after]
    split
    · exact right
    · split
      · exact ih
      · exact nothing

/-- The same without a premise, for classes of characters from lists. -/
theorem run_tables (tables : Tables) (depth : Nat) (calls : List (Retry.Call (Whole.Cache Token Links))) :
    (run tables.sound depth calls).snapshot =
      lexShared tables.unicode (Normalize.whole (Retry.seen calls).shown) :=
  run_correct tables.sound depth calls

/-- So the HTML of what the stream shows is what `marked.parse` writes for this text. -/
theorem run_html (tables : Tables) (depth : Nat) (calls : List (Retry.Call (Whole.Cache Token Links))) :
    htmlAll (run tables.sound depth calls).snapshot.1 = toHtml tables.unicode (Retry.seen calls).shown := by
  rw [run_tables]
  rfl

/-- So does the renderer with its caches. `parse` of the extension is called after some of these
calls, and each time the renderer gets what the stream shows. -/
theorem run_render (tables : Tables) (depth : Nat) (world : Render.World)
    (frames : List (List (Retry.Call (Whole.Cache Token Links)) × Render.Frame))
    (inside : ∀ frame ∈ frames, Render.allFit world frame.2.1 frame.2.2)
    (same : ∀ frame ∈ frames, Render.tokens frame.2.2 = (run tables.sound depth frame.1).snapshot.1) :
    (Render.drawEach (frames.map (·.2)) {}).1 =
      frames.map fun frame => toHtml tables.unicode (Retry.seen frame.1).shown := by
  rw [Render.every_render (forall_mem_map.mpr inside), map_map]
  exact map_congr_left fun frame h => by rw [Function.comp, same frame h, run_html]

end

end Incremental.Marked.Recall
