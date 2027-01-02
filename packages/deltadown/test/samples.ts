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

/** Each ASCII character takes the place of `C` here, so every set of characters in a rule gets all. */
const places = [
  // Blocks
  ...[
    'C a',
    'CCC',
    '-Ca',
    '- Ca',
    '1Ca',
    '1.Ca',
    '#Ca',
    '# a C',
    '# a #C',
    '>Ca',
    'aC\n===',
    'a\n=C=',
  ],
  ...[
    'a\n-C-',
    '---C',
    '- - C',
    '```C\nx\n```',
    '```a C\nx',
    '```\nx\n```C',
    '~~~C\nx',
    '<divC>x',
    '<divC\nx',
  ],
  ...[
    '<preC\nx',
    '</divC>',
    '<aC>\nx',
    '<!C>\nx',
    '<?C\nx',
    '|aC|b|\n|-|-|\n|C|d|',
    '|a|\n|C-|',
    '|a|\n|-C|',
  ],
  ...[
    '|a|\n|-|\nC b',
    'a\nC b',
    '- a\nC b',
    '- a\n\nCb',
    '- a\n  C',
    '- [C] a',
    '- [x]Ca',
    '[a]C /u\n\n[a]',
  ],
  ...[
    '[a]: /u C\n\n[a]',
    '[a]: C\n\n[a]',
    '[a]: <C>\n\n[a]',
    '[a]: /u "C"\n\n[a]',
    '[a]: /u (C)\n\n[a]',
  ],
  ...['[C]: /u\n\n[C]', '[aCb]: /u\n\n[aCb]'],
  // Text
  ...[
    'aC',
    '\\C',
    'a  C\nb',
    'a\nCb',
    '`C`',
    '``C``',
    '*C*',
    'C*a*',
    '*a*C',
    '*aC*',
    '_C_',
    'C_a_',
    '_a_C',
  ],
  ...[
    '**C**',
    '~C~',
    'C~~a~~',
    '~~a~~C',
    '&C;',
    '&Clt;',
    '&lCt;',
    '&ltC',
    '&#C;',
    '&#6C;',
    '&#xC;',
    '&#x4C;',
  ],
  ...[
    '[a](C)',
    '[a](<C>)',
    '[a](bC)',
    '[a](b C)',
    '[a](b "C")',
    '[a](b "c"C)',
    "[a](b 'C')",
    '[a](b (C))',
  ],
  ...[
    '[aCb](c)',
    '[a]C(b)',
    '![C](b)',
    '![a](C)',
    '<aC>',
    '<a C>',
    '<a bC="c">',
    '<a b=C>',
    "<a b='C'>",
  ],
  ...[
    '<a b="C">',
    '<a b="c"C>',
    '</aC>',
    'a<!C>',
    'a<!--C-->',
    'a<?C?>',
    'a<![CDATA[C]]>',
    '<aC:b>',
    '<ab:C>',
  ],
  ...[
    '<C@b.c>',
    '<aCb@c.d>',
    '<a@bCc.d>',
    '<a@b.cCd>',
    'http://C',
    'http://aCb.c',
    'http://a.bC',
    'httpC//a.b',
  ],
  ...[
    'http://a.b/Cc',
    'Chttp://a.b',
    'wwwCa.b',
    'www.aCb.c',
    'www.a.bC',
    'Cwww.a.b',
    'aCb@c.d',
    'a@bCc.d',
  ],
  ...['a@b.cC', 'Ca@b.c', 'mailtoCa@b.c'],
];
export const sweep = Array.from({ length: 128 }, (_, unit) =>
  places.map((place) => place.replaceAll('C', () => String.fromCharCode(unit))),
).flat();

