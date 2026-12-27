// A single line starting with a letter stays a paragraph until a newline.
// The caller excludes HTML and definitions, so there's no inherited link
// context. Only Marked recognizes syntax. These guards reject tokens which
// could still change, or whose masking might reach into a later write.
const opener = /[\\`\[*_~]/;

function selfContained(token) {
  switch (token.type) {
    case 'em':
    case 'strong':
    case 'del':
      // No inner delimiter runs, unmatched brackets, escapes or code masks.
      return !opener.test(token.text);
    case 'codespan':
      return !token.text.includes('`');
    case 'link':
    case 'image': {
      // A simple label and destination, with no title, nested brackets or
      // escapes. In particular, don't commit a GFM email or bare URL.
      const prefix = token.type === 'image' ? '!' : '';
      return (
        !token.autolink &&
        !/[\[\]\\`]/.test(token.text) &&
        !/[\s()\[\]\\`]/.test(token.href) &&
        token.raw === prefix + '[' + token.text + '](' + token.href + ')'
      );
    }
    default:
      return false;
  }
}

// Advance only over pairs of literal prose and a closed non-text token.
// Keep the following space in the suffix. This preserves delimiter flanking,
// prevents an email/URL crossing the cut and avoids a merge with old text.
// A dangling opener anywhere stops advancement, even if Marked currently
// labels it text. A future closer might swallow every token after it.
function advance(tokens, raw, index) {
  let offset = 0;
  for (let i = 0; i + 2 < tokens.length; i += 2) {
    const text = tokens[i];
    const span = tokens[i + 1];
    if (
      text.type !== 'text' ||
      !text.raw.endsWith(' ') ||
      opener.test(text.raw) ||
      !tokens[i + 2].raw.startsWith(' ') ||
      !selfContained(span)
    )
      break;
    offset += text.raw.length + span.raw.length;
    index += 2;
  }
  if (index) return { kind: 'inline', index, pending: raw.slice(offset) };
}

export function classifyInline(token) {
  if (
    token.type === 'paragraph' &&
    token.tokens.length >= 3 &&
    /^\p{L}/u.test(token.raw) &&
    !/[\r\n<]/.test(token.raw)
  )
    return advance(token.tokens, token.raw, 0);
}

export function extendInline(state, before, chunk, lexInline) {
  if (/[\r\n<]/.test(chunk)) return;
  const pending = state.pending + chunk;
  const tail = lexInline(pending);
  const next = advance(tail, pending, state.index);
  const raw = before.raw + chunk;
  const tokens = before.tokens.slice(0, state.index).concat(tail);
  return { token: { ...before, raw, text: raw, tokens }, next };
}
