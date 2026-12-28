import Std

/-!
# Type-6 and type-7 HTML blocks ending at a blank line

Input is normalized. The caller has already recognized a stock type-6
block with a confirmed opener followed by space, tab, '>' or '/>'.
Bare names and names followed by LF cannot enter this path. In the
latter case Marked consumes that LF as part of the opener. The caller
checks matching raw, text and source, and rules out reference recovery.
For type 7 we require the complete tag and a terminated physical line.
The type-7 lookahead does not consume the LF.

The grammar premise is that the first LF, horizontal whitespace and
second LF stop this block. A detected gap returns the whole decision
to Marked. On accepted updates even the trailing-blank-line trimming
step leaves the payload unchanged.
-/
namespace Incremental.HtmlGap
open List

abbrev Text := List UInt16
def horizontal (u : UInt16) : Bool := u == 32 || u == 9

/-- The pending bit stands for an LF followed solely by spaces and tabs. -/
def Pending (src : Text) : Prop :=
  ∃ before pad : Text, src = before ++ [10] ++ pad ∧ pad.all horizontal = true

def Gap (src : Text) : Prop :=
  ∃ before rest : Text, src = before ++ 10 :: rest ∧ Pending before

def pending (src : Text) : Bool :=
  (src.reverse.dropWhile horizontal).head? == some 10

theorem pending_correct (src : Text) : pending src = true ↔ Pending src := by
  simp only [pending, beq_iff_eq, List.head?_eq_some_iff]
  constructor
  · rintro ⟨rest, eq⟩
    have parts := List.takeWhile_append_dropWhile (l := src.reverse) (p := horizontal)
    rw [eq] at parts
    refine ⟨rest.reverse, (src.reverse.takeWhile horizontal).reverse, ?_, ?_⟩
    · simpa [List.append_assoc] using congrArg List.reverse parts.symm
    · simp [List.all_takeWhile]
  · rintro ⟨before, pad, rfl, ok⟩
    have clean : ∀ u ∈ pad.reverse, horizontal u = true := by
      simpa using List.all_eq_true.mp ok
    rw [List.reverse_append, List.dropWhile_append_of_pos clean]
    exact ⟨before.reverse, by simp [horizontal]⟩

def scan : Bool → Text → Option Bool
  | flag, [] => some flag
  | flag, u :: rest =>
    if flag && u == 10 then none
    else scan (u == 10 || (flag && horizontal u)) rest

theorem scan_append (flag : Bool) (xs ys : Text) :
    scan flag (xs ++ ys) = (scan flag xs).bind (fun b => scan b ys) := by
  induction xs generalizing flag with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.cons_append, scan]
    split
    · rfl
    · exact ih _

private theorem consume_pad (pad : Text) (all : pad.all horizontal = true) :
    scan true pad = some true := by
  induction pad with
  | nil => rfl
  | cons u us ih =>
    obtain ⟨unit, tail⟩ := Bool.and_eq_true_iff.mp all
    simp [horizontal] at unit
    rcases unit with rfl | rfl <;> simpa [scan, horizontal] using ih tail

private theorem pending_final (src : Text) (b : Bool) (ok : scan false src = some b)
    (ends : Pending src) : b = true := by
  obtain ⟨before, pad, rfl, all⟩ := ends
  rw [scan_append, scan_append] at ok
  cases h : scan false before with
  | none => simp [h] at ok
  | some flag => cases flag <;> simp [h, scan, consume_pad pad all] at ok <;> exact ok

private theorem interrupted (src : Text) (gap : Gap src) : scan false src = none := by
  obtain ⟨before, rest, rfl, ends⟩ := gap
  rw [scan_append]
  cases eq : scan false before with
  | none => rfl
  | some b => rw [pending_final before b eq ends]; rfl

private theorem sound (old delta : Text) (flag : Bool) (prior : flag = true → Pending old) :
    match scan flag delta with
    | none => Gap (old ++ delta)
    | some b => b = true → Pending (old ++ delta) := by
  induction delta generalizing old flag with
  | nil => simpa [scan]
  | cons u rest ih =>
    rw [scan]
    by_cases h : (flag && u == 10) = true
    · rw [ite_eq_left h]
      simp only [Bool.and_eq_true, beq_iff_eq] at h
      exact ⟨old, rest, by rw [h.2], prior h.1⟩
    · rw [ite_eq_right h, show old ++ u :: rest = (old ++ [u]) ++ rest by simp]
      apply ih
      simp only [Bool.or_eq_true, Bool.and_eq_true, beq_iff_eq]
      rintro (rfl | ⟨active, white⟩)
      · exact ⟨old, [], by simp, rfl⟩
      · obtain ⟨before, pad, rfl, all⟩ := prior active
        exact ⟨before, pad ++ [u], by simp, by simp [all, white]⟩

theorem scan_correct (src : Text) :
    (scan false src = none ↔ Gap src) ∧
    (∀ b, scan false src = some b → b = pending src) := by
  have valid := sound [] src false (by simp)
  simp only [List.nil_append] at valid
  constructor
  · exact ⟨fun fail => by rw [fail] at valid; exact valid, interrupted src⟩
  · intro b ok
    rw [ok] at valid
    exact Bool.eq_iff_iff.mpr (by rw [pending_correct]; exact ⟨valid, pending_final src b ok⟩)

private def blank (line : Text) := line.all horizontal

/-- Marked keeps zero or one final blank line. Starting from two, it
removes every trailing blank line and their separating newlines. -/
def trim (src : Text) : Text :=
  let rows := (src.splitOn 10).reverse
  if (rows.takeWhile blank).length ≤ 1 then src
  else [10].intercalate (rows.dropWhile blank).reverse

