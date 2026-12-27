const words = 'river stone quiet lamp garden copper winter signal paper orbit velvet harbor'.split(
  ' ',
);
const w = (i) => `${words[i % 12]} ${words[(i * 5 + 3) % 12]} ${words[(i * 7 + 1) % 12]}`;
const s = (i) => `The ${w(i)} was near the ${w(i + 4)} for a while.`;
const fill = (n, f) => {
  let t = '',
    i = 0;
  while (t.length < n) t += f(i++);
  return t;
};
const r = (u) => (n) => u.repeat(Math.ceil(n / u.length));
const ai = {
  prose: (n) => fill(n, (i) => `${s(i)} ${s(i + 3)}\n\n`),
  'one very long paragraph': (n) => fill(n, (i) => `${s(i)} `),
  'one long paragraph with bold and code': (n) =>
    fill(n, (i) => `${s(i)} Use \`${words[i % 12]}()\` and **${w(i)}** here. `),
  'one long paragraph with links': (n) =>
    fill(n, (i) => `${s(i)} See [${w(i)}](https://a.example/p/${i}?q=1) too. `),
  'one paragraph, hard line breaks': (n) => fill(n, (i) => `${s(i)}\n`),
  'one paragraph, line breaks and bold': (n) => fill(n, (i) => `**${w(i)}:** ${s(i)}\n`),
  'headings and prose with bold and code': (n) =>
    fill(n, (i) => `## ${w(i)}\n\n${s(i)} Use \`${words[i % 12]}()\` and **${w(i)}**.\n\n`),
  'bullets: **label**: text': (n) => fill(n, (i) => `- **${w(i)}**: ${s(i)}\n`),
  'bullets with code': (n) => fill(n, (i) => `- \`${words[i % 12]}(${i})\` ${s(i)}\n`),
  'bullets with links': (n) => fill(n, (i) => `- [${w(i)}](https://a.example/${i}) ${s(i)}\n`),
  'loose bullets': (n) => fill(n, (i) => `- **${w(i)}**: ${s(i)}\n\n`),
  'numbered steps, nested bullets': (n) =>
    fill(n, (i) => `${i + 1}. **${w(i)}**\n   - ${s(i)}\n   - ${s(i + 1)}\n`),
  'numbered steps, nested bullets, loose': (n) =>
    fill(n, (i) => `${i + 1}. **${w(i)}**\n\n   - ${s(i)}\n   - ${s(i + 1)}\n\n`),
  'numbered steps, each with a code block': (n) =>
    fill(
      n,
      (i) =>
        `${i + 1}. ${s(i)}\n\n   \`\`\`js\n   const v${i} = f(${i});\n   g(v${i});\n   \`\`\`\n\n`,
    ),
  'one numbered step with a long code block': (n) =>
    `1. Run this:\n\n   \`\`\`js\n${fill(n, (i) => `   const v${i} = f(${i}); // ${w(i)}\n`)}`,
  'three levels of bullets': (n) =>
    fill(n, (i) => `- ${w(i)}\n  - ${w(i + 1)}\n    - ${s(i)}\n    - ${s(i + 2)}\n`),
  'task list': (n) => fill(n, (i) => `- [${i % 2 ? 'x' : ' '}] ${s(i)}\n`),
  'code block': (n) => `\`\`\`ts\n${fill(n, (i) => `const v${i} = f(${i}); // ${w(i)}\n`)}`,
  'many short code blocks': (n) =>
    fill(n, (i) => `${s(i)}\n\n\`\`\`ts\nconst v${i} = f(${i});\n\`\`\`\n\n`),
  'markdown inside a four-backtick block': (n) =>
    `\`\`\`\`markdown\n${fill(n, (i) => `# ${w(i)}\n\n\`\`\`js\nf(${i})\n\`\`\`\n\n`)}`,
  'table, plain cells': (n) =>
    `| a | b | c |\n|---|---|---|\n${fill(n, (i) => `| ${w(i)} | ${i} | ${w(i + 2)} |\n`)}`,
  'table, bold, code and links': (n) =>
    `| a | b | c |\n|---|---|---|\n${fill(n, (i) => `| **${w(i)}** | \`f(${i})\` | [${w(i + 2)}](https://a.example/${i}) |\n`)}`,
  'quote, one long paragraph': (n) => `> ${fill(n, (i) => `${s(i)} `)}`,
  'quote, many lines': (n) => fill(n, (i) => `> ${s(i)}\n`),
  'quote, many paragraphs': (n) => fill(n, (i) => `> **Note:** ${s(i)}\n>\n`),
  'quote holding a list': (n) => `> Notes:\n>\n${fill(n, (i) => `> - **${w(i)}**: ${s(i)}\n`)}`,
  'links after each sentence': (n) =>
    fill(n, (i) => `${s(i)} [${i + 1}](https://a.example/${i})\n\n`),
  'citations [1] without definitions': (n) => fill(n, (i) => `${s(i)} [${i + 1}][${i + 2}]\n\n`),
  'citations, definitions at the end': (n) => {
    const m = Math.floor(n / 130);
    return `${Array.from({ length: m }, (_, i) => `${s(i)} [${i + 1}]\n\n`).join('')}${Array.from({ length: m }, (_, i) => `[${i + 1}]: https://a.example/${i}\n`).join('')}${fill(n, (i) => `${s(i)}\n\n`)}`;
  },
  'log lines [INFO]: in prose': (n) => fill(n, (i) => `[INFO]: ${s(i)}\n\n`),
  'array access a[i]: in prose': (n) => fill(n, (i) => `Take v[${i}]: ${s(i)}\n\n`),
  'math with dollars': (n) =>
    fill(
      n,
      (i) =>
        `The value $x_{${i}} = \\frac{a_${i}}{b^2}$ holds, and $$\\sum_{k=1}^{n} k_${i}$$ too.\n\n`,
    ),
  'math with \\( and \\[': (n) =>
    fill(
      n,
      (i) =>
        `Let \\(x_{${i}} = \\alpha_i\\) then\n\n\\[\n\\sum_{k=1}^{n} k_${i} = y_{${i}}\n\\]\n\n`,
    ),
  'HTML: details and br': (n) =>
    fill(
      n,
      (i) => `<details>\n<summary>${w(i)}</summary>\n\n${s(i)}<br>${s(i + 1)}\n\n</details>\n\n`,
    ),
  'thinking tag, then prose': (n) => `<think>\n${fill(n, (i) => `${s(i)}\n`)}`,
  'one long HTML block': (n) => `<div>\n${fill(n, (i) => `<p>${s(i)}</p>\n`)}`,
  'Chinese prose with bold': (n) =>
    fill(
      n,
      (i) =>
        `这是第${i}段，**重点内容**需要注意，另外\`代码\`也会出现。下一句说明原因：结果很稳定。\n\n`,
    ),
  'Chinese bullets': (n) =>
    fill(n, (i) => `- **第${i}点**：这里是说明文字，包含\`代码\`和一些解释。\n`),
  'one long Chinese paragraph': (n) =>
    fill(n, (i) => `这是第${i}句，**重点内容**需要注意，另外\`代码\`也会出现。`),
  'emoji headings and bullets': (n) =>
    fill(n, (i) => `### ✅ ${w(i)}\n\n- 🚀 ${s(i)}\n- ⚠️ ${s(i + 1)}\n\n`),
  'raw JSON without a fence': (n) => `{\n${fill(n, (i) => `  "key_${i}": "${w(i)}",\n`)}`,
  'sections split by ---': (n) => fill(n, (i) => `${s(i)}\n\n---\n\n`),
  // Adjacent blocks without intervening blank lines.
  'intro line, list right below': (n) => `${s(1)}\n${fill(n, (i) => `- **${w(i)}**: ${s(i)}\n`)}`,
  'intro line, code block right below': (n) =>
    `${s(1)}\n\`\`\`js\n${fill(n, (i) => `const v${i} = f(${i}); // ${w(i)}\n`)}`,
  'intro line, table right below': (n) =>
    `${s(1)}\n| a | b | c |\n|---|---|---|\n${fill(n, (i) => `| ${w(i)} | ${i} | ${w(i + 2)} |\n`)}`,
  'steps and code blocks, no blank lines': (n) =>
    fill(n, (i) => `${i + 1}. ${s(i)}\n\`\`\`bash\nrun ${words[i % 12]} --n ${i}\n\`\`\`\n`),
  'code block, text right below': (n) =>
    fill(n, (i) => `\`\`\`ts\nconst v${i} = f(${i});\n\`\`\`\n${s(i)}\n`),
  'sections without blank lines': (n) =>
    fill(n, (i) => `## ${w(i)}\n${s(i)}\n- ${s(i + 1)}\n- ${s(i + 2)}\n`),
  'bold label, bullets, no blank lines': (n) =>
    fill(n, (i) => `**${w(i)}:**\n- ${s(i)}\n- ${s(i + 1)}\n`),
  'numbered steps, wrapped text': (n) =>
    fill(n, (i) => {
      const indent = ' '.repeat(`${i + 1}. `.length);
      return `${i + 1}. **${w(i)}**\n${indent}${s(i)}\n${indent}${s(i + 1)}\n`;
    }),
  'numbered steps, own paragraphs': (n) =>
    fill(n, (i) => `${i + 1}. **${w(i)}**\n\n   ${s(i)} Use \`${words[i % 12]}()\`.\n\n`),
  'one bullet, very long text': (n) =>
    `- **${w(1)}**: ${fill(n, (i) => `${s(i)} Use \`${words[i % 12]}()\` here. `)}`,
  'Chinese steps, nested bullets': (n) =>
    fill(
      n,
      (i) =>
        `${i + 1}. **第${i}步：准备环境**\n   - 先安装依赖，再运行\`脚本${i}\`。\n   - 确认输出正确，然后继续。\n`,
    ),
  'long paragraph with file_names and ~5': (n) =>
    fill(
      n,
      (i) =>
        `${s(i)} The file src/${words[i % 12]}_${words[(i + 1) % 12]}.ts takes ~${i} ms & more. `,
    ),
  'long paragraph with 2 * 3 and x < y': (n) =>
    fill(n, (i) => `${s(i)} Here ${i} * 3 < ${i} * 4 holds. `),
  'footnotes [^1] and their text': (n) =>
    fill(n, (i) => `${s(i)}[^${i + 1}]\n\n[^${i + 1}]: ${s(i + 1)}\n\n`),
  'a whole chat reply, repeated': (n) =>
    fill(
      n,
      (i) =>
        `## ${i + 1}. ${w(i)}\n\n${s(i)} Use \`${words[i % 12]}()\`:\n\n\`\`\`ts\nconst v${i} = f(${i});\n\`\`\`\n\n**Why it works:**\n\n1. **${w(i + 1)}** — ${s(i + 2)}\n2. **${w(i + 2)}** — ${s(i + 3)}\n   - ${s(i + 4)}\n\n| Option | Cost |\n|---|---|\n| ${w(i)} | ${i} |\n\n> **Note:** ${s(i + 5)}\n\n---\n\n`,
    ),
};
const hostile = {
  '[': r('['),
  ']': r(']'),
  '![': r('!['),
  '[a](': r('[a]('),
  '[a](<': r('[a](<'),
  '[a](b "': r('[a](b "'),
  '[a][': r('[a]['),
  '[a': r('[a'),
  'a]': r('a]'),
  '[[a]]': r('[[a]] '),
  '](': r(']('),
  '\\[': r('\\['),
  '*': r('*'),
  _: r('_'),
  '*a ': r('*a '),
  'a* ': r('a* '),
  '*a_ ': r('*a_ '),
  '**a *b ': r('**a *b '),
  _a: r('_a'),
  '*a': r('*a'),
  '**a': r('**a'),
  'a**': r('a**'),
  '~a ': r('~a '),
  '~~a': r('~~a'),
  '*a**b_c__': r('*a**b_c__ '),
  '`a': r('`a'),
  '`': r('`'),
  'growing backticks': (n) => fill(n, (i) => `a${'`'.repeat((i % 60) + 1)} `),
  '``a` ': r('``a` '),
  '<': r('<'),
  '<a ': r('<a '),
  '<a>': r('<a>'),
  '<!--': r('<!-- '),
  'a <!-- ': r('a <!-- '),
  'a <? ': r('a <? '),
  'a <![CDATA[ ': r('a <![CDATA[ '),
  '<a b="': r('<a b="'),
  'a <a b="c" ': r('a <a b="c" '),
  '<div> lines': r('<div>\n'),
  '<pre> open': (n) => `<pre>\n${r('a\n')(n)}`,
  '<!-- open': (n) => `<!--\n${r('a b\n')(n)}`,
  '>': r('>'),
  '> ': r('> '),
  'quote depth zigzag': (n) => fill(n, (i) => `${'> '.repeat((i % 8) + 1)}a\n`),
  'quotes 20 deep': r(`${'> '.repeat(20)}a\n`),
  'quote then lazy line': r('> a\nb\n'),
  '- ': r('- '),
  '- - a lines': r('- - a\n'),
  'deeper list each line': (n) => {
    let t = '',
      i = 0;
    while (t.length < n) t += `${'  '.repeat(i++)}- a\n`;
    return t;
  },
  'list 30 deep, repeated': (n) => fill(n, (i) => `${'  '.repeat(i % 30)}- a\n`),
  '1. ': r('1. '),
  '- a one line each': r('- a\n'),
  '- empty items': r('-\n'),
  '* a / - a alternating': r('* a\n- a\n'),
  '- a, blank, text': r('- a\n\n  b\n'),
  'item, then lazy lines': (n) => `- a\n${r('b\n')(n)}`,
  '&': r('&'),
  '&amp;': r('&amp;'),
  '\\': r('\\'),
  '\\*': r('\\*'),
  '!': r('!'),
  '|': r('|'),
  '|a': r('|a'),
  '|a lines': r('|a\n'),
  '|a|\\n|-|\\n': r('|a|\n|-|\n'),
  'table, 200 columns': (n) =>
    `${'|a'.repeat(200)}|\n${'|-'.repeat(200)}|\n${r(`${'|b'.repeat(200)}|\n`)(n)}`,
  'table row without end': (n) => `|a|b|\n|-|-|\n|${r('c ')(n)}`,
  'escaped pipes': (n) => `|a|b|\n|-|-|\n${r('|a\\|b|c|\n')(n)}`,
  'www.': r('www.'),
  'www.a ': r('www.a '),
  'http://': r('http://'),
  'http://a.b/ ': r('http://a.b/ '),
  'http://a.b/( ': r('http://a.b/(( '),
  'a@b.c ': r('a@b.c '),
  'a.a.a.@': r('a.'),
  'a_a_a@': r('a_'),
  'a@a@': r('a@'),
  'a-a-': r('a-'),
  spaces: r(' '),
  newlines: r('\n'),
  tabs: r('\t'),
  'space newline': r(' \n'),
  'a newline': r('a\n'),
  'a two spaces newline': r('a  \n'),
  'indented code': r('    a\n'),
  'indented code, blank lines': r('    a\n\n'),
  'a then many spaces': (n) => `a${' '.repeat(n)}`,
  'setext a\\n=': r('a\n=\n'),
  'setext a\\n-': r('a\n-\n'),
  '# ': r('# '),
  '# a lines': r('# a\n'),
  '--- lines': r('---\n'),
  '- - - ': r('- - - '),
  '* * *a': (n) => `${r('* ')(n)}a`,
  'open fence': (n) => `\`\`\`\n${r('a\n')(n)}`,
  'open fence, inner ticks': (n) => `\`\`\`\`\n${r('```\n')(n)}`,
  'open ~~~': (n) => `~~~\n${r('~~\n')(n)}`,
  'fence pairs': r('```\na\n```\n'),
  'fence with long info': (n) => `\`\`\`${r('a ')(n)}`,
  '[a]: b lines, one label': r('[a]: b\n'),
  'new label each line': (n) => fill(n, (i) => `[a${i}]: b\n`),
  'use, then its definition': (n) => fill(n, (i) => `[a${i}]\n\n[a${i}]: b\n\n`),
  'uses first, definitions last': (n) => {
    const m = Math.floor(n / 24);
    return `${Array.from({ length: m }, (_, i) => `[a${i}] x\n\n`).join('')}${fill(n, (i) => `[a${i}]: b\n`)}`;
  },
  'definition never finished': (n) => `[a]:\n${r('b c\n')(n)}`,
  '[a]: b "title open': (n) => `[a]: b "${r('c\n')(n)}`,
  '[a]: in every paragraph': r('x [a]: b\n\n'),
  '`]:` once, then prose': (n) => `A \`]:\` b.\n\n${r('c d\n\n')(n)}`,
  '[ once, then prose': (n) => `A [ b.\n\n${r('c d\n\n')(n)}`,
  '<a > once, then prose': (n) => `<a >b\n\n${r('c d\n\n')(n)}`,
  '<a> never closed, then links': (n) => `<a>b\n\n${r('c http://a.b\n\n')(n)}`,
  'CRLF prose': r('ab cd\r\n\r\n'),
  'CRLF bullets': r('- ab\r\n'),
  'CR only': r('a\r'),
  'U+0000': r('a\0\n\n'),
  surrogates: r('😀'),
  'long word': r('a'),
};
export const shapes = [
  ...Object.entries(ai).map(([k, f]) => ['ai', k, f]),
  ...Object.entries(hostile).map(([k, f]) => ['hostile', k, f]),
];
