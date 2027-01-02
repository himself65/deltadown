import Incremental.Fence
import Incremental.Marked.Html

/-!
# HTML reuse in `src/render.ts`

The renderer keeps the HTML of a token with the object that the token is, so here each object has a
number. A snapshot never changes, and a later snapshot can have the same objects. An open code block
and an open paragraph are new objects after every write. For them the renderer keeps the HTML of the
part that stays.
-/
namespace Incremental.Render
open List Marked

/-- A token as an object of JavaScript. Two objects with one number are the same. `rows` is the
number of its array of rows, if it is a table. -/
inductive Object where
  | node (id rows : Nat) (raw : Text) (info : Info) (children : List Object)

def Object.id : Object → Nat
  | .node id .. => id

mutual
def Object.token : Object → Token
  | .node _ _ raw info children => .node raw info (tokens children)

def tokens : List Object → List Token
  | [] => []
  | o :: objects => o.token :: tokens objects
end

theorem tokens_eq (objects : List Object) : tokens objects = objects.map Object.token := by
  induction objects with
  | nil => rw [tokens]; rfl
  | cons o objects ih => rw [tokens, ih]; rfl

/-- `RenderTail`: the block that is still open. -/
inductive Tail where
  /-- A code block, and the object that stays the same while it grows. -/
  | fence (block identity : Nat)
  /-- A paragraph, and how many of its tokens can stay. -/
  | spans (block stop : Nat)

/-- What `tables` keeps for a header. `body` has all rows but the last. -/
structure Drawn where
  head : Text
  rows : Nat
  items : List Nat
  body : Text
  html : Text

/-- `RenderCache` -/
structure Cache where
  blocks : Nat → Option Text := fun _ => none
  tables : Nat → Option Drawn := fun _ => none
  fences : Nat → Option (Nat × Text) := fun _ => none
  spans : Nat → Option (Nat × Text) := fun _ => none

def put {β : Type} (map : Nat → Option β) (key : Nat) (value : β) : Nat → Option β :=
  fun n => if n = key then some value else map n

abbrev Draw := StateM Cache

/-- The HTML that is there for this object, or else this one. -/
def cached (id : Nat) (draw : Draw Text) : Draw Text := fun cache =>
  match cache.blocks id with
  | some html => (html, cache)
  | none => draw cache

def keep (id : Nat) (draw : Draw Text) : Draw Text := fun cache =>
  let (html, cache) := draw cache
  (html, { cache with blocks := put cache.blocks id html })

/-- `code` for the open block. Only the new text is escaped. -/
def drawFence (identity : Nat) (text : Text) (lang : Option Text) : Draw Text := fun cache =>
  let (start, html) := (cache.fences identity).getD (0, [])
  if text.length < start then (codeHtml text lang, cache) else
    let html := html ++ escapeAll (text.drop start)
    (codeTags lang (finishCode html), { cache with fences := put cache.fences identity (text.length, html) })

/-- `paragraph` for the open block. `first` is the object of its first token. -/
def drawSpans (first stop : Nat) (children : List Token) : Draw Text := fun cache =>
  let (start, html) := (cache.spans first).getD (0, [])
  if stop < start then (paragraphTags (htmlAll children), cache) else
    let html := html ++ htmlAll ((children.take stop).drop start)
    (paragraphTags (html ++ htmlAll (children.drop stop)),
      if start < stop then { cache with spans := put cache.spans first (stop, html) } else cache)

/-- The rows behind the first `kept`, whose HTML is `body`. The last row stays out of the next `body`. -/
def drawRows (head : Object) (array : Nat) (rows : List Object) (header : Text) (kept : Nat) (body : Text) :
    Draw Text := fun cache =>
  let body := body ++ htmlAll (tokens (rows.dropLast.drop kept))
  let html := tableTags header (body ++ htmlAll (tokens rows.getLast?.toList))
  (html, { cache with tables := put cache.tables head.id ⟨header, array, rows.map Object.id, body, html⟩ })

