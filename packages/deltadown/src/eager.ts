// The same library, with the fast paths from the start. Node.js and React Native get this one,
// where the size of the first download does not count.
import { createFastStream } from './fast.js';
import { setFastPaths } from './stream.js';

export * from './index.js';

setFastPaths(createFastStream);
