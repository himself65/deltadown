# Compared with other libraries

The numbers on the benchmark page of the website come from here.

```sh
npm run build:lib              # in the root of the repository
npm install && npm run build   # in packages/react
npm install                    # here, then:
npx playwright install chromium
node build.mjs                 # one page per library, and the sizes
node react.mjs                 # one update of a message, from the text to the DOM
node stays.mjs                 # how often text on screen is taken back
node parsers.mjs               # one write, without drawing
```

`react.mjs` and `parsers.mjs` take a minute at most. Close other programs first: both measure time.

- The versions in `package.json` are exact, and `package-lock.json` is part of the repository.
- All libraries get the same text (`texts.mjs`) in the same steps of 24 characters.
- Each library runs in a browser or process of its own. They take turns, the first round is dropped,
  and each update counts with the median of the other rounds.
- Streamdown is measured twice: as it is after installing, and with `streamdown/core`, no buttons
  and no line numbers. The second is closer to what the other libraries draw.
- Style, layout and paint are not part of the time. They depend on the CSS of the page.
- `parsers.mjs` compares the result of every write of the incremental parsers with the result for all
  text at once.

`markstream-react` is missing: it spreads its work over later frames, which `react.mjs` would not see.
