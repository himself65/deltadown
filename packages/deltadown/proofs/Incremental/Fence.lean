import Std

/-!
# Appending to an open, unindented code fence

The caller has recognized the opening line, including its LF, and has
already normalized CR and CRLF. The language tag stays fixed. For this
restricted case the reference operation on the body removes one final LF,
unless a blank line comes before it. A full marker run ends the append path. Only an
exact closer and gap can proceed locally. Marked handles other runs. The reference
guard checks for a possible earlier label opener. Recognition of labels,
fence reclassification and the fallback lexer are outside this model.

The alphabet is UTF-16 code units. Neither well-formed Unicode nor whole
lines at chunk boundaries are required.
-/

namespace Incremental.Fence
open List

abbrev Text := List UInt16

structure State where
  raw : Text
  text : Text
  /-- The body is empty or ends with an LF. -/
  afterLF : Bool
  /-- The final LF belongs to raw only. -/
  held : Bool
  deriving Repr, DecidableEq

private def lf : UInt16 := 10

private def endsLF (xs : Text) : Bool := xs.getLast? == some lf

/-- The opening line ends with an LF, so an empty body starts a line as well. -/
private def atLine (body : Text) : Bool := body.isEmpty || endsLF body

private def holds (body : Text) : Bool := endsLF body && !atLine body.dropLast

private def trimLF (xs : Text) : Text :=
  if holds xs then xs.dropLast else xs

private def saved (held : Bool) : Text := if held then [lf] else []

/-- Whole-body specification. -/
def parseOpen (header body : Text) : State :=
  ⟨header ++ body, trimLF body, atLine body, holds body⟩

/-- The empty write in src/index.ts and the append arithmetic in src/literals.ts. -/
def write (s : State) (chunk : Text) : State :=
  if chunk = [] then s else
    let blank := if chunk.dropLast = [] then s.afterLF else endsLF chunk.dropLast
    let held := endsLF chunk && !blank
    { raw := s.raw ++ chunk
      text := s.text ++ saved s.held ++ (if held then chunk.dropLast else chunk)
      afterLF := endsLF chunk
      held := held }

private theorem restore (xs : Text) :
    trimLF xs ++ saved (holds xs) = xs := by
  unfold trimLF saved
  split
  · rename_i h
    have last : xs.getLast? = some lf := by
      simp only [holds, Bool.and_eq_true] at h
      simpa [endsLF] using h.1
    obtain ⟨ys, rfl⟩ := List.getLast?_eq_some_iff.mp last
    rw [List.dropLast_concat]
  · simp

private theorem append_end (body chunk : Text) (h : chunk ≠ []) :
    endsLF (body ++ chunk) = endsLF chunk := by
  unfold endsLF
  rw [List.getLast?_append, List.getLast?_eq_some_getLast h]
  rfl

private theorem append_line (body chunk : Text) (h : chunk ≠ []) :
    atLine (body ++ chunk) = endsLF chunk := by
  simp [atLine, append_end body chunk h, h]

private theorem append_holds (body chunk : Text) (h : chunk ≠ []) :
    holds (body ++ chunk) = (endsLF chunk &&
      !(if chunk.dropLast = [] then atLine body else endsLF chunk.dropLast)) := by
  unfold holds
  rw [append_end body chunk h, List.dropLast_append_of_ne_nil h]
  split
  · rename_i none
    rw [none, append_nil]
  · rename_i some
    rw [append_line body _ some]

/-- Appending recovers a held LF before holding back a possible new one. -/
theorem write_correct (header body chunk : Text) :
    write (parseOpen header body) chunk = parseOpen header (body ++ chunk) := by
  by_cases h : chunk = []
  · simp [h, write]
  · simp only [write, ite_eq_right h, parseOpen]
    rw [restore, List.append_assoc, append_line body chunk h, trimLF, append_holds body chunk h,
      List.dropLast_append_of_ne_nil h]
    congr 1
    split <;> split <;> rfl

variable (marker : UInt16) (width : Nat)

