import Incremental.BlockCuts
import Incremental.TextHead

/-!
# Locating the last word and rebuilding a suffix

The word rule examines two UTF-16 units. It has no lookbehind and can
inspect only the second unit in its lookahead. These laws compare a
two-unit slice with matching at a specified index. They do not apply
to a Unicode-scalar expression or an expression using more context.

The suffix is an ordinary dense token array. A pending tag is an atom
for coalescing, even though its runtime type is text. The caller supplies
a stable inline cut and the freshly parsed suffix.
-/
namespace Incremental.InlineReplay
open TextHead (Text Span State)

abbrev Pair := UInt16 → UInt16 → Bool

def word (a b : UInt16) : Bool :=
  let marks := "，。、：；！？（）《》“”".toList.map (fun c => c.val.toUInt16)
  let excluded : Text := [119, 87, 92, 96, 91, 42, 95, 126, 60]
  !BlockCuts.space b && (a == 32 || a == 10 ||
    (marks.contains a && !(0xfe00 ≤ b && b ≤ 0xfe0f) && !(excluded.contains b)))

def sliced (test : Pair) (src : Text) (i : Nat) : Bool :=
  match (src.drop i).take 2 with
  | [a, b] => test a b
  | _ => false

def indexed (test : Pair) (src : Text) (i : Nat) : Bool :=
  match src[i]?, src[i+1]? with
  | some a, some b => test a b
  | _, _ => false

theorem window (test : Pair) (src : Text) (i : Nat) :
    indexed test src i = sliced test src i := by
  have first : src[i]? = (src.drop i)[0]? := by simp
  have second : src[i+1]? = (src.drop i)[1]? := by simp
  unfold indexed sliced
  rw [first, second]
  cases src.drop i with
  | nil => rfl
  | cons a rest => cases rest <;> rfl

/-- The candidate word starts at i+1, after the left unit of its window. -/
def search (check : Nat → Bool) : Nat → Nat
  | 0 => 0
  | i + 1 => if check i then i + 1 else search check i

def lastWord (src : Text) (limit : Nat) :=
  search (indexed word src) (min limit (src.length - 1))

theorem last_correct (src : Text) (limit : Nat) :
    lastWord src limit = search (sliced word src) (min limit (src.length - 1)) := by
  rw [lastWord, funext (window word src)]

variable {α : Type}

/-- Copy the prefix once and push dense suffix entries in order. -/
def appendFrom (out : Array α) (suffix : List α) (start : Nat) : List α :=
  ((suffix.drop start).foldl Array.push out).toList

theorem append_correct (out : Array α) (suffix : List α) (start : Nat) :
    appendFrom out suffix start = out.toList ++ suffix.drop start := by
  simp [appendFrom]

def conflict (s : State) : List Span → Bool
  | .text first :: _ => first.text != first.raw && s.head.contains 38
  | _ => false

/-- The cut in `advance` saves a literal head, represented by a single
sequence of units. A literal suffix can reuse the entire raw result. -/
def merge (s : State) (first : TextHead.Run) : TextHead.Run :=
  let raw := s.head ++ first.raw
  let text := if first.text = first.raw then raw else s.head ++ first.text
  ⟨raw, text, s.escaped⟩

theorem merge_correct (s : State) (first : TextHead.Run) :
    merge s first = ⟨s.head ++ first.raw, s.head ++ first.text, s.escaped⟩ := by
  by_cases same : first.text = first.raw <;> simp [merge, same]

def replay (old : List Span) (index : Nat) (head : Option State)
    (suffix : List Span) : Option (List Span) :=
  let out := (old.take index).toArray
  match head with
  | none => some (appendFrom out suffix 0)
  | some s =>
    if conflict s suffix then none else
      match suffix with
      | .text first :: _ =>
        some (appendFrom (out.push (.text (merge s first))) suffix 1)
      | _ => some (appendFrom (out.push (.text ⟨s.head, s.head, s.escaped⟩)) suffix 0)

/-- Empty and atom-led suffixes keep the head separate. A text-led
suffix consumes the first entry once and preserves the old escaped flag.
An entity conflict still declines the entire inline update. -/
theorem replay_correct (old : List Span) (index : Nat) (head : Option State)
    (suffix : List Span) :
    replay old index head suffix =
      match head with
      | none => some (old.take index ++ suffix)
      | some s => if conflict s suffix then none
        else some (old.take index ++ TextHead.resume s suffix) := by
  cases head with
  | none => simp [replay, append_correct]
  | some s =>
    cases suffix with
    | nil => simp [replay, append_correct, TextHead.resume]
    | cons first rest =>
      cases first with
      | text => simp [replay, append_correct, merge_correct, TextHead.resume_text]
      | atom => simp [replay, append_correct, TextHead.resume]

theorem coalesce_correct (old : List Span) (index : Nat) (s : State)
    (pieces : List Span) (safe : conflict s (TextHead.coalesce pieces) = false) :
    replay old index (some s) (TextHead.coalesce pieces) =
      some (old.take index ++
        TextHead.coalesce (.text ⟨s.head, s.head, s.escaped⟩ :: pieces)) := by
  simp [replay_correct, safe, TextHead.resume_correct]

end Incremental.InlineReplay
