A browser can keep a file in two ways [1](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/Caching):

| Header | What the browser does | Use it for |
| --- | --- | --- |
| `max-age=31536000` | Uses its copy **without asking** | Files with a hash in their name |
| `no-cache` | Keeps a copy, and **asks first** each time | The page itself |

If the copy is still good, the server answers **304** and sends no file [2](https://www.rfc-editor.org/rfc/rfc9110).
