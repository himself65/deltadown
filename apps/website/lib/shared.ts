/** The package these pages describe. The pages name it too: README.md says how to rename it. */
export const packageName = 'deltadown';
export const repository = `https://github.com/himself65/${packageName}`;

/** Where the site is public. Agents and search engines need complete addresses. */
export const site = 'https://deltadown.dev';

/** For a site that does not live at the root of its domain, such as `/markdown`. */
export const basePath = process.env.NEXT_PUBLIC_BASE_PATH ?? '';
