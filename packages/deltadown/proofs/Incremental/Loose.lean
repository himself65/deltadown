import Incremental.Tasks

/-!
# Blank lines in literal checkbox lists

The caller has isolated a top-level list with a fixed unordered bullet,
one nonempty literal line per item, and a verified ending. Internally a
single LF delimits siblings and a double LF adds one empty line. Only
internal empty lines switch the entire list to paragraph mode. We split
the normalized source again to check this distinction and the fields of
the nested text token. References, general inline syntax, recognition of
the final boundary and delegated suffixes remain outside this model.
-/

namespace Incremental.Loose
open Tasks

structure Followed where
  row : Row
  blank : Bool

/-- Paragraph mode puts the checkbox inside the first child. In tight
mode it is a sibling of that child. The checkbox's own raw is unchanged. -/
structure Fields where
  raw : Text
  text : Text
  paragraph : Bool
  childRaw : Text
  childText : Text
  checkbox : Text
  checked : Bool
  literal : Text
  deriving DecidableEq

def lines (bullet : UInt16) : List Followed → Row → List Text
  | [], last => [line bullet last]
  | p :: ps, last =>
    line bullet p.row :: (if p.blank then [[]] else []) ++ lines bullet ps last

def source (bullet : UInt16) (ps : List Followed) (last : Row) : Text :=
  [10].intercalate (lines bullet ps last)

def mode (ps : List Followed) : Bool := ps.any Followed.blank

private def decode (bullet : UInt16) (loose : Bool) (sep : Text) : Text → Option Fields
  | b :: 32 :: 91 :: u :: 93 :: 32 :: text =>
    if b == bullet && (u == 32 || u == 88 || u == 120) then
      let box : Text := [91, u, 93, 32]
      let extra := sep.drop 1
      let child := if loose then box ++ text else text
      some ⟨[b, 32] ++ box ++ text ++ sep, text ++ extra, loose,
        child ++ extra, child, box, u != 32, text⟩
    else none
  | _ => none

private def scan (bullet : UInt16) (loose : Bool) : List Text → Option (List Fields)
  | [] => some []
  | h :: [] :: tail => do
    let item ← decode bullet loose [10, 10] h
    return item :: (← scan bullet loose tail)
  | h :: tail => do
    let item ← decode bullet loose (if tail.isEmpty then [] else [10]) h
    return item :: (← scan bullet loose tail)

structure Block where
  raw : Text
  items : List Fields
  loose : Bool
  space : Text
  rest : Text

def parse (bullet : UInt16) (src : Text) (ending : Ending) : Option Block := do
  let rows := src.splitOn 10
  let loose := rows.any List.isEmpty
  let fs ← scan bullet loose rows
  return match ending with
  | .stop => ⟨src, fs, loose, [], []⟩
  | .terminal => ⟨src ++ [10], fs, loose, [], []⟩
  | .gap rest => ⟨src, fs, loose, [10, 10], rest⟩

/-- Reference fields for one sibling or the provisional last item. -/
def fields (bullet : UInt16) (loose : Bool) (r : Row) (more blank : Bool) : Fields :=
  let check : Text := [91, r.mark.unit, 93, 32]
  let extra : Text := if blank then [10] else []
  let child := (if loose then check else []) ++ r.text
  ⟨line bullet r ++ (if more then 10 :: extra else []), r.text ++ extra, loose,
    child ++ extra, child, check, r.mark != .blank, r.text⟩

def completed (bullet : UInt16) (loose : Bool) (p : Followed) : Fields :=
  fields bullet loose p.row true p.blank

def render (bullet : UInt16) (loose : Bool) (ps : List Followed) (last : Row) : List Fields :=
  ps.map (completed bullet loose) ++ [fields bullet loose last false false]

private theorem lines_mode (bullet : UInt16) (ps : List Followed) (last : Row) :
    (lines bullet ps last).any List.isEmpty = mode ps := by
  unfold mode
  induction ps with
  | nil => simp [lines, line]
  | cons p ps ih =>
    rw [lines]
    cases h : p.blank <;> simp [line, ih, h]

private theorem decoded (bullet : UInt16) (loose : Bool) (r : Row) (more blank : Bool)
    (valid : blank = true → more = true) :
    decode bullet loose (if more then (if blank then [10, 10] else [10]) else []) (line bullet r)
      = some (fields bullet loose r more blank) := by
  obtain ⟨mark, text⟩ := r
  cases mark <;> cases more <;> cases blank <;> cases loose <;>
    simp [line, fields, decode, Mark.unit] at *

