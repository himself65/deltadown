import { lexFull, lexAppend } from './.vecto-hawk/vecto-main/runnable.ts';
import { vectoStream } from './vecto.mjs';

export function create() {
  return vectoStream(lexFull, lexAppend);
}