/-- `table`. Only the last row can change while the table grows. -/
def drawTable (head : Object) (array : Nat) (rows : List Object) : Draw Text := fun cache =>
  match cache.tables head.id with
  | none => drawRows head array rows head.token.html 0 [] cache
  | some last =>
    if last.rows = array then (last.html, cache) else
      let count := last.items.length - 1
      if last.items.length ≤ rows.length ∧ (rows.map Object.id).take count = last.items.take count then
        drawRows head array rows last.head count last.body cache
      else drawRows head array rows last.head 0 [] cache

mutual
/-- `SnapshotRenderer`: what the parser calls for this object. -/
def Object.draw (tail : Option Tail) : Object → Draw Text
  | .node id rows raw info children => match info with
    | .code text lang =>
      let other := cached id (keep id (pure (codeHtml text lang)))
      match tail with
      | some (.fence block identity) => if block = id then drawFence identity text lang else other
      | _ => other
    | .heading .. => cached id (keep id (pure (Token.node raw info (tokens children)).html))
    | .quote .. => cached id (keep id do return quoteTags (← drawAll tail children))
    | .list start _ => cached id (keep id do return listTags start (← drawAll tail children))
    | .item .. => cached id (keep id do return itemTags (← drawAll tail children))
    | .paragraph .. =>
      let other := keep id (pure (Token.node raw info (tokens children)).html)
      cached id (match tail, children with
        | some (.spans block stop), first :: _ =>
          if block = id then drawSpans first.id stop (tokens children) else other
        | _, _ => other)
    | .table _ => match children with
      | head :: more => drawTable head rows more
      | [] => pure (Token.node raw info []).html
    | _ => pure (Token.node raw info (tokens children)).html

def drawAll (tail : Option Tail) : List Object → Draw Text
  | [] => pure []
  | o :: objects => do return (← o.draw tail) ++ (← drawAll tail objects)
end

/-! ## Reuse changes nothing -/

mutual
def decideToken : (a b : Token) → Decidable (a = b)
  | .node raw info children, .node raw' info' children' => match decideTokens children children' with
    | isTrue same => decidable_of_iff (raw = raw' ∧ info = info') (by simp [same])
    | isFalse other => isFalse (by simp [other])

def decideTokens : (a b : List Token) → Decidable (a = b)
  | [], [] => isTrue rfl
  | [], _ :: _ => isFalse nofun
  | _ :: _, [] => isFalse nofun
  | a :: as, b :: bs => match decideToken a b, decideTokens as bs with
    | isTrue x, isTrue y => isTrue (by rw [x, y])
    | isFalse x, _ => isFalse (by simp [x])
    | _, isFalse y => isFalse (by simp [y])
end

instance : DecidableEq Token := decideToken

/-- What the objects of a stream are. A snapshot never changes, so each object is one token, and
each array has the same rows. -/
structure World where
  token : Nat → Token
  rows : Nat → List Nat
  /-- A text that starts with every text that this open code block had. -/
  fence : Nat → Text
  /-- Tokens that start with all those that could stay in an open paragraph with this first token. -/
  spans : Nat → List Token

variable (w : World) (tail : Option Tail)

mutual
/-- Whether this object and all objects in it are of this world. This can be computed. -/
def Object.fits : Object → Bool
  | .node id rows raw info children =>
    w.token id = .node raw info (tokens children) &&
    (match info with
      | .table _ => decide (w.rows rows = (children.drop 1).map Object.id)
      | _ => true) &&
    (match tail, info, children with
      | some (.fence block identity), .code text _, _ => decide (block = id → text <+: w.fence identity)
      | some (.spans block stop), .paragraph .., first :: _ => decide (block = id →
        stop ≤ children.length ∧ (tokens children).take stop <+: w.spans first.id)
      | _, _, _ => true) &&
    allFit children

