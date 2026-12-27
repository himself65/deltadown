import Incremental.List
import Incremental.Fence

/-!
# A multiline body in the last ordinary list item

The fixed marker, sibling prefix and list mode are supplied by the caller.
The first line has content. Newlines have been normalized and whitespace
is restricted to spaces and LF. The caller excludes task, link and anchor
effects. A possible closer or a changed block boundary requires a separate
grammar decision. This model proves the source projection and the two
child updates under their respective continuation assumptions.
-/
namespace Incremental.ItemBody

open ListTail (Text)

private def gap (u : UInt16) : Bool := u == 32 || u == 10

def trim (src : Text) : ListTail.State :=
  ⟨(src.reverse.dropWhile gap).reverse, (src.reverse.takeWhile gap).reverse⟩

theorem restore (src : Text) : (trim src).body ++ (trim src).spaces = src := by
  simp only [trim, ← List.reverse_append, List.takeWhile_append_dropWhile, List.reverse_reverse]

private theorem retrim (src chunk : Text) :
    let more := trim ((trim src).spaces ++ chunk)
    trim (src ++ chunk) = ⟨(trim src).body ++ more.body, more.spaces⟩ := by
  have twice (xs : Text) : (xs.takeWhile gap).takeWhile gap = xs.takeWhile gap := by
    induction xs with
    | nil => rfl
    | cons x xs ih => by_cases h : gap x <;> simp [h, ih]
  have tail : (trim (src ++ chunk)).spaces = (trim ((trim src).spaces ++ chunk)).spaces := by
    simp only [trim, List.reverse_append, List.reverse_reverse, List.takeWhile_append, twice]
  refine ListTail.State.ext ?_ tail
  apply List.append_cancel_right (bs := (trim (src ++ chunk)).spaces)
  rw [restore, tail, List.append_assoc, restore, ← List.append_assoc, restore]

private def cat : Option Text → Option Text → Option Text
  | some x, some y => some (x ++ y)
  | _, _ => none

private theorem assoc (a b c : Option Text) : cat a (cat b c) = cat (cat a b) c := by
  cases a <;> cases b <;> cases c <;> simp [cat]

-- An LF always survives, even if the blank line has too few spaces.
-- A nonblank unit before the required indentation forces a fresh lex.
private def step (width need : Nat) (u : UInt16) : Nat × Option Text :=
  if u = 10 then (width, some [10])
  else if need = 0 then (0, some [u])
  else if u = 32 then (need - 1, some [])
  else (0, none)

def project (width need : Nat) : Text → Option Text
  | [] => some []
  | u :: rest => cat (step width need u).2 (project width (step width need u).1 rest)

/-- Strip at most the requested indentation. Surplus spaces are content. -/
theorem strip_indent (width need k : Nat) (rest : Text) (ok : k ≤ need) :
    project width need (List.replicate k 32 ++ rest) = project width (need - k) rest := by
  induction k generalizing need with
  | zero => simp
  | succ k ih =>
    cases need with
    | zero => omega
    | succ n =>
      rw [List.replicate_succ, List.cons_append, project]
      have next := ih n (by omega)
      simp [step, next]
      cases project width (n - k) rest <;> simp [cat]

/-- A short blank line resets the indent. A short nonblank one rejects. -/
theorem short_line (width k : Nat) (rest : Text) (short : k < width)
    (u : UInt16) (nonspace : u ≠ 32) :
    project width width (List.replicate k 32 ++ u :: rest) =
      if u = 10 then (project width width rest).map (10 :: ·) else none := by
  rw [strip_indent _ _ _ _ (by omega), project]
  have need : width - k ≠ 0 := by omega
  by_cases lf : u = 10
  · cases out : project width width rest <;> simp [step, lf, cat, out]
  · simp [step, nonspace, need, lf, cat]

/-- At a visible boundary there is no partially consumed indentation. -/
private theorem resume (width need : Nat) (xs ys : Text) (u : UInt16) (h : gap u = false) :
    project width need (xs ++ [u] ++ ys) =
      cat (project width need (xs ++ [u])) (project width 0 ys) := by
  induction xs generalizing need with
  | nil =>
    simp [gap] at h
    cases need <;> cases out : project width 0 ys <;> simp [project, step, cat, h, out]
  | cons x xs ih => simp only [List.cons_append, project, ih, assoc]

theorem project_append (width : Nat) (src delta : Text) :
    project width 0 ((trim src).body ++ delta) =
      cat (project width 0 (trim src).body) (project width 0 delta) := by
  unfold trim
  dsimp only
  generalize src.reverse = xs
  induction xs with
  | nil => cases out : project width 0 delta <;> simp [project, cat, out]
  | cons u xs ih =>
    rw [List.dropWhile_cons]
    split
    · exact ih
    · rename_i h
      rw [List.reverse_cons]
      exact resume width 0 xs.reverse delta u (by simpa using h)

