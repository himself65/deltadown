import { holdout } from './holdout.ts';

// Synthetic field notes. No network, clock, locale, or Markdown parser is needed.
// Slice by source offsets so all consumers receive the same unfinished syntax.
function fixture(id: string, source: string, count: number, seed?: number) {
  let state = seed ?? 0;
  const weights = Array.from({ length: count }, () => {
    if (seed === undefined) return 1;
    state = (Math.imul(1664525, state) + 1013904223) >>> 0;
    return 1 + (state >>> 26);
  });
  const total = weights.reduce((a, b) => a + b, 0);
  let previous = 0;
  let sum = 0;
  const chunks = weights.map((weight) => {
    sum += weight;
    const end = Math.floor((source.length * sum) / total);
    const chunk = source.slice(previous, end);
    previous = end;
    return chunk;
  });
  return { id, chunks };
}

const sites = ['Marsh', 'North bank', 'Pine ridge', 'Creek', 'Lake', 'Dunes', 'Forest', 'Bay'];
const species = ['egret', 'hawk', 'wren', 'otter', 'mallard', 'plover', 'owl', 'tern'];
const series = (count: number, write: (n: number) => string) =>
  Array.from({ length: count }, (_, i) => write(i + 1)).join('');
const site = (n: number) => sites[n % sites.length];
const animal = (n: number) => species[n % species.length];
const amount = (n: number) => 1 + ((n * 13) % 29);

function table(count: number, escaped: boolean) {
  const header =
    '| Visit | Site | Species | Count | Note |\n| ----: | :--- | :--- | ----: | :---: |\n';
  return (
    header +
    series(count, (n) => {
      const name = `[${site(n)}](/sites/${n % sites.length})`;
      const note = escaped && n % 2 ? 'east \\| west' : n % 3 ? 'verified' : '`check`';
      return (
        '| ' +
        n +
        ' | ' +
        name +
        ' | *' +
        animal(n) +
        '* | **' +
        amount(n) +
        '** | ' +
        note +
        ' |\n'
      );
    })
  );
}

function survey() {
  return (
    '# Spring observations\n\nWe walked the same route at dawn and again just before dusk.\n\n' +
    series(16, (n) => {
      const place = site(n);
      const extra = [
        '> Avoid the lower path after rain. Look for fresh tracks near the bridge.\n\n',
        '- [x] Check the recorder\n- [x] Save the track\n- [ ] Review the audio\n\n',
        `\`\`\`sh\nnode count.js --visit ${n} --period dawn\n\`\`\`\n\n`,
        '| Time | Sky |\n| --- | --- |\n| Dawn | Clear |\n| Dusk | Cloudy |\n\n',
      ][n % 4];
      return (
        '## Visit ' +
        n +
        ' at ' +
        place +
        '\n\n' +
        'The **' +
        animal(n) +
        '** count rose to ' +
        amount(n) +
        '. We spent *twenty minutes* on each transect and kept a separate audio log.\n\n' +
        extra +
        'Compare the [earlier notes](/log/' +
        (n - 1) +
        ') and run `verify` before marking the visit ~~pending~~ complete.\n\n'
      );
    }) +
    '## Next steps\n\nRepeat the survey in autumn and compare the two sets of observations.\n'
  );
}

function lateDefinitions() {
  return (
    '# Field notebook\n\nSee the [key][map] and [recording guide][audio].\n\n' +
    series(
      18,
      (n) =>
        '## Stop ' +
        n +
        '\n\n' +
        '> ' +
        site(n) +
        ' is on the [walk][map].\n>\n> - Morning count\n>   - ' +
        animal(n) +
        ' sightings near marker ' +
        n +
        '\n> - Evening count\n\n' +
        '1. Open the [field notes][log] and compare both visits.\n' +
        '   - Record ' +
        amount(n) +
        ' sightings.\n' +
        '   - Attach the [recording][audio].\n' +
        '2. Check the **weather log** before leaving the site.\n\n',
    ) +
    '[map]: /guide/route "Route map"\n[log]: /guide/log\n[audio]: /guide/audio\n\n' +
    'Use the [map] to find the next stop.\n'
  );
}

export function originalCases() {
  const plain = series(
    100,
    (n) =>
      'We returned to ' +
      site(n) +
      ' before sunrise on day ' +
      n +
      ' and waited by the water for the first calls to carry across the valley. ',
  ).trimEnd();
  const rich = series(
    48,
    (n) =>
      'At **' +
      site(n) +
      '** we saw *' +
      amount(n) +
      '* tracks on the muddy path. ' +
      'The [observation log](/log/' +
      n +
      ') lists `' +
      animal(n) +
      '` as the likely source. ',
  ).trimEnd();
  const fence =
    '## Offline sample\n\n```js\nconst visits = [\n' +
    series(
      190,
      (n) =>
        '  { site: "' +
        site(n) +
        '", day: ' +
        n +
        ', count: ' +
        amount(n) +
        ', id: "visit-' +
        n +
        '" },\n',
    ) +
    ']\n```\n\nEach record represents one visit.\n';
  const short = series(
    100,
    (n) =>
      'On day ' +
      n +
      ' the team recorded ' +
      amount(n) +
      ' separate ' +
      animal(n) +
      ' sightings near ' +
      site(n) +
      '.\n\n',
  );
  return [
    fixture('mixed-gfm', survey(), 61),
    fixture('table-500', table(500, false), 72),
    // This seed also cuts two escaped pipes between the backslash and the pipe.
    fixture(
      'table-random-200',
      'The observers revisited each site during the morning.\n\n' +
        table(200, true) +
        '\nThe final column records the side of the trail when available.\n',
      83,
      22,
    ),
    fixture('plain-long', plain, 64),
    fixture('rich-long', rich, 64),
    fixture('fence-long', fence, 64),
    fixture('late-defs', lateDefinitions(), 73, 463),
    fixture('short-paragraphs', short, 52),
  ];
}

export function cases() {
  return [...originalCases(), ...holdout()];
}
