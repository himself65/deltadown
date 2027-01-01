import Incremental.Marked.AloneHtml

/-!
# An HTML block that ends at a blank line

`HtmlOpener.opener` says with splits how such a block starts. The model looks for the same
tags from left to right. Here the first implies the second.
-/
namespace Incremental.Marked
open List

theorem of_takeWhile {p : UInt16 → Bool} {s : Text} {u : UInt16} (member : u ∈ s.takeWhile p) : p u = true :=
  all_eq_true.mp all_takeWhile u member

/-! ## No blank line -/

theorem gap_of_count {r s : Text} (all : ∀ u ∈ r, blankUnit u = true) (two : 2 ≤ r.count 10) (sub : r <:+: s) :
    HtmlGap.Gap s := by
  have cut (r : Text) (one : 1 ≤ r.count 10) : ∃ p q, r = p ++ 10 :: q ∧ 10 ∉ p := by
    have parts := line_rest r
    rcases rest_cases r with none | ⟨q, some⟩
    · rw [none, append_nil] at parts
      have : 10 ∈ r := one_le_count_iff.mp one
      rw [← parts] at this
      have := of_takeWhile this
      simp at this
    · exact ⟨line r, q, by rw [← some, parts], fun h => by simpa using of_takeWhile h⟩
  obtain ⟨p, q, rfl, single⟩ := cut r (by omega)
  rw [count_append, count_eq_zero.mpr single, count_cons_self] at two
  obtain ⟨p', q', rfl, single'⟩ := cut q (by omega)
  obtain ⟨x, y, rfl⟩ := sub
  refine ⟨x ++ p ++ [10] ++ p', q' ++ y, by simp, x ++ p, p', rfl, all_eq_true.mpr fun u member => ?_⟩
  have isBlank := all u (by simp [member])
  have lf : u ≠ 10 := by rintro rfl; exact single' member
  simpa [blankUnit, HtmlGap.horizontal, lf] using isBlank

theorem gap_part {s t : Text} (sub : t <:+: s) (gap : HtmlGap.Gap t) : HtmlGap.Gap s := by
  obtain ⟨_, q, rfl, p, pad, rfl, all⟩ := gap
  obtain ⟨x, y, rfl⟩ := sub
  exact ⟨x ++ (p ++ [10] ++ pad), q ++ y, by simp, x ++ p, pad, by simp, all⟩

theorem htmlGap_open {t : Text} (no : ¬ HtmlGap.Gap t) : htmlGap t = t := by
  induction t with
  | nil => rfl
  | cons u t ih =>
    unfold htmlGap
    dsimp only
    split
    · rename_i h
      simp only [Bool.and_eq_true, decide_eq_true_eq] at h
      refine absurd (gap_of_count (fun u member => ?_) h.2 ?_) no
      · exact of_takeWhile ((trimEnd_prefix _ _).subset member)
      · exact ((trimEnd_prefix _ _).trans (takeWhile_prefix _)).isInfix
    · rw [ih fun gap => no (gap_part (suffix_cons _ _).isInfix gap)]

theorem few_blanks {s : Text} (no : ¬ HtmlGap.Gap s) : (s.drop (trimEnd blankUnit s).length).count 10 ≤ 1 := by
  apply Classical.byContradiction
  intro many
  refine no (gap_of_count (r := s.drop (trimEnd blankUnit s).length) (fun u member => ?_) (by omega)
    (drop_suffix _ _).isInfix)
  have parts : trimEnd blankUnit s ++ (s.reverse.takeWhile blankUnit).reverse = s := by
    unfold trimEnd
    rw [← reverse_append, takeWhile_append_dropWhile, reverse_reverse]
  have tail : s.drop (trimEnd blankUnit s).length = (s.reverse.takeWhile blankUnit).reverse := by
    have := drop_left (l₁ := trimEnd blankUnit s) (l₂ := (s.reverse.takeWhile blankUnit).reverse)
    rwa [parts] at this
  rw [tail] at member
  exact of_takeWhile (mem_reverse.mp member)

/-! ## Attributes -/

/-- The units that a key can have after its first one. -/
abbrev keyUnit (u : UInt16) : Bool := wordUnit u || u == 46 || u == 58 || u == 45

/-- The units of a value without quotes. -/
abbrev bareValue (u : UInt16) : Bool := !white u && !(units "\"'=<>`").contains u

theorem white_of_pad {u : UInt16} (pad : spaceTab u = true) : white u = true := by
  simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at pad
  rcases pad with rfl | rfl <;> decide

/-- What follows an attribute: another one, or spaces and the end of the tag. -/
structure Ends (W : Text) : Prop where
  first : (∃ u W', W = u :: W' ∧ (spaceTab u = true ∨ u = 62)) ∨ ∃ W', W = 47 :: 62 :: W'
  equal : (W.dropWhile spaceTab).head? ≠ some 61

theorem key_some {k : Text} (h : HtmlOpener.key k = true) : ∃ u r, k = u :: r ∧
    (letter u || u == 58 || u == 95) = true ∧ ∀ v ∈ r, keyUnit v = true := by
  cases k with
  | nil => contradiction
  | cons u r =>
    simp only [HtmlOpener.key, Bool.and_eq_true, all_eq_true] at h
    refine ⟨u, r, rfl, h.1, fun v member => ?_⟩
    have := h.2 v member
    simp only [HtmlOpener.units, Bool.or_eq_true, contains_iff_mem] at this
    unfold keyUnit wordUnit
    rcases this with (isLetter | isDigit) | other
    · simp [letter, isLetter]
    · simp [digit, isDigit]
    · have : v = 95 ∨ v = 46 ∨ v = 58 ∨ v = 45 := by simpa using other
      rcases this with rfl | rfl | rfl | rfl <;> decide

