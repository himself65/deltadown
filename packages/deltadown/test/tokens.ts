import assert from 'node:assert/strict';
import type { MarkedToken, Token } from 'marked';

// The public Token union admits arbitrary plugin output. These tests use the
// stock grammar, so the discriminant identifies a built-in token shape.
function matches<K extends MarkedToken['type']>(
  token: Token | undefined,
  type: K,
): token is Extract<MarkedToken, { type: K }> {
  return token?.type === type;
}

export function tokenAt<K extends MarkedToken['type']>(
  tokens: readonly Token[],
  index: number,
  type: K,
) {
  const token = tokens.at(index);
  assert.ok(
    matches(token, type),
    `Expected a ${type} at index ${String(index)}, got ${String(token?.type)}`,
  );
  return token;
}
