import Incremental.HeldLine
import Incremental.Paragraph

/-!
# A tentative paragraph with letter-led continuations

The input is normalized. The caller establishes a paragraph, neutral inline
state and no reference recovery. It also checks that the initial line and
any fixed inline prefix meet the runtime grammar. The letter predicate is a
parameter on UTF-16 units for this model. The executable vectors use BMP
letters. Full Unicode classification is checked separately in TypeScript.

Indentation of a continuation line belongs to raw only. The caller removes
it, so that a line here starts with its first visible unit. The executable
vectors keep both forms.

A terminal LF is part of raw but is absent from the inline job. Until an
independent gap is known, every line stays available to the block lexer.
A later delimiter can reinterpret even the first line. The only property
assumed of the inline cut is stability under admitted continuations.
-/
namespace Incremental.Continuation

abbrev Text := List UInt16
variable (letter : UInt16 → Bool)

private def allowed (lf : Bool) (u : UInt16) : Bool :=
  u != 13 && u != 60 && u != 0x2028 && u != 0x2029 && (!lf || (u != 10 && letter u))

/-- True means the next unit must begin a continuation line. -/
def scan : Bool → Text → Option Bool
  | lf, [] => some lf
  | lf, u :: rest =>
    if allowed letter lf u then scan (u == 10) rest else none

theorem scan_append (lf : Bool) (xs ys : Text) :
    scan letter lf (xs ++ ys) = (scan letter lf xs).bind (fun b => scan letter b ys) := by
  induction xs generalizing lf with
  | nil => rfl
  | cons u xs ih =>
    simp only [List.cons_append, scan]
    split
    · exact ih _
    · rfl

/-- This excludes both a blank line and a potential delimiter at the
beginning of a line, regardless of where writes split the two units. -/
theorem line_starts {lf last : Bool} {before after : Text} {u : UInt16}
    (ok : scan letter lf (before ++ 10 :: u :: after) = some last) :
    u ≠ 10 ∧ letter u = true := by
  rw [scan_append] at ok
  obtain ⟨b, _, step⟩ := Option.bind_eq_some_iff.mp ok
  simp only [scan] at step
  split at step
  · split at step
    · rename_i h
      simp [allowed] at h
      exact h.2
    · contradiction
  · contradiction

theorem scan_clear {lf last : Bool} {xs : Text}
    (ok : scan letter lf xs = some last) :
    ∀ u ∈ xs, u ≠ 13 ∧ u ≠ 60 ∧ u ≠ 0x2028 ∧ u ≠ 0x2029 := by
  induction xs generalizing lf with
  | nil => simp
  | cons u xs ih =>
    rw [scan] at ok
    split at ok
    · rename_i check
      simp [allowed] at check
      simp only [List.forall_mem_cons]
      obtain ⟨⟨⟨⟨cr, html⟩, ls⟩, ps⟩, _⟩ := check
      exact ⟨⟨cr, html, ls, ps⟩, ih ok⟩
    · contradiction

def view (raw : Text) := HeldLine.view raw

private theorem last_bit {lf final : Bool} {xs : Text} (nonempty : xs ≠ [])
    (ok : scan letter lf xs = some final) : final = (view xs).afterLF := by
  obtain ⟨u, last⟩ : ∃ u, xs.getLast? = some u := ⟨_, List.getLast?_eq_some_getLast nonempty⟩
  obtain ⟨init, rfl⟩ := List.getLast?_eq_some_iff.mp last
  rw [scan_append] at ok
  obtain ⟨b, _, step⟩ := Option.bind_eq_some_iff.mp ok
  change final = ((init ++ [u]).getLast? == some (10 : UInt16))
  simp only [scan] at step
  split at step
  · simp [← Option.some.inj step]
  · contradiction

/-- The reference runs the line guard over the entire tentative input. -/
def full (raw : Text) : Option HeldLine.State :=
  (scan letter false raw).map fun _ => view raw

def write (s : HeldLine.State) (chunk : Text) : Option HeldLine.State :=
  (scan letter s.afterLF chunk).map fun _ => HeldLine.write s chunk

/-- Equality covers rejected transitions as well as raw, inline text and
terminal-LF state. A rejected transition delegates the entire raw input. -/
theorem write_correct {raw : Text} {last : Bool} (nonempty : raw ≠ [])
    (ok : scan letter false raw = some last) (chunk : Text) :
    write letter (view raw) chunk = full letter (raw ++ chunk) := by
  unfold full write
  rw [scan_append, ok, last_bit letter nonempty ok]
  simp [view, HeldLine.write_correct]

private def saved (s : HeldLine.State) : Text := if s.afterLF then [10] else []

private theorem restore (raw : Text) : (view raw).text ++ saved (view raw) = raw := by
  change (if raw.getLast? == some (10 : UInt16) then raw.dropLast else raw) ++
      (if raw.getLast? == some (10 : UInt16) then [10] else []) = raw
  split
  · rename_i last
    obtain ⟨body, rfl⟩ := List.getLast?_eq_some_iff.mp (beq_iff_eq.mp last)
    simp
  · simp

variable {α : Type} (lex : Text → List α)

/-- The pending part can contain newlines. A cut is valid only when the
prefix yields the same spans before and after replay of that entire part. -/
def Stable (fixed pending : Text) : Prop :=
  ∀ suffix : Text, (view pending).text <+: suffix →
    scan letter false (fixed ++ suffix) ≠ none →
    lex (fixed ++ suffix) = lex fixed ++ lex suffix

/-- With no cached spans, replaying the whole inline job needs no
grammar premise beyond an empty input producing no spans. -/
theorem plain_stable (empty : lex [] = []) (pending : Text) :
    Stable letter lex [] pending := by
  intro suffix _ _
  simp [empty]

