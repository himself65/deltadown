import { getDefaults, Hooks, Lexer } from 'marked';
import { classifyInline, extendInline } from './inline.js';

// A boundary between verified top-level tokens. A quote ends at an
// unquoted blank line. A list can still gain another item across the gap.
const initial = { offset: 0, index: 0 };
const startsContainer = /^[\s>+*\d-]/;
const blankRow = /^[^\S\n]+$/m;
const specials = /[^\p{L}\p{M}\p{N} .,，。！?？、：；’'“”()%–—-]/u;

function splitAt(tokens, src) {
  let cursor = 0;
  let cut = initial;
  let list = false;
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (!src.startsWith(t.raw, cursor)) break;
    // Inline anchors can suppress URLs in later paragraphs. Keep the
    // containing block in the live suffix until the stream is reset.
    if (t.raw.includes('<') && !['html', 'code', 'def'].includes(t.type)) break;
    cursor += t.raw.length;
    // Marked trims Unicode whitespace from list.raw and can emit it as a
    // separate paragraph. A later item can still make that list loose.
    if (t.type !== 'space' && (!list || t.raw.trim())) list = t.type === 'list';
    if (
      cursor < src.length &&
      src.endsWith('\n\n', cursor) &&
      !(list ? startsContainer : /\s/).test(src[cursor])
    ) {
      cut = { offset: cursor, index: i + 1 };
    }
  }
  return cut;
}

