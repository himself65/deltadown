import Incremental.Marked.LineItem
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
  quote raw text tokens := .node raw (.quote text (drawnAny tokens)) tokens
  list := listBlock
  space := spaceToken
  emit := emitItem context unicode
  promote := looseItem
  find := findList context unicode
  text raw := (itemAt context unicode raw).text
  gap := gapIn context unicode
  item := plainItem
  quotes links raw mode text more h none := by
    have read := scan_blocks (unicode := unicode) plain more h
    have none : definitions { context with top := true, inQuote := true } unicode text = [] := none
    constructor
    · show parse context unicode links raw = _
      unfold parse
      rw [read, show (grammarIn { context with top := true, inQuote := true } plain sound fenced).parse links text =
        fillAll (inline unicode links) (blocks { context with top := true, inQuote := true } unicode text).1 from
          (fillAll_eq ..).symm, fillAll_drawn]
      simp only [map_cons, map_nil, fill, Info.job]
    · show definitions context unicode raw = []
      unfold definitions at none ⊢
      rw [read]; exact none
  shown links _ _ found := list_shown plain found links
  partition _ _ found := list_partition plain found
  promotes := list_promotes
  twin := twin
  split _ _ _ _ _ _ one rows above rest same _ two _ none₁ none₂ :=
    ⟨findList_split plain one rows above rest same two, split_defs plain one rows above rest same two none₁ none₂⟩
  grow links _ _ _ _ _ _ found last grows tab projected rule free quiet none := by
    obtain ⟨found, token, defs⟩ := list_grow plain found last grows tab projected rule free quiet none
    exact ⟨found, token links, defs⟩
  next links bullet text line after isBullet prose single first last free none word clean found := by
    have single : 10 ∉ text := fun member => by
      have := any_eq_false.mp single 10 member; simp at this
    have clean : 91 ∉ line := fun member => by
      have := all_eq_true.mp clean 91 member; simp at this
    obtain ⟨found, token, defs⟩ := list_next sound plain isBullet prose single first last free clean found
    exact ⟨found, token links, defs⟩

end

end Incremental.Marked
