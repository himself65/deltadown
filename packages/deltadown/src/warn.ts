import { markedFingerprint, verifiedVersions } from './versions.js';

// Bundlers write the value in place of this. Without one, a browser has no such object.
declare const process: { env: { NODE_ENV?: string } };

let warned = false;

/** Says once, and not in production, why long texts take longer than they could. */
export function warnAboutMarked(): void {
  try {
    if (process.env.NODE_ENV === 'production' || warned) return;
  } catch {
    return;
  }
  warned = true;
  const versions = verifiedVersions();
  const last = versions.pop();
  console.warn(
    `deltadown: every update reads the complete text again, because the installed Marked has rules that are not known (${markedFingerprint()}). ` +
      `The result is right, but long texts get slow. Install marked ${versions.join(', ')} or ${String(last)}. See https://deltadown.dev/en/docs/limits/#marked`,
  );
}