def allFit : List Object → Bool
  | [] => true
  | o :: objects => o.fits && allFit objects
end

/-- All HTML in the cache is what a new renderer writes. -/
structure Valid (cache : Cache) : Prop where
  blocks : ∀ {id html}, cache.blocks id = some html → html = (w.token id).html
  tables : ∀ {id last}, cache.tables id = some last → last.head = (w.token id).html ∧
    w.rows last.rows = last.items ∧ last.body = htmlAll (last.items.dropLast.map w.token) ∧
    last.html = tableTags last.head (htmlAll (last.items.map w.token))
  fences : ∀ {id start html}, cache.fences id = some (start, html) → html = escapeAll ((w.fence id).take start)
  spans : ∀ {id start html}, cache.spans id = some (start, html) → html = htmlAll ((w.spans id).take start)

theorem valid_empty : Valid w {} where
  blocks h := nomatch h
  tables h := nomatch h
  fences h := nomatch h
  spans h := nomatch h

/-- This writes the HTML with any such cache, and leaves one. -/
def Draws (draw : Draw Text) (html : Text) : Prop :=
  ∀ cache, Valid w cache → (draw cache).1 = html ∧ Valid w (draw cache).2

variable {w tail}

theorem put_some {β : Type} {map : Nat → Option β} {key n : Nat} {value b : β}
    (h : put map key value n = some b) : (n = key ∧ b = value) ∨ map n = some b := by
  unfold put at h
  split at h
  · exact .inl ⟨‹_›, (Option.some.inj h).symm⟩
  · exact .inr h

theorem htmlAll_eq (ts : List Token) : htmlAll ts = ts.flatMap Token.html := by
  induction ts with
  | nil => rw [htmlAll]; rfl
  | cons t ts ih => rw [htmlAll, ih]; rfl

theorem htmlAll_append (a b : List Token) : htmlAll (a ++ b) = htmlAll a ++ htmlAll b := by
  simp [htmlAll_eq]

/-- The first part from the cache and the rest of the new text are the whole text. -/
theorem resume {α : Type} {f : List α → Text} (append : ∀ a b, f (a ++ b) = f a ++ f b) {new all : List α}
    (known : new <+: all) {start : Nat} (less : start ≤ new.length) :
    f (all.take start) ++ f (new.drop start) = f new := by
  obtain ⟨more, rfl⟩ := known
  rw [take_append_of_le_length less, ← append, take_append_drop]

theorem escapeAll_append (a b : Text) : escapeAll (a ++ b) = escapeAll a ++ escapeAll b := flatMap_append

theorem entity_end {u : UInt16} {e : Text} (h : entity u = some e) : u ≠ 10 ∧ ∃ front, e = front ++ [59] := by
  rw [← getLast?_eq_some_iff]
  unfold entity at h
  repeat' split at h
  all_goals first
    | contradiction
    | (have eq := beq_iff_eq.mp ‹_›
       subst eq; cases h
       exact ⟨by decide, by decide⟩)

/-- An LF stays an LF, and nothing else ends with one after the escapes. So the LF at the end of
code can be added before them or after them. -/
theorem finish_escape (text : Text) : finishCode (escapeAll text) = escapeAll (finishCode text) := by
  rcases eq_nil_or_concat text with rfl | ⟨front, u, rfl⟩
  · rfl
  have one (v : UInt16) (rest : Text) : escapeAll (v :: rest) = (entity v).getD [v] ++ escapeAll rest :=
    flatMap_cons
  have nil : escapeAll [] = [] := rfl
  have lf : entity 10 = none := by decide
  unfold finishCode
  rw [concat_eq_append, escapeAll_append, one]
  cases h : entity u with
  | none => by_cases eq : u = 10 <;> simp [eq, escapeAll_append, one, nil, lf, h]
  | some e =>
    obtain ⟨other, front, rfl⟩ := entity_end h
    simp [other, escapeAll_append, one, nil, lf, h]

