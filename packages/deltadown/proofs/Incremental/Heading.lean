import Incremental.List
import Incremental.Plain

/-!
# An ATX heading with plain text

`title` describes the headings that Marked reads with one text token: one to
six `#`, a space or tab, more white space, and then plain text that starts with
a letter. The heading text leaves out the spaces at the end, while the raw keeps
them. List.lean has this projection. Here we add the guard for the new text.
-/
namespace Incremental.Heading
open List

abbrev Text := List UInt16

def hashes (text : Text) : Bool := 1 ≤ text.length && text.length ≤ 6 && text.all (· == 35)

/-- The first unit is fixed by the rule. String.trim removes the others. A line
break of any kind would end the heading. -/
def gap : Text → Bool
  | [] => false
  | u :: rest => HtmlGap.horizontal u &&
      rest.all fun u => HtmlOpener.space u && ![10, 13, 8232, 8233].contains u

def isMarker (text : Text) : Bool := HtmlOpener.split text hashes gap

variable (uni : Plain.Unicode)

def title (marker text : Text) : Bool := isMarker marker && Plain.startsWithLetter uni text &&
  Plain.literal uni text && !Plain.www (marker ++ text)

structure State where
  tail : ListTail.State
  last : Text

def full (marker text : Text) : State :=
  ⟨ListTail.full text, Lookback.keep 3 (marker ++ text)⟩

/-- The `heading` case of extendLiteral in src/literals.ts. -/
def write (s : State) (chunk : Text) : Option State :=
  (Plain.literalTail uni s.last chunk).map fun last => ⟨ListTail.write s.tail chunk, last⟩

/-- The raw is the source, and the text loses only the spaces at its end. -/
theorem shown (marker text : Text) :
    ListTail.heading marker (full marker text).tail =
      (marker ++ text, (ListTail.full text).body) := by
  simpa [full, ListTail.full] using ListTail.heading_prefix marker text [] 0

/-- An accepted write gives the state of the longer heading, which is still plain. -/
theorem write_correct (marker text chunk : Text) (next : State)
    (plain : title uni marker text = true)
    (accepted : write uni (full marker text) chunk = some next) :
    title uni marker (text ++ chunk) = true ∧ next = full marker (text ++ chunk) := by
  simp only [title, Bool.and_eq_true, Bool.not_eq_true'] at plain ⊢
  obtain ⟨⟨⟨opening, letter⟩, inside⟩, clean⟩ := plain
  simp only [write, full, Option.map_eq_some_iff] at accepted
  obtain ⟨last, hit, rfl⟩ := accepted
  obtain ⟨more, still, rfl⟩ := Plain.literalTail_correct uni _ chunk last clean hit
  rw [append_assoc] at still
  refine ⟨⟨⟨⟨opening, Plain.letter_append uni _ _ letter⟩,
    Plain.every_append _ _ _ inside more⟩, still⟩, ?_⟩
  simp only [full, ListTail.write_correct, append_assoc]

end Incremental.Heading