/-- Reference count computed from the complete body, excluding the header. -/
def trailing (body : Text) : Nat :=
  (body.reverse.takeWhile (· == marker)).length

private def advance (count : Nat) (u : UInt16) : Nat :=
  if u = marker then count + 1 else 0

/-- The streaming guard needs only the previous count and the new units. -/
def scan (count : Nat) : Text → Option Nat
  | [] => some count
  | u :: rest =>
    let next := advance marker count u
    if next < width then scan next rest else none

theorem scan_append (count : Nat) (xs ys : Text) :
    scan marker width count (xs ++ ys) =
      (scan marker width count xs).bind fun n => scan marker width n ys := by
  induction xs generalizing count with
  | nil => rfl
  | cons u rest ih =>
    simp only [cons_append, scan]
    split
    · exact ih _
    · rfl

private theorem prefix_count (n : Nat) (xs : Text) :
    replicate n marker <+: xs ↔ n ≤ (xs.takeWhile (· == marker)).length := by
  induction n generalizing xs with
  | zero => simp
  | succ n ih =>
    cases xs with
    | nil => simp
    | cons u rest =>
      by_cases h : u = marker
      · simp [h, replicate_succ, ih]
      · simp [replicate_succ, h, Ne.symm h]

private theorem at_end (body : Text) (u : UInt16)
    (clean : ¬ replicate width marker <:+: body) :
    replicate width marker <:+: (body ++ [u]) ↔
      width ≤ trailing marker (body ++ [u]) := by
  have prior : ¬ replicate width marker <:+: body.reverse := by
    simpa using (mt reverse_infix.mp clean)
  rw [← reverse_infix, reverse_replicate]
  simp [trailing, infix_cons_iff, prior, prefix_count]

/-- The guard rejects exactly when a full run occurs anywhere, including
one that began in the previous body. Success retains its exact suffix count. -/
theorem scan_correct (body chunk : Text) (clean : ¬ replicate width marker <:+: body) :
    scan marker width (trailing marker body) chunk =
      if replicate width marker <:+: (body ++ chunk) then none
      else some (trailing marker (body ++ chunk)) := by
  induction chunk generalizing body with
  | nil => simp [scan, clean]
  | cons u rest ih =>
    have next : advance marker (trailing marker body) u = trailing marker (body ++ [u]) := by
      by_cases h : u = marker <;> simp [advance, trailing, h]
    have join : body ++ (u :: rest) = (body ++ [u]) ++ rest := by simp
    simp only [scan, next, join]
    split
    · rename_i small
      exact ih _ (mt (at_end marker width body u clean).mp (Nat.not_le.mpr small))
    · rename_i large
      have found := (at_end marker width body u clean).mpr (Nat.le_of_not_lt large)
      rw [ite_eq_left (infix_append_of_infix_left found)]

