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

theorem trim_blank {src : Text} : ∀ u ∈ (trim src).spaces, u = 32 ∨ u = 10 := by
  intro u member
  have := List.all_eq_true.mp List.all_takeWhile u (by simpa [trim] using member)
  simpa [gap] using this

theorem trim_last {src : Text} {v : UInt16} (h : (trim src).body.getLast? = some v) : v ≠ 32 ∧ v ≠ 10 := by
  have first := List.head?_dropWhile_not gap src.reverse
  rw [trim, List.getLast?_reverse] at h
  rw [h] at first
  simpa [gap] using first

theorem trim_twice (src : Text) : trim (trim src).body = ⟨(trim src).body, []⟩ := by
  have first := List.head?_dropWhile_not gap src.reverse
  unfold trim
  dsimp only
  generalize src.reverse.dropWhile gap = xs at first
  rw [List.reverse_reverse]
  cases xs with
  | nil => rfl
  | cons v xs =>
    rw [List.head?_cons] at first
    simp [first]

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

/-- Behind the indentation every unit of the line stays. -/
theorem project_unit (width : Nat) (u : UInt16) (rest : Text) (other : u ≠ 10) :
    project width 0 (u :: rest) = (project width 0 rest).map (u :: ·) := by
  rw [project]
  cases out : project width 0 rest <;> simp [step, other, cat, out]

theorem project_lf (width need : Nat) (rest : Text) :
    project width need (10 :: rest) = (project width width rest).map (10 :: ·) := by
  rw [project]
  cases out : project width width rest <;> simp [step, cat, out]

/-- The projection only leaves units out. -/
theorem project_units {width need : Nat} {src out : Text} (h : project width need src = some out) :
    ∀ u ∈ out, u ∈ src := by
  induction src generalizing need out with
  | nil => obtain rfl : out = [] := by simpa [project] using h.symm
           simp
  | cons v rest ih =>
    rw [project] at h
    have inside : ∀ x, (step width need v).2 = some x → ∀ u ∈ x, u = v := by
      intro x eq
      unfold step at eq
      split at eq
      · rename_i lf; cases eq; simp [lf]
      · split at eq
        · cases eq; simp
        · split at eq
          · cases eq; simp
          · contradiction
    cases one : (step width need v).2 with
    | none => rw [one] at h; simp [cat] at h
    | some x =>
      cases two : project width (step width need v).1 rest with
      | none => rw [one, two] at h; simp [cat] at h
      | some y =>
        rw [one, two] at h
        obtain rfl : x ++ y = out := by simpa [cat] using h
        intro u member
        rcases List.mem_append.mp member with member | member
        · rw [inside x one u member]; simp
        · exact List.mem_cons_of_mem _ (ih two u member)

/-- A visible unit at the end stays there. -/
theorem project_last {width need : Nat} {src out : Text} {v : UInt16} (h : project width need src = some out)
    (last : src.getLast? = some v) (other : v ≠ 32) : out.getLast? = some v := by
  induction src generalizing need out with
  | nil => simp at last
  | cons w rest ih =>
    rw [project] at h
    cases one : (step width need w).2 with
    | none => rw [one] at h; simp [cat] at h
    | some x =>
      cases two : project width (step width need w).1 rest with
      | none => rw [one, two] at h; simp [cat] at h
      | some y =>
        rw [one, two] at h
        obtain rfl : x ++ y = out := by simpa [cat] using h
        by_cases more : rest = []
        · subst more
          obtain rfl : w = v := by simpa using last
          obtain rfl : y = [] := by simpa [project] using two.symm
          unfold step at one
          split at one
          · rename_i lf; cases one; simp [lf]
          · split at one
            · cases one; simp
            · contradiction
        · rw [List.getLast?_cons_of_ne_nil more] at last
          rw [List.getLast?_append, ih two last]; rfl

/-- Blank lines always have a projection. -/
theorem project_blank (width need : Nat) {src : Text} (h : ∀ u ∈ src, u = 32 ∨ u = 10) :
    ∃ out, project width need src = some out := by
  induction src generalizing need with
  | nil => exact ⟨[], rfl⟩
  | cons u rest ih =>
    obtain ⟨y, eq⟩ := ih (step width need u).1 fun v member => h v (List.mem_cons_of_mem _ member)
    rw [project, eq]
    have : ∃ x, (step width need u).2 = some x := by
      unfold step
      rcases h u (by simp) with rfl | rfl
      · split
        · exact ⟨_, rfl⟩
        · split <;> exact ⟨_, rfl⟩
      · exact ⟨_, rfl⟩
    obtain ⟨x, eq⟩ := this
    rw [eq]; exact ⟨_, rfl⟩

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

/-- The units behind the last visible one only add blanks to the text. -/
theorem project_cut {width : Nat} {src text : Text} (h : project width 0 (trim src).body = some text) :
    ∃ more, project width 0 src = some (text ++ more) ∧ ∀ u ∈ more, u ∈ (trim src).spaces := by
  obtain ⟨more, eq⟩ := project_blank width 0 (trim_blank (src := src))
  refine ⟨more, ?_, project_units eq⟩
  conv => lhs; rw [← restore src]
  rw [project_append, h, eq]; rfl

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

/-- A one-unit gap is shown at the end of the outer raw. A longer one is a
token of its own. -/
theorem snapshot_fields (prior marker src : Text) (width : Nat) (s : State)
    (ok : full width src = some s) :
    let out := snapshot prior marker s
    out.itemRaw ++ s.outer.spaces = marker ++ src ∧
    out.listRaw = prior ++ out.itemRaw ++ (if s.outer.spaces.length = 1 then s.outer.spaces else []) ∧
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
