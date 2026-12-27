## Streaming a reply to the browser

Use **server-sent events**. The model produces text in small pieces, the traffic only flows one way, and `fetch` can read the response body while it is still arriving. You do not need a socket for this.

| Transport | Direction | Reconnects | Good for |
| --- | --- | --- | --- |
| Server-sent events | server to client | built in | model replies, logs |
| WebSocket | both ways | you write it | games, shared editing |
| Long polling | client asks | every request | very old proxies |

### On the client

1. Send the request and take a reader from `response.body`.
2. Decode with **one** `TextDecoder`, so that a character split between two pieces survives.
3. Hand the text to the parser and draw what comes back.

```ts
const reader = response.body.getReader();
const decoder = new TextDecoder();

while (true) {
  const { done, value } = await reader.read();
  if (done) break;
  show(stream.write(decoder.decode(value, { stream: true })));
}
```

> Keep the raw text. If the connection drops you can ask the model to go on from there, and you can always parse it again.

### What goes wrong

- Some proxies hold back the whole response. Send `X-Accel-Buffering: no` on this route.
- A slow phone may receive several pieces between two frames. Join them, and draw **once per frame**.
- When the reader closes the tab, abort the request. Otherwise the model keeps writing and you keep paying.

The format itself is small: lines that start with `data:`, and a blank line after each event. The [HTML standard](https://html.spec.whatwg.org/multipage/server-sent-events.html) describes all of it.
