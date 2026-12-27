/** The text of the cells of a table on the page. */
export function readTable(table: HTMLTableElement): string[][] {
  return Array.from(table.rows, (row) =>
    // biome-ignore lint/performance/useDomNodeTextContent: It has the line breaks of the page.
    Array.from(row.cells, (cell) => (cell.innerText ?? cell.textContent ?? '').trim()),
  );
}

export function toCsv(rows: string[][]): string {
  const cell = (text: string) => {
    // A spreadsheet runs what starts like this as a formula. Numbers such as -5% stay.
    const formula = /^[=@\t\r]|^[+-](?![\d.,\s]*%?$)/.test(text);
    const value = formula ? `'${text}` : text;
    return /[",\r\n]/.test(value) ? `"${value.replaceAll('"', '""')}"` : value;
  };
  return rows.map((row) => row.map(cell).join(',')).join('\r\n');
}

export function toMarkdown([head = [], ...rows]: string[][]): string {
  const line = (cells: string[]) =>
    `| ${cells.map((cell) => cell.replace(/([\\|])/g, '\\$1').replace(/\s*\n\s*/g, '<br>')).join(' | ')} |`;
  return [line(head), line(head.map(() => '---')), ...rows.map(line)].join('\n');
}