theorem draws_pure (html : Text) : Draws w (pure html) html := fun _ valid => ⟨rfl, valid⟩

theorem draws_map {draw : Draw Text} {html : Text} (right : Draws w draw html) (f : Text → Text) :
    Draws w (do return f (← draw)) (f html) := fun cache valid =>
  ⟨congrArg f (right cache valid).1, (right cache valid).2⟩

theorem draws_keep {id : Nat} {draw : Draw Text} {html : Text} (known : (w.token id).html = html)
    (right : Draws w draw html) : Draws w (keep id draw) html := fun cache valid => by
  obtain ⟨same, valid⟩ := right cache valid
  refine ⟨same, { valid with blocks := fun h => ?_ }⟩
  rcases put_some h with ⟨rfl, rfl⟩ | h
  · rw [same, known]
  · exact valid.blocks h

theorem draws_cached {id : Nat} {draw : Draw Text} {html : Text} (known : (w.token id).html = html)
    (right : Draws w draw html) : Draws w (cached id draw) html := fun cache valid => by
  unfold cached
  split
  · rename_i h; exact ⟨(valid.blocks h).trans known, valid⟩
  · exact right cache valid

/-- Without HTML in the cache, this is right too. -/
theorem kept_right {map : Nat → Option (Nat × Text)} {key : Nat} {f : Nat → Text} (empty : f 0 = [])
    (right : ∀ {start html}, map key = some (start, html) → html = f start) :
    ((map key).getD (0, [])).2 = f ((map key).getD (0, [])).1 := by
  cases h : map key with
  | none => exact empty.symm
  | some pair => exact right h

theorem draws_fence {identity : Nat} {text : Text} (lang : Option Text) (known : text <+: w.fence identity) :
    Draws w (drawFence identity text lang) (codeHtml text lang) := fun cache valid => by
  have kept := kept_right (f := fun start => escapeAll ((w.fence identity).take start)) rfl valid.fences
  unfold drawFence
  generalize (cache.fences identity).getD (0, []) = pair at kept
  obtain ⟨start, html⟩ := pair
  dsimp only at kept ⊢
  split
  · exact ⟨rfl, valid⟩
  · rename_i less
    rw [kept, resume escapeAll_append known (Nat.not_lt.mp less)]
    refine ⟨congrArg (codeTags lang) (finish_escape text), { valid with fences := fun h => ?_ }⟩
    rcases put_some h with ⟨rfl, same⟩ | h
    · cases same
      rw [← prefix_iff_eq_take.mp known]
    · exact valid.fences h

theorem draws_spans {first stop : Nat} {children : List Token} (inside : stop ≤ children.length)
    (known : children.take stop <+: w.spans first) :
    Draws w (drawSpans first stop children) (paragraphTags (htmlAll children)) := fun cache valid => by
  have kept := kept_right (f := fun start => htmlAll ((w.spans first).take start)) rfl valid.spans
  unfold drawSpans
  generalize (cache.spans first).getD (0, []) = pair at kept
  obtain ⟨start, html⟩ := pair
  dsimp only at kept ⊢
  split
  · exact ⟨rfl, valid⟩
  · rename_i less
    have size : (children.take stop).length = stop := length_take_of_le inside
    rw [kept, resume htmlAll_append known (by rw [size]; exact Nat.not_lt.mp less)]
    refine ⟨by rw [← htmlAll_append, take_append_drop], ?_⟩
    split
    · refine { valid with spans := fun h => ?_ }
      rcases put_some h with ⟨rfl, same⟩ | h
      · cases same
        have all := prefix_iff_eq_take.mp known
        rw [size] at all
        rw [← all]
      · exact valid.spans h
    · exact valid

theorem dropLast_last {α : Type} (l : List α) : l.dropLast ++ l.getLast?.toList = l := by
  rcases eq_nil_or_concat l with rfl | ⟨front, a, rfl⟩ <;> simp

