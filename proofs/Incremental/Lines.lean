import Std

/-!
# Single-line blocks and LF ownership

Split an already normalized suffix at each LF. The empty field between
two LFs becomes a space token. A single terminal LF belongs to the outer
block raw only. The line parser computes the payload (including any
heading or quote conversion) without that LF.
-/
namespace Incremental.Lines

abbrev Text := List UInt16
variable {α : Type}

inductive Token (α : Type) where
  | block (raw : Text) (payload : α)
  | gap
  deriving DecidableEq

def Token.raw : Token α → Text
  | .block src _ => src
  | .gap => [10, 10]

def Token.payload : Token α → Option α
  | .block _ body => some body
  | .gap => none

variable (eligible : Text → Bool) (parse : Text → α)

def assemble : List Text → Option (List (Token α))
  | [] => none
  | [line] =>
    if line.isEmpty then some []
    else if eligible line then some [.block line (parse line)] else none
  | line :: separator :: rest =>
    if line.isEmpty || !separator.isEmpty || !eligible line then none
    else if rest.isEmpty then some [.block (line ++ [10]) (parse line)]
    else (assemble rest).map (.block line (parse line) :: .gap :: ·)

private theorem assemble_correct (fields : List Text) {tokens : List (Token α)}
    (accepted : assemble eligible parse fields = some tokens) :
    tokens.flatMap Token.raw = List.intercalate [10] fields ∧
    tokens.filterMap Token.payload = (fields.filter (· != [])).map parse := by
  induction fields using assemble.induct eligible generalizing tokens with
  | case1 | case2 | case3 | case4 | case5 =>
    simp_all [assemble] <;> subst tokens <;> simp [Token.payload, Token.raw]
  | case6 line separator rest valid empty =>
    simp at valid empty
    obtain ⟨⟨nonempty, rfl⟩, ok⟩ := valid
    subst rest
    simp_all [assemble, List.intercalate_cons_cons]
    subst tokens
    simp [Token.payload, Token.raw]
  | case7 line separator rest valid more ih =>
    rw [assemble, ite_eq_right valid, ite_eq_right more] at accepted
    obtain ⟨tail, ok, rfl⟩ := Option.map_eq_some_iff.mp accepted
    obtain ⟨exactRaw, exactBody⟩ := ih ok
    simp at valid
    obtain ⟨⟨nonempty, rfl⟩, _⟩ := valid
    cases rest with
    | nil => contradiction
    | cons next more => simp [Token.raw, Token.payload, List.intercalate_cons_cons,
        List.filterMap_cons, exactRaw, exactBody, nonempty]

theorem partition {src : Text} {tokens : List (Token α)}
    (accepted : assemble eligible parse (src.splitOn 10) = some tokens) :
    tokens.flatMap Token.raw = src ∧
    tokens.filterMap Token.payload = ((src.splitOn 10).filter (· != [])).map parse := by
  simpa [List.intercalate_splitOn] using assemble_correct eligible parse _ accepted

/-- The raw token absorbs a single LF. Its payload remains identical. -/
theorem terminal {line : Text} (single : 10 ∉ line) (nonempty : line ≠ [])
    (allowed : eligible line) :
    assemble eligible parse (line.splitOn 10) = some [.block line (parse line)] ∧
    assemble eligible parse ((line ++ [10]).splitOn 10) =
      some [.block (line ++ [10]) (parse line)] := by
  rw [List.splitOn_eq_singleton single, List.splitOn_append_cons_self_of_not_mem single]
  simp [assemble, nonempty, allowed]

/-- On the second LF, the original single-line raw is restored and both
LFs form one gap token. An ineligible continuation rejects the whole run. -/
theorem gap {line : Text} (single : 10 ∉ line) (nonempty : line ≠ [])
    (allowed : eligible line) (rest : Text) :
    assemble eligible parse ((line ++ 10 :: 10 :: rest).splitOn 10) =
      (assemble eligible parse (rest.splitOn 10)).map (.block line (parse line) :: .gap :: ·) := by
  have second : (10 :: rest).splitOn 10 = [] :: rest.splitOn 10 :=
    List.splitOn_append_cons_self_of_not_mem (xs := []) (by simp) rest
  rw [List.splitOn_append_cons_self_of_not_mem single, second]
  simp [assemble, nonempty, allowed, List.splitOn_ne_nil]

-- A quoted line keeps its inner raw free of the terminal LF.
example : assemble (fun _ => true) (List.drop 2) ([62, 32, 65, 10].splitOn 10) =
    some [.block [62, 32, 65, 10] [65]] := by decide

example : assemble (fun _ => true) id ([65, 10, 10, 66, 10].splitOn 10) =
    some [.block [65] [65], .gap, .block [66, 10] [66]] := by decide

example : assemble (fun _ => true) id ([65, 10, 66].splitOn 10) = none := by decide

end Incremental.Lines
