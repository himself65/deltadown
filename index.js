import { getDefaults, Hooks, Lexer } from 'marked';

// Stock GFM only. A checkpoint is an offset in the original string and an
// index into the previous, read-only snapshot. No rendered HTML is cached.
const initial = { offset: 0, index: 0 };
const startsContainer = /^[\s>+*\d-]/;
const blankRow = /^[^\S\n]+$/m;
const specials = /[^\p{L}\p{M}\p{N} .,，。！?？、：；’'“”()%–—-]/u;

function splitAt(tokens, start, src) {
  let cursor = start.offset;
  let cut = start;
  let container = false;
  for (let i = start.index; i < tokens.length; i++) {
    const t = tokens[i];
    if (!src.startsWith(t.raw, cursor)) break;
    cursor += t.raw.length;
    if (t.type !== 'space') container = t.type === 'list' || t.type === 'blockquote';
    // The first character after the gap must already be present. A later
    // indent or another bullet can still extend the preceding container.
    if (
      cursor < src.length &&
      src.endsWith('\n\n', cursor) &&
      !(container ? startsContainer : /\s/).test(src[cursor])
    ) {
      cut = { offset: cursor, index: i + 1 };
    }
  }
  return cut;
}

function appendPrefix(prev, count, suffix) {
  if (!count) return suffix;
  const list = prev.slice(0, count);
  for (const token of suffix) list.push(token);
  list.links = suffix.links;
  return list;
}

function classify(t) {
  if (
    t.type === 'paragraph' &&
    t.tokens.length === 1 &&
    t.tokens[0].type === 'text' &&
    t.tokens[0].text === t.raw &&
    /^\p{L}/u.test(t.raw) &&
    !specials.test(t.raw) &&
    !/www\./i.test(t.raw)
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
  if (t.type !== 'table' || blankRow.test(t.raw)) return;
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
  if (blankRow.test(tail)) return;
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
  let source, snapshot, cut, open, unsafe, bracket, stats;
  function lex(text) {
    stats.lexCalls++;
    stats.lexUnits += text.length;
    return Lexer.lex(text, getDefaults());
  }

  function reset() {
    source = '';
    cut = initial;
    open = undefined;
    unsafe = false;
    bracket = false;
    stats = { writes: 0, lexCalls: 0, lexUnits: 0, full: 0, fallback: 0, tables: 0, literals: 0 };
    snapshot = new Lexer(getDefaults()).tokens;
  }

  function write(chunk) {
    if (typeof chunk !== 'string') throw new TypeError('Expected a string chunk');
    if (!chunk) return snapshot;
    stats.writes++;
    // Reference definitions can change old inline tokens. HTML anchors
    // carry state across blocks. CRLF can straddle writes. Stay on the
    // stock path until reset once source offsets or context become unsafe.
    unsafe ||= /[\r<]|\]:/.test(chunk) || (bracket && chunk.startsWith(':'));
    bracket = chunk.endsWith(']');
    source += chunk;
    if (unsafe) {
      open = undefined;
      stats.fallback++;
      stats.full++;
      return (snapshot = lex(source));
    }

    let local;
    if (open) {
      const previous = snapshot.at(-1);
      if (open.kind === 'table') {
        const result = extendTable(open, previous, chunk, lex);
        if (result) {
          stats.tables++;
          local = result.tokens;
          if (result.next) {
            open = result.next;
            return (snapshot = appendPrefix(snapshot, cut.index, local));
          }
        }
      } else {
        const result = extendLiteral(open, previous, chunk);
        if (result) {
          stats.literals++;
          open = result.next;
          const tokens = [result.token];
          tokens.links = snapshot.links;
          return (snapshot = appendPrefix(snapshot, cut.index, tokens));
        }
      }
    }
    if (!local) {
      if (cut.offset === 0) stats.full++;
      local = lex(source.slice(cut.offset));
    }

    // A matching prefix can include a previously tentative last block
    // that has just become stable. Preserve its identity too.
    for (let i = 0; i < local.length; i++) {
      const old = snapshot[cut.index + i];
      local[i] = retain(old, local[i]);
      if (local[i] !== old) break;
    }
    snapshot = appendPrefix(snapshot, cut.index, local);
    cut = splitAt(snapshot, cut, source);
    const last = snapshot.at(-1);
    open =
      snapshot.length === cut.index + 1 && last.raw.length === source.length - cut.offset
        ? classify(last)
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
