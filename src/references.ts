import { Lexer, type MarkedOptions, type Token, type Tokens, type TokensList } from 'marked';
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
  if (!equal(prior.links, local.links)) {
    const lexer = new Lexer(options);
    Object.assign(lexer.tokens.links, local.links);

    function visit(block: Token): Token | undefined {
      if (!block.raw.includes('[')) return block;
      if (isToken(block, 'code') || isToken(block, 'def') || isToken(block, 'html')) return block;
      // A late definition can move a closing anchor into a link label.
      // Replaying only selected inline jobs would lose cross-job state.
      if (/<a/i.test(block.raw)) return;
      if (isToken(block, 'paragraph') || isToken(block, 'heading') || isToken(block, 'text')) {
        // The inline queue uses text, excluding block delimiters and the
        // terminating LF. Open anchors are excluded at the checkpoint.
        if (!block.text.includes('[')) return block;
        stats.inlineCalls++;
        stats.inlineUnits += block.text.length;
        // Match Lexer.lex before each job, including after an open <code>.
        lexer.state.inRawBlock = false;
        const tokens = lexer.inlineTokens(block.text);
        if (block.tokens?.length === tokens.length && equal(block.tokens, tokens)) return block;
        return { ...block, tokens };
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
      // Use full recovery for tables and unfamiliar token shapes.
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