section Table
variable {head : Object} {array : Nat} {objects : List Object} (isHead : w.token head.id = head.token)
  (isRows : w.rows array = objects.map Object.id) (each : ∀ o ∈ objects, w.token o.id = o.token)
include each

theorem tokens_known {some : List Object} (sub : some ⊆ objects) : (some.map Object.id).map w.token = tokens some := by
  rw [tokens_eq, map_map]
  exact map_congr_left fun o h => each o (sub h)

include isHead isRows

theorem draws_rows {header body : Text} {kept : Nat} (same : header = head.token.html)
    (done : body = htmlAll (tokens (objects.dropLast.take kept))) :
    Draws w (drawRows head array objects header kept body)
      (tableTags head.token.html (htmlAll (tokens objects))) := fun cache valid => by
  have front : body ++ htmlAll (tokens (objects.dropLast.drop kept)) = htmlAll (tokens objects.dropLast) := by
    simp only [done, tokens_eq, ← htmlAll_append, ← map_append, take_append_drop]
  have whole : htmlAll (tokens objects.dropLast) ++ htmlAll (tokens objects.getLast?.toList) =
      htmlAll (tokens objects) := by
    simp only [tokens_eq, ← htmlAll_append, ← map_append, dropLast_last]
  unfold drawRows
  simp only [front, whole, same, true_and]
  refine { valid with tables := fun h => ?_ }
  rcases put_some h with ⟨rfl, rfl⟩ | h
  · refine ⟨by rw [isHead], isRows, ?_, by rw [tokens_known each (Subset.refl _)]⟩
    rw [← map_dropLast, tokens_known each (dropLast_subset _)]
  · exact valid.tables h

theorem draws_table :
    Draws w (drawTable head array objects) (tableTags head.token.html (htmlAll (tokens objects))) :=
  fun cache valid => by
  have rows {header body : Text} {kept : Nat} (same : header = head.token.html)
      (done : body = htmlAll (tokens (objects.dropLast.take kept))) :=
    draws_rows isHead isRows each same done cache valid
  unfold drawTable
  split
  · exact rows rfl (by simp [tokens_eq, htmlAll_eq])
  · rename_i last found
    obtain ⟨header, items, body, html⟩ := valid.tables found
    rw [isHead] at header
    dsimp only
    split
    · rename_i same
      rw [← items, same, isRows, tokens_known each (Subset.refl _), header] at html
      exact ⟨html, valid⟩
    · split
      · rename_i kept
        refine rows header (body.trans (congrArg htmlAll ?_))
        have cut : last.items.dropLast = (objects.dropLast.take (last.items.length - 1)).map Object.id := by
          rw [dropLast_eq_take, ← kept.2, ← map_take, dropLast_eq_take, take_take,
            Nat.min_eq_left (Nat.sub_le_sub_right kept.1 1)]
        rw [cut, tokens_known each ((take_subset _ _).trans (dropLast_subset _))]
      · exact rows header (by simp [tokens_eq, htmlAll_eq])

end Table

theorem fits_known : ∀ {o : Object}, o.fits w tail → w.token o.id = o.token
  | .node .., inside => by
    simp only [Object.fits, Bool.and_eq_true, decide_eq_true_eq] at inside
    exact inside.1.1.1

theorem allFit_known {objects : List Object} (inside : allFit w tail objects) :
    ∀ o ∈ objects, w.token o.id = o.token := by
  induction objects with
  | nil => simp
  | cons o objects ih =>
    rw [allFit, Bool.and_eq_true] at inside
    exact forall_mem_cons.mpr ⟨fits_known inside.1, ih inside.2⟩

