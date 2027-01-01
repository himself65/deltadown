import Incremental.Marked.Inline
import Incremental.Settle

/-!
# The spans of a paragraph

What the rules in `Settle` read from the inline tokens of the model.
-/
namespace Incremental.Marked
open List

/-- A token for the rules, with the spans in it. -/
def spanOf (raw : Text) (info : Info) (children : List Settle.Span) : Settle.Span :=
  let plain (kind : Settle.Kind) (text : Text) : Settle.Span :=
    { kind, raw, text, href := [], title := [], autolink := false, inside := false, children }
  match info with
  | .words text _ => plain .text text
  | .em text => plain .em text
  | .strong text => plain .strong text
  | .del text => plain .del text
  | .codespan text => plain .code text
  | .escape text => plain .escape text
  | .br => plain .br []
  | .tag text inLink inRaw => { plain .html text with inside := inLink || inRaw }
  | .link isImage auto href title text =>
    { plain (if isImage then .image else .link) text with href, title := title.getD [], autolink := auto }
  | _ => plain .other []

mutual
def viewSpan : Token → Settle.Span
  | .node raw info children => spanOf raw info (viewSpans children)

def viewSpans : List Token → List Settle.Span
  | [] => []
  | t :: more => viewSpan t :: viewSpans more
end

/-- A text token with another text. -/
def literalSpan : Token → Text → Text → Token
  | .node _ (.words _ escaped) children, raw, text => .node raw (.words text escaped) children
  | t, _, _ => t

end Incremental.Marked