const times = (text: string, ...counts: number[]) => counts.map((n) => text.repeat(n));
const quotes = (count: number) => '>'.repeat(count);
/** What the rules count, at each limit and behind it. */
export const limits = [
  ...times('1', 9, 10).map((number) => `${number}. a`),
  ...times(' ', 3, 4).flatMap((space) => [`${space}# a`, `-${space} a`, `a\n\n${space}- b`]),
  ...times('#', 6, 7).map((marks) => `${marks} a`),
  ...times('b', 999, 1000).map((label) => `[${label}]: /u\n\n[${label}]`),
  ...times('b', 63, 64).map((part) => `<a@${part}.c>`),
  ...times('b', 32, 33).map((scheme) => `<${scheme}:c>`),
  ...times('a.', 10, 11).map((parts) => `www.${parts}_b`),
  ...times('1', 7, 8).map((number) => `&#${number};`),
  ...times('1', 6, 7).map((number) => `&#x${number};`),
  // A label, and a text with references, in which the end of an emphasis does not count.
  ...times('b', 998, 999).map((label) => `[${label}*]: /u\n\n*[${label}*]* a`),
  `[${'b'.repeat(998)}*]: /u\n\n*[${'b'.repeat(998)}*b] a*`,
  ...['[c]', '`c` ', '\\!']
    .flatMap((part) => times(part, 999, 1000))
    .map((text) => `[a]: /u\n\n*b [${text}*][a] c*`),
  // To place the last line, the lexer reads these quotes and lists ahead. A document has 20000 units
  // for this. These need exactly so many, one more or a few more.
  ...[2, 3].map((marks) => `-\n  ${quotes(marks)} ${quotes(201 - marks)}\nb`),
  ...[4, 5].map((marks) => `- .\nb\n  ${quotes(marks)} ${quotes(201 - marks)}\nc`),
  `- - x\n\n  ${quotes(6)} ${quotes(195)}\nb`,
  `- ${quotes(14)}.\nb\n  ${quotes(169)} ${quotes(27)}\nc`,
  `-\n  ${quotes(202)}\nb\n-\n  ${quotes(12)} >>\nc`,
  `-\n  + ${quotes(202)}\nb\n\n  x\n  -\nc`,
  `-\n  + ${quotes(8)} ${quotes(190)}.\nb\n\n  x\n  -\nc`,
  `- a\n  ${'- + '.repeat(72)}-\nx`,
  // A stream gives only the list to the lexer at first.
  `a\n\n-\n  ${quotes(202)}\nb`,
];

/** Short documents for branches of Marked that no other document here reaches. A search found them. */
export const corners = [
  ...[
    '[<?]>',
    '>```\n>\t',
    '- >`\n.\n=',
    '1. \n\t>\nb',
    '>- |\n|\n>',
    '[\\]``]()',
    '~~*~~a~~',
    '*a**a**~*',
  ],
  ...[
    '-\t~~~\n\t -',
    '- >\n  >\n ',
    '>\t```\n> \t',
    '>- |\n!\n>]',
    '![~~)~~]()',
    '-    >.\n\t>',
    '- - ```\n|-',
    '- >y\n\t1.\nx',
  ],
  ...[
    '- x\n\t  y\n=',
    '1. >-|\n=\t>',
    '>\t~~~\n>~~~',
    '>0. ;\n \n>\t',
    '1. y\n[\n;]:c',
    '- - ```\n\t-\t=',
    '- - ```&`\n|-',
    '- v\n  1. \n-|',
  ],
  ...[
    '- x\n  2. z\nv',
    '- ~~~\n  .\n->',
    '1. y\n=\n   |-',
    '[```\\[```]()',
    'http://x\\~~]',
    ' 1. ```\n\t\n\n1.',
    '- - ~~~\n\t`\n|-',
    'http://x\\***<',
  ],
  ...[
    ' - - .\n   ->\na',
    '- - ~~~\n  `\n|-',
    '1.   - |\n    -',
    '1. - <\n   |\n|-',
    '1. - v\n\n   |\n|-',
    '1.\n   ~~~\n\t```\n|',
    '- x\n[a]:\n  -|\ny\n  =',
    '- - >--\n         y\n-|',
  ],
];
