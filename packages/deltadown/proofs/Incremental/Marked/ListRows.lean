import Incremental.Lists
import Incremental.Marked.Grammar
import Incremental.Marked.Pause

/-!
# The rows of a list

The laws in `Lists` see a list as rows, and each item comes from its own row. Here is what
the model has for them: `findList` gives the rows at the start of a text, and `emitItem`
reads one of them again.
-/
namespace Incremental.Marked
open List

deriving instance DecidableEq for Shape, Item

/-- The blocks in an item, and its definitions. -/
def Item.blocks (context : Context) (unicode : Unicode) (item : Item) : List Token × Links :=
  item.restored (Marked.blocks (item.inside context) unicode item.text)

def Item.row (context : Context) (unicode : Unicode) (item : Item) : Siblings.Row :=
  ⟨item.raw, (item.blocks context unicode).1.any Token.isGap || doubleBlank item.raw⟩

/-- The item that this text is. -/
def itemAt (context : Context) (unicode : Unicode) (raw : Text) : Item :=
  (readItem (level unicode raw.length) context raw).1

/-- The token of the item with this row. -/
def emitItem (context : Context) (unicode : Unicode) (links : Links) (loose : Bool) (row : Siblings.Row) :
    Token :=
  let item := itemAt context unicode row.raw
  fill (inline unicode links) (itemToken loose item (item.blocks context unicode).1)

/-- The list with these rows, and what the lexer reads behind them. -/
def foundList (context : Context) (unicode : Unicode) (src : Text) (rows : List Siblings.Row) :
    Lists.Found Token Links :=
  let behind := behind context unicode (src.drop (Siblings.raw rows).length)
  { start := numberOf src, rows, ending := behind.1
    rest := fun links => behind.2.1.map (fill (inline unicode links)) }

/-- The rows of the list at the start of a text, and what follows them. In rare texts with tabs
the last item changes with the blank lines below it. They are not in a row, so there is no
result then, and also none if an item has drawn on what all items share. -/
def findList (context : Context) (unicode : Unicode) (src : Text) :
    Option (Lists.Found Token Links) :=
  let items := (readItems (level unicode src.length) context (markOf src) src).1
  if itemStart (markOf src) src then items.getLast?.bind fun final =>
    if itemAt context unicode final.trimmed.raw = final.trimmed ∧ items.any Item.drawn = false then
      some (foundList context unicode src
        ((items.dropLast ++ [final.trimmed]).map (Item.row context unicode)))
    else none
  else none

/-! ## The list is made of its rows -/

theorem doubleBlank_ends {raw : Text} (h : [10, 10] <:+ raw) : doubleBlank raw = true := by
  obtain ⟨p, rfl⟩ := h
  have same : trimEnd blankUnit (p ++ [10, 10]) = trimEnd blankUnit p :=
    trimEnd_all (by simp [blankUnit])
  obtain ⟨q, split⟩ := trimEnd_prefix blankUnit p
  unfold doubleBlank
  rw [same]
  generalize trimEnd blankUnit p = T at split
  subst split
  rw [append_assoc, drop_left, count_append]
  simp

theorem doubleBlank_trimmed (raw : Text) : doubleBlank (trimEnd blankUnit raw) = false := by
  unfold doubleBlank
  rw [trimEnd_self fun u h => trimEnd_last h]
  simp

section
variable {context : Context} {unicode : Unicode} {lexer : Lexer} {mark : Option UInt16} {src : Text} {n : Nat}

theorem readItem_raw (src : Text) : src = (readItem lexer context src).1.raw ++ (readItem lexer context src).2 := by
  obtain ⟨c, split, _⟩ := readItem_past lexer context src
  have raw : (readItem lexer context src).1.raw = src.take (src.length - (readItem lexer context src).2.length) := rfl
  rw [raw]
  generalize (readItem lexer context src).2 = after at split
  subst split
  simp

theorem readItems_raws (src : Text) :
    src = (readItems lexer context mark src).1.flatMap Item.raw ++ (readItems lexer context mark src).2 := by
  fun_induction readItems lexer context mark src with
  | case1 src _ item items after eq ih =>
    rw [eq] at ih
    have first := readItem_raw (lexer := lexer) (context := context) src
    dsimp only at ih ⊢
    rw [flatMap_cons, append_assoc, ← ih]
    exact first
  | case2 => simp

/-- The marker of an item is a unit that stays. -/
theorem itemStart_visible (start : itemStart mark src = true) :
    indent src ≤ 3 ∧ ∃ u rest, src = spaces (indent src) ++ u :: rest ∧ blankUnit u = false ∧
      (BlockCuts.bullet u = true ∨ digit u = true) := by
  simp only [itemStart, listStart, within, Bool.and_eq_true, decide_eq_true_eq, bne_iff_ne] at start
  obtain ⟨⟨⟨near, some, _⟩, _⟩, _⟩ := start
  obtain ⟨u, first, seen⟩ := bullet_visible some
  refine ⟨near, ?_⟩
  cases eq : src.drop (indent src) with
  | nil => rw [eq] at first; simp at first
  | cons v rest =>
    obtain rfl : v = u := by rw [eq] at first; simpa using first
    refine ⟨v, rest, ?_, seen, ?_⟩
    · have pad : src.take (indent src) = spaces (indent src) := by
        unfold spaces indent
        rw [← prefix_iff_eq_take.mp (takeWhile_prefix _)]
        exact eq_replicate_iff.mpr ⟨rfl, fun w member => by simpa using all_eq_true.mp all_takeWhile w member⟩
      conv => lhs; rw [← take_append_drop (indent src) src, pad, eq]
    · rw [eq] at some
      unfold bullet at some
      dsimp only at some
      split at some
      · rename_i one; exact .inl (by simpa using one)
      · split at some
        · rename_i two
          right
          simp only [Bool.and_eq_true, decide_eq_true_eq] at two
          cases d : digit v with
          | true => rfl
          | false => simp [d] at two
        · contradiction

