The amount after some years is \(A = P(1 + r)^n\).[^1] With 1,000 at 5% for ten years, that is **1,628.89**. The [article on Wikipedia](https://en.wikipedia.org/wiki/Compound_interest) derives it.

```ts
/** The amount after some years. */
function amount(start: number, rate: number, years: number) {
  return start * (1 + rate) ** years; // once a year
}
```

| Year | Amount | Change |
| :--- | ---: | ---: |
| 0 | 1,000.00 | |
| 5 | 1,276.28 | +27.6% |
| 10 | 1,628.89 | +62.9% |

```mermaid
flowchart LR
  A[Start] --> B{Next year?}
  B -- yes --> C[Add interest]
  C --> B
  B -- no --> D[Result]
```

<details>
<summary>What if interest is added every month?</summary>

Divide the rate by 12 and multiply the years by 12: 1,647.01.

</details>

[^1]: *P* is the start, *r* the rate for one year, *n* the number of years.
