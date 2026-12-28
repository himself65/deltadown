/** The package these pages describe. The pages name it too: README.md says how to rename it. */
export const packageName = 'deltadown';
export const repository = `https://github.com/himself65/${packageName}`;

/** Where the site is public. Agents and search engines need complete addresses. */
export const site = 'https://deltadown.dev';

/**
 * Set to true with the first npm release, when the repository is public as well. Until then, the pages
 * explain how to build the archive, and nothing on the first page leads to the repository.
 */
export const released = false as boolean;

/** For a site that does not live at the root of its domain, such as `/markdown`. */
export const basePath = process.env.NEXT_PUBLIC_BASE_PATH ?? '';
