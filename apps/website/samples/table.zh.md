常见的 HTTP 状态码按顺序列在下面。

| 状态码 | 名称 | 什么时候会看到 |
| ---: | --- | --- |
| 100 | Continue | 服务器可以接收很大的请求体了 |
| 101 | Switching Protocols | 连接升级成 WebSocket |
| 103 | Early Hints | 页面还没好，先告诉你可以预加载什么 |
| 200 | OK | 成功 |
| 201 | Created | 新资源已建好，地址在 `Location` 里 |
| 202 | Accepted | 收下了，稍后处理 |
| 204 | No Content | 成功，没有内容要显示 |
| 206 | Partial Content | 回应 `Range` 请求 |
| 301 | Moved Permanently | 永久搬走，请更新链接 |
| 302 | Found | 暂时去那边，旧链接还要留着 |
| 303 | See Other | 用 `GET` 去取结果 |
| 304 | Not Modified | 缓存还能用 |
| 307 | Temporary Redirect | 同 302，请求方法不变 |
| 308 | Permanent Redirect | 同 301，请求方法不变 |
| 400 | Bad Request | 服务器看不懂这个请求 |
| 401 | Unauthorized | 没登录 |
| 403 | Forbidden | 登录了，但没有权限 |
| 404 | Not Found | 这个地址什么都没有 |
| 405 | Method Not Allowed | 地址对，方法不对 |
| 408 | Request Timeout | 客户端太慢 |
| 409 | Conflict | 别人先改过了 |
| 410 | Gone | 以前有，以后不会再有 |
| 412 | Precondition Failed | `If-Match` 对不上 |
| 413 | Content Too Large | 请求体太大 |
| 415 | Unsupported Media Type | `Content-Type` 不对 |
| 422 | Unprocessable Content | 格式没错，内容讲不通 |
| 429 | Too Many Requests | 等一会儿再试 |
| 500 | Internal Server Error | 服务器自己出错 |
| 502 | Bad Gateway | 代理拿到了坏的响应 |
| 503 | Service Unavailable | 过载，或者在维护 |
| 504 | Gateway Timeout | 代理等不到响应 |

有两个要小心：遇到 **429** 和 **503**，按 `Retry-After` 给的时间等过再重试。
