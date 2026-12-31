import {
  Lexer,
  type Links,
  type MarkedOptions,
  type Token,
  type Tokens,
  type TokensList,
} from 'marked';
import { plainSpans } from './blocks.js';
import { equal, isToken, withLinks } from './snapshot.js';
import type { LexerStats } from './types.js';

// A label can span blank lines. An unescaped '[' at the start of a
// physical line before the first marker rules out a label beginning in
// the older prefix. The checkpoint already excludes open definition titles.
export function startsLocally(tail: string): boolean {
  if (tail.startsWith('[')) return true;
  const line = tail.indexOf('\n[');
  return line >= 0 && line < tail.indexOf(']:');
}

// After an unescaped ] with no subsequent [ in the stable prefix,
// no label from before the fence can reach its body. If the ] begins
// a token or follows a backslash, leave the decision to Marked.
export function labelsClosed(tokens: TokensList, count: number): boolean {
  for (let i = count - 1; i >= 0; i--) {
    const raw = tokens[i]?.raw;
    if (!raw) continue;
    const start = raw.lastIndexOf('[');
    const end = raw.lastIndexOf(']');
    if (end > start && end > 0 && raw[end - 1] !== '\\') return true;
    if (start >= 0) return false;
  }
  return false;
}

// Include disappearing definitions and title-only edits, not just new labels.
function changedLabels(old: Links, fresh: Links): string[] {
  const changed: string[] = [];
  for (const key of Object.keys(old)) {
    const a = old[key];
    const b = fresh[key];
    if (!b || a?.href !== b.href || a.title !== b.title) changed.push(key);
  }
  for (const key of Object.keys(fresh)) if (!Object.hasOwn(old, key)) changed.push(key);
  return changed;
}

// Filter each actual inline job, after container stripping and splitting
// table cells. Escape processing can expose a different nested label.
// For ASCII, Marked's lower/upper/lower fold reduces to lowercasing.
function affected(text: string, changed: string[]): boolean {
  if (!text.includes('[')) return false;
  if (text.includes('\\') || /[^\p{ASCII}]|[\v\f]/u.test(text)) return true;
  const normalized = text.toLowerCase().replace(/\s+/g, ' ');
  for (const key of changed) if (normalized.includes(key)) return true;
  return false;
}

// A leading shortcut with a single literal suffix can switch between
// a link and text many times as a later definition takes shape. Neither
// the punctuation nor the space can extend the label. Reconstruct only
// these two known shapes. An unresolved '[' has no escaped property.
const simpleLabel = /^\[([a-zA-Z0-9]+(?:[ -][a-zA-Z0-9]+)*)\](?=[,:;.!?] )/;

function shortcut(block: Tokens.Paragraph, changed: string[], links: Links) {
  const { text } = block;
  const match = simpleLabel.exec(text);
  const label = match?.[1];
  if (!match || !label || text.includes('\n') || text.includes('\r')) return;
  const raw = match[0];
  const tail = plainSpans(text.slice(raw.length));
  if (!tail) return;
  const key = label.toLowerCase();
  if (!changed.includes(key)) return block;
  const binding = links[key];
  if (!binding) return { ...block, tokens: [{ type: 'text', raw: text, text }] };
  // Marked turns an empty title into null.
  const title = binding.title === '' ? null : (binding.title ?? null);
  const old = block.tokens[0];
  if (isToken(old, 'link') && old.href === binding.href && old.title === title) return block;
  const link: Tokens.Link = {
    type: 'link',
    raw,
    text: label,
    href: binding.href,
    title,
    tokens: [{ type: 'text', raw: label, text: label, escaped: false }],
  };
  return { ...block, tokens: [link, ...tail] };
}

// Revisit the inline inputs of a stable prefix when definitions change.
// Copy only paths to changed blocks. Never mutate the old array or links.
export function rebind(
  prior: TokensList,
  count: number,
  local: TokensList,
  options: MarkedOptions,
  stats: LexerStats,
): TokensList | undefined {
  const tokens = prior.slice(0, count);
  const changed = changedLabels(prior.links, local.links);
  if (changed.length) {
    let lexer: Lexer | undefined;

    function updateJob(text: string, old?: Token[]): Token[] | undefined {
      if (!affected(text, changed)) return;
      if (!lexer) {
        lexer = new Lexer(options);
        Object.assign(lexer.tokens.links, local.links);
      }
      stats.inlineCalls++;
      stats.inlineUnits += text.length;
      // Match Lexer.lex before each job, including after an open <code>.
      lexer.state.inRawBlock = false;
      const next = lexer.inlineTokens(text);
      if (old?.length === next.length && equal(old, next)) return;
      return next;
    }

    function updateCells(cells: Tokens.TableCell[]): Tokens.TableCell[] {
      let next: Tokens.TableCell[] | undefined;
      for (const [i, cell] of cells.entries()) {
        const tokens = updateJob(cell.text, cell.tokens);
        if (!tokens) continue;
        next ??= cells.slice();
        next[i] = { ...cell, tokens };
      }
      return next ?? cells;
    }

    function visit(block: Token): Token | undefined {
      if (!block.raw.includes('[')) return block;
      if (isToken(block, 'code') || isToken(block, 'def') || isToken(block, 'html')) return block;
      // A late definition can move a closing anchor into a link label.
      // Replaying only selected inline jobs would lose cross-job state.
      if (/<a/i.test(block.raw)) return;
      // Job replay has no block/leaf context for declared tags.
      if (options.extensions && block.raw.includes('<')) return;
      if (isToken(block, 'paragraph') && block.text.startsWith('[')) {
        const updated = shortcut(block, changed, local.links);
        if (updated) return updated;
      }
      if (isToken(block, 'paragraph') || isToken(block, 'heading') || isToken(block, 'text')) {
        const tokens = updateJob(block.text, block.tokens);
        return tokens ? { ...block, tokens } : block;
      }
      if (isToken(block, 'table')) {
        const header = updateCells(block.header);
        let rows: Tokens.TableCell[][] | undefined;
        for (const [i, row] of block.rows.entries()) {
          const next = updateCells(row);
          if (next === row) continue;
          rows ??= block.rows.slice();
          rows[i] = next;
        }
        if (header === block.header && !rows) return block;
        return { ...block, header, rows: rows ?? block.rows };
      }
      if (isToken(block, 'list')) {
        let items: Tokens.ListItem[] | undefined;
        for (const [i, item] of block.items.entries()) {
          // Marked injects checkbox tokens into its inline queue.
          if (item.task) return;
          if (!item.raw.includes('[')) continue;
          const children = walk(item.tokens);
          if (!children) return;
          if (children === item.tokens) continue;
          items ??= block.items.slice();
          items[i] = { ...item, tokens: children };
        }
        return items ? { ...block, items } : block;
      }
      if (isToken(block, 'blockquote')) {
        const children = walk(block.tokens);
        if (children) return children === block.tokens ? block : { ...block, tokens: children };
      }
      // Use full recovery for unfamiliar token shapes.
      return;
    }

    function walk(children: Token[]): Token[] | undefined {
      let next: Token[] | undefined;
      for (const [i, child] of children.entries()) {
        const value = visit(child);
        if (!value) return;
        if (value === child) continue;
        next ??= children.slice();
        next[i] = value;
      }
      return next ?? children;
    }

    for (const [i, block] of tokens.entries()) {
      const value = visit(block);
      if (!value) return;
      tokens[i] = value;
    }
  }
  for (const token of local) tokens.push(token);
  return withLinks(tokens, local.links);
}
