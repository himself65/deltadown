import Incremental.Marked.Cuts
import Incremental.Marked.Kept
import Incremental.Marked.Levels

/-!
# The model obeys the laws for a cut

`Cut.Reader` has the laws that the theorem about cuts assumes about Marked. Here they are
theorems about the model.
-/
namespace Incremental.Cut
open List

/-! ## Only some parts of a token count -/

section
variable {S Token : Type} (g : S → Token) (kind : Token → Kind) (raw : Token → Text) (leaks : Token → Bool)
  (defines : Token → Bool) (fenced : Token → Nat)

theorem raws_map (tokens : List S) : raws raw (tokens.map g) = raws (raw ∘ g) tokens := by simp [raws]

theorem settled_map (left : Text) (tokens : List S) (tail : Text) :
    settled kind raw defines fenced left (tokens.map g) tail =
      settled (kind ∘ g) (raw ∘ g) (defines ∘ g) (fenced ∘ g) left tokens tail := by
  induction tokens generalizing left with
  | nil => rfl
  | cons t tokens ih => rw [map_cons, settled, settled, ih, raws_map]; rfl

theorem inList_map (tokens : List S) : inList kind raw (tokens.map g) = inList (kind ∘ g) (raw ∘ g) tokens := by
  unfold inList
  rw [← map_reverse, find?_map, Option.any_map]
  rfl

theorem upwards_map (tokens : List S) :
    upwards kind raw (tokens.map g) = (upwards (kind ∘ g) (raw ∘ g) tokens).map g := by
  unfold upwards
  rw [← map_reverse, dropWhile_map]
  rfl

theorem above_map (tokens : List S) : above kind raw (tokens.map g) = above (kind ∘ g) (raw ∘ g) tokens := by
  unfold above
  rw [upwards_map]
  cases upwards (kind ∘ g) (raw ∘ g) tokens <;> rfl

theorem alone_map (tokens : List S) : alone kind raw (tokens.map g) = alone (kind ∘ g) (raw ∘ g) tokens := by
  unfold alone openProse
  rw [above_map, ← map_reverse, takeWhile_map, countP_map]
  rfl

theorem otherList_map (tokens : List S) (next : Option Kind) (tail : Text) :
    otherList kind raw (tokens.map g) next tail = otherList (kind ∘ g) (raw ∘ g) tokens next tail := by
  match tokens, next with
  | [], _ => rfl
  | [_], none => rfl
  | _ :: _ :: _, none => rfl
  | [t], some k => unfold otherList; cases k <;> simp [raws]
  | [t, u], some k => unfold otherList; cases k <;> simp [raws]
  | t :: u :: v :: more, some k => unfold otherList; cases k <;> simp [raws]

theorem splits_map (tokens : List S) (next : Option Kind) (tail : Text) :
    splits kind raw leaks defines fenced (tokens.map g) next tail =
      splits (kind ∘ g) (raw ∘ g) (leaks ∘ g) (defines ∘ g) (fenced ∘ g) tokens next tail := by
  unfold splits ends stops run
  simp only [raws_map, settled_map, inList_map, above_map, alone_map, otherList_map, any_map, all_map,
    getLast?_map, Option.any_map]
  rfl

end

end Incremental.Cut

namespace Incremental.Marked
open List
open Cut (raws)

theorem fill_info (read : Text → List Token) (t : Token) : (fill read t).info = t.info := by
  cases t
  unfold fill
  split <;> rfl

/-- The levels of a longer text are enough as well. -/
theorem blocks_level {context : Context} (unicode : Unicode) {src : Text} {n : Nat} (h : src.length ≤ n) :
    blocks context unicode src = run unicode (level unicode n) context none src :=
  levels_enough unicode (weight_le src) (Nat.le_trans (weight_le src) h)

section
variable {context : Context} {unicode : Unicode} {links : Links} {tokens rest : List Token} {tail other : Text}
  {fenced : Token → Nat}

