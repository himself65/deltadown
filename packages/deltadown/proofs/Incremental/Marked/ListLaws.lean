import Incremental.Marked.ListBody
import Incremental.Marked.QuoteLaws

/-!
# The laws of lists and quotes

`Lists.Laws` is what the paths for lists and quotes assume about Marked. Here all of it is proved
for the model, in a document and inside of other lists and quotes.
-/
namespace Incremental.Marked
open List

section
variable (context : Context) (plain : context.column = none) {unicode : Unicode} (sound : unicode.Sound)
  (fenced : Token → Nat)

def listLaws : Lists.Laws (grammarIn context plain sound fenced) Token where
  quoted := grammarIn { context with top := true, inQuote := true } plain sound fenced
  inner := grammarIn { context with top := false } plain sound fenced
  quote raw text tokens := .node raw (.quote text) tokens
  list := listBlock
  space := spaceToken
  emit := emitItem context unicode
  promote := looseItem
  find := findList context unicode
  gap := gapIn context unicode
  item := plainItem
  quotes links raw mode text more h none := by
    have read := scan_blocks (unicode := unicode) plain more h
    have none : definitions { context with top := true, inQuote := true } unicode text = [] := none
    constructor
    · show parse context unicode links raw = _
      unfold parse
      rw [read]
      simp only [map_cons, map_nil, fill, Info.job, fillAll_eq]
      rfl
    · show definitions context unicode raw = []
      unfold definitions at none ⊢
      rw [read]; exact none
  shown links _ _ found := list_shown plain found links
  partition _ _ found := list_partition plain found
  promotes := list_promotes
  split _ _ _ _ _ _ one rows rest pre _ two _ _ none₁ none₂ :=
    ⟨findList_split plain one rows rest pre two, split_defs plain one rows rest pre two none₁ none₂⟩
  body links _ _ _ mark tab full first free none := by
    obtain ⟨found, token, defs⟩ := list_body plain mark tab full first free
    exact ⟨found, token links, defs none⟩
  next links bullet text line after isBullet prose single first last free none word clean found := by
    have single : 10 ∉ text := fun member => by
      have := any_eq_false.mp single 10 member; simp at this
    have clean : 91 ∉ line := fun member => by
      have := all_eq_true.mp clean 91 member; simp at this
    obtain ⟨found, token, defs⟩ := list_next sound plain isBullet prose single first last free clean found
    exact ⟨found, token links, defs⟩

include sound plain in
/-- The law in `Lists.Lines`: a line of prose in an item is one token of text. -/
theorem line_law (item : context.top = false) (links : Links) (raw : Text)
    (h : Quick.prose unicode.toUnicode raw = true) (single : 10 ∉ raw) (start : raw.head? ≠ some 32) :
    parse context unicode links raw = [.node raw (.textBlock raw raw) (inline unicode links raw)] ∧
      definitions context unicode raw = [] := by
  have read := line_item sound plain item h single start
  exact ⟨by rw [parse, read]; rfl, by rw [definitions, read]⟩

end

end Incremental.Marked