private theorem scan_correct (bullet : UInt16) (loose : Bool) (ps : List Followed) (last : Row) :
    scan bullet loose (lines bullet ps last) = some (render bullet loose ps last) := by
  induction ps with
  | nil =>
    have h := decoded bullet loose last false false (by simp)
    simp only [Bool.false_eq_true, ↓reduceIte] at h
    simp [lines, scan, render, h]
  | cons p ps ih =>
    have d := decoded bullet loose p.row true p.blank (by simp)
    have step : scan bullet loose (lines bullet (p :: ps) last) =
        (do let x ← decode bullet loose (if p.blank then [10, 10] else [10]) (line bullet p.row)
            return x :: (← scan bullet loose (lines bullet ps last))) := by
      cases h : p.blank <;> cases ps <;> simp [lines, h, scan, line]
    simp only [↓reduceIte] at d
    rw [step, ih]
    simp [render, completed, d]

theorem parse_correct (bullet : UInt16) (ps : List Followed) (last : Row) (ending : Ending)
    (single : ∀ r ∈ lines bullet ps last, 10 ∉ r) :
    let src := source bullet ps last
    let fs := render bullet (mode ps) ps last
    parse bullet src ending = some (match ending with
      | .stop => ⟨src, fs, mode ps, [], []⟩
      | .terminal => ⟨src ++ [10], fs, mode ps, [], []⟩
      | .gap rest => ⟨src, fs, mode ps, [10, 10], rest⟩) := by
  have ne : lines bullet ps last ≠ [] := by cases ps <;> simp [lines]
  simp only [source, parse, List.splitOn_intercalate 10 single ne, lines_mode, scan_correct]
  rfl

theorem partition (bullet : UInt16) (loose : Bool) (ps : List Followed) (last : Row) :
    (render bullet loose ps last).flatMap Fields.raw = source bullet ps last := by
  unfold source render
  induction ps with
  | nil => simp [lines, fields]
  | cons p ps ih =>
    rw [List.map_cons, List.cons_append, List.flatMap_cons, ih, lines]
    cases h : p.blank <;> cases ps <;>
      simp [lines, completed, fields, h, List.intercalate_cons_cons]

/-- Reuse earlier siblings only if the global paragraph mode still holds. -/
def update (bullet : UInt16) (ps : List Followed) (old : Row)
    (more : List Followed) (last : Row) : List Fields :=
  let loose := mode (ps ++ more)
  if mode ps == loose then
    (render bullet (mode ps) ps old).take ps.length ++ render bullet loose more last
  else render bullet loose (ps ++ more) last

theorem reuse_prefix (bullet : UInt16) (ps : List Followed) (old : Row)
    (more : List Followed) (last : Row) (stable : mode ps = mode (ps ++ more)) :
    render bullet (mode (ps ++ more)) (ps ++ more) last =
    (render bullet (mode ps) ps old).take ps.length ++ render bullet (mode ps) more last := by
  rw [← stable]
  simp [render]

theorem reclassify (bullet : UInt16) (ps : List Followed) (old : Row)
    (more : List Followed) (last : Row)
    (tight : mode ps = false) (blank : mode more = true) :
    update bullet ps old more last = render bullet true (ps ++ more) last ∧
    ∀ item ∈ update bullet ps old more last, item.paragraph = true := by
  have changed : mode (ps ++ more) = true := by
    simp [mode, List.any_append] at blank ⊢
    simp [blank]
  simp [update, changed, tight, render]
  rintro _ (⟨_, _, rfl⟩ | ⟨_, _, rfl⟩ | rfl) <;> rfl

theorem update_correct (bullet : UInt16) (ps : List Followed) (old : Row)
    (more : List Followed) (last : Row) :
    update bullet ps old more last = render bullet (mode (ps ++ more)) (ps ++ more) last := by
  unfold update
  dsimp only
  split
  · rename_i eq
    have stable := eq_of_beq eq
    rw [reuse_prefix bullet ps old more last stable, ← stable]
  · rfl

/-- At any recognized prefix the complete split and the optimized update
agree on the items, and the list, gap and remaining input own exactly
the normalized source including the ending. -/
theorem every_update (bullet : UInt16) (ps : List Followed) (old : Row)
    (more : List Followed) (last : Row) (ending : Ending)
    (single : ∀ r ∈ lines bullet (ps ++ more) last, 10 ∉ r) :
    let src := source bullet (ps ++ more) last
    ∃ b, parse bullet src ending = some b ∧ b.loose = mode (ps ++ more) ∧
      b.items = update bullet ps old more last ∧ b.items.flatMap Fields.raw = src ∧
      b.raw ++ b.space ++ b.rest = src ++ ending.units := by
  dsimp only
  rw [parse_correct bullet (ps ++ more) last ending single, update_correct]
  cases ending <;> simp [partition, Ending.units]

end Incremental.Loose
