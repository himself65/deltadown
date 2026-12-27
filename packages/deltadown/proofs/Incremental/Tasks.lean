import Std

/-!
# Tight checkbox lists

A caller has isolated the normalized list, with a fixed unordered bullet,
one literal line per item and a known ending. The marker decoder checks
the bullet, spaces and checkbox. Body eligibility, deciding whether a new
line continues this list, and recognizing a safe suffix stay with the caller.
On another eligible write, only the provisional last line and the new
suffix need rescanning. Earlier items already own their separating LFs.
-/
namespace Incremental.Tasks

abbrev Text := List UInt16

inductive Mark where
  | blank | lower | upper
  deriving DecidableEq

def Mark.unit : Mark → UInt16
  | .blank => 32
  | .lower => 120
  | .upper => 88

structure Row where
  mark : Mark
  text : Text

structure Item where
  raw : Text
  box : Text
  checked : Bool
  text : Text
  deriving DecidableEq

inductive Ending where
  | stop | terminal | gap (rest : Text)

def Ending.units : Ending → Text
  | .stop => []
  | .terminal => [10]
  | .gap rest => 10 :: 10 :: rest

structure Block where
  raw : Text
  items : List Item
  space : Text
  rest : Text

def line (bullet : UInt16) (r : Row) : Text :=
  [bullet, 32, 91, r.mark.unit, 93, 32] ++ r.text

def body (bullet : UInt16) (rows : List Row) : Text :=
  [10].intercalate (rows.map (line bullet))

-- A list item owns the next LF exactly when another item follows.
private def decode (bullet : UInt16) (more : Bool) : Text → Option Item
  | b :: 32 :: 91 :: u :: 93 :: 32 :: text =>
    if b == bullet && (u == 32 || u == 88 || u == 120) then
      let raw := [b, 32, 91, u, 93, 32] ++ text
      some ⟨if more then raw ++ [10] else raw, [91, u, 93, 32], u != 32, text⟩
    else none
  | _ => none

private def scan (bullet : UInt16) : List Text → Option (List Item)
  | [] => some []
  | head :: tail => do
    let item ← decode bullet (!tail.isEmpty) head
    return item :: (← scan bullet tail)

def parse (bullet : UInt16) (src : Text) (ending : Ending) : Option Block := do
  let items ← scan bullet (src.splitOn 10)
  return match ending with
    | .stop => ⟨src, items, [], []⟩
    | .terminal => ⟨src ++ [10], items, [], []⟩
    | .gap rest => ⟨src, items, [10, 10], rest⟩

/-- Structural specification of the emitted fields for recognized rows. -/
def items (bullet : UInt16) : List Row → List Item
  | [] => []
  | row :: rows =>
    let raw := line bullet row ++ (if rows.isEmpty then [] else [10])
    ⟨raw, [91, row.mark.unit, 93, 32], row.mark != .blank, row.text⟩ :: items bullet rows

private theorem scan_lines (bullet : UInt16) (rows : List Row) :
    scan bullet (rows.map (line bullet)) = some (items bullet rows) := by
  induction rows with
  | nil => rfl
  | cons row rows ih =>
    obtain ⟨mark, text⟩ := row
    rw [List.map_cons, scan, ih, items]
    cases mark <;> cases rows <;> simp [line, decode, Mark.unit]

theorem parse_correct (bullet : UInt16) (rows : List Row) (ending : Ending)
    (nonempty : rows ≠ []) (single : ∀ r ∈ rows, 10 ∉ line bullet r) :
    let src := body bullet rows
    parse bullet src ending = some (match ending with
      | .stop => ⟨src, items bullet rows, [], []⟩
      | .terminal => ⟨src ++ [10], items bullet rows, [], []⟩
      | .gap rest => ⟨src, items bullet rows, [10, 10], rest⟩) := by
  have clean : ∀ xs ∈ rows.map (line bullet), (10 : UInt16) ∉ xs := by
    simpa using single
  simp only [parse, body, List.splitOn_intercalate 10 clean (by simpa using nonempty),
    scan_lines]
  rfl