structure State where
  outer : ListTail.State
  text : Text

def full (width : Nat) (src : Text) : Option State :=
  (project width 0 (trim src).body).map fun text => ⟨trim src, text⟩

def write (width : Nat) (s : State) (chunk : Text) : Option State :=
  let more := trim (s.outer.spaces ++ chunk)
  (project width 0 more.body).map fun delta =>
    ⟨⟨s.outer.body ++ more.body, more.spaces⟩, s.text ++ delta⟩

/-- A failed indentation guard agrees with rejection on the complete input. -/
theorem write_correct (width : Nat) (src chunk : Text) :
    (full width src).bind (fun s => write width s chunk) = full width (src ++ chunk) := by
  unfold full
  rw [retrim]
  dsimp only
  rw [project_append]
  cases project width 0 (trim src).body <;>
    cases h : project width 0 (trim ((trim src).spaces ++ chunk)).body <;> simp [write, cat, h]

theorem every_prefix (width : Nat) (src : Text) (chunks : List Text) (n : Nat) :
    (chunks.take n).foldl (fun s chunk => s.bind (fun st => write width st chunk))
        (full width src) = full width (src ++ (chunks.take n).flatten) := by
  induction chunks generalizing src n with
  | nil => simp
  | cons chunk more ih =>
    cases n with
    | zero => simp
    | succ n =>
      rw [List.take_succ_cons, List.foldl_cons, write_correct, ih]
      simp

structure Snapshot where
  listRaw : Text
  itemRaw : Text
  itemText : Text
  spacer : Option Text

def snapshot (prior marker : Text) (s : State) : Snapshot :=
  let (shown, spacer) := ListTail.visible s.outer
  ⟨prior ++ marker ++ shown, marker ++ s.outer.body, s.text, spacer⟩

/-- A one-unit gap is shown as a synthetic outer LF, even if it was a
space. The unmodified gap, never the synthetic LF, restores the source. -/
theorem snapshot_fields (prior marker src : Text) (width : Nat) (s : State)
    (ok : full width src = some s) :
    let out := snapshot prior marker s
    out.itemRaw ++ s.outer.spaces = marker ++ src ∧
    out.listRaw = prior ++ out.itemRaw ++ (if s.outer.spaces.length = 1 then [10] else []) ∧
    out.spacer = (if s.outer.spaces.length > 1 then some s.outer.spaces else none) := by
  obtain ⟨text, _, rfl⟩ := Option.map_eq_some_iff.mp ok
  refine ⟨by simp [snapshot, List.append_assoc, restore], ?_⟩
  rcases h : (trim src).spaces with _ | ⟨a, _ | ⟨b, xs⟩⟩ <;>
    simp [snapshot, ListTail.visible, h, List.append_assoc]

variable {width : Nat} {old next : State} {chunk : Text}

def delta (old next : State) : Text := next.text.drop old.text.length

theorem visible_delta (ok : write width old chunk = some next) :
    project width 0 (trim (old.outer.spaces ++ chunk)).body = some (delta old next) ∧
    next.text = old.text ++ delta old next := by
  obtain ⟨more, projected, rfl⟩ := Option.map_eq_some_iff.mp ok
  simp [delta, projected]

/-- The existing fence model runs only on the visible projected suffix. -/
theorem fence_correct (ok : write width old chunk = some next)
    (fixed header body : Text) (partition : old.text = fixed ++ header ++ body) :
    let child := Fence.write (Fence.parseOpen header body) (delta old next)
    fixed ++ child.raw = next.text ∧
      child = Fence.parseOpen header (body ++ delta old next) := by
  dsimp only
  rw [Fence.write_correct, (visible_delta ok).2, partition]
  simp [Fence.parseOpen, List.append_assoc]

/-- For a loose list the caller verifies a stable block prefix. Read the
last paragraph with top=false and apply the loose promotion afterwards.
The proof does not require the suffix to stay a single paragraph. -/
theorem suffix_correct {α : Type} (ok : write width old chunk = some next)
    (parse inner : Text → List α) (promote : α → α) (fixed : List α) (before tail : Text)
    (partition : old.text = before ++ tail)
    (stable : ∀ t, t = tail ∨ t = tail ++ delta old next →
      parse (before ++ t) = fixed ++ (inner t).map promote) :
    (parse old.text).take fixed.length ++ (inner (tail ++ delta old next)).map promote =
      parse next.text := by
  rw [(visible_delta ok).2, partition, stable tail (.inl rfl), List.append_assoc before,
    stable _ (.inr rfl)]
  simp

end Incremental.ItemBody
