import Lean
import Incremental.Marked.Tables
import Incremental.Render

/-!
Reads series of snapshots from standard input and draws them with the renderer in Lean.

The first line has the tables of Unicode for the characters in the documents. Every other line is
one stream with one cache. It has how many objects there are, and for each snapshot its text, the
block that is still open, and a tree with the numbers of its objects. The tokens of the snapshot
are those that the Lean model of Marked reads.

The answer says whether the objects are as `every_render` needs them. Then it has the HTML of each
snapshot, and all that is in the cache at the end.
-/
open Lean Incremental Marked Render

private def encode (t : Text) : Json := Json.str (String.ofList (t.map fun u =>
  Char.ofNat (if Plain.high u || Plain.low u then 0x100000 + u.toNat else u.toNat)))

private def decode (s : String) : Text := s.toList.map fun c =>
  (if 0x100000 ≤ c.toNat then c.toNat - 0x100000 else c.toNat).toUInt16

deriving instance FromJson for Tables

/-- The numbers of a token, of its array of rows and of the tokens in it. -/
inductive Numbers where
  | node (id rows : Nat) (children : List Numbers)

partial def Numbers.read : Json → Except String Numbers
  | .arr #[id, rows, .arr children] => return .node (← id.getNat?) (← rows.getNat?) (← children.toList.mapM read)
  | json => throw s!"not an object: {json}"

mutual
def number : Token → Numbers → Option Object
  | .node raw info children, .node id rows numbers => return .node id rows raw info (← numberAll children numbers)

def numberAll : List Token → List Numbers → Option (List Object)
  | [], [] => some []
  | t :: ts, n :: ns => return (← number t n) :: (← numberAll ts ns)
  | _, _ => none
end

def readTail : Json → Except String (Option Tail)
  | .null => return none
  | .arr #["fence", block, identity] => return some (.fence (← block.getNat?) (← identity.getNat?))
  | .arr #["spans", block, stop] => return some (.spans (← block.getNat?) (← stop.getNat?))
  | json => throw s!"not an open block: {json}"

def readFrame (unicode : Unicode) : Json → Except String Frame
  | .arr #[.str source, tail, .arr numbers] => do
    let numbers ← numbers.toList.mapM Numbers.read
    let some objects := numberAll (lexShared unicode (decode source) 20000).1 numbers
      | throw s!"not the tokens of the model: {source}"
    return (← readTail tail, objects)
  | json => throw s!"not a snapshot: {json}"

/-- What is known about the objects. -/
structure Found where
  token : Std.HashMap Nat Token := {}
  rows : Std.HashMap Nat (List Nat) := {}
  fence : Std.HashMap Nat Text := {}
  spans : Std.HashMap Nat (List Token) := {}

partial def Found.add (tail : Option Tail) (found : Found) : Object → Found
  | object@(.node id rows _ info children) =>
    let found := children.foldl (add tail) { found with token := found.token.insertIfNew id object.token }
    match tail, info, children with
    | _, .table _, _ => { found with rows := found.rows.insertIfNew rows ((children.drop 1).map Object.id) }
    | some (.fence block identity), .code text _, _ =>
      if block = id ∧ (found.fence.getD identity []).length ≤ text.length then
        { found with fence := found.fence.insert identity text } else found
    | some (.spans block stop), .paragraph .., first :: _ =>
      let run := (tokens children).take stop
      if block = id ∧ (found.spans.getD first.id []).length ≤ run.length then
        { found with spans := found.spans.insert first.id run } else found
    | _, _, _ => found

/-- If these snapshots are of any world, they are of this one. -/
def world (frames : List Frame) : World :=
  let found := frames.foldl (fun found (tail, objects) => objects.foldl (Found.add tail) found) {}
  { token := fun id => found.token.getD id (.node [] .space [])
    rows := fun id => found.rows.getD id []
    fence := fun id => found.fence.getD id []
    spans := fun id => found.spans.getD id [] }

/-- All HTML in the cache, by the number of the object. -/
def entries (count : Nat) (cache : Cache) : Json :=
  let all {β : Type} (map : Nat → Option β) (fields : β → List Json) : Json :=
    .arr ((List.range count).filterMap fun id => (map id).map fun b => .arr (toJson id :: fields b).toArray).toArray
  let part := fun (stop, html) => [toJson (α := Nat) stop, encode html]
  .arr #[all cache.blocks fun html => [encode html],
    all cache.tables fun t => [encode t.head, toJson t.rows, toJson t.items, encode t.body, encode t.html],
    all cache.fences part, all cache.spans part]

def main : IO Unit := do
  let stdin ← IO.getStdin
  let tables ← IO.ofExcept (Json.parse (← stdin.getLine) >>= fromJson? (α := Tables))
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let (count, frames) ← IO.ofExcept (Json.parse line >>= fromJson? (α := Nat × Array Json))
    let frames ← IO.ofExcept (frames.toList.mapM (readFrame tables.unicode))
    let w := world frames
    let fits := frames.all fun (tail, objects) => allFit w tail objects
    let (html, cache) := drawEach frames {}
    IO.println (Json.arr #[toJson fits, .arr (html.map encode).toArray, entries count cache]).compress
