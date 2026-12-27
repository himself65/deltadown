import { Tokenizer, type TokenizerObject, type Tokens } from 'marked';
import { recordMaskedCell } from './tag-context.js';
import type { TagGrammar } from './tags.js';

// Choose a separator absent from this table. The leading private-use
// unit never occurs inside the rest of the marker, even in the collision case.
function pipeMarker(input: string): string {
  let marker = '\uE000';
  while (input.includes(marker)) marker += '\uE001';
  return marker;
}

function protect(raw: string, grammar: TagGrammar, marker: string): string {
  return raw
    .split('\n')
    .map((line) => {
      let masked = '';
      let last = 0;
      if (line.includes('<') && line.includes('|')) {
        for (const { offset, tag } of grammar.spans(line, true)) {
          if (!tag.raw.includes('|')) continue;
          masked += line.slice(last, offset) + tag.raw.replaceAll('|', marker);
          last = offset + tag.raw.length;
        }
      }
      return masked + line.slice(last);
    })
    .join('\n');
}

/** Keep Marked in charge of row boundaries, alignment, padding and escapes. */
export function tagTable(grammar: TagGrammar): TokenizerObject['table'] {
  return function (src) {
    const raw = this.rules.block.table.exec(src)?.[0];
    if (!raw?.includes('<')) return false;
    const marker = pipeMarker(raw);
    const masked = protect(raw, grammar, marker);
    if (masked === raw) return false;
    const queue = this.lexer.inlineQueue;
    const before = queue.length;
    const table = Tokenizer.prototype.table.call(this, masked);
    if (!table) return;
    const restore = (text: string) => text.replaceAll(marker, '|');
    const cell = (entry: Tokens.TableCell) => {
      entry.text = restore(entry.text);
    };
    recordMaskedCell(table);
    table.raw = restore(table.raw);
    table.header.forEach(cell);
    for (const row of table.rows) row.forEach(cell);
    // Marked queued strings during table(). Restore those snapshots as
    // well, before it evaluates any of the table's inline jobs.
    for (let i = before; i < queue.length; i++) {
      const job = queue[i];
      if (job) job.src = restore(job.src);
    }
    return table;
  };
}
