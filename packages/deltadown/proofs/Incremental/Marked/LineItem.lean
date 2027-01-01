import Incremental.Marked.Growing

/-!
# An item with one line

The next item of a list makes the last one complete. Here the last item has one line of text. The
stream puts it into the list and reads only the new item.
-/
namespace Incremental.Marked
open List

theorem prose_padded {u : UInt16} {t : Text} (h : Textual u t) :
    bullet (u :: t) = 0 ∨ ((u :: t).drop (bullet (u :: t))).takeWhile spaceTab = [] := by
  refine h.bullet.imp_right fun no => ?_
  cases eq : (u :: t).drop (bullet (u :: t)) with
  | nil => rfl
  | cons v r =>
    rw [eq] at no
    rw [takeWhile_cons, blank_tab no]; rfl

theorem expandMarkerTabs_prose {u : UInt16} {t : Text} (h : Textual u t) (n column : Nat) :
    expandMarkerTabs n column (u :: t) = u :: t := by
  cases n with
  | zero => rfl
  | succ n =>
    unfold expandMarkerTabs
    dsimp only
    rcases prose_padded h with none | none <;> simp [none]

theorem dropContainers_prose {u : UInt16} {t : Text} (h : Textual u t) (n : Nat) :
    dropContainers n (u :: t) = u :: t := by
  cases n with
  | zero => rfl
  | succ n =>
    have pad : indent (u :: t) = 0 := by simp [indent, h.not32]
    have quote : ((u :: t).head? == some 62) = false := by
      have : u ≠ 62 := h.not (by decide)
      simpa using this
    have marker : (bullet (u :: t) != 0 && ((u :: t).drop (bullet (u :: t))).head?.any spaceTab) = false := by
      rcases prose_padded h with none | none
      · simp [none]
      · cases eq : (u :: t).drop (bullet (u :: t)) with
        | nil => simp
        | cons v r =>
          rw [eq, takeWhile_cons] at none
          cases tab : spaceTab v with
          | true => simp [tab] at none
          | false => simp [tab]
    unfold dropContainers
    dsimp only
    rw [pad, drop_zero, quote, marker]
    rfl

theorem hasTabbedTable_prose {u : UInt16} {t : Text} (single : 10 ∉ u :: t) (h : Textual u t) :
    hasTabbedTable (u :: t) = false := by
  have solid : trimStart white (u :: t) = u :: t := by
    have : white u = false := h.seen
    simp [trimStart, this]
  have none := h.delimiter (pad := []) (by simp)
  rw [nil_append, (line_whole single).1] at none
  have pad : indent (u :: t) = 0 := by simp [indent, h.not32]
  have none : delimiter (u :: t) = false := by simpa [within, pad] using none
  have tab : spaceTab u = false := blank_tab h.solid
  unfold hasTabbedTable
  rw [lines, splitOn_eq_singleton single]
  simp only [any_cons, any_nil, Bool.or_false, solid, dropContainers_prose h]
  unfold delimiterRow
  rw [show (u :: t).dropWhile spaceTab = u :: t by simp [tab], none]
  simp

theorem openItem_line (context : Context) {b u : UInt16} {t : Text} (isBullet : BlockCuts.bullet b = true)
    (h : Textual u t) : openItem context 0 (b :: 32 :: u :: t) =
      (⟨2, 0⟩, { contents := u :: t, line := u :: t, blank := false }) := by
  have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
  have pad : indent (b :: 32 :: u :: t) = 0 := by simp [indent, other]
  have marker : bullet (b :: 32 :: u :: t) = 1 := Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: u :: t)
  have tab : spaceTab u = false := blank_tab h.solid
  have first : expandIndent 1 (32 :: u :: t) = 32 :: u :: t := by
    have run : (32 :: u :: t).takeWhile spaceTab = [32] := by
      rw [takeWhile_cons_of_pos (by decide), takeWhile_cons_of_neg (by simp [tab])]
    unfold expandIndent
    rw [run]
    rfl
  have full : blank (32 :: u :: t) = false := by simp [blank, tab]
  have one : indent (32 :: u :: t) = 1 := by simp [indent, h.not32]
  unfold openItem
  rw [pad, drop_zero, marker]
  dsimp only
  rw [show (b :: 32 :: u :: t).drop (0 + 1) = 32 :: u :: t from rfl,
    show ((0 : Int) + ((0 + 1 : Nat) : Int)).toNat = 1 from rfl, first, full, one]
  simp [expandMarkerTabs_prose h]

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer}

/-- The item of one line. -/
def lineItem (b : UInt16) (text : Text) : Item := ⟨[b, 32] ++ text ++ [10], text, ⟨2, 0⟩, none⟩

