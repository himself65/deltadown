/** The package these pages describe. The pages name it too: README.md says how to rename it. */
export const packageName = 'deltadown';
export const repository = `https://github.com/himself65/${packageName}`;

/** Set to true with the first npm release. Until then, the pages explain how to build the archive. */
export const released = false as boolean;

/** For a site that does not live at the root of its domain, such as `/markdown`. */
export const basePath = process.env.NEXT_PUBLIC_BASE_PATH ?? '';
