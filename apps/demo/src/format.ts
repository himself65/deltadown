const integers = new Intl.NumberFormat('en-US');
export const count = (value: number) => integers.format(value);
export function ms(value: number) {
  if (value === 0) return '0 ms';
  if (value < 0.001) return '<0.001 ms';
  return `${value.toFixed(value < 1 ? 3 : 2)} ms`;
}
export function speed(stock: number, incremental: number) {
  if (!stock || !incremental) return null;
  const ratio = stock / incremental;
  if (ratio < 0.01) return '<0.01';
  return ratio.toFixed(ratio < 10 ? 2 : 1);
}
