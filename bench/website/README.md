# Compared with other libraries

The numbers on the benchmark page of the website come from here.

```sh
pnpm install && pnpm run build # in the root of the repository
pnpm install                   # here, then:
pnpm exec playwright install chromium
node build.mjs                 # one page per library, and the sizes
node react.mjs                 # one update of a message, from the text to the DOM
node story.mjs                 # every update of a long plan, on a slower processor
node memory.mjs                # memory for the same plan
node peak.mjs                  # the most memory at one time, for the same plan
node colors.mjs                # the same for code with colors
node stays.mjs                 # how often text on screen is taken back
node parsers.mjs               # one write, without drawing
node parser-memory.mjs         # memory for the same, without drawing
node grammar.mjs               # which parsers leave links and columns to the application
node engines.mjs               # the library alone, in each JavaScript engine on this machine
```

Each takes about a minute or less, and `story.mjs` and `peak.mjs` about two. Close other programs first: all but `stays.mjs`, `grammar.mjs` and the three for
memory measure time.
Turn off Low Power Mode, which makes everything about 50% slower. Run a script twice before you record its
numbers: here the totals of two runs differed by 6% at most, except for one of about 1 ms.

- The versions in `package.json` are exact, and `pnpm-lock.yaml` is part of the repository.
- All libraries get the same text (`texts.mjs`) in the same steps of 24 characters.
- Each library runs in a browser or process of its own, which is warm before the first measurement.
  In the browser they take turns, and each update counts with the median of all rounds.
- Streamdown and deltadown are measured twice: with buttons, line numbers and HTML (`streamdown` and
  `StyledMarkdown`), and without (`streamdown/core` and `Markdown`).
- Style, layout and paint are not part of the time. They depend on the CSS of the page.
- `parsers.mjs` compares the result of every write of the incremental parsers with the result for all
  text at once.
- `engines.mjs` uses Firefox from `/Applications` or `FIREFOX`, the `jsc` of macOS or `JSC`, and a
  Hermes named by `HERMES`. Engines that are missing are left out. Firefox starts with an empty
  profile in a temporary folder and without a network.

`markstream-react` is missing: it spreads its work over later frames, which `react.mjs` would not see.
