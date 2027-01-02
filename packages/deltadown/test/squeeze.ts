/** Calls this with hardly any stack left, then with a little more each time, until it returns. */
export function squeeze(call: () => void, ...padding: number[]): void {
  try {
    squeeze(call, ...padding);
  } catch {
    call();
  }
}
