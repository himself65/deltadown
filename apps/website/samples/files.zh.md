### 回答为什么停在一半

reader 释放得太早。<file line="42">src/stream.ts</file> 在循环里就调用了 `releaseLock()`，第二次读取会报错。

1. 把这行移到循环下面的 `finally` 里。
2. 删掉 <file line="17">src/chat.tsx</file> 里的重试，它把错误盖住了。
3. 再跑一遍 <file line="88">test/stream.test.ts</file>。

锁一旦释放，这个 reader 就不能再读了。<reference url="https://developer.mozilla.org/en-US/docs/Web/API/ReadableStreamDefaultReader/releaseLock">MDN</reference>
