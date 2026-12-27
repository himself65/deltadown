import { Renderer, type Token, type Tokens } from 'marked';
import type { OpenInline } from './inline.js';
import type { OpenLiteral } from './literals.js';
import { isTag } from './tags.js';

export type RenderTail = OpenInline | Extract<OpenLiteral, { kind: 'fence' }>;

type Row = Tokens.TableCell[];

// Keep only identity-backed results. In particular, raw text alone is not a
// cache key: a late definition can change a link in an earlier paragraph.
export class RenderCache {
  readonly blocks = new WeakMap<Token, string>();
  readonly tables = new WeakMap<Row, { head: string; rows: Row[]; body: string; html: string }>();
  readonly fences = new WeakMap<object, { end: number; html: string }>();
  readonly spans = new WeakMap<Token, { end: number; html: string }>();
}

// Renderer instances are scoped to one parse. Only immutable fragments are
// shared between parses, via weak keys owned by each stream.
export class SnapshotRenderer extends Renderer {
  private readonly cache: RenderCache;
  private readonly current: () => RenderTail | undefined;
  constructor(cache: RenderCache, current: () => RenderTail | undefined) {
    super();
    this.cache = cache;
    this.current = current;
  }

  override code(token: Tokens.Code) {
    const open = this.current();
    if (open?.kind !== 'fence' || open.token !== token || token.escaped) {
      const cached = this.cache.blocks.get(token);
      if (cached !== undefined) return cached;
      const html = super.code(token);
      this.cache.blocks.set(token, html);
      return html;
    }
    const key = open.identity;
    const previous = this.cache.fences.get(key);
    const start = previous?.end ?? 0;
    if (start > token.text.length) return super.code(token);
    const text = token.text.slice(start);
    // Marked 18.1.2 uses the same unconditional escaping for code spans
    // and fences. Let it escape the delta (including incomplete entities)
    // and format the language class and final newline as usual.
    const escaped = super.codespan({ type: 'codespan', raw: text, text });
    const html = (previous?.html ?? '') + escaped.slice('<code>'.length, -'</code>'.length);
    this.cache.fences.set(key, { end: token.text.length, html });
    return super.code({ ...token, text: html, escaped: true });
  }

  override heading(token: Tokens.Heading) {
    const cached = this.cache.blocks.get(token);
    if (cached !== undefined) return cached;
    const html = super.heading(token);
    this.cache.blocks.set(token, html);
    return html;
  }

  override list(token: Tokens.List) {
    const cached = this.cache.blocks.get(token);
    if (cached !== undefined) return cached;
    const html = super.list(token);
    this.cache.blocks.set(token, html);
    return html;
  }

  override listitem(item: Tokens.ListItem) {
    const cached = this.cache.blocks.get(item);
    if (cached !== undefined) return cached;
    const html = super.listitem(item);
    this.cache.blocks.set(item, html);
    return html;
  }

  override blockquote(token: Tokens.Blockquote) {
    const cached = this.cache.blocks.get(token);
    if (cached !== undefined) return cached;
    const html = super.blockquote(token);
    this.cache.blocks.set(token, html);
    return html;
  }

  override paragraph(token: Tokens.Paragraph) {
    const cached = this.cache.blocks.get(token);
    if (cached !== undefined) return cached;
    const open = this.current();
    const first = token.tokens[0];
    if (first && open?.kind === 'inline' && token === open.token) {
      // An edit can replace a terminal tag while retaining the first
      // child. Once a suffix follows, changing the tag would discard
      // this whole run, so the tag can join the cached prefix.
      const previous = this.cache.spans.get(first);
      const start = previous?.end ?? 0;
      const last = open.index === token.tokens.length && token.tokens[open.index - 1];
      const end = last && isTag(last) ? open.index - 1 : open.index;
      if (start > end) return super.paragraph(token);
      let prefix = previous?.html ?? '';
      if (end > start) {
        prefix += this.parser.parseInline(token.tokens.slice(start, end));
        this.cache.spans.set(first, { end, html: prefix });
      }
      return `<p>${prefix}${this.parser.parseInline(token.tokens.slice(end))}</p>\n`;
    }
    const html = super.paragraph(token);
    this.cache.blocks.set(token, html);
    return html;
  }

  private row(row: Row) {
    let text = '';
    for (const cell of row) text += this.tablecell(cell);
    return this.tablerow({ text });
  }

  override table(token: Tokens.Table) {
    const { header, rows } = token;
    const last = this.cache.tables.get(header);
    if (last?.rows === rows) return last.html;
    const head = last?.head ?? this.row(header);
    // Only the last row can be tentative on the continuing-table path.
    // An interrupted table can have fewer shared rows, so verify identity.
    let body = '';
    let i = 0;
    if (last && last.rows.length <= rows.length) {
      const count = Math.max(0, last.rows.length - 1);
      while (i < count && rows[i] === last.rows[i]) i++;
      if (i === count) body = last.body;
      else i = 0;
    }
    for (; i < rows.length - 1; i++) {
      const row = rows[i];
      if (row) body += this.row(row);
    }
    const tail = rows.at(-1);
    const complete = body;
    if (tail) body += this.row(tail);
    // Keep the two wrappers in sync with the pinned stock Marked renderer.
    const html = `<table>\n<thead>\n${head}</thead>\n${body ? `<tbody>${body}</tbody>` : ''}</table>\n`;
    this.cache.tables.set(header, { head, rows, body: complete, html });
    return html;
  }
}
