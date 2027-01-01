import Lean
import Incremental.Affected

open Lean Incremental.Affected
open Incremental.Rebind (Text)

-- All fixtures are BMP. Supply the dictionary keys explicitly, since
-- the filter relies on Marked to perform Unicode folding before lookup.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def bindings (d : Dict) : Json :=
  toJson ((d.map Prod.fst).eraseDups.map fun k =>
    let v := (d.lookup k).getD ⟨[], none⟩
    Json.mkObj [("key", toJson (str k)), ("href", toJson (str v.href)),
      ("title", toJson (v.title.map str))])

-- Appending a character after the closing quote invalidates the
-- definition. Restore it, shadow it with a duplicate, then add and
-- invalidate a second label without changing the first. Finally add
-- two definitions in one write. A job matching both is replayed once.
private def emit (source key : String) (jobs : List String) : IO Unit := do
  let tag := "[" ++ key ++ "]"
  let target := fun (path : String) => (bmp key, Target.mk (bmp path) none)
  let restored := [target "/again", target "/ignored"]
  let steps : List (String × Dict) := [
    (": /one", [target "/one"]),
    ("2", [target "/one2"]),
    (" \"Guide\"", [(bmp key, ⟨bmp "/one2", some (bmp "Guide")⟩)]),
    ("x", []),
    ("\n\n" ++ tag ++ ": /again", [target "/again"]),
    ("\n\n" ++ tag ++ ": /ignored", restored),
    ("\n\n[spare]: /two", restored ++ [(bmp "spare", ⟨bmp "/two", none⟩)]),
    (" words", restored),
    ("\n\n[extra]: /new\n\n[spare]: /twice", restored ++
      [(bmp "extra", ⟨bmp "/new", none⟩), (bmp "spare", ⟨bmp "/twice", none⟩)])]
  let mut old := []
  let mut trace := #[]
  for (append, fresh) in steps do
    let keys := changed old fresh
    trace := trace.push (Json.mkObj [
      ("append", toJson append), ("links", bindings fresh),
      ("changed", toJson (keys.map str)), ("selected", toJson (jobs.map fun j => affected keys (bmp j)))])
    old := fresh
  IO.println (Json.mkObj [
    ("start", toJson (source ++ "\n\n" ++ tag)),
    ("jobs", toJson jobs), ("steps", toJson trace)]).compress

def main : IO Unit := do
  for (source, key) in [
      ("Unrelated [other]", "target"),
      ("Both [spare] and [extra]", "target"),
      ("A [spare] and [target]", "target"),
      ("Read [MAP]", "map"),
      ("See [ A \t B ]", "a b"),
      ("See [A\x0cB]", "a\x0cb"),
      ("See [A\x0b B]", "a\x0b b"),
      ("[title][ref] and ![image][ref]", "ref"),
      ("Read [ref][]", "ref"),
      ("Read [__proto__]", "__proto__"),
      ("Read `[map]`", "map"),
      ("Word [other]", "word"),
      ("[Straße]", "strasse"),
      ("[ẞ]", "ss"),
      ("[ﬀ]", "ff"),
      ("[ΟΣ]", "ος"),
      ("文字 [other]", "target"),
      ("*a \\[b*]", "b*"),
      ("![[a\\\\]b\\]](/img)", "a\\]b"),
      ("![\\[a\\\\[b]](/img)", "a\\[b")] do
    emit source key [source]
  emit "# Read [ref]" "ref" ["Read [ref]"]
  -- The text of a paragraph drops the indentation of its lines.
  emit "See [a\n b]" "a b" ["See [a\nb]"]
  emit "> See [a\n> b]" "a b" ["See [a\nb]"]
  emit "- Read [map]\n- Keep [other]\n- Last [spare]" "map"
    ["Read [map]", "Keep [other]", "Last [spare]"]
  emit "| [Map] | [other] |\n|:---|---:|\n| [map] | plain |\n| [other] | [spare] |\n| [map] | plain |"
    "map" ["[Map]", "[other]", "[map]", "plain", "[other]", "[spare]", "[map]", "plain"]
  emit "| [a\\|b] | Note |\n|:-|-:|\n| [a\\|b] | [spare] |"
    "a|b" ["[a|b]", "Note", "[a|b]", "[spare]"]
  emit "| [ref] <code> | [ref] & text |\n|-|-|\n| [other] | [ref] |"
    "ref" ["[ref] <code>", "[ref] & text", "[other]", "[ref]"]
  emit "| [spare] | [other] |\n|-|-|\n| [other] | [map] |"
    "map" ["[spare]", "[other]", "[other]", "[map]"]
  emit "| [only] | [other] |\n|-|-|\n| [other] | [other] |"
    "only" ["[only]", "[other]", "[other]", "[other]"]