mutual
theorem Object.draws : ∀ o : Object, o.fits w tail → Draws w (o.draw tail) o.token.html
  | .node id rows raw info children, inside => by
    simp only [Object.fits, Bool.and_eq_true, decide_eq_true_eq] at inside
    obtain ⟨⟨⟨self, table⟩, ends⟩, inside⟩ := inside
    have known := congrArg Token.html self
    have inner := draws_all children inside
    rw [Object.draw.eq_def, Object.token]
    cases info <;> dsimp only at table ends ⊢
    case code text lang =>
      have other := draws_cached known (draws_keep known (draws_pure _))
      rw [Token.html] at other ⊢
      split
      · split
        · exact draws_fence lang (of_decide_eq_true ends ‹_›)
        · exact other
      · exact other
    case heading => exact draws_cached known (draws_keep known (draws_pure _))
    case quote =>
      rw [Token.html] at known ⊢
      exact draws_cached known (draws_keep known (draws_map inner quoteTags))
    case list start _ =>
      rw [Token.html] at known ⊢
      exact draws_cached known (draws_keep known (draws_map inner (listTags start)))
    case item =>
      rw [Token.html] at known ⊢
      exact draws_cached known (draws_keep known (draws_map inner itemTags))
    case paragraph =>
      have other := draws_keep known (draws_pure _)
      refine draws_cached known ?_
      split
      · split
        · obtain ⟨less, run⟩ := of_decide_eq_true ends ‹_›
          rw [Token.html]
          exact draws_spans (by rw [tokens_eq, length_map]; exact less) run
        · exact other
      · exact other
    case table =>
      cases children with
      | nil => exact draws_pure _
      | cons head more =>
        rw [allFit, Bool.and_eq_true] at inside
        rw [tokens, Token.html]
        exact draws_table (fits_known inside.1) (of_decide_eq_true table) (allFit_known inside.2)
    all_goals exact draws_pure _

theorem draws_all : ∀ objects, allFit w tail objects → Draws w (drawAll tail objects) (htmlAll (tokens objects))
  | [], _ => by rw [drawAll, tokens, htmlAll]; exact draws_pure _
  | o :: objects, inside => fun cache valid => by
    rw [allFit, Bool.and_eq_true] at inside
    obtain ⟨one, valid⟩ := o.draws inside.1 cache valid
    obtain ⟨more, valid⟩ := draws_all objects inside.2 _ valid
    rw [drawAll, tokens, htmlAll, ← one, ← more]
    exact ⟨rfl, valid⟩
end

/-- What the renderer gets for one call of `parse`. -/
abbrev Frame := Option Tail × List Object

/-- The HTML of these calls, one after another with the same cache. -/
def drawEach : List Frame → Draw (List Text)
  | [] => pure []
  | (tail, objects) :: frames => do return (← drawAll tail objects) :: (← drawEach frames)

/-- With the cache, every call gives the HTML that a renderer without one writes for its tokens. -/
theorem every_render {frames : List Frame} (inside : ∀ frame ∈ frames, allFit w frame.1 frame.2) :
    (drawEach frames {}).1 = frames.map fun frame => htmlAll (tokens frame.2) := by
  suffices ∀ cache, Valid w cache → (drawEach frames cache).1 = frames.map fun frame => htmlAll (tokens frame.2) from
    this _ (valid_empty w)
  induction frames with
  | nil => exact fun _ _ => rfl
  | cons frame frames ih =>
    intro cache valid
    obtain ⟨one, valid⟩ := draws_all frame.2 (inside _ mem_cons_self) cache valid
    have more := ih (fun f h => inside f (mem_cons_of_mem _ h)) _ valid
    rw [map_cons, ← one, ← more]
    rfl

/-- The text of an open code block only grows. So there is a text as in `World.fence`. -/
theorem fence_grows (header body chunk : Fence.Text) :
    (Fence.parseOpen header body).text <+: (Fence.parseOpen header (body ++ chunk)).text := by
  rw [← Fence.write_correct]
  unfold Fence.write
  split
  · exact prefix_rfl
  · exact ⟨_, (append_assoc ..).symm⟩

end Incremental.Render