private theorem visible_append (fixed pending : Text) (more : pending ≠ []) :
    (view (fixed ++ pending)).text = fixed ++ (view pending).text := by
  change (if (fixed ++ pending).getLast? == some (10 : UInt16) then
      (fixed ++ pending).dropLast else fixed ++ pending) =
    fixed ++ (if pending.getLast? == some (10 : UInt16) then pending.dropLast else pending)
  rw [List.getLast?_append, List.getLast?_eq_some_getLast more,
    List.dropLast_append_of_ne_nil more]
  simp only [Option.some_or]
  rw [apply_ite (fun x => fixed ++ x)]
  rfl

private theorem visible_ok {fixed pending : Text}
    (ok : scan letter false (fixed ++ pending) ≠ none) :
    scan letter false (fixed ++ (view pending).text) ≠ none := by
  intro fail
  apply ok
  rw [← restore pending, ← List.append_assoc, scan_append, fail]
  rfl

/-- Only the previous committed spans are retained. Provisional spans
can change arbitrarily, including a hard break before the latest LF. -/
theorem inline_correct {fixed pending chunk : Text} (more : pending ≠ [])
    (stable : Stable letter lex fixed pending)
    (prior : scan letter false (fixed ++ pending) ≠ none)
    (ok : scan letter false (fixed ++ (pending ++ chunk)) ≠ none) :
    (lex (view (fixed ++ pending)).text).take (lex fixed).length ++
      lex (HeldLine.write (view pending) chunk).text =
        lex (view (fixed ++ (pending ++ chunk))).text := by
  rw [visible_append fixed pending more, visible_append fixed (pending ++ chunk) (by simp [more])]
  have eq : HeldLine.write (view pending) chunk = view (pending ++ chunk) :=
    HeldLine.write_correct pending chunk
  have grows : (view pending).text <+: (view (pending ++ chunk)).text := by
    rw [← eq, HeldLine.write]
    split
    · exact List.prefix_refl _
    · exact ⟨_, (List.append_assoc _ _ _).symm⟩
  rw [eq, stable _ (List.prefix_refl _) (visible_ok letter prior), List.take_left,
    stable _ grows (visible_ok letter ok)]

/-- Return the old LF to the undecided input before looking for an exact
two-LF gap. This makes a gap split over two writes indistinguishable from
one supplied in a single write. -/
def close (space : UInt16 → Bool) (s : HeldLine.State) (chunk : Text) : Option (Text × Text) := do
  let (delta, rest) ← Paragraph.split space (saved s ++ chunk)
  if (scan letter false delta).isSome then some (delta, rest) else none

private theorem close_split {space : UInt16 → Bool} {s : HeldLine.State} {chunk delta rest : Text}
    (ok : close letter space s chunk = some (delta, rest)) :
    Paragraph.split space (saved s ++ chunk) = some (delta, rest) ∧
      scan letter false delta ≠ none := by
  cases splitOk : Paragraph.split space (saved s ++ chunk) with
  | none => simp [close, splitOk] at ok
  | some pair =>
    obtain ⟨body, tail⟩ := pair
    simp [close, splitOk] at ok
    obtain ⟨clear, rfl, rfl⟩ := ok
    exact ⟨rfl, fun fail => by simp [fail] at clear⟩

theorem close_correct {space : UInt16 → Bool} {raw chunk delta rest : Text}
    (ok : close letter space (view raw) chunk = some (delta, rest)) :
    raw ++ chunk = (view raw).text ++ delta ++ [10, 10] ++ rest ∧
      10 ∉ delta ∧ ∃ u tail, rest = u :: tail ∧ space u = false := by
  obtain ⟨line, exactGap, start⟩ := Paragraph.split_exact (close_split letter ok).1
  refine ⟨?_, line, start⟩
  calc
    raw ++ chunk = (view raw).text ++ (saved (view raw) ++ chunk) := by
      rw [← List.append_assoc, restore]
    _ = _ := by rw [exactGap]; simp [List.append_assoc]

/-- Closing uses the same cut as an append, except that any pending
LF joins the gap and never reaches the final inline job. -/
theorem close_inline_correct {space : UInt16 → Bool} {fixed pending chunk delta rest : Text}
    (more : pending ≠ []) (stable : Stable letter lex fixed pending)
    (prior : scan letter false (fixed ++ pending) ≠ none)
    (ok : close letter space (view (fixed ++ pending)) chunk = some (delta, rest)) :
    (lex (view (fixed ++ pending)).text).take (lex fixed).length ++
      lex ((view pending).text ++ delta) =
        lex ((view (fixed ++ pending)).text ++ delta) := by
  have visible := visible_ok letter prior
  have after : scan letter false (fixed ++ ((view pending).text ++ delta)) ≠ none := by
    obtain ⟨splitOk, clear⟩ := close_split letter ok
    cases savedLf : (view (fixed ++ pending)).afterLF with
    | true =>
      have empty := (Paragraph.split_exact splitOk).2.1
      simp [saved, savedLf] at empty
      cases delta with
      | nil => simpa using visible
      | cons u us =>
        have first : u = 10 := (List.cons.inj empty).1.symm
        exact False.elim ((Paragraph.split_exact splitOk).1 (by simp [first]))
    | false =>
      have old := restore (fixed ++ pending)
      simp [saved, savedLf] at old
      rw [← List.append_assoc, ← visible_append fixed pending more, old, scan_append]
      obtain ⟨b, checked⟩ := Option.ne_none_iff_exists'.mp prior
      rw [checked, last_bit letter (by simp [more]) checked, savedLf]
      exact clear
  rw [visible_append fixed pending more, stable _ (List.prefix_refl _) visible, List.take_left,
    List.append_assoc, stable _ ⟨_, rfl⟩ after]

end Incremental.Continuation
