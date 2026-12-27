几年之后的金额是 \(A = P(1 + r)^n\)。[^1] 本金 1,000，年利率 5%，十年后是 **1,628.89**。推导过程见[维基百科](https://zh.wikipedia.org/wiki/复利)。

```ts
/** 几年之后的金额。 */
function amount(start: number, rate: number, years: number) {
  return start * (1 + rate) ** years; // 每年计一次息
}
```

| 年 | 金额 | 变化 |
| :--- | ---: | ---: |
| 0 | 1,000.00 | |
| 5 | 1,276.28 | +27.6% |
| 10 | 1,628.89 | +62.9% |

```mermaid
flowchart LR
  A[开始] --> B{还有下一年？}
  B -- 有 --> C[加上利息]
  C --> B
  B -- 没有 --> D[结果]
```

<details>
<summary>如果每个月计一次息呢？</summary>

利率除以 12，年数乘以 12：1,647.01。

</details>

[^1]: *P* 是本金，*r* 是年利率，*n* 是年数。
