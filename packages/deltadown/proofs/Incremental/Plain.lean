import Incremental.HtmlOpener
import Incremental.Lookback

/-!
# A paragraph that is one line of plain text

`line` describes the text that Marked reads as one paragraph with one text
token: it starts with a letter and has only letters, marks, numbers and the
punctuation of `specials` in literals.ts. One opening `*`, `**`, `~~` or
backtick can occur after a space, because nothing in the rest can close it.
Text with `www.` can be a link, so it is excluded. The unit before it does not
matter here, so this also covers `cjkUrlBoundary`, where a link can follow a CJK
character without a space.

A write needs the new text and the last three units of the old. Which code
points are letters, marks and numbers is a parameter. Surrogates count only in
pairs, so a write that splits a pair is declined.
-/
namespace Incremental.Plain
open List

abbrev Text := List UInt16

structure Unicode where
  letter : Nat → Bool
  mark : Nat → Bool
  number : Nat → Bool

def high (u : UInt16) : Bool := 55296 ≤ u && u ≤ 56319
def low (u : UInt16) : Bool := 56320 ≤ u && u ≤ 57343
def pair (u v : UInt16) : Nat := 65536 + (u.toNat - 55296) * 1024 + (v.toNat - 56320)

/-- Every code point of the text is accepted. -/
def every (accept : Nat → Bool) : Text → Bool
  | [] => true
  | [u] => !high u && !low u && accept u.toNat
  | u :: v :: rest =>
    if high u then low v && accept (pair u v) && every accept rest
    else !low u && accept u.toNat && every accept (v :: rest)

