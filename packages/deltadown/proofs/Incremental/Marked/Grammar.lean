import Incremental.Marked.AloneLine
import Incremental.Marked.AloneTag
import Incremental.Marked.Jobs

/-!
# The model fulfils the laws for the stream

`Whole.Grammar` is what the theorem about the stream assumes about Marked. Here all of it is
proved for the model, so the theorem holds for the model without an assumption about its
grammar. Only the tables of Unicode have to be sound.
-/
namespace Incremental.Marked
open List

/-- Prose with one token of text. -/
def plainToken (context : Context) (body : Text) : Token :=
  .node body (context.prose body body) [wordsToken body]

theorem plain_alone {context : Context} (plain : context.column = none) {unicode : Unicode}
    (sound : unicode.Sound) {links : Links} {body : Text} (flat : Flat body)
    (first : ∃ u t, body = u :: t ∧ (Leads u ∨ u = 124)) :
    parse context unicode links body = [plainToken context body] ∧
      definitions context unicode body = [] := by
  obtain ⟨u, t, rfl, leads⟩ := first
  obtain ⟨tokens, none⟩ := line_alone plain (unicode := unicode) (links := links) leads
    (flat.soft.no (u := 10) (by decide))
  exact ⟨by rw [tokens, inline_flat sound flat (by simp)]; rfl, none⟩

theorem leads_first {body : Text} (first : ∃ u t, body = u :: t ∧ Leads u) :
    ∃ u t, body = u :: t ∧ (Leads u ∨ u = 124) :=
  let ⟨u, t, eq, leads⟩ := first
  ⟨u, t, eq, .inl leads⟩

/-- Marked as the theorem about the stream sees it, in a document or inside an item or a quote. -/
def grammarIn (context : Context) (plain : context.column = none) {unicode : Unicode}
    (sound : unicode.Sound) (fenced : Token → Nat) : Whole.Grammar Token Links where
  toReader := reader context plain unicode fenced
  jobs := linker context plain sound fenced
  code := codeToken
  html := htmlToken
  plain := plainToken context
  heading := headingToken
  unicode := unicode.toUnicode
  fence _ _ _ _ _ opener still := fence_alone opener still
  rawHtml _ _ opener still := rawHtml_alone opener still
  htmlGap _ _ opener clean := htmlGap_alone opener clean
  plainLine _ _ h := plain_alone plain sound (flat_plain sound h)
    (leads_first (letter_first sound (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp h).1).1))
  asciiLine _ _ h := plain_alone plain sound (flat_tilde h) (leads_first (tilde_first h))
  headingLine _ _ _ h := heading_alone sound h

/-- The grammar of a document. -/
abbrev grammar {unicode : Unicode} (sound : unicode.Sound) (fenced : Token → Nat) : Whole.Grammar Token Links :=
  grammarIn {} rfl sound fenced

/-- Eight paths of the stream, with no assumption about the grammar: after each call the tokens and
the definitions are those that the model reads in the whole text. -/
theorem every_prefix {unicode : Unicode} (sound : unicode.Sound) (fenced : Token → Nat)
    (count : Whole.Cursor Token Links → Nat) (find : Text → Option Whole.Block)
    (right : ∀ src b, find src = some b → Whole.Open (grammar sound fenced) src b)
    (calls : List (Retry.Call (Whole.Cache Token Links))) (n : Nat) (s : Retry.State (Whole.Cache Token Links))
    (run : s = (calls.take n).foldl (Whole.step (grammar sound fenced)
      (Whole.settled (grammar sound fenced) count find fun _ c => c) (Whole.paths (grammar sound fenced) []) [])
      (Retry.reset (Whole.parse (grammar sound fenced) (Whole.settled (grammar sound fenced) count find fun _ c => c))))
    (healthy : s.failed = false) :
    let src := Normalize.whole ((calls.take n).foldl Retry.consume [])
    Whole.view (grammar sound fenced) s.cache.2 = (lex unicode src, definitions {} unicode src) :=
  Whole.every_prefix (grammar sound fenced) count find (fun _ c => c) [] [] right (fun _ _ valid => valid)
    (by simp) (by simp) calls n s run healthy

end Incremental.Marked
