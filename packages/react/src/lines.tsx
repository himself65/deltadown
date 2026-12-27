import { type CSSProperties, memo } from 'react';

/** A piece of a line in one color. */
export interface Piece {
  content: string;
  style?: CSSProperties | undefined;
}
export type Line = string | readonly Piece[];

const size = 32;

/**
 * The lines of a block of code, each in a `<span class="line">`. The same line has to be the same
 * object: groups of lines that did not change are not drawn again.
 */
export function Lines({ lines }: { lines: readonly Line[] }) {
  const groups = [];
  for (let at = 0; at < lines.length; at += size)
    groups.push(<Group key={at} lines={lines.slice(at, at + size)} />);
  return groups;
}

const Group = memo(
  function Group({ lines }: { lines: readonly Line[] }) {
    // biome-ignore lint/suspicious/noArrayIndexKey: Lines are only added at the end.
    return lines.map((line, i) => <Row key={i} line={line} />);
  },
  ({ lines: a }, { lines: b }) => a.length === b.length && a.every((line, i) => line === b[i]),
);

const Row = memo(function Row({ line }: { line: Line }) {
  return (
    <>
      <span className="line">
        {typeof line === 'string'
          ? line
          : line.map(({ content, style }, i) => (
              // biome-ignore lint/suspicious/noArrayIndexKey: A piece has nothing else to go by.
              <span key={i} style={style}>
                {content}
              </span>
            ))}
      </span>
      {'\n'}
    </>
  );
});