theorem flatMap_raw (items : List Item) :
    Siblings.raw (items.map (Item.row context unicode)) = items.flatMap Item.raw := by
  rw [Siblings.raw, flatMap_map]; rfl

theorem readItems_cons (src : Text) : readItems lexer context mark src =
    if src ≠ [] ∧ itemStart mark src = true then
      ((readItem lexer context src).1 :: (readItems lexer context mark (readItem lexer context src).2).1,
        (readItems lexer context mark (readItem lexer context src).2).2) else ([], src) := by
  rw [readItems]; simp only [dite_eq_ite]

/-- The raw of each item starts with its marker. -/
theorem items_visible (src : Text) : ∀ item ∈ (readItems lexer context mark src).1,
    ∃ u ∈ item.raw, blankUnit u = false := by
  generalize size : src.length = n
  induction n using Nat.strongRecOn generalizing src with
  | ind n ih =>
    rw [readItems_cons]
    split
    · rename_i go
      obtain ⟨more, start⟩ := go
      have short := readItem_length lexer context more
      intro item member
      rcases mem_cons.mp member with rfl | member
      · obtain ⟨_, u, rest, shape, seen, _⟩ := itemStart_visible start
        obtain ⟨c, split, ends⟩ := readItem_past lexer context src
        have raw := readItem_raw (lexer := lexer) (context := context) src
        have same : c = (readItem lexer context src).1.raw := append_cancel_right (split.symm.trans raw)
        subst same
        refine ⟨u, (line_consumed split ends).subset ?_, seen⟩
        have lf : u ≠ 10 := by rintro rfl; simp [blankUnit] at seen
        rw [shape, line, takeWhile_append_of_pos]
        · simp [lf]
        · intro v member; rw [eq_of_mem_replicate member]; decide
      · exact ih _ (by omega) _ rfl item member
    · simp

/-- The raw of the list is its rows. -/
theorem list_raw {items : List Item} {final : Item} {after : Text}
    (read : readItems lexer context mark src = (items ++ [final], after)) :
    trimEnd blankUnit (src.take (src.length - after.length)) =
      (items ++ [final.trimmed]).flatMap Item.raw := by
  have raws := readItems_raws (lexer := lexer) (context := context) (mark := mark) src
  have seen := items_visible (lexer := lexer) (context := context) (mark := mark) src final
  rw [read] at raws seen
  have taken : src.take (src.length - after.length) = (items ++ [final]).flatMap Item.raw := by
    conv => lhs; rw [raws]
    rw [length_append, Nat.add_sub_cancel, take_left]
  rw [taken, flatMap_append, flatMap_append, flatMap_singleton, flatMap_singleton,
    trimEnd_behind (seen (by simp))]
  rfl

/-- The levels of the source are enough for the text of an item. -/
theorem item_blocks {item : Item} (less : weight item.text < n) :
    item.restored ((level unicode n).run (item.inside context) [] item.text) = item.blocks context unicode := by
  obtain ⟨m, rfl⟩ : ∃ m, n = m + 1 := ⟨n - 1, by omega⟩
  unfold Item.blocks Marked.blocks
  simp only [level]
  rw [levels_enough unicode (n := m) (m := item.text.length) (by omega) (weight_le _)]
  simp

theorem any_either {α : Type} (l : List α) (p q : α → Bool) :
    l.any (fun x => p x || q x) = (l.any p || l.any q) := by
  induction l with
  | nil => rfl
  | cons x l ih => simp only [any_cons, ih]; cases p x <;> cases q x <;> simp

theorem zip_results {α β γ : Type} (l : List α) (f : α → β) (g : α → β → γ) :
    (l.zip (l.map f)).map (fun (x, y) => g x y) = l.map fun x => g x (f x) := by
  induction l with
  | nil => rfl
  | cons x l ih => simp only [map_cons, zip_cons_cons, ih]

theorem loose_row (item : Item) :
    ((item.row context unicode).blank || Siblings.witness (item.row context unicode)) =
      (doubleBlank item.raw || (item.blocks context unicode).1.any Token.isGap) := by
  unfold Item.row
  dsimp only
  cases two : doubleBlank item.raw with
  | true => simp
  | false =>
    have : Siblings.witness ⟨item.raw, (item.blocks context unicode).1.any Token.isGap || false⟩ = false := by
      simp only [Siblings.witness, decide_eq_false_iff_not]
      intro h; rw [doubleBlank_ends h] at two; contradiction
    rw [this]; simp

/-- The rows say whether the list is loose. -/
theorem loose_rows (items : List Item) (final : Item) :
    (((items ++ [final]).dropLast.any fun item => doubleBlank item.raw) ||
      ((items ++ [final.trimmed]).map (Item.blocks context unicode)).any
        fun result => result.1.any Token.isGap) =
      Siblings.loose ((items ++ [final.trimmed]).map (Item.row context unicode)) := by
  have last : doubleBlank final.trimmed.raw = false := doubleBlank_trimmed _
  unfold Siblings.loose
  rw [any_map, any_map, show ((fun row : Siblings.Row => row.blank || Siblings.witness row) ∘
    Item.row context unicode) = fun item => doubleBlank item.raw ||
      (item.blocks context unicode).1.any Token.isGap from funext loose_row, any_either]
  rw [dropLast_concat, any_append (f := fun item : Item => doubleBlank item.raw)]
  simp [last, Function.comp_def]