theorem partition (bullet : UInt16) (rows : List Row) :
    (items bullet rows).flatMap Item.raw = body bullet rows := by
  induction rows with
  | nil => rfl
  | cons row rows ih =>
    rw [items, List.flatMap_cons, ih]
    cases rows <;> simp [body, List.intercalate_cons_cons]

/-- The last old line and the fresh suffix are both nonempty. Every
earlier item still has a successor, so its text, checkbox and trailing LF
are unchanged. Even the first fresh line may differ from the old last one. -/
theorem reuse_prefix (bullet : UInt16) (stable : List Row) (old fresh : Row)
    (more : List Row) :
    items bullet (stable ++ fresh :: more) =
      (items bullet (stable ++ [old])).take stable.length ++ items bullet (fresh :: more) := by
  induction stable with
  | nil => simp
  | cons row rows ih =>
    rw [List.cons_append, List.cons_append, items, items, List.length_cons, List.take_succ_cons,
      List.cons_append, ih]
    cases rows <;> simp

/-- Every confirmed row preceding another list item owns a separating LF. -/
def followed (bullet : UInt16) (r : Row) : Item :=
  ⟨line bullet r ++ [10], [91, r.mark.unit, 93, 32], r.mark != .blank, r.text⟩

private theorem followed_prefix (bullet : UInt16) (stable : List Row) (old : Row) (src : Text) :
    items bullet (stable ++ [old]) = stable.map (followed bullet) ++ items bullet [old] ∧
    [10].intercalate (stable.map (line bullet) ++ [src]) =
      (stable.map (followed bullet)).flatMap Item.raw ++ src := by
  induction stable with
  | nil => simp
  | cons row rows ih =>
    constructor
    · rw [List.cons_append, items, ih.1]
      cases rows <;> simp [followed]
    · rw [List.map_cons, List.cons_append]
      have h := ih.2
      cases rows <;> simp only [List.map_cons, List.map_nil, List.cons_append, List.nil_append]
        at h ⊢ <;> rw [List.intercalate_cons_cons, h] <;> simp [followed]

/-- A partial sibling can be a non-task token. Leave its shape abstract
and require that delegation produced the reference tail. The raw guarantee
uses the delegated block's own raw, independently of its child tokens. -/
theorem delegated_suffix {α : Type} (emit : Item → α) (bullet : UInt16)
    (stable : List Row) (old : Row) (head : α) (tail reference : List α) (raw src : Text)
    (correct : head :: tail = reference) (owns : raw = src) :
    let kept := (items bullet (stable ++ [old])).take stable.length
    kept.map emit ++ head :: tail = (stable.map (followed bullet)).map emit ++ reference ∧
    kept.flatMap Item.raw ++ raw = [10].intercalate (stable.map (line bullet) ++ [src]) := by
  obtain ⟨before, joined⟩ := followed_prefix bullet stable old src
  have kept := List.append_cancel_right ((reuse_prefix bullet stable old old []).symm.trans before)
  simp only [kept, correct, owns, joined, and_self]

theorem every_prefix (bullet : UInt16) (first : Row) (rows : List Row)
    (single : ∀ r ∈ first :: rows, 10 ∉ line bullet r) (n : Nat) (ending : Ending) :
    let current := first :: rows.take n
    let src := body bullet current
    ∃ b, parse bullet src ending = some b ∧ b.items = items bullet current ∧
      b.items.flatMap Item.raw = src ∧ b.raw ++ b.space ++ b.rest = src ++ ending.units := by
  have clean : ∀ r ∈ first :: rows.take n, 10 ∉ line bullet r := by
    intro r h
    apply single r
    simp only [List.mem_cons] at h ⊢
    exact h.imp_right List.mem_of_mem_take
  dsimp only
  rw [parse_correct bullet _ ending (by simp) clean]
  cases ending <;> simp [partition, Ending.units]

end Incremental.Tasks