private theorem last_two (line a b : Text) (rows : List Text) :
    [10].intercalate ((line :: rows) ++ [a, b]) =
    [10].intercalate (line :: rows) ++ [10] ++ a ++ [10] ++ b := by
  induction rows generalizing line with
  | nil => simp [List.intercalate_cons_cons]
  | cons head rest ih =>
    rw [List.cons_append, List.cons_append, List.intercalate_cons_cons,
      List.intercalate_cons_cons (l := line) (l' := head) (zs := rest)]
    simp [List.append_assoc] at ih ⊢
    exact ih head

private theorem no_angle (line : Text) (ok : blank line = true) : 60 ∉ line := by
  intro mem
  have := List.all_eq_true.mp ok 60 mem
  contradiction

theorem trim_safe (src : Text) (tag : 60 ∈ src) (clean : ¬ Gap src) : trim src = src := by
  unfold trim
  dsimp only
  apply ite_eq_left
  let rows := (src.splitOn 10).reverse
  have eq : src = [10].intercalate rows.reverse := by simp [rows]
  change (rows.takeWhile blank).length ≤ 1
  match rows with
  | [] => simp
  | [last] => by_cases h : blank last <;> simp [h]
  | last :: prev :: rest =>
    by_cases a : blank last
    · by_cases b : blank prev
      · exfalso
        rw [List.reverse_cons, List.reverse_cons, List.append_assoc] at eq
        cases h : rest.reverse with
        | nil =>
          rw [eq, h] at tag
          simp [List.intercalate_cons_cons, no_angle last a, no_angle prev b] at tag
        | cons head tail =>
          rw [h] at eq
          change src = [10].intercalate ((head :: tail) ++ [prev, last]) at eq
          rw [last_two] at eq
          apply clean
          exact ⟨_, last, by simpa [List.append_assoc] using eq,
            [10].intercalate (head :: tail), prev, rfl, b⟩
      · simp [a, b]
    · simp [a]

/-- To test the next chunk, prepend one LF precisely when pending.
The number of trailing spaces and tabs is immaterial. -/
def window (flag : Bool) (chunk : Text) : Text :=
  if flag then 10 :: chunk else chunk

theorem window_correct (flag : Bool) (chunk : Text) :
    scan false (window flag chunk) = scan flag chunk := by
  cases flag <;> rfl

structure State where
  raw : Text
  text : Text
  pendingLF : Bool
  deriving DecidableEq

def full (src : Text) : Option State :=
  (scan false src).map fun bit => ⟨trim src, trim src, bit⟩

/-- None means that the caller must delegate. This model follows the
same open block only until the first such transition. -/
def write (prior : Option State) (chunk : Text) : Option State :=
  prior.bind fun state =>
    let probe := window state.pendingLF chunk
    (scan false probe).map fun _ => ⟨state.raw ++ chunk, state.text ++ chunk, pending probe⟩

theorem write_correct (src chunk : Text) (tag : 60 ∈ src) :
    write (full src) chunk = full (src ++ chunk) := by
  have more : 60 ∈ src ++ chunk := List.mem_append_left _ tag
  unfold full write
  rw [scan_append]
  cases prior : scan false src with
  | none => rfl
  | some flag =>
    have clean : ¬ Gap src := fun gap => by rw [interrupted src gap] at prior; contradiction
    rw [trim_safe src tag clean]
    simp only [Option.map_some, Option.bind_some, window_correct]
    cases next : scan flag chunk with
    | none => rfl
    | some b =>
      have all : scan false (src ++ chunk) = some b := by rw [scan_append, prior]; exact next
      have cleanAll : ¬ Gap (src ++ chunk) :=
        fun gap => by rw [interrupted _ gap] at all; contradiction
      have bit := (scan_correct (window flag chunk)).2 b (by rw [window_correct, next])
      rw [trim_safe _ more cleanAll, ← bit]
      rfl

/-- The local state exists exactly while no blank line has ended the block. -/
theorem full_open (src : Text) (tag : 60 ∈ src) (state : State) :
    full src = some state ↔ ¬ Gap src ∧ state = ⟨src, src, pending src⟩ := by
  have spec := scan_correct src
  unfold full
  cases found : scan false src with
  | none => simp [spec.1.mp found]
  | some bit =>
    have clean : ¬ Gap src := fun gap => by simp [spec.1.mpr gap] at found
    simp [clean, trim_safe src tag clean, spec.2 bit found, eq_comm]

private theorem run_correct (src : Text) (chunks : List Text) (tag : 60 ∈ src) :
    chunks.foldl write (full src) = full (src ++ chunks.flatten) := by
  induction chunks generalizing src with
  | nil => simp
  | cons chunk rest ih =>
    rw [List.foldl_cons, write_correct _ _ tag, ih _ (List.mem_append_left _ tag)]
    simp

theorem every_prefix (src : Text) (chunks : List Text) (n : Nat) (tag : 60 ∈ src) :
    (chunks.take n).foldl write (full src) = full (src ++ (chunks.take n).flatten) :=
  run_correct src _ tag

/-- A type-7 tag can lose block status while the first line is open.
Once a physical LF follows the tag, a later append cannot change any
decision made on that line, including the whitespace after the tag.
The stock grammar must independently have recognized a complete tag
whose closing angle bracket lies before this LF. -/
theorem first_line_fixed (line rest chunk : Text) (noLF : 10 ∉ line) :
    ((line ++ 10 :: rest) ++ chunk).takeWhile (· != 10) = line := by
  induction line with
  | nil => rfl
  | cons u tail ih =>
    simp only [List.mem_cons, not_or] at noLF
    simpa [Ne.symm noLF.1] using ih noLF.2
end Incremental.HtmlGap