private theorem suffix_window (count : Nat) (chunk : Text) (short : count < width) :
    replicate width marker <:+: (replicate count marker ++ chunk) ↔
    replicate width marker <:+: chunk ∨ replicate (width - count) marker <+: chunk := by
  induction count with
  | zero => simp [or_iff_left_of_imp IsPrefix.isInfix]
  | succ n ih =>
    have across : replicate width marker <+: (replicate (n+1) marker ++ chunk) ↔
        replicate (width - (n+1)) marker <+: chunk := by
      have split : replicate (n+1) marker ++ replicate (width - (n+1)) marker =
          replicate width marker := by
        rw [replicate_append_replicate, Nat.add_sub_of_le (Nat.le_of_lt short)]
      rw [← split, prefix_append_right_inj]
    have shorter : replicate (width - (n+1)) marker <+: replicate (width - n) marker := by
      refine ⟨[marker], ?_⟩
      rw [← replicate_succ', show width - (n+1) + 1 = width - n by omega]
    rw [replicate_succ, cons_append] at across ⊢
    rw [infix_cons_iff, across, ih (by omega)]
    exact ⟨fun h => h.elim Or.inr (Or.imp_right shorter.trans),
      fun h => h.elim (fun found => Or.inr (Or.inl found)) Or.inl⟩

private theorem trailing_append (body chunk : Text) :
    trailing marker (body ++ chunk) =
      if trailing marker chunk = chunk.length then trailing marker body + chunk.length
      else trailing marker chunk := by
  simp only [trailing, reverse_append, takeWhile_append, length_reverse]
  split <;> rename_i h <;> simp [h, Nat.add_comm]

/-- The two substring tests and the all-marker count update in literals.ts.
No assumption is made about runs earlier in the reclassified body. A zero
count makes the prefix test redundant because it then implies the first test. -/
theorem scan_guard (count : Nat) (chunk : Text) (short : count < width) :
    scan marker width count chunk =
      if replicate width marker <:+: chunk ∨ replicate (width - count) marker <+: chunk
      then none
      else some (if trailing marker chunk = chunk.length then count + chunk.length
        else trailing marker chunk) := by
  have clean : ¬ replicate width marker <:+: replicate count marker := by
    intro found
    have bound := found.length_le
    simp only [length_replicate] at bound
    omega
  have same : trailing marker (replicate count marker) = count := by
    simp [trailing]
  simpa only [same, trailing_append, suffix_window marker width count chunk short] using
    scan_correct marker width (replicate count marker) chunk clean

structure Guarded where
  token : State
  count : Nat

def whole (header body : Text) : Guarded :=
  ⟨parseOpen header body, trailing marker body⟩

def guardedWrite (s : Guarded) (chunk : Text) : Option Guarded :=
  (scan marker width s.count chunk).map fun n => ⟨write s.token chunk, n⟩

def run (s : Guarded) : List Text → Option Guarded
  | [] => some s
  | chunk :: rest =>
    (guardedWrite marker width s chunk).bind fun next => run next rest

private theorem run_scan (header body : Text) (count : Nat) (chunks : List Text) :
    run marker width ⟨parseOpen header body, count⟩ chunks =
      (scan marker width count chunks.flatten).map fun n =>
        ⟨parseOpen header (body ++ chunks.flatten), n⟩ := by
  induction chunks generalizing body count with
  | nil => simp [run, scan]
  | cons chunk rest ih =>
    simp only [run, guardedWrite, write_correct, flatten_cons, scan_append, ← append_assoc]
    cases scan marker width count chunk with
    | none => rfl
    | some n => exact ih _ n

/-- A reclassified body can contain a full run that Marked treated as literal
code. Only a fresh occurrence wholly inside or straddling the delta matters. -/
theorem run_resumed (header body : Text) (chunks : List Text)
    (short : trailing marker body < width) :
    run marker width (whole marker header body) chunks =
      if replicate width marker <:+: chunks.flatten ∨
         replicate (width - trailing marker body) marker <+: chunks.flatten then none
      else some (whole marker header (body ++ chunks.flatten)) := by
  rw [whole, run_scan, scan_guard marker width _ _ short, whole, trailing_append]
  split <;> rfl

/-- From an already verified open body, every chunking agrees with searching
the entire result and then projecting raw, displayed text, LF and run count. -/
theorem run_correct (header body : Text) (chunks : List Text)
    (clean : ¬ replicate width marker <:+: body) :
    run marker width (whole marker header body) chunks =
      if replicate width marker <:+: (body ++ chunks.flatten) then none
      else some (whole marker header (body ++ chunks.flatten)) := by
  rw [whole, run_scan, scan_correct marker width _ _ clean]
  split <;> rfl

/-- A stream with no complete run at all is safe at every prefix. -/
theorem prefix_correct (header body : Text) (chunks : List Text)
    (safe : ¬ replicate width marker <:+: (body ++ chunks.flatten)) (n : Nat) :
    ¬ replicate width marker <:+: (body ++ (chunks.take n).flatten) ∧
    run marker width (whole marker header body) (chunks.take n) =
      some (whole marker header (body ++ (chunks.take n).flatten)) := by
  have clean : ¬ replicate width marker <:+: body :=
    fun h => safe (infix_append_of_infix_left h)
  have prefixSafe : ¬ replicate width marker <:+: (body ++ (chunks.take n).flatten) := by
    intro found
    apply safe
    rw [← take_append_drop n chunks, flatten_append, ← append_assoc]
    exact infix_append_of_infix_left found
  exact ⟨prefixSafe, (run_correct marker width header body _ clean).trans (ite_eq_right prefixSafe)⟩

/-- A normalized opener at a known block start. The caller splits the
maximal marker run and the first LF. Marked trims the language tag
separately. With no escape its value is independent of the body. -/
def directOpen (info body : Text) : Option Guarded :=
  if (marker = 96 ∨ marker = 126) ∧ 3 ≤ width ∧ info.head? ≠ some marker ∧
      10 ∉ info ∧ 96 ∉ info ∧ 92 ∉ info ∧ ¬ replicate width marker <:+: body then
    some (whole marker (replicate width marker ++ info ++ [lf]) body)
  else none

/-- Building the token directly gives the same raw, visible text, LF
and run count as starting at the opener and streaming the body. -/
theorem direct_open_correct (info body : Text) (s : Guarded)
    (accepted : directOpen marker width info body = some s) :
    run marker width (whole marker (replicate width marker ++ info ++ [lf]) []) [body] =
      some s := by
  unfold directOpen at accepted
  split at accepted
  · rename_i ok
    obtain ⟨_, boundWidth, _, _, _, _, clearBody⟩ := ok
    have clean : ¬ replicate width marker <:+: [] := by
      intro h
      have bound := h.length_le
      simp only [length_replicate, length_nil] at bound
      omega
    rw [run_correct marker width _ _ _ clean]
    simpa [clearBody] using accepted
  · contradiction

structure Closed where
  raw : Text
  text : Text
  rest : Text

private def lineStart (s : State) (delta : Text) : Bool :=
  if delta = [] then s.afterLF else endsLF delta

/-- At offset zero the opener LF counts even when the body is empty. -/
theorem line_start_correct (header body delta : Text) (openingLF : endsLF header) :
    lineStart (parseOpen header body) delta = endsLF (header ++ body ++ delta) := by
  by_cases empty : delta = []
  · subst delta
    by_cases nilBody : body = []
    · simpa [lineStart, parseOpen, nilBody, atLine] using openingLF
    simp [lineStart, parseOpen, append_end header body nilBody, atLine, nilBody]
  · rw [append_end (header ++ body) delta empty]
    simp [lineStart, empty]

/-- The caller locates a candidate delimiter at offset i. Check the
pieces on both sides. The state is already known to be open, with no
pending reference recovery. Only the first full run can be accepted. -/
def exactClose (space : UInt16 → Bool) (s : Guarded) (chunk : Text) (i : Nat) :
    Option Closed :=
  let delta := chunk.take i
  let ending := chunk.drop i
  let delim := replicate width marker
  if (s.count = 0 ∨ chunk.head? ≠ some marker) ∧ ¬ delim <:+: delta ∧
      lineStart s.token delta ∧ ending.take width = delim then
    match ending.drop width with
    | 10 :: 10 :: u :: rest =>
      if space u then none
      else
        some ⟨s.token.raw ++ delta ++ delim, (write s.token delta).text, u :: rest⟩
    | _ => none
  else none

private theorem of_guard {p : Prop} [Decidable p] {o : Option Closed} {out : Closed}
    (h : (if p then o else none) = some out) : p ∧ o = some out := by
  split at h
  · exact ⟨by assumption, h⟩
  · contradiction

/-- A short saved run can only extend if the new chunk begins with a marker.
Consequently the original guard accepts the entire pre-closer delta. -/
private theorem preclose_safe (chunk : Text) (i count : Nat) (short : count < width)
    (apart : count = 0 ∨ chunk.head? ≠ some marker)
    (clean : ¬ replicate width marker <:+: chunk.take i) :
    ∃ n, scan marker width count (chunk.take i) = some n := by
  have across : ¬ replicate (width - count) marker <+: chunk.take i := by
    intro found
    rcases apart with rfl | first
    · exact clean (by simpa using found.isInfix)
    have part : chunk.take i <+: chunk := ⟨chunk.drop i, take_append_drop i chunk⟩
    obtain ⟨rest, eq⟩ := found.trans part
    apply first
    rw [← eq]
    cases diff : width - count with
    | zero => omega
    | succ n => simp [replicate_succ]
  rw [scan_guard marker width count _ short, ite_eq_right (not_or.mpr ⟨clean, across⟩)]
  exact ⟨_, rfl⟩

/-- Every accepted close yields the same code text as reading the whole
body once. The returned code, two-unit separator and independent suffix
partition the original input, even for a close at offset zero. -/
theorem exact_close_correct (space : UInt16 → Bool) (header body chunk : Text)
    (i : Nat) (out : Closed) (openingLF : endsLF header) (short : trailing marker body < width)
    (accepted : exactClose marker width space (whole marker header body) chunk i = some out) :
    endsLF (header ++ body ++ chunk.take i) ∧
    (∃ n, scan marker width (trailing marker body) (chunk.take i) = some n) ∧
    out.raw = header ++ (body ++ chunk.take i) ++ replicate width marker ∧
    out.text = trimLF (body ++ chunk.take i) ∧
    out.raw ++ [lf, lf] ++ out.rest = header ++ body ++ chunk ∧
    ∃ u tail, out.rest = u :: tail ∧ space u = false := by
  unfold exactClose at accepted
  dsimp only [whole, parseOpen] at accepted
  obtain ⟨⟨apart, clean, start, matched⟩, accepted⟩ := of_guard accepted
  refine ⟨(line_start_correct header body (chunk.take i) openingLF).symm.trans start,
    preclose_safe marker width chunk i _ short apart clean, ?_⟩
  split at accepted
  · rename_i u tail ending
    split at accepted
    · contradiction
    · rename_i notSpace
      cases Option.some.inj accepted
      refine ⟨by simp, ?_, ?_, u, tail, rfl, Bool.eq_false_iff.mpr notSpace⟩
      · change (write (parseOpen header body) (chunk.take i)).text = _
        rw [write_correct]
        rfl
      · have parts := take_append_drop width (chunk.drop i)
        rw [matched, ending] at parts
        simp only [append_assoc, lf, cons_append, nil_append]
        rw [parts, take_append_drop]
  · contradiction

/-- First zero-based '[' offset in normalized UTF-16. None represents infinity. -/
def firstBracket (source : Text) : Option Nat := source.idxOf? 91

def trackBracket (known : Option Nat) (offset : Nat) (chunk : Text) : Option Nat :=
  match known with
  | some i => some i
  | none => (firstBracket chunk).map (· + offset)

theorem bracket_append (source chunk : Text) :
    trackBracket (firstBracket source) source.length chunk = firstBracket (source ++ chunk) := by
  unfold trackBracket firstBracket idxOf?
  rw [findIdx?_append]
  cases source.findIdx? (· == 91) <;> rfl

/-- The continuation check is applied only after a successful fence update. -/
def clearBefore (start : Nat) (first : Option Nat) : Prop :=
  match first with
  | none => True
  | some i => start ≤ i

/-- No possible reference label can begin before the opening line. Whether
Marked treats the rest as opaque code remains a runtime premise. -/
theorem bracket_guard (before fence : Text) :
    clearBefore before.length (firstBracket (before ++ fence)) ↔ 91 ∉ before := by
  rw [← bracket_append, ← idxOf?_eq_none_iff]
  change clearBefore before.length _ ↔ firstBracket before = none
  cases hit : firstBracket before with
  | none =>
    cases found : firstBracket fence <;> simp [trackBracket, clearBefore, found]
  | some i =>
    obtain ⟨lt, _, _⟩ := idxOf?_eq_some_iff.mp hit
    simp [trackBracket, clearBefore, Nat.not_le.mpr lt]

theorem no_label_start (before fence : Text)
    (safe : clearBefore before.length (firstBracket (before ++ fence))) :
    ∀ i, i < before.length → (before ++ fence)[i]? ≠ some 91 := by
  intro i lt hit
  rw [getElem?_append_left lt] at hit
  exact (bracket_guard before fence).mp safe (mem_iff_getElem?.mpr ⟨i, hit⟩)

/-- Source length after this write minus the new chunk and previous open token
recovers the start of the fence in normalized units. -/
theorem continued_guard (before tail chunk : Text) :
    clearBefore ((before ++ tail ++ chunk).length - chunk.length - tail.length)
      (trackBracket (firstBracket (before ++ tail)) (before ++ tail).length chunk) ↔
      91 ∉ before := by
  rw [bracket_append, length_append, Nat.add_sub_cancel, length_append, Nat.add_sub_cancel,
    append_assoc, bracket_guard]

/-- Overapproximate a reference label that could continue across the fence.
Any '[' can start one. A backslash quotes the next unit, including a bracket.
The boolean records a final backslash still waiting for that unit. -/
inductive OpenLabel : Text → Bool → Prop where
  | start (pre : Text) : OpenLabel (pre ++ [91]) false
  | literal {xs : Text} {u : UInt16} : OpenLabel xs false → u ≠ 91 → u ≠ 93 →
      OpenLabel (xs ++ [u]) (u == 92)
  | escaped {xs : Text} (u : UInt16) : OpenLabel xs true → OpenLabel (xs ++ [u]) false

private theorem previous_unit {xs : Text} {u : UInt16} {pending : Bool}
    (label : OpenLabel (xs ++ [u]) pending) (later : u ≠ 91) :
    ∃ prior, OpenLabel xs prior ∧ (u = 93 → prior = true) := by
  generalize eq : xs ++ [u] = input at label
  cases label with
  | start => exact (later (append_singleton_inj.mp eq).2).elim
  | literal openBefore _ notClose =>
    obtain ⟨rfl, rfl⟩ := append_singleton_inj.mp eq
    exact ⟨false, openBefore, fun h => (notClose h).elim⟩
  | escaped _ openBefore =>
    obtain ⟨rfl, rfl⟩ := append_singleton_inj.mp eq
    exact ⟨true, openBefore, fun _ => rfl⟩

private theorem pending_slash {xs : Text} (label : OpenLabel xs true) :
    xs.getLast? = some 92 := by
  generalize eq : true = pending at label
  cases label with
  | start | escaped => contradiction
  | literal => simp_all

/-- An unambiguously unescaped ']' followed by no '[' through the opening
line rules out any label crossing the boundary. Earlier unfinished definition
titles and recognition of the continuing fence are independent runtime checks. -/
theorem closed_label_guard (pre suffix : Text) (a : UInt16) (plain : a ≠ 92)
    (clean : 91 ∉ suffix) (pending : Bool) :
    ¬ OpenLabel (pre ++ [a, 93] ++ suffix) pending := by
  have closed : ∀ flag, ¬ OpenLabel (pre ++ [a, 93]) flag := by
    intro flag label
    rw [show pre ++ [a, 93] = (pre ++ [a]) ++ [93] by simp] at label
    obtain ⟨prior, prev, escaped⟩ := previous_unit label (by decide)
    rw [escaped rfl] at prev
    exact plain (by simpa using pending_slash prev)
  generalize pre ++ [a, 93] = before at closed ⊢
  induction suffix generalizing before pending with
  | nil => simpa using closed pending
  | cons u rest ih =>
    simp only [mem_cons, not_or] at clean
    rw [show before ++ (u :: rest) = (before ++ [u]) ++ rest by simp]
    apply ih clean.2
    intro flag label
    obtain ⟨prior, prev, _⟩ := previous_unit label (Ne.symm clean.1)
    exact closed prior prev

end Incremental.Fence
