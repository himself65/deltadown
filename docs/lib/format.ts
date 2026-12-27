/** 27,234,495 */
export const count = (n: number) => n.toLocaleString('en');

/** Two or three digits are enough for a time: 0.0066, 0.40, 5.7, 11.3, 939 */
export const digits = (ms: number) =>
  ms >= 100 ? count(Math.round(ms)) : ms >= 1 || ms === 0 ? ms.toFixed(1) : ms.toPrecision(2);