/-- An item with one line ends before the next item. -/
theorem readItem_line (plain : context.column = none) {b u : UInt16} {t X : Text} {mark : Option UInt16}
    (isBullet : BlockCuts.bullet b = true) (single : 10 ∉ u :: t) (h : Textual u t)
    (start : itemStart mark X = true) (near : indent X ≤ 1) :
    readItem lexer context ([b, 32] ++ (u :: t) ++ [10] ++ X) = (lineItem b (u :: t), X) := by
  have other : b ≠ 10 := by rintro rfl; revert isBullet; decide
  have single' : 10 ∉ b :: 32 :: u :: t := by
    simp only [mem_cons, not_or] at single ⊢
    exact ⟨Ne.symm other, by decide, single⟩
  have whole : [b, 32] ++ (u :: t) ++ [10] ++ X = (b :: 32 :: u :: t) ++ 10 :: X := by simp
  have column : context.columnAt ((b :: 32 :: u :: t) ++ 10 :: X).length = 0 := by simp [Context.columnAt, plain]
  have full : X ≠ [] := by rintro rfl; rw [itemStart_nil] at start; contradiction
  have stop (opens : Option (Nat → Int) → Text → Bool) (s : Loop) :
      scanLines (Loop.next ⟨2, 0⟩ opens context.ahead) s X = (s, X) := by
    have ends : Loop.next ⟨2, 0⟩ opens context.ahead s (line X) = (s, false) := by
      rcases itemStart_next (shape := ⟨2, 0⟩) (opens := opens) (ahead := context.ahead) (s := s) start (by decide)
        with ⟨_, eq⟩ | ⟨far, _⟩
      · exact eq
      · simp only [Shape.most] at far; omega
    rw [scanLines, ite_eq_right full, ends]
    simp
  unfold readItem
  rw [whole, column, line_line single', next_line single', openItem_line context isBullet h]
  dsimp only
  rw [Bool.false_and, ite_eq_right (by simp), stop, hasTabbedTable_prose single h]
  dsimp only
  have size : ((b :: 32 :: u :: t) ++ 10 :: X).length - X.length = ((b :: 32 :: u :: t) ++ [10]).length := by
    simp only [length_append, length_cons, length_nil]; omega
  rw [size, show (b :: 32 :: u :: t) ++ 10 :: X = ((b :: 32 :: u :: t) ++ [10]) ++ X by simp, take_left]
  simp [lineItem]

/-- One line of prose without spaces before it. -/
theorem prose_line (sound : unicode.Sound) {raw : Text} (h : Quick.prose unicode.toUnicode raw = true)
    (single : 10 ∉ raw) (start : raw.head? ≠ some 32) :
    ∃ u t, raw = u :: t ∧ Textual u t ∧ Quick.unlabelled raw = true := by
  have last : raw.getLast? ≠ some 10 := fun last => single (mem_of_getLast? last)
  obtain ⟨n, u, t, more, whole, _, _, free, _, textual⟩ := prose_parts sound (view_open last) h
  obtain rfl : more = [] := by
    cases more with
    | nil => rfl
    | cons l more => exact absurd (by rw [whole]; simp [under]) single
  obtain rfl : n = 0 := by
    cases n with
    | zero => rfl
    | succ n => exact absurd (by rw [whole]; simp [spaces, replicate_succ]) start
  have text := (textual [] rfl).1
  simp only [under, map_nil, flatten_nil, append_nil] at text
  exact ⟨u, t, by rw [whole]; simp [spaces, under], text, free⟩

/-- In an item it is one text token. -/
theorem line_item (sound : unicode.Sound) (plain : context.column = none) (item : context.top = false)
    {raw : Text} (h : Quick.prose unicode.toUnicode raw = true) (single : 10 ∉ raw) (start : raw.head? ≠ some 32) :
    blocks context unicode raw = ([.node raw (.textBlock raw raw) []], []) := by
  obtain ⟨u, t, rfl, text, free⟩ := prose_line sound h single start
  have made := prose_text (unicode := unicode) (lexer := level unicode (u :: t).length) (more := []) (after := [])
    item plain single (by simpa [under] using text) trivial (.inl rfl) (by simp) (by simpa [under] using free)
  rw [show u :: t ++ under [] [] = u :: t by simp [under]] at made
  exact blocks_single (cons_ne_nil _ _) made rfl

