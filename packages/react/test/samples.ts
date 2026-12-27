/** Every kind of block, with formatting that is open for a while in a stream. */
export const page = `Setup
===

# A **bold** start & a \`code\` end

One paragraph with **bold**, *italic*, ***both***, ~~old~~ and **bold with *more* inside**.
It has a [link to **docs**](https://example.com/a_b "Title"), a bare https://example.com/x_y,
snake_case, 2 * 3 * 4, C:\\\\dir and &lt;tag&gt;.

- one
- two **strong**
  - nested \`a | b\`
  - [ ] a task
  - [x] a **finished** one
- three

1. First

   More of it.
2. Second
3. Third

> **Note** in a quote
> - with a list
>
> and an end

| Name | Count | Note |
| :--- | ---: | :-: |
| **a** | 1 | \`x\` |
| [b](/b) | 22 | line<br>break |
| c | 333 |

\`\`\`ts title="a.ts"
const a: string = \`**not bold**\`;

---
\`\`\`

---

![A **small** picture](https://example.com/a.png) and the last words.
`;

export const cjk = `# 流式**输出**

这是**重点**，这也是**“引号”**的强调，中间的**词**也可以。访问https://example.com/路径。看看5~6、7~8。

1. **先冻结分支。**只收修复。
2. **再发预发布版。**

| 名称 | 说明 |
| --- | --- |
| **甲** | 第一~~行~~ |
`;

export const cjkOptions = { cjkEmphasis: true, singleTilde: false, cjkUrlBoundary: true };