/-- The cut theorem for complete texts: the blocks above the cut stay, and so do their
definitions. The text below it is read alone. -/
theorem blocks_cut (plain : context.column = none)
    (shown : parse context unicode links (raws Token.raw tokens ++ tail) = tokens ++ rest)
    (h : Cut.splits Token.kind Token.raw (fun _ => false) Token.isDefinition fenced tokens
      (rest.head?.map Token.kind) tail = true)
    (next : Cut.follows letterLike (raws Token.raw tokens) tail other = true)
    (free : Cut.closed (raws Token.raw tokens) = true ∨ Cut.fits other = true) :
    (blocks context unicode (raws Token.raw tokens)).1.map (fill (inline unicode links)) = tokens ∧
    blocks context unicode (raws Token.raw tokens ++ other) =
      ((blocks context unicode (raws Token.raw tokens)).1 ++ (blocks context unicode other).1,
        (blocks context unicode (raws Token.raw tokens)).2 ++ (blocks context unicode other).2) := by
  generalize size : (raws Token.raw tokens ++ tail).length + other.length = n
  rw [length_append] at size
  unfold parse at shown
  rw [blocks_level unicode (n := n) (by rw [length_append]; omega)] at shown
  rw [blocks_level unicode (n := n) (src := raws Token.raw tokens) (by omega),
    blocks_level unicode (n := n) (src := raws Token.raw tokens ++ other) (by rw [length_append]; omega),
    blocks_level unicode (n := n) (src := other) (by omega)]
  obtain ⟨first, below, split, same, sameRest⟩ := map_eq_append_iff.mp shown
  have raw : Token.raw ∘ fill (inline unicode links) = Token.raw := funext (fill_raw _)
  have kind : Token.kind ∘ fill (inline unicode links) = Token.kind :=
    funext fun t => by simp [Token.kind, fill_info]
  have defines : Token.isDefinition ∘ fill (inline unicode links) = Token.isDefinition :=
    funext fun t => by simp [Token.isDefinition, fill_info]
  have text : raws Token.raw tokens = raws Token.raw first := by rw [← same, Cut.raws_map, raw]
  rw [text] at split next free ⊢
  rw [← same, Cut.splits_map, raw, kind, defines] at h
  have head : rest.head?.map Token.kind = below.head?.map Token.kind := by
    rw [← sameRest, head?_map, Option.map_map, kind]
  rw [head] at h
  obtain ⟨one, two⟩ := run_cut (level_steady unicode n) plain split h (.inr next) free
  exact ⟨by rw [one, same], by rw [two, one]⟩

end

/-- Marked as the theorems see it, for a document and for the inside of an item or a quote. The
fields are functions of the model, and the laws are theorems. The stream can count the labels in
a list as it likes. -/
def reader (context : Context) (plain : context.column = none) (unicode : Unicode)
    (fenced : Token → Nat) : Cut.Reader Token Links where
  parse := parse context unicode
  defs := definitions context unicode
  empty := []
  merge := (· ++ ·)
  kind := Token.kind
  raw := Token.raw
  leaks _ := false
  defines := Token.isDefinition
  fenced := fenced
  letter := letterLike
  quiet := definitions_quiet context unicode
  merge_empty := append_nil
  empty_merge := nil_append
  merge_assoc := append_assoc
  keep links tokens rest tail other shown h next free := by
    obtain ⟨one, two⟩ := blocks_cut plain shown h next free
    exact ⟨by rw [parse, two, map_append, one]; rfl, by rw [definitions, two]; rfl⟩
  join links tokens rest tail other shown h next free safe l := by
    obtain ⟨one, two⟩ := blocks_cut plain shown h next free
    refine ⟨by rw [parse, two, map_append]; rfl, ?_⟩
    rw [← one] at safe
    simp only [parse, all_map] at safe ⊢
    refine Eq.trans (congrArg (fun p => all _ p) (funext fun t => ?_)) safe
    simp [Cut.linkable, fill_raw, Token.kind, fill_info]

/-- `lex` of the theorems is `lex` of the model. -/
theorem reader_lex (unicode : Unicode) (fenced : Token → Nat) (src : Text) :
    (reader {} rfl unicode fenced).lex src = (lex unicode src, definitions {} unicode src) := rfl

end Incremental.Marked