/-- An equals sign with spaces around it, and a text with or without quotes. -/
theorem value_some {v : Text} (h : HtmlOpener.value v = true) : v = [] ∨ ∃ p q w, v = p ++ 61 :: (q ++ w) ∧
    (∀ u ∈ p, spaceTab u = true) ∧ (∀ u ∈ q, spaceTab u = true) ∧
    ((∃ mark inner, (mark = 34 ∨ mark = 39) ∧ w = mark :: (inner ++ [mark]) ∧ ∀ u ∈ inner, u ≠ mark ∧ u ≠ 10) ∨
      w ≠ [] ∧ ∀ u ∈ w, bareValue u = true) := by
  have mark {mark : UInt16} {w : Text} (h : HtmlOpener.quoted mark w = true) :
      ∃ inner, w = mark :: (inner ++ [mark]) ∧ ∀ u ∈ inner, u ≠ mark ∧ u ≠ 10 := by
    simp only [HtmlOpener.quoted, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, all_eq_true, bne_iff_ne] at h
    obtain ⟨⟨⟨long, first⟩, last⟩, inner⟩ := h
    obtain ⟨w, rfl⟩ := head?_eq_some_iff.mp first
    have more : w ≠ [] := by rintro rfl; simp at long
    rw [getLast?_cons_of_ne_nil more] at last
    obtain ⟨w, rfl⟩ := getLast?_eq_some_iff.mp last
    exact ⟨w, rfl, by simpa using inner⟩
  unfold HtmlOpener.value at h
  rcases Bool.or_eq_true_iff.mp h with none | h
  · exact .inl (isEmpty_iff.mp none)
  obtain ⟨p, r, rfl, pad, h⟩ := split_iff.mp h
  simp only [Bool.and_eq_true, beq_iff_eq] at h
  obtain ⟨first, h⟩ := h
  obtain ⟨r, rfl⟩ := head?_eq_some_iff.mp first
  obtain ⟨q, w, rest, pad', kind⟩ := split_iff.mp h
  obtain rfl : r = q ++ w := rest
  refine .inr ⟨p, q, w, rfl, all_eq_true.mp pad, all_eq_true.mp pad', ?_⟩
  simp only [Bool.or_eq_true, Bool.and_eq_true, Bool.not_eq_true', isEmpty_eq_false_iff] at kind
  rcases kind with (h | h) | h
  · obtain ⟨inner, eq, all⟩ := mark h; exact .inl ⟨_, inner, .inl rfl, eq, all⟩
  · obtain ⟨inner, eq, all⟩ := mark h; exact .inl ⟨_, inner, .inr rfl, eq, all⟩
  · exact .inr ⟨h.1, all_eq_true.mp h.2⟩

/-- What follows a value, if there is one. `T` is the text after the key. -/
def valueEnd (T : Text) : Text → Option Text
  | [] => some T
  | q :: inner =>
    if q == 34 || q == 39 then
      match inner.dropWhile fun u => u != q && (spaceTab 10 || u != 10) with
      | v :: rest => if v == q then some rest else some T
      | [] => some T
    else if ((q :: inner).dropWhile bareValue).length == (q :: inner).length then some T
      else some ((q :: inner).dropWhile bareValue)

theorem tagAttribute_eq {u : UInt16} {r T : Text} (start : (letter u || u == 58 || u == 95) = true)
    (skip : (r ++ T).dropWhile keyUnit = T) : tagAttribute spaceTab (u :: (r ++ T)) =
      match T.dropWhile spaceTab with
      | 61 :: value => valueEnd T (value.dropWhile spaceTab)
      | _ => some T := by
  have start : (!(letter u || u == 58 || u == 95)) = false := by rw [start]; rfl
  unfold tagAttribute
  dsimp only
  rw [start]
  simp only [Bool.false_eq_true, ↓reduceIte]
  have skip : ((r ++ T).dropWhile fun u => wordUnit u || u == 46 || u == 58 || u == 45) = T := skip
  rw [skip]
  rcases h : T.dropWhile spaceTab with _ | ⟨e, value⟩
  · rfl
  by_cases equal : e = 61
  · subst equal
    change (match value.dropWhile spaceTab with
      | [] => some T
      | q :: inner =>
        if q == 34 || q == 39 then
          match inner.dropWhile fun u => u != q && (spaceTab 10 || u != 10) with
          | v :: rest => if v == q then some rest else some T
          | [] => some T
        else if ((value.dropWhile spaceTab).dropWhile bareValue).length == (value.dropWhile spaceTab).length
          then some T else some ((value.dropWhile spaceTab).dropWhile bareValue)) =
      valueEnd T (value.dropWhile spaceTab)
    generalize value.dropWhile spaceTab = v
    cases v <;> rfl
  · split
    · rename_i eq; exact absurd (by simpa using (cons.inj eq).1) equal
    · split
      · rename_i eq; exact absurd (by simpa using (cons.inj eq).1) equal
      · rfl

theorem tagAttribute_reads {k v W : Text} (key : HtmlOpener.key k = true) (value : HtmlOpener.value v = true)
    (ends : Ends W) : tagAttribute spaceTab (k ++ (v ++ W)) = some W ∨
      ∃ after, W = 47 :: 62 :: after ∧ tagAttribute spaceTab (k ++ (v ++ W)) = some (62 :: after) := by
  obtain ⟨u, r, rfl, start, keys⟩ := key_some key
  have padKey {u : UInt16} (pad : spaceTab u = true) : keyUnit u = false := by
    simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at pad
    rcases pad with rfl | rfl <;> decide
  have stopKey : ∀ u, (v ++ W).head? = some u → keyUnit u = false := by
    intro u first
    rcases value_some value with rfl | ⟨p, q, w, rfl, pad, _, _⟩
    · rcases ends.first with ⟨x, W', rfl, one | rfl⟩ | ⟨W', rfl⟩
      · obtain rfl : x = u := by simpa using first
        exact padKey one
      · obtain rfl : 62 = u := by simpa using first
        decide
      · obtain rfl : 47 = u := by simpa using first
        decide
    · cases p with
      | nil => obtain rfl : 61 = u := by simpa using first
               decide
      | cons x p =>
        obtain rfl : x = u := by simpa using first
        exact padKey (pad x mem_cons_self)
  rw [cons_append, tagAttribute_eq start (takeWhile_name keys stopKey).2]
  rcases value_some value with rfl | ⟨p, q, w, rfl, pad, pad', kind⟩
  · rw [nil_append]
    split
    · rename_i eq; exact absurd (by rw [eq]; rfl) ends.equal
    · exact .inl rfl
  have one : (p ++ 61 :: (q ++ w) ++ W).dropWhile spaceTab = 61 :: (q ++ (w ++ W)) := by
    rw [append_assoc, dropWhile_append_of_pos pad, cons_append, dropWhile_cons, append_assoc]
    rfl
  rw [one]
  generalize p ++ 61 :: (q ++ w) ++ W = T
  change valueEnd T ((q ++ (w ++ W)).dropWhile spaceTab) = _ ∨
    ∃ after, _ ∧ valueEnd T ((q ++ (w ++ W)).dropWhile spaceTab) = _
  rw [dropWhile_append_of_pos pad']
  rcases kind with ⟨mark, inner, isMark, rfl, all⟩ | ⟨more, all⟩
  · have noPad : spaceTab mark = false := by rcases isMark with rfl | rfl <;> decide
    have quotes : (mark == 34 || mark == 39) = true := by rcases isMark with rfl | rfl <;> rfl
    have two : (mark :: (inner ++ [mark]) ++ W).dropWhile spaceTab = mark :: (inner ++ mark :: W) := by
      rw [cons_append, dropWhile_cons, noPad]; simp
    have three : (inner ++ mark :: W).dropWhile (fun u => u != mark && (spaceTab 10 || u != 10)) = mark :: W := by
      rw [dropWhile_append_of_pos fun u member => by
        have := all u member
        simp [this.1, this.2]]
      simp
    rw [two]
    have four : valueEnd T (mark :: (inner ++ mark :: W)) = some W := by
      unfold valueEnd
      dsimp only
      rw [quotes, three]
      simp
    exact .inl four
  · obtain ⟨u, w, rfl⟩ := exists_cons_of_ne_nil more
    have first := all u mem_cons_self
    have noPad : spaceTab u = false := by
      rw [Bool.eq_false_iff]
      intro pad
      simp [white_of_pad pad] at first
    have quotes : (u == 34 || u == 39) = false := by
      rw [Bool.eq_false_iff]
      intro h
      simp only [Bool.or_eq_true, beq_iff_eq] at h
      rcases h with rfl | rfl <;> revert first <;> decide
    have two : (u :: w ++ W).dropWhile spaceTab = u :: w ++ W := by
      rw [cons_append, dropWhile_cons, noPad]; rfl
    rw [two]
    unfold valueEnd
    rw [cons_append]
    dsimp only
    rw [quotes, ← cons_append, dropWhile_append_of_pos all]
    rcases ends.first with ⟨x, W', rfl, stop⟩ | ⟨W', rfl⟩
    · have no : bareValue x = false := by
        rcases stop with pad | rfl
        · simp [bareValue, white_of_pad pad]
        · decide
      have three : (x :: W').dropWhile bareValue = x :: W' := by rw [dropWhile_cons, no]; rfl
      rw [three]
      left
      simp
      omega
    · have three : (47 :: 62 :: W').dropWhile bareValue = 62 :: W' := by
        rw [dropWhile_cons, show bareValue 47 = true by decide]
        simp only [↓reduceIte]
        rw [dropWhile_cons, show bareValue 62 = false by decide]
        rfl
      rw [three]
      right
      refine ⟨W', rfl, ?_⟩
      simp
      omega

/-- The end of a tag, and the text after it. -/
def Closing (C after : Text) : Prop := C = 62 :: after ∨ C = 47 :: 62 :: after

theorem attr_some {text : Text} (h : HtmlOpener.attr text = true) : ∃ x p k v, text = x :: p ++ (k ++ v) ∧
    (∀ u ∈ x :: p, spaceTab u = true) ∧ HtmlOpener.key k = true ∧ HtmlOpener.value v = true := by
  obtain ⟨p, rest, rfl, pad, h⟩ := split_iff.mp h
  obtain ⟨k, v, rfl, key, value⟩ := split_iff.mp h
  simp only [Bool.and_eq_true, Bool.not_eq_true', isEmpty_eq_false_iff] at pad
  obtain ⟨x, p, rfl⟩ := exists_cons_of_ne_nil pad.1
  exact ⟨x, p, k, v, rfl, all_eq_true.mp pad.2, key, value⟩

theorem key_first {k T : Text} {p : Text} (pad : ∀ u ∈ p, spaceTab u = true) (h : HtmlOpener.key k = true) :
    ∃ u r, (p ++ (k ++ T)).dropWhile spaceTab = u :: r ∧ u :: r = k ++ T ∧ u ≠ 61 ∧ u ≠ 62 ∧ u ≠ 47 := by
  obtain ⟨u, r, rfl, start, _⟩ := key_some h
  have no (x : UInt16) (bad : (letter x || x == 58 || x == 95) = false) : u ≠ x := by
    rintro rfl; rw [bad] at start; contradiction
  have noPad : spaceTab u = false := by
    rw [Bool.eq_false_iff]
    intro pad
    simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at pad
    rcases pad with rfl | rfl <;> revert start <;> decide
  refine ⟨u, r ++ T, ?_, rfl, no 61 (by decide), no 62 (by decide), no 47 (by decide)⟩
  rw [dropWhile_append_of_pos pad, cons_append, dropWhile_cons, noPad]
  rfl

theorem attributes_first {k : Nat} {text : Text} (h : HtmlOpener.attributes k text = true) :
    text = [] ∨ ∃ x t, text = x :: t ∧ spaceTab x = true := by
  cases k with
  | zero => exact .inl (by simpa [HtmlOpener.attributes] using h)
  | succ k =>
    unfold HtmlOpener.attributes at h
    rcases Bool.or_eq_true_iff.mp h with none | h
    · exact .inl (isEmpty_iff.mp none)
    obtain ⟨_, text, rfl, one, _⟩ := split_iff.mp h
    obtain ⟨x, q, key, value, rfl, pad, _, _⟩ := attr_some one
    exact .inr ⟨x, _, rfl, pad x mem_cons_self⟩

theorem attributes_reads {C after : Text} (closing : Closing C after) {p : Text} (pad : ∀ u ∈ p, spaceTab u = true)
    (k : Nat) (text : Text) (h : HtmlOpener.attributes k text = true) (n : Nat) (fuel : text.length < n) :
    Ends (text ++ (p ++ C)) ∧ attributes spaceTab n (text ++ (p ++ C)) = some after := by
  have stop : (p ++ C).dropWhile spaceTab = C := by
    rw [dropWhile_append_of_pos pad]
    rcases closing with rfl | rfl <;> rfl
  have empty (n : Nat) (more : 0 < n) : Ends (p ++ C) ∧ attributes spaceTab n (p ++ C) = some after := by
    obtain ⟨n, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩
    refine ⟨⟨?_, ?_⟩, ?_⟩
    · cases p with
      | nil => rcases closing with rfl | rfl
               · exact .inl ⟨62, after, rfl, .inr rfl⟩
               · exact .inr ⟨after, rfl⟩
      | cons x p => exact .inl ⟨x, p ++ C, rfl, .inl (pad x mem_cons_self)⟩
    · rw [stop]; rcases closing with rfl | rfl <;> simp
    · unfold attributes
      rw [stop]
      rcases closing with rfl | rfl <;> rfl
  induction k generalizing text n with
  | zero =>
    obtain rfl : text = [] := by simpa [HtmlOpener.attributes] using h
    exact empty n (by omega)
  | succ k ih =>
    unfold HtmlOpener.attributes at h
    rcases Bool.or_eq_true_iff.mp h with none | h
    · obtain rfl : text = [] := isEmpty_iff.mp none
      exact empty n (by omega)
    obtain ⟨first, text, rfl, one, more⟩ := split_iff.mp h
    obtain ⟨x, q, key, value, rfl, pad', isKey, isValue⟩ := attr_some one
    obtain ⟨n, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩
    have short : text.length < n := by simp at fuel; omega
    obtain ⟨ends, rest⟩ := ih text more n short
    have whole : x :: q ++ (key ++ value) ++ text ++ (p ++ C) =
        x :: q ++ (key ++ (value ++ (text ++ (p ++ C)))) := by simp
    rw [whole]
    obtain ⟨u, r, skip, same, not61, not62, not47⟩ := key_first (T := value ++ (text ++ (p ++ C))) pad' isKey
    refine ⟨⟨.inl ⟨x, _, rfl, .inl (pad' x mem_cons_self)⟩, ?_⟩, ?_⟩
    · rw [skip]; simpa using not61
    · unfold attributes
      rw [skip]
      have size : ((u :: r).length == (x :: q ++ (key ++ (value ++ (text ++ (p ++ C))))).length) = false := by
        rw [same]; simp; omega
      split
      · rename_i eq; exact absurd (cons.inj eq).1 not62
      · rename_i eq; exact absurd (cons.inj eq).1 not47
      · rw [size, same]
        simp only [Bool.false_eq_true, ↓reduceIte]
        rcases tagAttribute_reads isKey isValue ends with eq | ⟨after', eq, last⟩
        · rw [eq]; exact rest
        · rw [last, Option.bind_some]
          -- A slash right after the value: the tag ends there.
          have none : text = [] ∧ p = [] := by
            rcases attributes_first more with rfl | ⟨y, t, rfl, padY⟩
            · refine ⟨rfl, ?_⟩
              cases p with
              | nil => rfl
              | cons y p =>
                obtain rfl : y = 47 := by simpa using (cons.inj eq).1
                exact absurd (pad 47 mem_cons_self) (by decide)
            · obtain rfl : y = 47 := by simpa using (cons.inj eq).1
              exact absurd padY (by decide)
          obtain ⟨rfl, rfl⟩ := none
          obtain rfl : after' = after := by
            rcases closing with rfl | rfl
            · simp at eq
            · simpa using eq.symm
          obtain ⟨n, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩
          rfl

/-! ## The two kinds of opening lines -/

/-- The units that a tag name can have after its first one. -/
abbrev nameUnit (u : UInt16) : Bool := letter u || digit u || u == 45

theorem tagName_some {name : Text} (h : HtmlOpener.tagName name = true) :
    ∃ u r, name = u :: r ∧ letter u = true ∧ ∀ v ∈ u :: r, nameUnit v = true := by
  cases name with
  | nil => contradiction
  | cons u r =>
    simp only [HtmlOpener.tagName, Bool.and_eq_true, all_eq_true] at h
    refine ⟨u, r, rfl, h.1, fun v member => ?_⟩
    rcases mem_cons.mp member with rfl | member
    · have : letter v = true := h.1
      simp [nameUnit, this]
    · exact h.2 v member

theorem line_tag {close : Bool} {s : Text} (h : HtmlOpener.line close s = true) : ∃ tag p more,
    s = tag ++ (p ++ 10 :: more) ∧ HtmlOpener.tag close tag = true ∧ (∀ u ∈ p, spaceTab u = true) := by
  simp only [HtmlOpener.line, Bool.and_eq_true, contains_iff_mem] at h
  obtain ⟨tag, p, eq, one, pad⟩ := split_iff.mp h.2
  rcases rest_cases s with none | ⟨more, some⟩
  · have parts := line_rest s
    rw [none, append_nil] at parts
    have member := h.1
    rw [← parts] at member
    have := of_takeWhile member
    simp at this
  · refine ⟨tag, p, more, ?_, one, all_eq_true.mp pad⟩
    have parts := line_rest s
    rw [some, show line s = tag ++ p from eq] at parts
    rw [← parts, append_assoc]

theorem blank_pad {p more : Text} (pad : ∀ u ∈ p, spaceTab u = true) : blank (line (p ++ 10 :: more)) = true := by
  have single : 10 ∉ p := fun member => absurd (pad 10 member) (by decide)
  have : line (p ++ 10 :: more) = p := by
    unfold line
    rw [takeWhile_append_of_pos fun u member => by
      have : u ≠ 10 := by rintro rfl; exact single member
      simpa using this]
    simp
  rw [this]
  exact all_eq_true.mpr pad

theorem name_stop {C after : Text} (closing : Closing C after) {k : Nat} {text p : Text}
    (h : HtmlOpener.attributes k text = true) (pad : ∀ u ∈ p, spaceTab u = true) : ∀ u, (text ++ (p ++ C)).head? = some u → nameUnit u = false := by
  intro u first
  rcases (attributes_reads closing pad k text h _ (Nat.lt_succ_self _)).1.first with ⟨x, W, eq, stop⟩ | ⟨W, eq⟩
  · rw [eq] at first
    obtain rfl : x = u := by simpa using first
    rcases stop with pad | rfl
    · simp only [spaceTab, HtmlGap.horizontal, Bool.or_eq_true, beq_iff_eq] at pad
      rcases pad with rfl | rfl <;> decide
    · decide
  · rw [eq] at first
    obtain rfl : 47 = u := by simpa using first
    decide

/-- What follows a closing tag. `s` is the text after its slash. -/
def closeEnd (s : Text) : Option Text :=
  match (s.dropWhile nameUnit).dropWhile spaceTab with
  | 62 :: after => some after
  | _ => none

theorem tagLine_slash (s : Text) : tagLine (47 :: s) =
    (s.head?.any letter && (closeEnd s).any fun after => blank (line after)) := rfl

theorem tagLine_name {u : UInt16} (start : letter u = true) (s : Text) : tagLine (u :: s) =
    (!HtmlOpener.rawNames.contains (((u :: s).takeWhile nameUnit).map lower) &&
      (attributes spaceTab (u :: s).length ((u :: s).drop ((u :: s).takeWhile nameUnit).length)).any
        fun after => blank (line after)) := by
  unfold tagLine
  split
  · rename_i eq
    obtain rfl := (cons.inj eq).1
    contradiction
  · dsimp only [head?_cons, Option.any_some]
    rw [start, Bool.true_and]

theorem tagLine_close {s : Text} (h : HtmlOpener.line true s = true) : tagLine (47 :: s) = true := by
  obtain ⟨tag, q, more, rfl, h, pad⟩ := line_tag h
  simp only [HtmlOpener.tag, Bool.and_eq_true, beq_iff_eq, ↓reduceIte] at h
  obtain ⟨tag, rfl⟩ := getLast?_eq_some_iff.mp h.1
  rw [dropLast_concat] at h
  obtain ⟨name, p, rfl, isName, pad'⟩ := split_iff.mp h.2
  obtain ⟨u, r, rfl, start, units⟩ := tagName_some isName
  have pad' := all_eq_true.mp pad'
  have whole : u :: r ++ p ++ [62] ++ (q ++ 10 :: more) = u :: r ++ (p ++ 62 :: (q ++ 10 :: more)) := by simp
  have skip : closeEnd (u :: r ++ (p ++ 62 :: (q ++ 10 :: more))) = some (q ++ 10 :: more) := by
    have stop := name_stop (text := []) (k := 0) (.inl rfl) (after := q ++ 10 :: more) rfl pad'
    rw [nil_append] at stop
    unfold closeEnd
    rw [(takeWhile_name units stop).2, dropWhile_append_of_pos pad']
    rfl
  rw [whole, tagLine_slash, skip]
  have : (u :: r ++ (p ++ 62 :: (q ++ 10 :: more))).head? = some u := rfl
  rw [this, Option.any_some, Option.any_some, start, blank_pad pad]
  rfl

theorem white_small {u : UInt16} (h : white u = true) : u.toNat ≤ 32 ∨ 160 ≤ u.toNat := by
  simp only [white, HtmlOpener.space, Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le,
    contains_iff_mem, mem_cons, not_mem_nil, or_false] at h
  rcases h with (h | h) | h
  · exact .inl (by have := h.2; simp at this; omega)
  · exact .inr (by have := h.1; simp at this; omega)
  · rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem nameUnit_small {u : UInt16} (h : nameUnit u = true) : 45 ≤ u.toNat ∧ u.toNat ≤ 122 := by
  simp only [nameUnit, letter, digit, HtmlOpener.letter, HtmlOpener.digit, HtmlOpener.lower, Bool.or_eq_true,
    Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, UInt16.le_iff_toNat_le] at h
  rcases h with (h | h) | rfl
  · split at h
    · rename_i big; simp at big; omega
    · simp at h; omega
  · simp at h; omega
  · decide

/-- After the name of a raw tag there is no unit that other names can have. -/
theorem rawTag_name {s : Text} (raw : rawTag true s = true) : s.takeWhile nameUnit = s.takeWhile letter := by
  have parts : s.takeWhile letter ++ s.dropWhile letter = s := takeWhile_append_dropWhile
  have stop := (Bool.and_eq_true_iff.mp (show (_ && _) = true from raw)).2
  have tail : s.drop (s.takeWhile letter).length = s.dropWhile letter := by
    have := drop_left (l₁ := s.takeWhile letter) (l₂ := s.dropWhile letter)
    rwa [parts] at this
  rw [tail] at stop
  have := (takeWhile_name (p := nameUnit) (name := s.takeWhile letter) (after := s.dropWhile letter)
    (fun u member => by have := of_takeWhile member; simp [nameUnit, this]) fun u first => by
      rw [first, Option.all_some, Bool.or_eq_true, beq_iff_eq] at stop
      rcases stop with isWhite | rfl
      · rw [Bool.eq_false_iff]
        intro isName
        have := white_small isWhite
        have := nameUnit_small isName
        omega
      · decide).1
  rwa [parts] at this

theorem tagLine_open {s : Text} (h : HtmlOpener.line false s = true) :
    tagLine s = true ∧ rawTag true s = false ∧ ∃ u t, s = u :: t ∧ letter u = true := by
  obtain ⟨tag, q, more, rfl, h, pad⟩ := line_tag h
  simp only [HtmlOpener.tag, Bool.and_eq_true, beq_iff_eq, Bool.false_eq_true, ↓reduceIte] at h
  obtain ⟨tag, rfl⟩ := getLast?_eq_some_iff.mp h.1
  rw [dropLast_concat] at h
  -- The tag ends with `>` or `/>`.
  obtain ⟨inner, C, eq, closing, h⟩ : ∃ inner C, tag ++ [62] ++ (q ++ 10 :: more) = inner ++ C ∧
      Closing C (q ++ 10 :: more) ∧ HtmlOpener.split inner
        (fun name => HtmlOpener.tagName name && !HtmlOpener.rawNames.contains (name.map HtmlOpener.lower)) (fun rest =>
          HtmlOpener.split rest (HtmlOpener.attributes rest.length) HtmlOpener.pad) = true := by
    have h := h.2
    split at h
    · rename_i slash
      obtain ⟨inner, rfl⟩ := getLast?_eq_some_iff.mp slash
      rw [dropLast_concat] at h
      exact ⟨inner, _, by simp, .inr rfl, h⟩
    · exact ⟨tag, _, by simp, .inl rfl, h⟩
  rw [eq]
  obtain ⟨name, rest, rfl, isName, h⟩ := split_iff.mp h
  obtain ⟨text, p, same, attrs, pad'⟩ := split_iff.mp h
  have pad' := all_eq_true.mp pad'
  simp only [Bool.and_eq_true, Bool.not_eq_true'] at isName
  obtain ⟨u, r, rfl, start, units⟩ := tagName_some isName.1
  have whole : u :: r ++ rest ++ C = u :: r ++ (text ++ (p ++ C)) := by rw [same]; simp
  rw [whole]
  have stop := name_stop closing attrs pad'
  have name := takeWhile_name units stop
  refine ⟨?_, ?_, u, _, rfl, start⟩
  · rw [cons_append] at name ⊢
    rw [tagLine_name start, name.1, ← cons_append, drop_left,
      (attributes_reads closing pad' _ text attrs _ (by simp; omega)).2, Option.any_some, blank_pad pad]
    simpa using isName.2
  · -- A raw name ends where the whole name ends.
    rw [Bool.eq_false_iff]
    intro raw
    have known : HtmlOpener.rawNames.contains (((u :: r ++ (text ++ (p ++ C))).takeWhile letter).map lower) = true := by
      unfold rawTag at raw
      exact (Bool.and_eq_true_iff.mp raw).1
    rw [← rawTag_name raw, name.1] at known
    exact Bool.false_ne_true (isName.2.symm.trans known)

/-- The names of other blocks have no capital letters, and none of them is a raw name. -/
theorem blockNames_plain : (HtmlOpener.blockNames.all fun name =>
    name.all alphanumeric && !HtmlOpener.rawNames.contains name) = true := by decide

theorem alphanumeric_lower {v : UInt16} (h : alphanumeric (lower v) = true) : alphanumeric v = true := by
  unfold lower HtmlOpener.lower at h
  split at h
  · rename_i big
    have : HtmlOpener.letter v = true := by
      simp only [Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le] at big
      simp only [HtmlOpener.letter, HtmlOpener.lower, Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le, big]
      simp at big ⊢
      omega
    simp [alphanumeric, this]
  · exact h

theorem block_some {s : Text} (h : HtmlOpener.block s = true) : ∃ u name after, s = u :: name ++ after ∧
    (u :: name).map lower ∈ HtmlOpener.blockNames ∧ (∀ v ∈ u :: name, alphanumeric v = true) ∧
    ((∃ v t, after = v :: t ∧ (v = 9 ∨ v = 32 ∨ v = 62)) ∨ ∃ t, after = 47 :: 62 :: t) := by
  simp only [HtmlOpener.block, any_eq_true, Bool.and_eq_true, isPrefixOf_iff_prefix] at h
  obtain ⟨name, known, start, stop, ends, found⟩ := h
  have size : name.length ≤ s.length := by simpa using start.length_le
  have same : (s.take name.length).map lower = name := by
    rw [map_take]; exact (prefix_iff_eq_take.mp start).symm
  have some : name ≠ [] := by
    rintro rfl
    exact absurd known (by decide)
  obtain ⟨u, r, eq⟩ := exists_cons_of_ne_nil (l := s.take name.length) fun none => by
    rw [none] at same; exact some same.symm
  have plain := Bool.and_eq_true_iff.mp (all_eq_true.mp blockNames_plain _ known)
  refine ⟨u, r, s.drop name.length, by rw [← eq, take_append_drop], by rw [← eq, same]; exact known, ?_, ?_⟩
  · intro v member
    rw [← eq] at member
    have : lower v ∈ name := by rw [← same]; exact mem_map_of_mem member
    exact alphanumeric_lower (all_eq_true.mp plain.1 _ this)
  · obtain ⟨t, eq⟩ := found
    rw [← eq]
    simp only [mem_cons, not_mem_nil, or_false] at ends
    rcases ends with rfl | rfl | rfl | rfl
    · exact .inl ⟨9, t, rfl, .inl rfl⟩
    · exact .inl ⟨32, t, rfl, .inr (.inl rfl)⟩
    · exact .inl ⟨62, t, rfl, .inr (.inr rfl)⟩
    · exact .inr ⟨t, rfl⟩

/-- `s` is the text after `<`, or after `</`. -/
theorem blockTag_some {s : Text} (h : HtmlOpener.block s = true) :
    blockTag true true (47 :: s) = true ∧ blockTag true true s = true ∧ rawTag true s = false ∧
      ∃ u t, s = u :: t ∧ alphanumeric u = true := by
  obtain ⟨u, name, after, rfl, known, all, stop⟩ := block_some h
  have first : alphanumeric u = true := all u mem_cons_self
  have ends : tagEnds true after = true := by
    rcases stop with ⟨v, t, rfl, rfl | rfl | rfl⟩ | ⟨t, rfl⟩ <;> rfl
  have outside (p : UInt16 → Bool) (no : p 9 = false ∧ p 32 = false ∧ p 62 = false ∧ p 47 = false) :
      ∀ u, after.head? = some u → p u = false := by
    intro v first
    rcases stop with ⟨w, t, rfl, rfl | rfl | rfl⟩ | ⟨t, rfl⟩ <;> obtain rfl := Option.some.inj first
    · exact no.1
    · exact no.2.1
    · exact no.2.2.1
    · exact no.2.2.2
  have name1 := (takeWhile_name all (outside alphanumeric (by decide))).1
  have found : HtmlOpener.blockNames.contains (((u :: name ++ after).takeWhile alphanumeric).map lower) = true ∧
      tagEnds true ((u :: name ++ after).drop ((u :: name ++ after).takeWhile alphanumeric).length) = true := by
    rw [name1, drop_left]
    exact ⟨contains_iff_mem.mpr known, ends⟩
  have noSlash : u ≠ 47 := by rintro rfl; exact absurd first (by decide)
  refine ⟨Bool.and_eq_true_iff.mpr found, ?_, ?_, u, _, rfl, first⟩
  · unfold blockTag
    rw [show ((u :: name ++ after).head? == some 47) = false by simpa using noSlash]
    exact Bool.and_eq_true_iff.mpr found
  · rw [Bool.eq_false_iff]
    intro raw
    have name2 := (takeWhile_name (p := nameUnit) (fun v member => by
      have := all v member
      simp only [alphanumeric, Bool.or_eq_true] at this
      simpa [nameUnit] using .inl this) (outside nameUnit (by decide))).1
    have isRaw : HtmlOpener.rawNames.contains (((u :: name ++ after).takeWhile letter).map lower) = true :=
      (Bool.and_eq_true_iff.mp (show (_ && _) = true from raw)).1
    rw [← rawTag_name raw, name2] at isRaw
    have plain := (Bool.and_eq_true_iff.mp (all_eq_true.mp blockNames_plain _ known)).2
    rw [isRaw] at plain
    contradiction

/-! ## The law -/

theorem htmlAfter_gap {u : UInt16} {t : Text} (raw : rawTag true (u :: t) = false) (not33 : u ≠ 33) (not63 : u ≠ 63)
    (tag : blockTag true true (u :: t) = true ∨ tagLine (u :: t) = true) (no : ¬ HtmlGap.Gap (u :: t)) :
    htmlAfter (u :: t) = some (u :: t, []) := by
  have whole (n : Nat) : (u :: t).take n ++ htmlGap ((u :: t).drop n) = u :: t := by
    rw [htmlGap_open fun gap => no (gap_part (drop_suffix _ _).isInfix gap), take_append_drop]
  have mark {text more : Text} (eq : text = 33 :: more) : text.isPrefixOf (u :: t) = false := by
    subst eq
    rw [isPrefixOf_cons_cons]
    simp [Ne.symm not33]
  have noDeclaration : declaration (u :: t) = false := by
    unfold declaration
    split
    · rename_i eq; exact absurd (cons.inj eq).1 not33
    · rfl
  have noCdata : cdata true (u :: t) = false := by
    have low : lower u ≠ 33 := by
      intro eq
      unfold lower HtmlOpener.lower at eq
      split at eq
      · rename_i h
        simp only [Bool.and_eq_true, decide_eq_true_eq, UInt16.le_iff_toNat_le] at h
        have := congrArg UInt16.toNat eq
        rw [UInt16.toNat_add] at this
        simp at h this
        omega
      · exact not33 eq
    unfold cdata
    simp only [↓reduceIte, map_cons]
    change isPrefixOf (33 :: _) _ = false
    rw [isPrefixOf_cons_cons]
    simp [Ne.symm low]
  unfold htmlAfter
  dsimp only
  rw [raw, mark (text := units "!-->") rfl, mark (text := units "!--->") rfl, mark (text := units "!--") rfl,
    noDeclaration, noCdata, whole, whole]
  have no63 : ((u :: t).head? == some 63) = false := by simpa using not63
  rw [no63]
  rcases tag with tag | tag
  · rw [tag]; rfl
  · rw [tag]
    cases blockTag true true (u :: t) <;> rfl

theorem htmlGap_alone {context : Context} {unicode : Unicode} {links : Links} {body : Text} (opener : HtmlOpener.opener body = true)
    (no : ¬ HtmlGap.Gap body) :
    parse context unicode links body = [htmlToken body] ∧ definitions context unicode body = [] := by
  simp only [HtmlOpener.opener, any_eq_true, Bool.and_eq_true, Bool.or_eq_true, isPrefixOf_iff_prefix, mem_range] at opener
  obtain ⟨n, near, close, _, ⟨s, rfl⟩, tag⟩ := opener
  rw [drop_left] at tag
  obtain ⟨u, t, eq, raw, not33, not63, tag⟩ : ∃ u t, (if close then [47] else []) ++ s = u :: t ∧
      rawTag true (u :: t) = false ∧ u ≠ 33 ∧ u ≠ 63 ∧ (blockTag true true (u :: t) = true ∨ tagLine (u :: t) = true) := by
    cases close with
    | true =>
      refine ⟨47, s, rfl, rfl, by decide, by decide, ?_⟩
      exact tag.imp (fun h => (blockTag_some h).1) tagLine_close
    | false =>
      have plain {u : UInt16} (h : alphanumeric u = true) : u ≠ 33 ∧ u ≠ 63 := by
        constructor <;> (rintro rfl; exact absurd h (by decide))
      rcases tag with h | h
      · obtain ⟨_, found, raw, u, t, rfl, first⟩ := blockTag_some h
        exact ⟨u, t, rfl, raw, (plain first).1, (plain first).2, .inl found⟩
      · obtain ⟨found, raw, u, t, rfl, first⟩ := tagLine_open h
        have first : alphanumeric u = true := by simp [alphanumeric, first]
        exact ⟨u, t, rfl, raw, (plain first).1, (plain first).2, .inr found⟩
  have whole : HtmlOpener.head n close ++ s = spaces n ++ 60 :: (u :: t) := by
    rw [← eq]; simp [HtmlOpener.head, spaces]
  rw [whole] at no ⊢
  refine html_alone (name := []) (by omega) ?_ (few_blanks no)
  rw [html_shown (by omega), htmlAfter_gap raw not33 not63 tag fun gap =>
    no (gap_part ⟨spaces n ++ [60], [], by simp⟩ gap)]
  rfl

end Incremental.Marked