/-- The list at the start of a text, if the levels are enough. -/
theorem listToken_items {items : List Item} {final : Item} {after : Text} (start : listStart 3 src = true)
    (long : src.length ≤ n)
    (read : readItems (level unicode n) context (markOf src) src = (items ++ [final], after)) :
    listToken (level unicode n) context none src =
      some (.node ((items ++ [final.trimmed]).flatMap Item.raw)
        (.list (numberOf src) (Siblings.loose ((items ++ [final.trimmed]).map (Item.row context unicode))))
        ((items ++ [final.trimmed]).map fun item => itemToken
          (Siblings.loose ((items ++ [final.trimmed]).map (Item.row context unicode))) item
          (item.blocks context unicode).1),
        (items ++ [final.trimmed]).flatMap fun item => (item.blocks context unicode).2) := by
  have weights : ∀ item ∈ items ++ [final.trimmed], weight item.text < n := by
    have less := (readItems_same (context := context) (markOf src)
      (L := level unicode n) (L' := level unicode n) (src := src)
      ⟨rfl, fun _ _ => ⟨fun _ _ => rfl, fun _ _ => rfl, fun _ => rfl⟩⟩).2
    rw [read] at less
    have fits := weight_le src
    intro item member
    rcases mem_append.mp member with member | member
    · have := (less item (mem_append_left _ member)).1; omega
    · obtain rfl := mem_singleton.mp member
      have := ((less final (by simp)).trans (trimEnd_inner blankUnit _)).1
      change weight (trimEnd blankUnit final.text) < n
      omega
  unfold listToken
  rw [read, ite_eq_right (by simp [noList, start])]
  dsimp only
  rw [list_raw read, getLast?_concat, Option.map_some, dropLast_concat, map_congr_left fun item member => item_blocks (context := context) (unicode := unicode)
      (weights item member)]
  have loose := loose_rows (context := context) (unicode := unicode) items final
  rw [dropLast_concat] at loose
  unfold listOf
  dsimp only
  rw [dropLast_concat, loose, zip_results _ _ fun item (result : List Token × Links) => itemToken _ item result.1]
  simp [flatMap_def, Function.comp_def]

/-! ## Where an item ends -/

theorem itemStart_lead (start : itemStart mark src = true) : ∃ u, Lead (indent src) u src := by
  obtain ⟨near, u, rest, eq, seen, _⟩ := itemStart_visible start
  exact ⟨u, near, ⟨rest, eq⟩, seen⟩

theorem itemStart_stops (start : itemStart mark src = true) {shape : Shape} (near : indent src ≤ shape.most) :
    shape.stops (line src) = true := by
  have : listStart shape.most src = true := by
    simp only [itemStart, listStart, within, Bool.and_eq_true, decide_eq_true_eq] at start ⊢
    exact ⟨near, start.1.1.2⟩
  unfold Shape.stops
  rw [listStart_self, this]
  rfl

/-- The next item ends this one, or it stands inside of it. -/
theorem itemStart_next {shape : Shape} {opens : CanContinue} {s : Loop}
    (start : itemStart mark src = true) (width : 0 < shape.width) :
    indent src ≤ shape.most ∧ Loop.next shape opens s (line src) = (s, false) ∨
      shape.most < indent src ∧ (Loop.next shape opens s (line src)).2 = true := by
  by_cases near : indent src ≤ shape.most
  · left
    refine ⟨near, ?_⟩
    unfold Loop.next
    rw [itemStart_stops start near]; rfl
  · right
    refine ⟨by omega, ?_⟩
    obtain ⟨u, lead⟩ := itemStart_lead start
    obtain ⟨t, first, _⟩ := lead.line
    have inside : shape.width ≤ indent src := by
      have := lead.near
      unfold Shape.most at near
      omega
    unfold Loop.next
    rw [stops_far (by rw [indent_self]; omega), first]
    dsimp only
    rw [search_lead lead.shown]
    simp [inside]

/-- Two texts that start with an item of the same list end the item above in the same way. -/
theorem apart_items {X Z : Text} {isBlank : Bool} (x : itemStart mark X = true)
    (z : Z = [] ∨ itemStart mark Z = true ∧ indent X = indent Z) : Apart isBlank X Z where
  item shape opens s t width _ stop := by
    rcases itemStart_next (opens := opens) (s := s) x width with ⟨near, eq⟩ | ⟨_, on⟩
    · rw [eq] at stop
      cases stop
      refine ⟨fun _ => rfl, fun some => ?_⟩
      obtain ⟨z, same⟩ := z.resolve_left some
      rcases itemStart_next (opens := opens) (s := s) z width with ⟨_, eq⟩ | ⟨far, _⟩
      · exact eq
      · omega
    · rw [stop] at on; contradiction
  start other no := by
    rcases z with rfl | ⟨z, _⟩
    · exact itemStart_nil other
    · simp only [itemStart, Bool.and_eq_true, beq_iff_eq] at x z
      have : (markOf X == other) = false := by
        simpa [itemStart, x.1.1, x.2] using no
      unfold itemStart
      rw [z.1.2, ← x.1.2, this]
      simp

theorem itemStart_start (start : itemStart mark src = true) : Start src := by
  obtain ⟨u, lead⟩ := itemStart_lead start
  obtain ⟨_, t, first⟩ := lead.pad
  exact .inr ⟨lead.near, by rw [first]; simp [lead.shown]⟩

/-- An item that another item of the list follows is the same item alone. -/
theorem readItem_alone (plain : context.column = none) (start : itemStart mark src = true)
    (next : itemStart mark (readItem lexer context src).2 = true) :
    readItem lexer context (readItem lexer context src).1.raw = ((readItem lexer context src).1, []) := by
  have raw := readItem_raw (lexer := lexer) (context := context) src
  obtain ⟨c, split, ends⟩ := readItem_past lexer context src
  obtain rfl : c = (readItem lexer context src).1.raw := append_cancel_right (split.symm.trans raw)
  have full : (readItem lexer context src).2 ≠ [] := by
    intro none; rw [none, itemStart_nil] at next; contradiction
  have rows := rows_iff.mpr (.inr (ends.resolve_left full))
  have more : (readItem lexer context src).1.raw ≠ [] := by
    intro none; rw [none] at ends; exact full (by simpa using ends)
  have out := readItem_rows (lexer := lexer) (Z := []) plain rows more (fun l b eq single => ?_)
    ((itemStart_start next).visible full) full (fun some => (some rfl).elim) fun _ => apart_items next (.inl rfl)
  · rw [← raw] at out
    rcases out with short | ⟨item, p, b, eq, _, _, _, one, two⟩
    · exact absurd short (Nat.lt_irrefl _)
    · rw [one] at two ⊢
      obtain rfl : b = [] := by
        have := congrArg (fun r => r.2.length) one
        rw [length_append] at this
        exact length_eq_zero_iff.mp (by omega)
      simpa using two
  · rw [raw, eq, append_assoc, cons_append] at start
    simp only [itemStart, Bool.and_eq_true] at start
    exact listStart_marker start.1.1

theorem itemStart_rows {a : Text} (rows : Rows a) (more : a ≠ []) (x : Text) :
    itemStart mark (a ++ x) = itemStart mark a := by
  obtain ⟨l, b, rfl, _, _⟩ := rows_line rows more
  rw [append_assoc, cons_append, itemStart_line, itemStart_line (y := b)]

/-- The raw of an item that another one follows has complete lines. -/
theorem item_rows (full : (readItem lexer context src).2 ≠ []) :
    Rows (readItem lexer context src).1.raw ∧ (readItem lexer context src).1.raw ≠ [] := by
  have raw := readItem_raw (lexer := lexer) (context := context) src
  obtain ⟨c, split, ends⟩ := readItem_past lexer context src
  obtain rfl : c = (readItem lexer context src).1.raw := append_cancel_right (split.symm.trans raw)
  have last := ends.resolve_left full
  exact ⟨rows_iff.mpr (.inr last), fun none => by rw [none] at last; simp at last⟩

/-- Every level reads the same item. -/
theorem readItem_level (n m : Nat) : readItem (level unicode n) context src = readItem (level unicode m) context src := by
  unfold readItem; rw [level_ahead, level_ahead]

/-- Every item but the last one is the same item alone. -/
theorem items_alone (plain : context.column = none) (long : src.length ≤ n) {items : List Item} {final : Item}
    {after : Text} (read : readItems (level unicode n) context mark src = (items ++ [final], after)) :
    ∀ item ∈ items, itemAt context unicode item.raw = item := by
  induction items generalizing src with
  | nil => simp
  | cons first items ih =>
    rw [readItems_cons] at read
    split at read
    · rename_i go
      simp only [cons_append, Prod.mk.injEq, cons.injEq] at read
      obtain ⟨⟨rfl, later⟩, rfl⟩ := read
      have short := readItem_length (level unicode n) context go.1
      intro item member
      rcases mem_cons.mp member with rfl | member
      · have next : itemStart mark (readItem (level unicode n) context src).2 = true := by
          rw [readItems_cons] at later
          split at later
          · rename_i h; exact h.2
          · simp at later
        have alone := readItem_alone plain go.2 next
        obtain ⟨rows, more⟩ := item_rows (lexer := level unicode n) (context := context) (src := src) fun none => by
          rw [none, itemStart_nil] at next; contradiction
        have raw := readItem_raw (lexer := level unicode n) (context := context) src
        have start : itemStart mark (readItem (level unicode n) context src).1.raw = true := by
          rw [← itemStart_rows rows more (readItem (level unicode n) context src).2, ← raw]; exact go.2
        have size := congrArg length raw
        rw [length_append] at size
        have fits := weight_le (readItem (level unicode n) context src).1.raw
        unfold itemAt
        rw [readItem_level _ n, alone]
      · exact ih (by omega) (Prod.ext later rfl) item member
    · simp at read

/-! ## The list in the text -/

/-- No other rule takes the start of an item. -/
theorem list_step (start : itemStart mark src = true) {s : Step}
    (h : listStep lexer context none src = some s) : step unicode lexer context none src = some s := by
  obtain ⟨near, u, rest, eq, seen, which⟩ := itemStart_visible start
  have no (v : UInt16) (bad : BlockCuts.bullet v = false ∧ digit v = false) : u ≠ v := by
    rintro rfl; rw [bad.1, bad.2] at which; simp at which
  have rule : hrStep src = none := by
    have : hr 3 src = false := by
      simp only [itemStart, Bool.and_eq_true, Bool.not_eq_true'] at start; exact start.2
    simp [hrStep, this]
  rw [eq] at rule h ⊢
  generalize indent src = i at near rule h
  exact step_iff.mpr <| .inr ⟨spaceStep_no seen, .inr ⟨codeStep_no seen near,
    .inr ⟨fenceStep_no seen near (no 96 (by decide)) (no 126 (by decide)),
    .inr ⟨headingStep_no seen near (no 35 (by decide)), .inr ⟨rule,
    .inr ⟨quoteStep_no seen near (no 62 (by decide)), .inl h⟩⟩⟩⟩⟩⟩

theorem itemStart_list (start : itemStart mark src = true) : listStart 3 src = true := by
  simp only [itemStart, Bool.and_eq_true] at start; exact start.1.1

/-- What `findList` knows. -/
theorem findList_some {l : Lists.Found Token Links} : findList context unicode src = some l ↔
    itemStart (markOf src) src = true ∧ ∃ items final after,
      readItems (level unicode src.length) context (markOf src) src = (items ++ [final], after) ∧
      itemAt context unicode final.trimmed.raw = final.trimmed ∧
      (items ++ [final]).any Item.drawn = false ∧
      l = foundList context unicode src ((items ++ [final.trimmed]).map (Item.row context unicode)) := by
  unfold findList
  dsimp only
  rw [Option.ite_none_right_eq_some]
  refine and_congr_right fun _ => ?_
  generalize readItems (level unicode src.length) context (markOf src) src = out
  obtain ⟨all, after⟩ := out
  dsimp only
  constructor
  · intro found
    obtain ⟨final, last, found⟩ := Option.bind_eq_some_iff.mp found
    obtain ⟨same, found⟩ := Option.ite_none_right_eq_some.mp found
    obtain ⟨items, rfl⟩ := getLast?_eq_some_iff.mp last
    rw [dropLast_concat] at found
    exact ⟨items, final, after, rfl, same.1, same.2, (Option.some.inj found).symm⟩
  · rintro ⟨items, final, after', eq, same, own, rfl⟩
    obtain ⟨rfl, rfl⟩ := Prod.mk.inj eq
    rw [getLast?_concat, Option.bind_some, ite_eq_left ⟨same, own⟩, dropLast_concat]

/-- The blocks of a text that starts with a list. -/
theorem list_blocks (plain : context.column = none) {l : Lists.Found Token Links}
    (found : findList context unicode src = some l) :
    ∃ items, items ≠ [] ∧ l = foundList context unicode src (items.map (Item.row context unicode)) ∧
      (∀ item ∈ items, itemAt context unicode item.raw = item) ∧
      blocks context unicode src =
        (.node (Siblings.raw l.rows ++ l.ending) (.list l.start (Siblings.loose l.rows))
          (items.map fun item => itemToken (Siblings.loose l.rows) item (item.blocks context unicode).1) ::
            (behind context unicode (src.drop (Siblings.raw l.rows).length)).2.1,
          (items.flatMap fun item => (item.blocks context unicode).2) ++
            (behind context unicode (src.drop (Siblings.raw l.rows).length)).2.2) ∧
      Siblings.raw l.rows <+: src ∧
      blank (line (src.drop (Siblings.raw l.rows).length)) = true := by
  obtain ⟨start, items, final, after, read, same, _, rfl⟩ := findList_some.mp found
  refine ⟨items ++ [final.trimmed], by simp, rfl, ?_, ?_⟩
  · intro item member
    rcases mem_append.mp member with member | member
    · exact items_alone plain (Nat.le_refl _) read item member
    · obtain rfl := mem_singleton.mp member; exact same
  have more : src ≠ [] := by rintro rfl; rw [itemStart_nil] at start; contradiction
  have token := listToken_items (itemStart_list start) (Nat.le_refl _) read
  have step := list_step (unicode := unicode) start (by
    unfold listStep; rw [token]; rfl)
  have took := step_took (fun _ h => by simp at h) more step
  have pre := took.raw rfl
  have ends := took.ended
  have raw : Siblings.raw (foundList context unicode src
      ((items ++ [final.trimmed]).map (Item.row context unicode))).rows =
        (items ++ [final.trimmed]).flatMap Item.raw := flatMap_raw _
  rw [raw]
  dsimp only at pre ends
  have last : ((items ++ [final.trimmed]).flatMap Item.raw).getLast? ≠ some 10 := by
    rw [← list_raw read]
    intro h; exact absurd (trimEnd_last h) (by decide)
  have blank := ends.resolve_right last
  refine ⟨?_, prefix_iff_eq_take.mpr pre, blank⟩
  unfold blocks
  rw [run_step (fun _ h => by simp at h) more step]
  have := run_behind (context := context) (unicode := unicode) (n := src.length)
    (z := src.drop ((items ++ [final.trimmed]).flatMap Item.raw).length)
    (t := .node ((items ++ [final.trimmed]).flatMap Item.raw)
        (.list (numberOf src) (Siblings.loose ((items ++ [final.trimmed]).map (Item.row context unicode))))
        ((items ++ [final.trimmed]).map fun item => itemToken
          (Siblings.loose ((items ++ [final.trimmed]).map (Item.row context unicode))) item
          (item.blocks context unicode).1)) rfl blank (by rw [length_drop]; omega)
  have raws : Siblings.raw ((items ++ [final.trimmed]).map (Item.row context unicode)) =
      (items ++ [final.trimmed]).flatMap Item.raw := flatMap_raw _
  unfold foundList
  dsimp only
  rw [raws]
  exact congrArg (fun r => (r.1, ((items ++ [final.trimmed]).flatMap fun item =>
    (item.blocks context unicode).2) ++ r.2)) this

/-! ## Other text behind complete rows -/

theorem indent_rows {a : Text} (rows : Rows a) (more : a ≠ []) (x : Text) : indent (a ++ x) = indent a := by
  obtain ⟨l, b, rfl, _, _⟩ := rows_line rows more
  rw [append_assoc, cons_append, indent_line, indent_line]

/-- The marker of an item. -/
theorem bullet_label {s : Text} (some : bullet s ≠ 0) : ∃ label rest, s = label ++ rest ∧ Label label := by
  obtain ⟨u, t, rfl⟩ := exists_cons_of_ne_nil (show s ≠ [] by rintro rfl; exact some rfl)
  unfold bullet at some
  dsimp only at some
  split at some
  · rename_i one
    exact ⟨[u], t, rfl, .inl ⟨u, rfl, by simpa using one⟩⟩
  · split at some
    · rename_i two
      simp only [Bool.and_eq_true, decide_eq_true_eq] at two
      have whole := takeWhile_append_dropWhile (p := digit) (l := u :: t)
      have digits : ∀ d ∈ (u :: t).takeWhile digit, digit d = true := all_eq_true.mp all_takeWhile
      generalize (u :: t).takeWhile digit = ds at two whole digits
      generalize (u :: t).dropWhile digit = rest at whole
      rw [← whole, drop_left] at two
      obtain ⟨⟨pos, short⟩, stop⟩ := two
      cases rest with
      | nil => simp at stop
      | cons p rest =>
        exact ⟨ds ++ [p], rest, by rw [← whole]; simp, .inr ⟨ds, p, rfl, by simpa using stop,
          length_pos_iff.mp pos, short, digits⟩⟩
    · contradiction

theorem Label.digits {label : Text} (h : Label label) (r : Text) :
    (label ++ r).takeWhile digit = label.takeWhile digit := by
  refine takeWhile_append_not fun all => ?_
  rcases h with ⟨u, rfl, hit⟩ | ⟨ds, p, rfl, hit, _⟩
  · have := all u (by simp); rw [(bullet_visible' hit).2.1] at this; contradiction
  · have := all p (by simp); rw [stop_digit hit] at this; contradiction

/-- More text behind the marker of an item. -/
theorem marker_more (start : itemStart mark src = true) (x : Text) :
    indent (src ++ x) = indent src ∧ markOf (src ++ x) = markOf src ∧ numberOf (src ++ x) = numberOf src := by
  obtain ⟨_, u, rest, eq, seen, _⟩ := itemStart_visible start
  have some : bullet (src.drop (indent src)) ≠ 0 := by
    simp only [itemStart, listStart, within, Bool.and_eq_true, bne_iff_ne] at start
    exact start.1.1.2.1
  have pad : indent (src ++ x) = indent src := by
    conv => lhs; rw [eq, append_assoc, cons_append, indent_shown seen]
  have drop : (src ++ x).drop (indent src) = src.drop (indent src) ++ x :=
    drop_append_of_le_length (indent_le src)
  obtain ⟨label, more, split, valid⟩ := bullet_label some
  have pos : label ≠ [] := by
    obtain ⟨u, t, rfl, _⟩ := valid.first; simp
  have inside : label.length - 1 < label.length := by have := length_pos_iff.mpr pos; omega
  refine ⟨pad, ?_, ?_⟩
  · unfold markOf
    rw [pad, drop, split, append_assoc, valid.bullet, valid.bullet,
      getElem?_append_left inside, getElem?_append_left inside]
  · unfold numberOf
    dsimp only
    rw [pad, drop, split, append_assoc, valid.bullet, valid.bullet, valid.digits, valid.digits]

/-- Complete rows stay, if an item of the same list with the same indentation follows. -/
theorem readItems_swap (plain : context.column = none) {X Z : Text} (z : itemStart mark Z = true)
    (same : indent X = indent Z) {kept old : List Item} {after : Text} (x : itemStart mark X = true)
    (read : readItems lexer context mark (kept.flatMap Item.raw ++ X) = (kept ++ old, after)) :
    itemStart mark (kept.flatMap Item.raw ++ X) = true ∧ itemStart mark (kept.flatMap Item.raw ++ Z) = true ∧
      indent (kept.flatMap Item.raw ++ X) = indent (kept.flatMap Item.raw ++ Z) ∧
      (kept ≠ [] → numberOf (kept.flatMap Item.raw ++ X) = numberOf (kept.flatMap Item.raw ++ Z)) ∧
      readItems lexer context mark (kept.flatMap Item.raw ++ Z) =
        (kept ++ (readItems lexer context mark Z).1, (readItems lexer context mark Z).2) := by
  induction kept with
  | nil => exact ⟨x, z, same, fun none => absurd rfl none, rfl⟩
  | cons item kept ih =>
    rw [flatMap_cons, append_assoc] at read ⊢
    rw [append_assoc]
    generalize kept.flatMap Item.raw = rest at ih read ⊢
    rw [readItems_cons] at read
    split at read
    · rename_i go
      simp only [cons_append, Prod.mk.injEq, cons.injEq] at read
      obtain ⟨⟨first, later⟩, last⟩ := read
      have raw := readItem_raw (lexer := lexer) (context := context) (item.raw ++ (rest ++ X))
      rw [first] at raw
      have behind := (append_cancel_left raw).symm
      rw [behind] at later last
      obtain ⟨x', z', same', _, read'⟩ := ih (Prod.ext later last)
      have full : rest ++ X ≠ [] := by intro none; rw [none, itemStart_nil] at x'; contradiction
      have full' : rest ++ Z ≠ [] := by intro none; rw [none, itemStart_nil] at z'; contradiction
      obtain ⟨rows, more⟩ := item_rows (lexer := lexer) (context := context) (src := item.raw ++ (rest ++ X))
        (by rw [behind]; exact full)
      rw [first] at rows more
      have alone : itemStart mark item.raw = true := by
        rw [← itemStart_rows rows more (rest ++ X)]; exact go.2
      have start : itemStart mark (item.raw ++ (rest ++ Z)) = true := by rw [itemStart_rows rows more]; exact alone
      refine ⟨go.2, start, by rw [indent_rows rows more, indent_rows rows more],
        fun _ => by rw [(marker_more alone _).2.2, (marker_more alone _).2.2], ?_⟩
      have out := readItem_rows (lexer := lexer) plain rows more (fun l b eq single => ?_)
        ((itemStart_start x').visible full) full (itemStart_start z').visible fun _ => apart_items x' (.inr ⟨z', same'⟩)
      · rcases out with short | ⟨item', p, b, eq, _, _, _, one, two⟩
        · rw [behind] at short; exact absurd short (Nat.lt_irrefl _)
        · have pair : readItem lexer context (item.raw ++ (rest ++ X)) = (item, rest ++ X) := Prod.ext first behind
          rw [pair] at one
          obtain ⟨rfl, tail⟩ := Prod.mk.inj one
          obtain rfl : b = [] := by simpa using tail
          rw [readItems_cons, ite_eq_left ⟨by simp [more], start⟩, two, nil_append, read']
          rfl
      · have go := go.2
        rw [eq, append_assoc, cons_append] at go
        simp only [itemStart, Bool.and_eq_true] at go
        exact listStart_marker go.1.1
    · simp at read

/-- More levels than the text has units make no difference for its items. -/
theorem readItems_level (long : src.length ≤ n) : readItems (level unicode n) context mark src =
    readItems (level unicode src.length) context mark src :=
  (readItems_same mark (level_agree unicode (by have := weight_le src; omega) (weight_le src))).1

/-- The text behind some of the items starts with the next one. -/
theorem readItems_peel {X after : Text} {kept old : List Item} (more : old ≠ [])
    (read : readItems lexer context mark (kept.flatMap Item.raw ++ X) = (kept ++ old, after)) :
    itemStart mark X = true ∧ readItems lexer context mark X = (old, after) := by
  induction kept with
  | nil =>
    refine ⟨?_, read⟩
    change readItems lexer context mark X = _ at read
    rw [readItems_cons] at read
    split at read
    · rename_i h; exact h.2
    · exact absurd (Prod.mk.inj read).1.symm more
  | cons item kept ih =>
    rw [flatMap_cons, append_assoc, readItems_cons] at read
    split at read
    · simp only [cons_append, Prod.mk.injEq, cons.injEq] at read
      obtain ⟨⟨first, later⟩, last⟩ := read
      have raw := readItem_raw (lexer := lexer) (context := context)
        (item.raw ++ (kept.flatMap Item.raw ++ X))
      rw [first] at raw
      rw [← append_cancel_left raw] at later last
      exact ih (Prod.ext later last)
    · simp at read

theorem raw_append (kept rows : List Siblings.Row) :
    Siblings.raw (kept ++ rows) = Siblings.raw kept ++ Siblings.raw rows := by
  simp [Siblings.raw]

/-- If one of these texts starts with an item, the other one starts with an item of the same list. -/
def twin (tail more : Text) : Bool := indent tail == indent more && markOf tail == markOf more

/-- Complete rows stay, and the text behind them is a list like without them. -/
theorem findList_split (plain : context.column = none) {kept old : List Siblings.Row} {tail more : Text}
    {before after : Lists.Found Token Links}
    (one : findList context unicode (Siblings.raw kept ++ tail) = some before)
    (rows : before.rows = kept ++ old) (above : kept ≠ []) (rest : old ≠ []) (same : twin tail more = true)
    (two : findList context unicode more = some after) :
    findList context unicode (Siblings.raw kept ++ more) =
      some { after with start := before.start, rows := kept ++ after.rows } := by
  obtain ⟨start, items, final, last, read, spaced, own, rfl⟩ := findList_some.mp one
  obtain ⟨start', items', final', last', read', spaced', own', rfl⟩ := findList_some.mp two
  change (items ++ [final.trimmed]).map _ = _ at rows
  obtain ⟨first, later, split, rfl, rfl⟩ := map_eq_append_iff.mp rows
  obtain ⟨x, z, rfl⟩ : ∃ x z, later = x ++ [z] := by
    rcases eq_nil_or_concat later with rfl | ⟨x, z, rfl⟩
    · simp at rest
    · exact ⟨x, z, by simp⟩
  obtain ⟨rfl, _⟩ := append_inj' (split.trans (append_assoc ..).symm) rfl
  simp only [twin, Bool.and_eq_true, beq_iff_eq] at same
  rw [flatMap_raw] at start read ⊢
  generalize size : (first.flatMap Item.raw ++ tail).length + (first.flatMap Item.raw ++ more).length = n
  rw [← readItems_level (n := n) (by omega), append_assoc] at read
  rw [← readItems_level (n := n) (by rw [length_append, length_append] at size; omega)] at read'
  obtain ⟨x', _⟩ := readItems_peel (by simp) read
  have tailMark : markOf tail = markOf (first.flatMap Item.raw ++ tail) := by
    simp only [itemStart, Bool.and_eq_true, beq_iff_eq] at x'; exact x'.1.2
  rw [← same.2, tailMark] at start' read'
  have ⟨_, startM, _, number, readM⟩ := readItems_swap plain start' same.1 x' read
  have markM : markOf (first.flatMap Item.raw ++ more) = markOf (first.flatMap Item.raw ++ tail) := by
    simp only [itemStart, Bool.and_eq_true, beq_iff_eq] at startM; exact startM.1.2
  rw [read', ← append_assoc] at readM
  refine findList_some.mpr ⟨by rw [markM]; exact startM, first ++ items', final', last', ?_, spaced', ?_, ?_⟩
  · rw [markM, ← readItems_level (n := n) (by omega)]; exact readM
  · simp only [append_assoc, any_append, Bool.or_eq_false_iff] at own own' ⊢
    exact ⟨own.1, own'⟩
  · have parts : (first ++ items' ++ [final'.trimmed]).map (Item.row context unicode) =
        first.map (Item.row context unicode) ++ (items' ++ [final'.trimmed]).map (Item.row context unicode) := by
      rw [append_assoc, map_append]
    rw [parts]
    generalize (items' ++ [final'.trimmed]).map (Item.row context unicode) = rows'
    have drop : (first.flatMap Item.raw ++ more).drop
          (Siblings.raw (first.map (Item.row context unicode) ++ rows')).length =
        more.drop (Siblings.raw rows').length := by
      rw [raw_append, flatMap_raw, length_append, ← drop_drop, drop_left]
    unfold foundList
    rw [drop, number (by simpa using above)]

/-- More text behind an item starts with the same item. -/
theorem twin_more {kept old : List Siblings.Row} {tail more : Text} {before : Lists.Found Token Links}
    (one : findList context unicode (Siblings.raw kept ++ tail) = some before)
    (rows : before.rows = kept ++ old) (rest : old ≠ []) (pre : tail <+: more) : twin tail more = true := by
  obtain ⟨_, items, final, _, read, _, _, rfl⟩ := findList_some.mp one
  change (items ++ [final.trimmed]).map _ = _ at rows
  obtain ⟨first, later, split, rfl, rfl⟩ := map_eq_append_iff.mp rows
  obtain ⟨x, z, rfl⟩ : ∃ x z, later = x ++ [z] := by
    rcases eq_nil_or_concat later with rfl | ⟨x, z, rfl⟩
    · simp at rest
    · exact ⟨x, z, by simp⟩
  obtain ⟨rfl, _⟩ := append_inj' (split.trans (append_assoc ..).symm) rfl
  obtain ⟨d, rfl⟩ := pre
  rw [flatMap_raw, append_assoc] at read
  have ⟨pad, mark, _⟩ := marker_more (readItems_peel (by simp) read).1 d
  simp [twin, pad, mark]

/-! ## The laws -/

/-- The list in the output of the stream. -/
def listBlock (block : Siblings.Block Token) : Token := .node block.raw (.list block.start block.loose) block.items

theorem emit_row {item : Item} (alone : itemAt context unicode item.raw = item) (links : Links) (loose : Bool) :
    emitItem context unicode links loose (item.row context unicode) =
      fill (inline unicode links) (itemToken loose item (item.blocks context unicode).1) := by
  unfold emitItem
  rw [show (item.row context unicode).raw = item.raw from rfl, alone]

theorem list_shown (plain : context.column = none) {l : Lists.Found Token Links}
    (found : findList context unicode src = some l) (links : Links) :
    parse context unicode links src =
      listBlock (Siblings.render (emitItem context unicode links) l.start l.rows l.ending) :: l.rest links := by
  obtain ⟨items, _, rfl, alone, blocks, _⟩ := list_blocks plain found
  unfold parse
  rw [blocks, map_cons]
  congr 1
  unfold fill
  dsimp only [Info.job]
  rw [fillAll_eq, map_map]
  unfold listBlock Siblings.render
  dsimp only
  have rows : (foundList context unicode src (items.map (Item.row context unicode))).rows =
      items.map (Item.row context unicode) := rfl
  rw [rows, map_map]
  congr 1
  exact map_congr_left fun item member => (emit_row (alone item member) links _).symm

theorem list_partition (plain : context.column = none) {l : Lists.Found Token Links}
    (found : findList context unicode src = some l) : Siblings.raw l.rows <+: src := by
  obtain ⟨_, _, _, _, _, pre, _⟩ := list_blocks plain found
  exact pre

/-- The definitions in the rows and behind them. -/
theorem list_defs (plain : context.column = none) {l : Lists.Found Token Links}
    (found : findList context unicode src = some l) :
    definitions context unicode src =
      (l.rows.flatMap fun row => ((itemAt context unicode row.raw).blocks context unicode).2) ++
        (behind context unicode (src.drop (Siblings.raw l.rows).length)).2.2 := by
  obtain ⟨items, _, rfl, alone, blocks, _⟩ := list_blocks plain found
  unfold definitions
  rw [blocks]
  dsimp only
  have rows : (foundList context unicode src (items.map (Item.row context unicode))).rows =
      items.map (Item.row context unicode) := rfl
  rw [rows, flatMap_map]
  refine congrArg (· ++ _) ?_
  rw [flatMap_def, flatMap_def, map_congr_left fun item member => ?_]
  rw [show (item.row context unicode).raw = item.raw from rfl, alone item member]

/-- If no row of the old list and no row of the new one defines anything, no row of both does. -/
theorem split_defs (plain : context.column = none) {kept old : List Siblings.Row} {tail more : Text}
    {before after : Lists.Found Token Links}
    (one : findList context unicode (Siblings.raw kept ++ tail) = some before)
    (rows : before.rows = kept ++ old) (above : kept ≠ []) (rest : old ≠ []) (same : twin tail more = true)
    (two : findList context unicode more = some after)
    (none₁ : definitions context unicode (Siblings.raw kept ++ tail) = [])
    (none₂ : definitions context unicode more = []) :
    definitions context unicode (Siblings.raw kept ++ more) = [] := by
  rw [list_defs plain one, rows, flatMap_append] at none₁
  rw [list_defs plain two] at none₂
  rw [list_defs plain (findList_split plain one rows above rest same two), flatMap_append]
  simp only [append_eq_nil_iff] at none₁ none₂ ⊢
  refine ⟨⟨none₁.1.1, none₂.1⟩, ?_⟩
  rw [raw_append, length_append, ← drop_drop, drop_left]
  exact none₂.2

/-! ## The texts of a loose list are paragraphs -/

/-- The text of a paragraph or of a text token. -/
def Info.body : Info → Option Text
  | .paragraph body _ => some body
  | .textBlock body _ => some body
  | _ => none

/-- The children of an item in a loose list. The box of a task moves into its paragraph. -/
def looseChildren : Option Bool → List Token → List Token
  | some _, box :: .node raw info kids :: more => match info.body with
    | some body => .node (box.raw ++ raw) (.paragraph (box.raw ++ body) body) (box :: kids) ::
        more.map (promote true)
    | none => (box :: .node raw info kids :: more).map (promote true)
  | _, children => children.map (promote true)

/-- An item of a tight list as an item of a loose one. -/
def looseItem : Token → Token
  | .node raw (.item text task checked _ drawn) children =>
    .node raw (.item text task checked true drawn) (looseChildren checked children)
  | t => t

theorem promote_false (tokens : List Token) : tokens.map (promote false) = tokens := by
  have : promote false = id := funext fun t => by
    obtain ⟨raw, info, children⟩ := t
    cases info <;> rfl
  rw [this, map_id]

theorem promote_fill (read : Text → List Token) (t : Token) :
    promote true (fill read t) = fill read (promote true t) := by
  obtain ⟨raw, info, children⟩ := t
  cases info <;> simp [promote, fill, Info.job]

theorem promote_filled (read : Text → List Token) (tokens : List Token) :
    (tokens.map (fill read)).map (promote true) = (tokens.map (promote true)).map (fill read) := by
  rw [map_map, map_map]
  exact map_congr_left fun t _ => promote_fill read t

theorem looseItem_plain (read : Text → List Token) (raw text : Text) (task drawn : Bool) (tokens : List Token) :
    looseItem (fill read (.node raw (.item text task none false drawn) (tokens.map (promote false)))) =
      fill read (.node raw (.item text task none true drawn) (tokens.map (promote true))) := by
  rw [promote_false]
  simp only [fill, Info.job, fillAll_eq]
  rw [← promote_filled]
  rfl

theorem looseItem_token (read : Text → List Token) (item : Item) (tokens : List Token) :
    looseItem (fill read (itemToken false item tokens)) = fill read (itemToken true item tokens) := by
  unfold itemToken
  dsimp only
  split
  · exact looseItem_plain ..
  · split
    · rename_i raw info tokens
      split
      · simp only [Bool.false_eq_true, ↓reduceIte]
        rw [promote_false, map_cons]
        have shape (raw body text : Text) (kids : List Token) :
            promote true (.node raw (.paragraph text body) kids) = .node raw (.paragraph text body) kids := rfl
        rw [shape]
        split <;>
        · simp only [fill, fillAll_eq, Info.job, looseItem, looseChildren, Info.body, map_cons, map_nil,
            promote_filled]
          rfl
      · exact looseItem_plain ..
      · exact looseItem_plain ..
    · exact looseItem_plain ..

theorem list_promotes (links : Links) :
    Siblings.PromotionLaw (emitItem context unicode links) looseItem := fun _ => looseItem_token ..

end

end Incremental.Marked
