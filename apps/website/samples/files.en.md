### Why the reply stops halfway

The reader is released too early. <file line="42">src/stream.ts</file> calls `releaseLock()` inside the loop, so the second read throws.

1. Move the call into `finally`, below the loop.
2. Remove the retry in <file line="17">src/chat.tsx</file>. It hides the error.
3. Run <file line="88">test/stream.test.ts</file> again.

Once the lock is released, that reader cannot read any more. <reference url="https://developer.mozilla.org/en-US/docs/Web/API/ReadableStreamDefaultReader/releaseLock">MDN</reference>
