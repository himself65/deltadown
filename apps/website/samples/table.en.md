Here are the HTTP status codes you are likely to meet, in order.

| Code | Name | When you see it |
| ---: | --- | --- |
| 100 | Continue | The server is ready for a large request body |
| 101 | Switching Protocols | A connection becomes a WebSocket |
| 103 | Early Hints | Links to preload, sent ahead of the page |
| 200 | OK | It worked |
| 201 | Created | A new resource exists, see `Location` |
| 202 | Accepted | The work will happen later |
| 204 | No Content | It worked and there is nothing to show |
| 206 | Partial Content | An answer to a `Range` request |
| 301 | Moved Permanently | Update your links |
| 302 | Found | Go there for now, keep the old link |
| 303 | See Other | Fetch the result with `GET` |
| 304 | Not Modified | Your cached copy is still good |
| 307 | Temporary Redirect | Like 302, and the method stays the same |
| 308 | Permanent Redirect | Like 301, and the method stays the same |
| 400 | Bad Request | The server could not read the request |
| 401 | Unauthorized | You are not signed in |
| 403 | Forbidden | You are signed in, and still not allowed |
| 404 | Not Found | Nothing at this address |
| 405 | Method Not Allowed | Right address, wrong method |
| 408 | Request Timeout | The client was too slow |
| 409 | Conflict | Somebody else changed it first |
| 410 | Gone | It was here, and it will not come back |
| 412 | Precondition Failed | `If-Match` did not match |
| 413 | Content Too Large | Send less |
| 415 | Unsupported Media Type | Wrong `Content-Type` |
| 422 | Unprocessable Content | Well formed, but it makes no sense |
| 429 | Too Many Requests | Wait, then try again |
| 500 | Internal Server Error | A bug on the server |
| 502 | Bad Gateway | The proxy got a broken answer |
| 503 | Service Unavailable | Overloaded, or down for maintenance |
| 504 | Gateway Timeout | The proxy got no answer in time |

Two of them deserve care: retry **429** and **503** only after the time in `Retry-After`.