// A new ]: can finish a multiline label anywhere in an earlier block.
// A title can absorb even a blank line. Resume only after every marker
// belongs to a stable top-level definition. Backslash-escaped titles
// can change interpretation when a later closing quote arrives.
function canResume(tokens, cut, src) {
  if (!cut.index || src.lastIndexOf(']:') >= cut.offset) return false;
  let end = 0;
  for (let i = 0; i < cut.index; i++) {
    const { raw, type } = tokens[i];
    end += raw.length;
    if (!raw.includes(']:')) continue;
    if (type !== 'def' || raw.includes('\\')) return false;
    // A later quote can turn a second ">" from the URL into title text.
    if (raw.includes('<') && !/^[^<>]*<[^<>]*>[^<>]*$/.test(raw)) return false;
    if (!src.startsWith('\n\n', end) && !(raw.endsWith('\n') && !/[ \t"'(]/.test(src[end])))
      return false;
  }
  return true;
}

function appendPrefix(prev, count, suffix) {
  if (!count) return suffix;
  const list = prev.slice(0, count);
  for (const token of suffix) list.push(token);
  list.links = suffix.links;
  return list;
}

function literalLine(text) {
  return /^\p{L}/u.test(text) && !specials.test(text) && !/www\./i.test(text);
}

// Stock GFM has only one possible interpretation of these runs of single
// literal lines. Every separator must be an exact pair of newlines. A
// partial delimiter, indent, reference, URL or markup returns to Marked.
function paragraphs(src) {
  if (!src.includes('\n\n') || !/^\p{L}/u.test(src)) return;
  const parts = src.split('\n\n');
  const tokens = [];
  for (let i = 0; i < parts.length; i++) {
    const text = parts[i];
    if (i) tokens.push({ type: 'space', raw: '\n\n' });
    if (!text && i === parts.length - 1) break;
    if (!literalLine(text)) return;
    tokens.push({
      type: 'paragraph',
      raw: text,
      text,
      tokens: [{ type: 'text', raw: text, text, escaped: false }],
    });
  }
  tokens.links = Object.create(null);
  return tokens;
}

function classify(t) {
  if (
    t.type === 'paragraph' &&
    t.tokens.length === 1 &&
    t.tokens[0].type === 'text' &&
    t.tokens[0].text === t.raw &&
    literalLine(t.raw)
  ) {
    return { kind: 'plain', last: t.raw.slice(-3) };
  }
  if (t.type === 'code' && /^(?:~{3,}|\x60{3,})/.test(t.raw)) {
    const body = t.raw.indexOf('\n') + 1;
    if (body && !t.raw.includes(t.raw[0], body)) {
      return {
        kind: 'fence',
        marker: t.raw[0],
        afterLF: t.raw.length > body && t.raw.endsWith('\n'),
      };
    }
  }
  if (t.type !== 'table' || t.raw.includes('<') || blankRow.test(t.raw)) return;
  const body = t.raw.indexOf('\n', t.raw.indexOf('\n') + 1) + 1;
  if (!body) return;
  const complete = t.raw.lastIndexOf('\n') + 1;
  return {
    kind: 'table',
    header: t.raw.slice(0, body),
    sealed: t.raw.slice(0, complete),
    pending: t.raw.slice(complete),
    rows: t.rows.length - Number(complete < t.raw.length),
  };
}

// Ask the actual GFM lexer to recognize every changed row, including pipes
// inside code, escapes, alignments, and any block interrupting the table.
// Never expose the synthetic header in the output or edit an old snapshot.
function extendTable(state, before, chunk, lex) {
  const tail = state.pending + chunk;
  if (chunk.includes('<') || blankRow.test(tail)) return;
  const tokens = lex(state.header + tail);
  const t = tokens[0];
  if (t?.type !== 'table') return;
  const n = state.header.length;
  // At a blank line Marked gives the terminating newlines to a space
  // token, even when the shortened table contains only the delimiter.
  if (t.raw.length < n && t.raw !== state.header.slice(0, -1)) return;
  const raw = t.raw.length < n ? state.sealed.slice(0, -1) : state.sealed + t.raw.slice(n);
  const rows = before.rows.slice(0, state.rows);
  // The open row may have gained only a closing pipe or newline.
  if (state.pending && t.rows.length && equal(before.rows[state.rows], t.rows[0])) {
    t.rows[0] = before.rows[state.rows];
  }
  for (const row of t.rows) rows.push(row);
  tokens[0] = { ...before, raw, rows };
  if (tokens.length !== 1 || t.raw.length !== n + tail.length) return { tokens };
  const edge = tail.lastIndexOf('\n') + 1;
  return {
    tokens,
    next: {
      kind: 'table',
      header: state.header,
      sealed: state.sealed + tail.slice(0, edge),
      pending: tail.slice(edge),
      rows: rows.length - Number(edge < tail.length),
    },
  };
}

function extendLiteral(state, before, chunk) {
  const raw = before.raw + chunk;
  if (state.kind === 'plain') {
    const joined = state.last + chunk;
    if (specials.test(chunk) || /www\./i.test(joined)) return;
    const text = { ...before.tokens[0], raw, text: raw };
    return {
      token: { ...before, raw, text: raw, tokens: [text] },
      next: { kind: 'plain', last: joined.slice(-3) },
    };
  }
  if (chunk.includes(state.marker)) return;
  const afterLF = chunk.endsWith('\n');
  const text = before.text + (state.afterLF ? '\n' : '') + (afterLF ? chunk.slice(0, -1) : chunk);
  return { token: { ...before, raw, text }, next: { ...state, afterLF } };
}

// A tentative block can keep its raw text and type while Marked changes
// its payload (e.g. an indent before a new table delimiter). Compare the
// entire data tree before restoring tentative identities.
function equal(a, b, depth = 0) {
  if (a === b) return true;
  // Reusing a provisional identity is optional. Don't add a second
  // unbounded call stack after parsing deeply nested quotes.
  if (depth >= 128) return false;
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object') return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  const keys = Object.keys(a);
  return (
    keys.length === Object.keys(b).length &&
    keys.every((k) => Object.hasOwn(b, k) && equal(a[k], b[k], depth + 1))
  );
}

function retain(old, token) {
  if (old?.type !== token.type) return token;
  if (old.raw === token.raw && equal(old, token)) return old;
  if (token.type === 'table' && equal(token.header, old.header)) {
    token.header = old.header;
    token.align = old.align;
    for (let i = 0; i < token.rows.length && equal(old.rows[i], token.rows[i]); i++) {
      token.rows[i] = old.rows[i];
    }
  }
  return token;
}

export function createIncrementalLexer() {
  let source, snapshot, count, tail, open, links, recovering, previousCR, bracket, stats;
  let options;

  function lex(text) {
    stats.lexCalls++;
    stats.lexUnits += text.length;
    const lexer = new Lexer(options);
    // Definitions resolve from the start of the document. Never give a
    // mutable lexer the dictionary owned by an earlier snapshot.
    if (links) Object.assign(lexer.tokens.links, links);
    return lexer.lex(text);
  }

  function lexInline(text) {
    stats.inlineCalls++;
    stats.inlineUnits += text.length;
    return Lexer.lexInline(text, options);
  }

  function reset() {
    options = getDefaults();
    source = tail = '';
    count = 0;
    open = links = undefined;
    recovering = previousCR = bracket = false;
    stats = {
      writes: 0,
      lexCalls: 0,
      lexUnits: 0,
      inlineCalls: 0,
      inlineUnits: 0,
      paragraphs: 0,
      full: 0,
      fallback: 0,
      tables: 0,
      literals: 0,
    };
    snapshot = new Lexer(options).tokens;
  }

  function extend(chunk) {
    const previous = snapshot.at(-1);
    if (open.kind === 'table') {
      const result = extendTable(open, previous, chunk, lex);
      if (result) stats.tables++;
      return result;
    }
    const inline = open.kind === 'inline';
    const result = inline
      ? extendInline(open, previous, chunk, lexInline)
      : extendLiteral(open, previous, chunk);
    if (!result) return;
    if (!inline) stats.literals++;
    const tokens = [result.token];
    tokens.links = snapshot.links;
    return { tokens, next: result.next };
  }

  function write(chunk) {
    if (typeof chunk !== 'string') throw new TypeError('Expected a string chunk');
    if (!chunk) return snapshot;
    stats.writes++;
    // Match Marked's normalization before using offsets. Keep the raw
    // source separately for update() and document-wide recovery.
    source += chunk;
    if (previousCR && chunk[0] === '\n') chunk = chunk.slice(1);
    previousCR = chunk.endsWith('\r');
    if (!chunk) return snapshot;
    if (chunk.includes('\r')) chunk = chunk.replace(/\r\n?/g, '\n');
    recovering ||= chunk.includes(']:') || (bracket && chunk[0] === ':');
    bracket = chunk.endsWith(']');

    let local;
    if (recovering) {
      open = links = undefined;
      count = 0;
      stats.fallback++;
      tail = source.replace(/\r\n?/g, '\n');
    } else {
      const result = open && extend(chunk);
      if (result?.next) {
        open = result.next;
        tail = result.tokens[0].raw;
        return (snapshot = appendPrefix(snapshot, count, result.tokens));
      }
      local = result?.tokens;
      tail += chunk;
    }
    if (!local && !recovering && !links) {
      local = paragraphs(tail);
      if (local) stats.paragraphs++;
    }
    if (!local) {
      if (!count) stats.full++;
      local = lex(tail);
    }

    // Only restore identities in a region whose link context is unchanged.
    if (!recovering) {
      for (let i = 0; i < local.length; i++) {
        const old = snapshot[count + i];
        local[i] = retain(old, local[i]);
        if (local[i] !== old) break;
      }
    }
    snapshot = appendPrefix(snapshot, count, local);
    const cut = splitAt(local, tail);
    if (recovering) {
      if (!canResume(local, cut, tail)) return snapshot;
      recovering = false;
      if (Object.keys(snapshot.links).length) links = snapshot.links;
    }
    count += cut.index;
    tail = tail.slice(cut.offset);
    const last = snapshot.at(-1);
    open =
      snapshot.length === count + 1 && last.raw === tail
        ? (classify(last) ?? (!links ? classifyInline(last) : undefined))
        : undefined;
    return snapshot;
  }

  function update(input) {
    if (typeof input !== 'string') throw new TypeError('Expected a string snapshot');
    if (!input.startsWith(source)) reset();
    return write(input.slice(source.length));
  }

  reset();
  return {
    write,
    update,
    reset,
    end: () => snapshot,
    get stats() {
      return { ...stats };
    },
    extension: {
      hooks: {
        provideLexer(block) {
          if (!block) return Lexer.lexInline;
          return (input, options) => {
            const o = options ?? getDefaults();
            if (
              !o.gfm ||
              o.pedantic ||
              o.breaks ||
              o.tokenizer ||
              o.extensions ||
              o.walkTokens ||
              o.renderer ||
              !o.hooks ||
              o.hooks.provideParser !== Hooks.prototype.provideParser ||
              o.hooks.processAllTokens !== Hooks.prototype.processAllTokens ||
              o.hooks.emStrongMask !== Hooks.prototype.emStrongMask
            ) {
              return Lexer.lex(input, o);
            }
            return update(input);
          };
        },
      },
    },
  };
}
