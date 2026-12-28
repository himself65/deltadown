import { colors, download, type Library, react, result, type TextName } from '@/lib/results';
import { memoryTable, parserTable, reactTable, type Results, sizeTable, staysTable, time, type Value } from '@/lib/tables';

/** The lowest values are marked. */
function Table({ head, rows }: Results) {
  return (
    <div className="results">
      <table>
        <thead>
          <tr>{head.map((text) => <th key={text} scope="col">{text}</th>)}</tr>
        </thead>
        {[...Map.groupBy(rows, ({ group }) => group)].map(([group, rows]) => (
          <tbody key={group ?? ''}>
            {group && <tr className="results-group"><th scope="rowgroup" colSpan={head.length}>{group}</th></tr>}
            {rows.map(({ name, note, cells, best }) => (
              <tr key={name}>
                <th scope="row">{name}{note && <small>{note}</small>}</th>
                {cells.map((text, i) => <td key={head[i + 1]}>{best[i] ? <strong>{text}</strong> : text}</td>)}
              </tr>
            ))}
          </tbody>
        ))}
      </table>
    </div>
  );
}

export const ReactTable = ({ locale, value }: { locale: string; value: Value }) => <Table {...reactTable(locale, value)} />;
export const SizeTable = ({ locale }: { locale: string }) => <Table {...sizeTable(locale)} />;
export const MemoryTable = ({ locale }: { locale: string }) => <Table {...memoryTable(locale)} />;
export const StaysTable = ({ locale }: { locale: string }) => <Table {...staysTable(locale)} />;
export const ParserTable = ({ locale }: { locale: string }) => <Table {...parserTable(locale)} />;

/** A measured time in the middle of a sentence. */
export const Ms = ({ text, library, value = 'p95' }: { text: TextName; library: Library; value?: Value }) =>
  `${time(result(text, library)[value])} ms`;

/** What a library adds to a page, compressed, with what it loads later. */
export const Size = ({ library }: { library: Library }) => `${String(Math.round(download(react.about.sizes[library]) / 1000))} kB`;

/** The time for the whole block of code, with colors. */
export const ColorTime = ({ library }: { library: keyof typeof colors.results }) => `${String(Math.round(colors.results[library]))} ms`;