theorem start_line {b u : UInt16} {t z : Text} (isBullet : BlockCuts.bullet b = true) (single : 10 ∉ u :: t)
    (h : Textual u t) (ends : z = [] ∨ ∃ X, z = 10 :: X) : itemStart (some b) (b :: 32 :: u :: t ++ z) = true := by
  have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
  have lf : b ≠ 10 := by rintro rfl; revert isBullet; decide
  have single' : 10 ∉ b :: 32 :: u :: t := by
    simp only [mem_cons, not_or] at single ⊢
    exact ⟨Ne.symm lf, by decide, single⟩
  have pad : indent (b :: 32 :: u :: t ++ z) = 0 := by simp [indent, other]
  have marker : bullet (b :: 32 :: u :: t ++ z) = 1 :=
    Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: u :: t ++ z)
  have first : line (b :: 32 :: u :: t ++ z) = b :: 32 :: u :: t := by
    rcases ends with rfl | ⟨X, rfl⟩
    · rw [append_nil]; exact (line_whole single').1
    · exact line_line single'
  have rule : hr 3 (b :: 32 :: u :: t ++ z) = false := by
    unfold hr within
    rw [pad, drop_zero]
    dsimp only
    rw [first]
    simp only [cons_append, head?_cons, Option.any_some]
    by_cases kind : b = 45 ∨ b = 95 ∨ b = 42
    · have : (b :: 32 :: u :: t).all (fun v => v == b || spaceTab v) = false := by
        refine Bool.eq_false_iff.mpr fun all => ?_
        simp only [all_cons, Bool.and_eq_true] at all
        obtain ⟨_, _, here, after⟩ := all
        rw [blank_tab h.solid, Bool.or_false, beq_iff_eq] at here
        subst here
        have mixed := h.mixed kind
        rw [(line_whole single).1, all_cons, after] at mixed
        simp at mixed
      rw [this]; simp
    · simp only [not_or] at kind
      simp [kind]
  unfold itemStart markOf listStart within
  rw [rule, pad, drop_zero]
  dsimp only
  rw [marker]
  simp [breaks, blankUnit]

theorem lineItem_blocks (sound : unicode.Sound) (plain : context.column = none) {b : UInt16} {text : Text}
    (h : Quick.prose unicode.toUnicode text = true) (single : 10 ∉ text) (start : text.head? ≠ some 32) :
    (lineItem b text).blocks context unicode = ([.node text (.textBlock text text) []], []) ∧
      blocks { context with top := false } unicode text = ([.node text (.textBlock text text) []], []) := by
  have inside := line_item (context := { context with top := false }) sound plain rfl h single start
  refine ⟨?_, inside⟩
  obtain ⟨top, inQuote, column, ahead⟩ := context
  obtain rfl : column = Option.none := plain
  unfold Item.blocks lineItem
  dsimp only [Option.map_none] at inside ⊢
  rw [inside]
  dsimp only
  split
  · simp [restoreTabs, Token.raw]
  · rfl

/-- An item with one line stands before a list with the same marker. Nothing else changes. -/
theorem list_next (sound : unicode.Sound) (plain : context.column = none) {b : UInt16} {text line : Text}
    {after : Lists.Found Token Links} (isBullet : BlockCuts.bullet b = true)
    (h : Quick.prose unicode.toUnicode text = true) (single : 10 ∉ text)
    (first : text.head?.any BlockCuts.space = false) (last : text.getLast?.any BlockCuts.space = false)
    (free : LastItem.boxed text = false) (clean : 91 ∉ line)
    (found : findList context unicode ([b, 32] ++ line) = some after) :
    findList context unicode ([b, 32] ++ text ++ [10] ++ ([b, 32] ++ line)) = some { after with
      rows := ⟨[b, 32] ++ text ++ [10], false⟩ :: after.rows } ∧
    (∀ links loose, emitItem context unicode links loose ⟨[b, 32] ++ text ++ [10], false⟩ =
      plainItem loose ([b, 32] ++ text ++ [10]) text
        (parse { context with top := false } unicode links text)) ∧
    definitions context unicode ([b, 32] ++ text ++ [10] ++ ([b, 32] ++ line)) = [] := by
  have begin : text.head? ≠ some 32 := by
    intro eq; rw [eq] at first; revert first; decide
  obtain ⟨inside, alike⟩ := lineItem_blocks (b := b) sound plain h single begin
  obtain ⟨u, t, rfl, textual, _⟩ := prose_line sound h single begin
  have other : b ≠ 32 := by rintro rfl; revert isBullet; decide
  have marks (s : Text) : markOf ([b, 32] ++ s) = some b := by
    have pad : indent ([b, 32] ++ s) = 0 := by simp [indent, other]
    have marker : bullet ([b, 32] ++ s) = 1 := Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: s)
    unfold markOf
    rw [pad, drop_zero, marker]
    rfl
  have numbers (s : Text) : numberOf ([b, 32] ++ s) = none := by
    have pad : indent ([b, 32] ++ s) = 0 := by simp [indent, other]
    have marker : bullet ([b, 32] ++ s) = 1 := Label.bullet (.inl ⟨b, rfl, isBullet⟩) (32 :: s)
    unfold numberOf
    rw [pad, drop_zero]
    dsimp only
    rw [marker]
    rfl
  obtain ⟨start, items, final, out, read, same, eq⟩ := findList_some.mp found
  rw [marks] at start read
  have near : indent ([b, 32] ++ line) ≤ 1 := by simp [indent, other]
  have whole : [b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line) = [b, 32] ++ ((u :: t) ++ [10] ++ ([b, 32] ++ line)) := by
    simp
  have start' : itemStart (some b) ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = true := by
    have := start_line isBullet single textual (.inr ⟨[b, 32] ++ line, rfl⟩)
    simpa using this
  have here (lexer : Lexer) := readItem_line (lexer := lexer) plain isBullet single textual start near
  have alone : itemAt context unicode (lineItem b (u :: t)).raw = lineItem b (u :: t) := by
    have := readItem_alone (lexer := level unicode (lineItem b (u :: t)).raw.length) plain start'
      (by rw [here]; exact start)
    rw [here] at this
    unfold itemAt
    rw [this]
  have row : (lineItem b (u :: t)).row context unicode = ⟨[b, 32] ++ (u :: t) ++ [10], false⟩ := by
    have trimmed : trimEnd blankUnit ([b, 32] ++ (u :: t) ++ [10]) = [b, 32] ++ (u :: t) := by
      rw [trimEnd_all (by simp [blankUnit])]
      refine trimEnd_self fun v eq => ?_
      rw [getLast?_append] at eq
      cases final : (u :: t).getLast? with
      | none => simp at final
      | some w =>
        rw [final] at eq last
        cases eq
        exact space_shown (by simpa using last)
    have one : doubleBlank ([b, 32] ++ (u :: t) ++ [10]) = false := by
      unfold doubleBlank
      rw [trimmed, drop_left]
      rfl
    unfold Item.row
    rw [inside, show (lineItem b (u :: t)).raw = [b, 32] ++ (u :: t) ++ [10] from rfl, one]
    rfl
  have items' : readItems (level unicode ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)).length) context
      (markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)))
      ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = ((lineItem b (u :: t) :: items) ++ [final], out) := by
    have mark : markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = some b := by rw [whole]; exact marks _
    rw [mark, readItems_cons, ite_eq_left ⟨by simp, start'⟩, here]
    dsimp only
    rw [readItems_level (by simp only [length_append]; omega), read]
    rfl
  have rest (rows : List Siblings.Row) :
      ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)).drop
        (Siblings.raw (⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: rows)).length =
      ([b, 32] ++ line).drop (Siblings.raw rows).length := by
    have : Siblings.raw (⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: rows) =
        [b, 32] ++ (u :: t) ++ [10] ++ Siblings.raw rows := by simp [Siblings.raw]
    rw [this, length_append, ← drop_drop, drop_left]
  have found' : findList context unicode ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = some { after with
      rows := ⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: after.rows } := by
    have start'' : itemStart (markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)))
        ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = true := by
      rw [show markOf ([b, 32] ++ (u :: t) ++ [10] ++ ([b, 32] ++ line)) = some b by rw [whole]; exact marks _]
      exact start'
    refine findList_some.mpr ⟨start'', lineItem b (u :: t) :: items, final, out, items', same, ?_⟩
    have rows : (lineItem b (u :: t) :: items ++ [final.trimmed]).map (Item.row context unicode) =
        ⟨[b, 32] ++ (u :: t) ++ [10], false⟩ :: (items ++ [final.trimmed]).map (Item.row context unicode) := by
      rw [cons_append, map_cons, row]
    rw [rows, eq]
    unfold foundList
    rw [rest, whole, numbers, numbers]
  refine ⟨found', fun links loose => ?_, ?_⟩
  · rw [← row]
    refine emit_plain alone (task_boxed free) ?_ links loose
    rw [inside, show (lineItem b (u :: t)).text = u :: t from rfl, alike]
    unfold itemTokens
    split
    · simp [restoreTabs, Token.raw]
    · rfl
  · have none : definitions context unicode ([b, 32] ++ line) = [] := by
      refine definitions_inert _ _ (k := false) ?_
      show 91 ∉ [b, 32] ++ line
      have : 91 ≠ b := by rintro rfl; revert isBullet; decide
      simp [this, clean]
    rw [list_defs plain found] at none
    rw [list_defs plain found']
    dsimp only
    rw [rest, flatMap_cons, append_assoc, none, append_nil]
    change ((itemAt context unicode (lineItem b (u :: t)).raw).blocks context unicode).2 = []
    rw [alone, inside]

end

end Incremental.Marked
