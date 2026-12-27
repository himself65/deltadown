import assert from 'node:assert/strict';
import { isDeepStrictEqual } from 'node:util';
import { marked } from 'marked';
import * as hawk from './hawk.mjs';
import * as vecto from './vecto.mjs';
import * as vectoMain from './vecto-main.mjs';

const source =
  '[link][ref]\n\n' +
  'Long paragraph with relatively stable words.\n\n'.repeat(8) +
  '[ref]: /resolved\n';

for (const [name, adapter] of Object.entries({ vecto, vectoMain, hawk })) {
  const stream = await adapter.create();
  const table = await adapter.create();
  const first = table.write('Stable\n\n| H |\n|---|\n| a |\n');
  let prefix = '';
  let payloadMismatches = 0;
  let snapshotMismatches = 0;
  for (const char of source) {
    prefix += char;
    const result = stream.write(char);
    const expected = marked.lexer(prefix);
    if (!isDeepStrictEqual(result, expected)) snapshotMismatches++;
    if (!isDeepStrictEqual([...result], [...expected])) payloadMismatches++;
  }
  const final = stream.end();
  assert.deepStrictEqual([...final], [...marked.lexer(source)]);
  if (adapter === hawk) {
    assert(!Object.hasOwn(final, 'links'));
    assert(payloadMismatches > 0);
  } else {
    assert.equal(stream.degradedReason, 'link-definition');
    assert.equal(snapshotMismatches, 0);
  }
  const second = table.write('| b |\n');
  assert.deepStrictEqual([...second], [...marked.lexer('Stable\n\n| H |\n|---|\n| a |\n| b |\n')]);
  const reusedRow = first.at(-1).rows[0] === second.at(-1).rows[0];
  console.log({ name, prefixes: prefix.length, payloadMismatches, snapshotMismatches, reusedRow });
}
