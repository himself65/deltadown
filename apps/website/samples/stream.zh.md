## 把模型的回复流式传到浏览器

用**服务器推送事件**（SSE）就够了。模型本来就是一小段一小段地吐字，数据只往一个方向走，`fetch` 又能边收边读，不需要为此开一个 WebSocket。

| 方式 | 方向 | 断线重连 | 适合 |
| --- | --- | --- | --- |
| SSE | 服务器到客户端 | 自带 | 模型回复、日志 |
| WebSocket | 双向 | 自己写 | 游戏、协同编辑 |
| 长轮询 | 客户端去问 | 每次请求 | 很旧的代理 |

### 客户端要做的事

1. 发出请求，从 `response.body` 拿到 reader。
2. 全程只用**一个** `TextDecoder`，这样被切成两半的汉字也能拼回来。
3. 把文字交给解析器，再把拿到的结果画出来。

```ts
const reader = response.body.getReader();
const decoder = new TextDecoder();

while (true) {
  const { done, value } = await reader.read();
  if (done) break;
  show(stream.write(decoder.decode(value, { stream: true })));
}
```

> 留好原文。连接断了可以让模型接着写，也随时可以重新解析一遍。

### 容易出问题的地方

- 有的代理会攒够整个响应才往下发。给这个接口加上 `X-Accel-Buffering: no`。
- 手机慢的时候，两帧之间可能收到好几段。先拼起来，**一帧只画一次**。
- 用户关掉页面时要中止请求，不然模型还在写，你还在付钱。

格式本身很简单：每行以 `data:` 开头，每个事件后面空一行。[HTML 标准](https://html.spec.whatwg.org/multipage/server-sent-events.html)里写得很清楚。
