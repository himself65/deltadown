import Incremental.Marked.Inline
import Incremental.Marked.Raw

/-!
# What a text asks the dictionary

The inline lexer only looks up labels that stand in its text, and without a `[` it looks
up nothing. So two dictionaries that agree about these labels give the same tokens.
-/
namespace Incremental.Marked
open List

/-! ## The mask -/

section
variable {has has' : Text → Bool}

theorem searchRef_infix {s : Text} (size : Nat) : (searchRef (s.take size)).2 <:+: s := by
  unfold searchRef
  dsimp only
  have inside : ((s.take size).reverse.takeWhile (· != 91)).reverse <:+ s.take size := by
    have := takeWhile_prefix (p := (· != 91)) (l := (s.take size).reverse)
    simpa using reverse_suffix.mpr this
  exact ((dropLast_prefix _).isInfix.trans inside.isInfix).trans (take_prefix _ _).isInfix

theorem text_infix {s : Text} (size place : Nat) : ((s.take size).take (place - 1)).drop 1 <:+: s :=
  ((drop_suffix _ _).isInfix.trans (take_prefix _ _).isInfix).trans (take_prefix _ _).isInfix

theorem linkInRefs_same {inside inside' : Text → Bool} (n : Nat) {s : Text}
    (labels : ∀ label, label <:+: s → has label = has' label)
    (inner : ∀ text, text <:+: s → inside text = inside' text) :
    linkInRefs has inside n s = linkInRefs has' inside' n s := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    cases s with
    | nil => rfl
    | cons u after =>
      have later {t : Text} (h : t <:+ u :: after) : linkInRefs has inside n t = linkInRefs has' inside' n t :=
        ih (fun label sub => labels label (sub.trans h.isInfix)) fun text sub => inner text (sub.trans h.isInfix)
      unfold linkInRefs
      dsimp only
      split
      · rw [labels _ (searchRef_infix _), inner _ (text_infix _ _), later (drop_suffix _ _)]
      · exact later (suffix_cons _ _)

theorem linkInText_same (n : Nat) {s : Text} (labels : ∀ label, label <:+: s → has label = has' label) :
    linkInText has n s = linkInText has' n s := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    unfold linkInText
    rw [linkInRefs_same _ labels fun text sub => ih fun label sub' => labels label (sub'.trans sub)]

theorem maskRefs_same {linked linked' : Text → Bool} {inside inside' : Text → Text} (n : Nat) (slashes : Bool)
    {s : Text} (labels : ∀ label, label <:+: s → has label = has' label)
    (one : ∀ text, text <:+: s → linked text = linked' text)
    (two : ∀ text, text <:+: s → inside text = inside' text) :
    maskRefs has linked inside n slashes s = maskRefs has' linked' inside' n slashes s := by
  induction n generalizing s slashes with
  | zero => rfl
  | succ n ih =>
    cases s with
    | nil => rfl
    | cons u after =>
      have later {t : Text} (b : Bool) (h : t <:+ u :: after) :
          maskRefs has linked inside n b t = maskRefs has' linked' inside' n b t :=
        ih b (fun label sub => labels label (sub.trans h.isInfix))
          (fun text sub => one text (sub.trans h.isInfix)) fun text sub => two text (sub.trans h.isInfix)
      unfold maskRefs
      dsimp only
      split
      · rw [labels _ (searchRef_infix _), one _ (text_infix _ _), two _ (text_infix _ _),
          later _ (drop_suffix _ _), later _ (suffix_cons _ _)]
      · rw [later _ (suffix_cons _ _)]

theorem maskReflinks_same (n : Nat) {s : Text} (labels : ∀ label, label <:+: s → has label = has' label) :
    maskReflinks has n s = maskReflinks has' n s := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih =>
    unfold maskReflinks
    exact maskRefs_same _ _ labels (fun text sub => linkInText_same _ fun label sub' => labels label (sub'.trans sub))
      fun text sub => ih fun label sub' => labels label (sub'.trans sub)

theorem mask_same {unicode : Unicode} {s : Text}
    (labels : ∀ label, label <:+: s → 91 ∈ s → has label = has' label) :
    mask unicode has s = mask unicode has' s := by
  unfold mask
  dsimp only
  split
  · rename_i bracket
    have bracket := contains_iff_mem.mp bracket
    rw [maskReflinks_same _ fun label sub => labels label sub bracket]
  · rfl

end

/-! ## Brackets -/

theorem bracketStart_some {s inner : Text} {isImage : Bool} (h : bracketStart s = some (isImage, inner)) :
    inner <:+ s ∧ 91 ∈ s := by
  unfold bracketStart at h
  split at h
  · cases h; exact ⟨⟨[33, 91], rfl⟩, by simp⟩
  · cases h; exact ⟨⟨[91], rfl⟩, by simp⟩
  · contradiction

theorem blockLabel_some {s label after : Text} (h : blockLabel s = some (label, after)) :
    s = label ++ 93 :: after := by
  obtain ⟨_, found, h⟩ := Option.bind_eq_some_iff.mp h
  dsimp only at h
  split at h
  · contradiction
  · cases h; exact labelEnd_suffix found

theorem linkRule_some {s : Text} {b : Bracket} (h : linkRule s = some b) : b.label <:+: s ∧ 91 ∈ s := by
  obtain ⟨⟨isImage, inner⟩, start, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨sub, bracket⟩ := bracketStart_some start
  refine ⟨?_, bracket⟩
  obtain ⟨k, _, h⟩ := exists_of_findSome?_eq_some h
  dsimp only at h
  split at h
  · obtain ⟨_, _, rfl⟩ := Option.map_eq_some_iff.mp h
    exact (take_prefix _ _).isInfix.trans sub.isInfix
  · contradiction

theorem refRule_some {s : Text} {b : Bracket} (h : refRule s = some b) :
    b.label <:+: s ∧ b.ref <:+: s ∧ 91 ∈ s := by
  obtain ⟨⟨isImage, inner⟩, start, h⟩ := Option.bind_eq_some_iff.mp h
  obtain ⟨sub, bracket⟩ := bracketStart_some start
  simp only [Option.orElse_eq_orElse, Option.orElse_eq_or, Option.or_eq_some_iff] at h
  rcases h with h | ⟨_, h⟩
  · obtain ⟨k, _, h⟩ := exists_of_findSome?_eq_some h
    split at h
    · rename_i ref rest
      obtain ⟨⟨label, after⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
      have whole := blockLabel_some found
      have inside : ref <:+ inner := (suffix_cons 91 ref).trans (rest ▸ drop_suffix _ _)
      refine ⟨(take_prefix _ _).isInfix.trans sub.isInfix, ?_, bracket⟩
      have part : label <:+: ref := ⟨[], 93 :: after, by rw [whole]; simp⟩
      exact part.trans (inside.trans sub).isInfix
    · contradiction
  · obtain ⟨⟨label, after⟩, found, rfl⟩ := Option.map_eq_some_iff.mp h
    have part : label <:+: inner := ⟨[], 93 :: after, by rw [blockLabel_some found]; simp⟩
    exact ⟨part.trans sub.isInfix, part.trans sub.isInfix, bracket⟩

/-! ## The lexer -/

/-- Two dictionaries agree about all labels that this text can ask for. -/
def Knows (find find' : Text → Option Affected.Target) (s : Text) : Prop :=
  ∀ label, label <:+: s → 91 ∈ s → find label = find' label

theorem Knows.part {find find' : Text → Option Affected.Target} {s t : Text} (labels : Knows find find' s)
    (sub : t <:+: s) : Knows find find' t :=
  fun label inside bracket => labels label (inside.trans sub) (sub.subset bracket)

section
variable {unicode : Unicode} {find find' : Text → Option Affected.Target} {nested nested' : Nested}
variable {state : State} {s : Text}

theorem outputLink_same {b : Bracket} {target : Affected.Target} (sub : b.label <:+: s)
    (inner : ∀ state t, t <:+: s → nested state t = nested' state t) :
    outputLink nested state s b target = outputLink nested' state s b target := by
  unfold outputLink
  rw [inner _ _ sub]

theorem linkPiece_same (inner : ∀ state t, t <:+: s → nested state t = nested' state t) :
    linkPiece nested state s = linkPiece nested' state s := by
  unfold linkPiece
  cases h : linkRule s with
  | none => rfl
  | some b => simp only [Option.bind_some, outputLink_same (linkRule_some h).1 inner]

theorem refPiece_same (labels : Knows find find' s) (inner : ∀ state t, t <:+: s → nested state t = nested' state t) :
    refPiece find nested state s = refPiece find' nested' state s := by
  unfold refPiece
  cases h : refRule s with
  | none => rfl
  | some b =>
    obtain ⟨label, ref, bracket⟩ := refRule_some h
    simp only [Option.bind_some, labels _ ref bracket, outputLink_same label inner]

theorem spanPiece_same {info : Text → Info} {size outer : Nat}
    (inner : ∀ state t, t <:+: s → nested state t = nested' state t) :
    spanPiece nested state s info size outer = spanPiece nested' state s info size outer := by
  unfold spanPiece
  dsimp only
  rw [inner _ _ (((take_prefix _ _).isInfix.trans (drop_suffix _ _).isInfix).trans (take_prefix _ _).isInfix)]

theorem emphasisPiece_same {masked : Text} {before : Option Nat}
    (inner : ∀ state t, t <:+: s → nested state t = nested' state t) :
    emphasisPiece unicode nested state s masked before = emphasisPiece unicode nested' state s masked before := by
  unfold emphasisPiece
  simp only [spanPiece_same inner]

theorem piece_same {masked : Text} {mails : List (Nat × Nat)} {before : Option Nat} (labels : Knows find find' s)
    (inner : ∀ state t, t <:+: s → nested state t = nested' state t) :
    piece unicode find nested state s masked mails before =
      piece unicode find' nested' state s masked mails before := by
  unfold piece
  rw [linkPiece_same inner, refPiece_same labels inner, emphasisPiece_same inner]

theorem pass_same {masked : Text} {mails : List (Nat × Nat)} {before : Option Nat} {last : Option Token}
    (labels : Knows find find' s) (inner : ∀ state t, t <:+: s → nested state t = nested' state t) :
    pass unicode find nested masked mails state before last s =
      pass unicode find' nested' masked mails state before last s := by
  generalize size : s.length = n
  induction n using Nat.strongRecOn generalizing state before last s with
  | ind n ih =>
    unfold pass
    dsimp only
    rw [piece_same labels inner]
    split
    · rfl
    · rename_i more
      have short {k : Nat} : (s.drop (k + 1)).length < n := by
        have := length_pos_iff.mpr more
        rw [length_drop]; omega
      have sub {k : Nat} : s.drop k <:+: s := (drop_suffix _ _).isInfix
      have later (state : State) (before : Option Nat) (last : Option Token) (k : Nat) :=
        ih _ short (state := state) (before := before) (last := last) (s := s.drop (k + 1))
          (labels.part sub) (fun state t inside => inner state t (inside.trans sub)) rfl
      simp only [later]

end

theorem inlineAt_same (unicode : Unicode) {find find' : Text → Option Affected.Target} (n : Nat) {state : State}
    {s : Text} (labels : Knows find find' s) : inlineAt unicode find n state s = inlineAt unicode find' n state s := by
  induction n generalizing state s with
  | zero => rfl
  | succ n ih =>
    unfold inlineAt
    rw [mask_same fun label sub bracket => congrArg Option.isSome (labels label sub bracket)]
    exact pass_same labels fun state t sub => ih (labels.part sub)

/-- A text only depends on the targets of the labels in it. -/
theorem inline_same (unicode : Unicode) {links links' : Links} {s : Text}
    (same : ∀ label, label <:+: s → 91 ∈ s →
      links.lookup (normalizeLabel unicode label) = links'.lookup (normalizeLabel unicode label)) :
    inline unicode links s = inline unicode links' s :=
  congrArg Prod.fst (inlineAt_same unicode _ same)

end Incremental.Marked
