浏览器缓存文件有两种方式 [1](https://developer.mozilla.org/zh-CN/docs/Web/HTTP/Guides/Caching)：

| 响应头 | 浏览器怎么做 | 适合什么 |
| --- | --- | --- |
| `max-age=31536000` | **不问服务器**，直接用缓存 | 文件名里带哈希的文件 |
| `no-cache` | 存一份，但每次都**先问一下** | 页面本身 |

缓存还能用的话，服务器只回一个 **304**，不会再发文件 [2](https://www.rfc-editor.org/rfc/rfc9110)。
