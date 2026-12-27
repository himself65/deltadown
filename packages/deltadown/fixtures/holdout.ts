// Independent synthetic streams from a fictional rail operator. Pick distinct
// interior UTF-16 offsets without looking at syntax, characters or line breaks.
function stream(id: string, text: string, count: number, seed: number) {
  if (count > text.length) throw new RangeError(id);
  const offsets = new Set<number>();
  let state = seed;
  while (offsets.size < count - 1) {
    state ^= state << 13;
    state ^= state >>> 17;
    state ^= state << 5;
    offsets.add(1 + ((state >>> 0) % (text.length - 1)));
  }
  const cuts = [0, ...Array.from(offsets).sort((a, b) => a - b), text.length];
  const chunks = cuts.slice(1).map((end, i) => text.slice(cuts[i], end));
  if (chunks.join('') !== text || chunks.includes('')) throw new Error(id);
  return { id, chunks };
}

const stations = ['Lock Street', 'Museum', 'West End', 'Parc des Îles', 'Canal', 'East Market'];
const at = (i: number) => stations[i % stations.length];
const train = (i: number) => `R${String(201 + i)}`;
const sequence = (n: number, item: (i: number) => string) =>
  Array.from({ length: n }, (_, i) => item(i)).join('');

function localizationReview() {
  const examples = [
    'The sign reads **Voie B** on the platform but *quai B* in the app.',
    'Use 「下一站」 before the name, leaving the **换乘** icon next to the line number.',
    'Keep the literal \\* in `A*_west` and check [the mock‑up](/art/a_(blue) "Platform A").',
    'The display still says ~~en retard~~ **à l’heure**. Verify it against https://rail.example/live.',
    '駅名の後に「行き」を付けず、_出口_ の番号は半角で表示します。',
    'Leave the [draft] tag alone until the reviewer signs off. Compare ``use `short` here``.',
    'The reader pauses after <em>attention</em> and sometimes repeats “track 2 &amp; 3”.',
    'Copy the message as ***service suspended***, with a space before the ⚠️ symbol.',
  ];
  return sequence(
    51,
    (i) =>
      'On ' +
      train(i) +
      ' near ' +
      String(at(i)) +
      ', check cue ' +
      String(i + 1) +
      '. ' +
      String(examples[i % examples.length]) +
      ' ',
  ).trimEnd();
}

function liveReply() {
  return (
    'Take the **local** to Museum. The last express skips your stop.\n\n' +
    'After the bridge\n----------------\n\n' +
    '1. Leave through exit `B2`.\n' +
    '2. Follow the blue signs.\n' +
    '   - The ramp is on the left.\n' +
    '   - The lift is closed until *Friday*.\n\n' +
    '> Keep your ticket for the bus.\n\n' +
    'If you miss it, check [departures](/bus/76) or call the desk. 🚍'
  );
}

function references() {
  return (
    '[Guide]: </travel/guide> "Riding the line"\n\n' +
    '## Step-free transfers\n\nUse the [guide] and [station index][All   stops].\n\n' +
    sequence(
      14,
      (i) =>
        '### ' +
        train(i) +
        ' at ' +
        String(at(i)) +
        '\n\n' +
        'See the [lift map][ramps] in the [guide][] before boarding. ' +
        'Pick up a [pass][day] on the platform.\n\n' +
        (i === 4 ? '[ramps]: /maps/access\n  "Lifts and ramps"\n\n' : '') +
        (i === 9 ? '[gUiDe]: /archive/guide "Superseded edition"\n\n' : '') +
        '> During planned work, [ask for help][team] or see [all stops].\n\n',
    ) +
    "[day]: /tickets/day\n  'Day pass'\n[all stops]: /places\n[team]: /help\n\n" +
    'Contact the [team] for audio instructions.\n'
  );
}

function board() {
  const notes = ['On time', 'West \\| East', '**Last train**', 'Change at *Canal*', '`B2`', ''];
  return (
    '### Evening departures\r\n\r\n' +
    'Train | Destination | Platform | Leaves | Notes\r\n' +
    ':---- | :---------- | :------: | -----: | -----\r\n' +
    sequence(256, (i) => {
      const minute = 18 * 60 + i;
      const time = `${String(Math.floor(minute / 60))}:${String(minute % 60).padStart(2, '0')}`;
      const note = i % 13 ? ` | ${String(notes[(i * 5) % notes.length])}` : '';
      return (
        '[' +
        train(i) +
        '](/run/' +
        train(i) +
        ') | ' +
        String(at(i)) +
        ' | ' +
        String((i % 7) + 1) +
        ' | ' +
        time +
        note +
        '\r\n'
      );
    }) +
    '\r\nTimes shown are local. Look for the blue route number above the stairs.\r\n'
  );
}

function dispatchLog() {
  const remarks = [
    'Rainwater collected by the ticket machines. The cleaners have moved the queue indoors.',
    'A school group filled the front car. There was plenty of room further down the train.',
    'The doors opened on both sides. The driver waited for everyone to clear the yellow line.',
    'Two cyclists boarded at the rear. The guard helped them secure their bikes.',
    'A broken sign made it hard to find the stairs. A steward stayed by the escalator.',
    'The new timetable was visible from the street and the ticket office opened on time.',
    'The driver announced the next connection before pulling away from the platform.',
  ];
  return sequence(
    68,
    (i) =>
      'The crew of ' +
      train(i) +
      ' called from ' +
      String(at(i)) +
      '. ' +
      String(remarks[i % remarks.length]) +
      '\n\n',
  ).trimEnd();
}

function displayPreview() {
  return (
    '## Platform display preview\n\nThe local controller generated this fallback board.\n\n' +
    '<pre class="departures">\n' +
    sequence(80, (i) => `  <span data-run="${train(i)}">${String(at(i))} &amp; beyond</span>\n`) +
    '</pre>\n\nUse the same order in the **print view**.\n\n' +
    '~~~~csv\nrun,station,track,carriages,status\n' +
    sequence(
      153,
      (i) =>
        train(i) +
        ',"' +
        String(at(i)) +
        '",' +
        String((i % 7) + 1) +
        ',' +
        (i % 2 ? '8,local' : '6,express') +
        '\n',
    ) +
    '~~~~\n\nReload the preview after editing the manifest.\n'
  );
}

function inspections() {
  return sequence(
    18,
    (i) =>
      `${String(i + 1)}. Inspect the signs at **${String(at(i))}**.\n` +
      `    - Check that the departure time for ${train(i)} is visible from both ends of the platform.\n` +
      '    - Confirm the printed map matches the accessible route through the building.\n',
  ).trimEnd();
}

export function holdout() {
  return [
    stream('cue-review', localizationReview(), 79, 0x544ba121),
    stream('last-bus', liveReply(), 107, 0x03c30bea),
    stream('transfer-guide', references(), 94, 0x72419c30),
    stream('departure-board', board(), 103, 0x917d02c7),
    stream('dispatch-log', dispatchLog(), 63, 0xeaa871d8),
    stream('display-preview', displayPreview(), 71, 0x23ce20f1),
    stream('inspections', inspections(), 217, 0x1b7ae903),
  ];
}