theorem every_append (accept : Nat → Bool) (xs ys : Text) (left : every accept xs = true)
    (right : every accept ys = true) : every accept (xs ++ ys) = true := by
  fun_induction every accept xs with
  | case1 => exact right
  | case2 u =>
    simp only [Bool.and_eq_true, Bool.not_eq_true'] at left
    cases ys <;> simp_all [every]
  | case3 u v rest isHigh ih =>
    simp only [Bool.and_eq_true] at left
    simp [every, isHigh, left.1, ih left.2]
  | case4 u v rest notHigh ih =>
    simp only [Bool.and_eq_true] at left
    simpa [every, notHigh, left.1] using ih left.2

variable (uni : Unicode)

def word (c : Nat) : Bool := uni.letter c || uni.number c || c == 32

def allowed (c : Nat) : Bool := word uni c || uni.mark c ||
  (".,，。！?？、：；’'“”()%–—-".toList.any fun p => p.toNat == c)

def literal : Text → Bool := every (allowed uni)

def startsWithLetter : Text → Bool
  | [] => false
  | [u] => every uni.letter [u]
  | u :: v :: _ => every uni.letter (if high u then [u, v] else [u])

def www (text : Text) : Bool :=
  decide ([119, 119, 119, 46] <:+: text.map HtmlOpener.lower)

/-- At most one opening run, with a space before it. -/
def body (text : Text) : Bool := literal uni text || HtmlOpener.split text
  (fun head => every (word uni) head && head.getLast? == some 32) fun rest =>
    ["*", "**", "~~", "`"].any fun run =>
      (HtmlOpener.units run).isPrefixOf rest && literal uni (rest.drop run.length)

def line (text : Text) : Bool := startsWithLetter uni text && body uni text && !www text

structure State where
  raw : Text
  last : Text
  deriving DecidableEq

def full (text : Text) : State := ⟨text, Lookback.keep 3 text⟩

/-- literalTail in src/literals.ts: the next last three units, if the text is accepted. -/
def literalTail (last chunk : Text) : Option Text :=
  if !literal uni chunk || (chunk.contains 46 && www (last ++ chunk)) then none
  else some (if 3 ≤ chunk.length then Lookback.keep 3 chunk else Lookback.keep 3 (last ++ chunk))

/-- The `plain` case of extendLiteral. -/
def write (s : State) (chunk : Text) : Option State :=
  (literalTail uni s.last chunk).map fun last => ⟨s.raw ++ chunk, last⟩

private theorem lower_dot (u : UInt16) (h : HtmlOpener.lower u = 46) : u = 46 := by
  unfold HtmlOpener.lower at h
  split at h
  · rename_i range
    simp only [Bool.and_eq_true, decide_eq_true_eq] at range
    exfalso
    have small := range.2
    have large := range.1
    have value := congrArg UInt16.toNat h
    simp only [UInt16.le_iff_toNat_le, UInt16.toNat_add, UInt16.toNat_ofNat] at *
    omega
  · exact h

/-- Three old units and a dot in the new text are all that a new `www.` needs. -/
theorem www_append (old chunk : Text) (clean : www old = false) :
    www (old ++ chunk) = (chunk.contains 46 && www (Lookback.keep 3 old ++ chunk)) := by
  have absent : ¬ [119, 119, 119, 46] <:+: old.map HtmlOpener.lower := by simpa [www] using clean
  have kept : (Lookback.keep 3 old).map HtmlOpener.lower =
      Lookback.keep 3 (old.map HtmlOpener.lower) := by simp [Lookback.keep, map_drop]
  by_cases dot : 46 ∈ chunk
  · simp only [www, map_append, kept, contains_iff_mem.mpr dot, Bool.true_and]
    exact decide_eq_decide.mpr (Lookback.www _ absent)
  · have none : 46 ∉ chunk.map HtmlOpener.lower := by
      intro found
      obtain ⟨u, known, eq⟩ := mem_map.mp found
      exact dot (lower_dot u eq ▸ known)
    have far := Lookback.unclosed (last := 46) (by rfl) absent none
    simp [www, far, dot]

private theorem last_append (old chunk : Text) :
    (if 3 ≤ chunk.length then Lookback.keep 3 chunk
      else Lookback.keep 3 (Lookback.keep 3 old ++ chunk)) = Lookback.keep 3 (old ++ chunk) := by
  split
  · rename_i long
    unfold Lookback.keep
    have gone : old.drop (old.length + chunk.length - 3) = [] := drop_eq_nil_of_le (by omega)
    rw [length_append, drop_append, gone, nil_append]
    congr 1
    omega
  · exact Lookback.update 3 old chunk

theorem letter_append (xs ys : Text) (h : startsWithLetter uni xs = true) :
    startsWithLetter uni (xs ++ ys) = true := by
  match xs, ys with
  | [], _ => contradiction
  | [u], [] => simpa using h
  | [u], v :: _ =>
    have single : high u = false := by
      simp only [startsWithLetter, every, Bool.and_eq_true, Bool.not_eq_true'] at h
      exact h.1.1
    simpa [startsWithLetter, single] using h
  | _ :: _ :: _, _ => exact h

/-- Three units stand for all of the old text. -/
theorem literalTail_correct (old chunk next : Text) (clean : www old = false)
    (accepted : literalTail uni (Lookback.keep 3 old) chunk = some next) :
    literal uni chunk = true ∧ www (old ++ chunk) = false ∧
      next = Lookback.keep 3 (old ++ chunk) := by
  unfold literalTail at accepted
  split at accepted
  · contradiction
  · rename_i ok
    simp only [Bool.or_eq_true, Bool.not_eq_true', not_or, Bool.not_eq_false] at ok
    refine ⟨ok.1, ?_, ?_⟩
    · rw [www_append old chunk clean]
      exact Bool.eq_false_iff.mpr ok.2
    · rw [← Option.some.inj accepted, last_append]

private theorem body_append (text chunk : Text) (h : body uni text = true)
    (more : literal uni chunk = true) : body uni (text ++ chunk) = true := by
  simp only [body, Bool.or_eq_true, HtmlOpener.split, any_eq_true, Bool.and_eq_true, mem_range,
    isPrefixOf_iff_prefix] at *
  rcases h with plain | ⟨i, small, before, run, known, start, rest⟩
  · exact Or.inl (every_append _ _ _ plain more)
  · right
    have within : i ≤ text.length := by omega
    refine ⟨i, by simp; omega, ?_, run, known, ?_, ?_⟩
    · rw [take_append_of_le_length within]; exact before
    · rw [drop_append_of_le_length within]; exact start.trans (prefix_append _ _)
    · have size : run.length ≤ (text.drop i).length := by
        have := start.length_le
        simpa [HtmlOpener.units, ← String.length_toList] using this
      rw [drop_append_of_le_length within, drop_append_of_le_length size]
      exact every_append _ _ _ rest more

/-- An accepted write gives the state of the longer line, which is still plain. -/
theorem write_correct (text chunk : Text) (next : State) (plain : line uni text = true)
    (accepted : write uni (full text) chunk = some next) :
    line uni (text ++ chunk) = true ∧ next = full (text ++ chunk) := by
  simp only [line, Bool.and_eq_true, Bool.not_eq_true'] at plain ⊢
  obtain ⟨⟨letter, inside⟩, clean⟩ := plain
  simp only [write, full, Option.map_eq_some_iff] at accepted
  obtain ⟨last, hit, rfl⟩ := accepted
  obtain ⟨more, still, rfl⟩ := literalTail_correct uni text chunk last clean hit
  exact ⟨⟨⟨letter_append uni _ _ letter, body_append uni _ _ inside more⟩, still⟩, rfl⟩

end Incremental.Plain
