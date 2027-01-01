import Incremental.TagMask
import Incremental.Quick

/-!
# Direct output for flat literal tags

A neutral, initially empty inline job contains at least one scanned slot.
A gap is plain text, possibly empty. Only the masked parser's atomicity
and the freshness of the chosen markers are assumed. The scanner, the
choice of eligible jobs and Marked's inline grammar are outside this model.
-/
namespace Incremental.FlatTags
open TagMask

inductive Run where
  | last (gap : String) (tag : Slot) (trailing : String)
  | more (gap : String) (tag : Slot) (rest : Run)

private def addGap (gap : String) (body : Body) : Body :=
  if gap = "" then body else .pair (.word gap) body

def tree : Run → Body
  | .last gap t s => addGap gap (if s = "" then .slot t else .pair (.slot t) (.word s))
  | .more gap t rest => addGap gap (.pair (.slot t) (tree rest))

/-- Pair nodes express concatenation, not a wrapper token. -/
def leaves : View → List View
  | .pair a b => leaves a ++ leaves b
  | v => [v]

private def text (gap : String) : List View :=
  if gap = "" then [] else [.word gap]

/-- No marker construction, lookup or second pass over the emitted tokens. -/
def direct : Run → List View
  | .last gap t s => text gap ++ .slot t :: text s
  | .more gap t rest => text gap ++ .slot t :: direct rest

def raw : View → String
  | .word s | .html s | .span _ s _ _ => s
  | .slot t => t.raw
  | .pair a b => raw a ++ raw b

private theorem direct_original (r : Run) : direct r = leaves (original (tree r)) := by
  induction r with
  | last gap t s =>
    by_cases left : gap = "" <;> by_cases right : s = "" <;>
      simp [direct, text, tree, addGap, original, emit, leaves, left, right]
  | more gap t rest ih =>
    unfold original at ih
    by_cases left : gap = "" <;>
      simp [direct, text, tree, addGap, original, emit, leaves, left, ih]

/-- Omitting an empty gap never drops the tag next to it, even a pending
tag with no visible text. All original code units are accounted for. -/
theorem direct_raw (r : Run) :
    String.join ((direct r).map raw) = spell Slot.raw (tree r) := by
  induction r with
  | last gap t s =>
    by_cases left : gap = "" <;> by_cases right : s = "" <;>
      simp [direct, text, tree, addGap, raw, spell, left, right]
  | more gap t rest ih =>
    by_cases left : gap = "" <;>
      simp [direct, text, tree, addGap, raw, spell, left, ih]

variable (lookup : String → Option Slot) (expand : String → String)

private theorem restore_leaves (v : View) :
    (leaves v).map (restore lookup expand) = leaves (restore lookup expand v) := by
  induction v with
  | pair a b left right => simp [leaves, restore, left, right]
  | html key =>
    cases h : lookup key <;> simp [leaves, restore, h]
  | _ => simp [leaves, restore]

/-- The caller supplies the masked parse, including the exact segmentation
of the gaps. No substitution or parsing premise concerns the direct result. -/
theorem projection_exact (parse : String → List View) (r : Run)
    (fresh : Fresh lookup expand (tree r))
    (atomic : parse (spell Slot.marker (tree r)) = leaves (masked (tree r))) :
    direct r = (parse (spell Slot.marker (tree r))).map (restore lookup expand) := by
  rw [atomic, restore_leaves, (restore_exact lookup expand (tree r) fresh).2, direct_original]

/-- A final letter-led line is eligible only when the paragraph law applies
and Marked keeps the whole source as its inline text. -/
def finalLine (unicode : Plain.Unicode) (line : Whole.Text) : Bool :=
  Plain.startsWithLetter unicode line && !line.any (fun u => [10, 13, 0x2028, 0x2029].contains u) &&
    Quick.prose unicode line && Quick.text line == line

/-- The masked inline input uses the same markers as the configured lexer.
Bypassing its block queue gives one paragraph and no link definitions. -/
theorem paragraph_exact {Token Links Row : Type} {g : Whole.Grammar Token Links}
    (parts : Quick.Parts g Row) (encode : View → Token) (units : String → Whole.Text)
    (parse : String → List View) (r : Run)
    (fresh : Fresh lookup expand (tree r))
    (atomic : parse (spell Slot.marker (tree r)) = leaves (masked (tree r)))
    (line : Whole.Text) (source : units (spell Slot.raw (tree r)) = line)
    (ok : finalLine g.unicode line = true)
    (configured : parts.inline g.empty line =
      ((parse (spell Slot.marker (tree r))).map (restore lookup expand)).map encode) :
    g.parse g.empty line = [parts.paragraph line ((direct r).map encode)] ∧
      g.defs line = g.empty ∧ units (String.join ((direct r).map raw)) = line := by
  simp only [finalLine, Bool.and_eq_true, beq_iff_eq] at ok
  obtain ⟨paragraph, defs⟩ := parts.prose g.empty line ok.1.2
  rw [ok.2, configured, ← projection_exact lookup expand parse r fresh atomic] at paragraph
  exact ⟨paragraph, defs, by rw [direct_raw, source]⟩

end Incremental.FlatTags
