// How long one write takes in several JavaScript engines, next to Marked reading all text again.
// Each engine runs the same file, dist/engine.js. Engines that are not installed are left out.
//
//   node engines.mjs
//   HERMES=./hermes HERMES_NAME='Hermes 0.86' node engines.mjs
import { execFileSync, spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { cpus, tmpdir } from 'node:os';
import { join } from 'node:path';

const root = import.meta.dirname;
const script = `${root}/dist/engine.js`;
const run = (...command) => execFileSync(command[0], command.slice(1), { encoding: 'utf8' }).trim();

const framework = '/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current';
const jsc = process.env.JSC ?? `${framework}/Helpers/jsc`;
const firefox = process.env.FIREFOX ?? '/Applications/Firefox.app/Contents/MacOS/firefox';
const { HERMES: hermes, HERMES_NAME: hermesName = 'Hermes' } = process.env;

/** Runs the script in a worker of a headless Firefox with a home folder and a profile of its own. */
async function inFirefox() {
  const home = mkdtempSync(join(tmpdir(), 'bench-firefox-'));
  const profile = join(home, 'profile');
  // Folders that macOS makes for Firefox could not be deleted afterwards.
  for (const name of ['profile', 'Downloads', 'Library/Application Support/Firefox'])
    mkdirSync(join(home, name), { recursive: true });
  const prefs = {
    'app.update.auto': false,
    'app.update.background.enabled': false,
    'app.update.staging.enabled': false,
    'browser.aboutwelcome.enabled': false,
    'browser.shell.checkDefaultBrowser': false,
    'datareporting.policy.dataSubmissionEnabled': false,
    'privacy.reduceTimerPrecision': false,
    // Without a network it cannot look for updates of itself while it is measured.
    'network.proxy.type': 1,
    'network.proxy.http': '127.0.0.1',
    'network.proxy.http_port': 1,
    'network.proxy.ssl': '127.0.0.1',
    'network.proxy.ssl_port': 1,
    'network.proxy.no_proxies_on': '127.0.0.1',
  };
  const lines = Object.entries(prefs).map(([name, value]) => `user_pref("${name}", ${JSON.stringify(value)});`);
  writeFileSync(join(profile, 'user.js'), lines.join('\n'));

  const path = `/${randomUUID()}/`;
  const files = {
    '': ['text/html', '<!doctype html><script src="page.js"></script>'],
    'page.js': [
      'text/javascript',
      `new Worker('worker.js').onmessage = ({ data }) => fetch('done', { method: 'POST', body: data });`,
    ],
    'worker.js': ['text/javascript', `self.lanes = 40;\n${readFileSync(script, 'utf8')}`],
  };
  const result = Promise.withResolvers();
  const server = createServer(async (request, response) => {
    // An isolated page has the finest clock.
    response.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
    response.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
    const name = request.url.startsWith(path) ? request.url.slice(path.length) : undefined;
    if (name === 'done') {
      result.resolve((await request.toArray()).join(''));
      return response.writeHead(204).end();
    }
    const [type, body] = files[name] ?? [];
    if (!type) return response.writeHead(404).end();
    response.writeHead(200, { 'Content-Type': `${type}; charset=utf-8` }).end(body);
  }).listen(0, '127.0.0.1');
  await once(server, 'listening');

  const url = `http://127.0.0.1:${server.address().port}${path}`;
  const child = spawn(firefox, ['-profile', profile, '-headless', '-no-remote', url], {
    env: { ...process.env, HOME: home, CFFIXED_USER_HOME: home },
    stdio: 'ignore',
  });
  const stopped = once(child, 'exit');
  const timer = setTimeout(() => result.reject(new Error('Firefox did not answer')), 60_000);
  try {
    return await result.promise;
  } finally {
    clearTimeout(timer);
    child.kill();
    await stopped;
    server.closeAllConnections();
    server.close();
    rmSync(home, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
  }
}

const engines = [
  { name: 'V8', version: `Node.js ${process.version}`, run: () => run(process.execPath, script) },
  { name: 'SpiderMonkey', needs: firefox, version: () => run(firefox, '--version'), run: inFirefox },
  { name: 'JavaScriptCore', needs: jsc, version: systemVersion, run: () => run(jsc, script) },
  {
    name: 'JavaScriptCore, no JIT',
    needs: jsc,
    version: systemVersion,
    run: () => run(jsc, '--useJIT=false', script),
  },
  { name: 'Hermes', needs: hermes, version: hermesName, run: () => run(hermes, script) },
];
function systemVersion() {
  return process.env.JSC ? process.env.JSC : `macOS ${run('sw_vers', '-productVersion')}`;
}

const quantile = (values, q) => {
  const sorted = values.toSorted((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * q))];
};
const summary = (times) => ({
  p50: Number(quantile(times, 0.5).toPrecision(3)),
  p95: Number(quantile(times, 0.95).toPrecision(3)),
  max: Number(Math.max(...times).toPrecision(3)),
});

const results = [];
let characters;
for (const engine of engines) {
  if ('needs' in engine && !(engine.needs && existsSync(engine.needs))) {
    console.log(engine.name.padEnd(24), 'not installed');
    continue;
  }
  const measured = JSON.parse(await engine.run());
  if (!measured.same) throw new Error(`${engine.name}: the tokens differ from Marked's`);
  characters = measured.characters;
  const version = typeof engine.version === 'function' ? engine.version() : engine.version;
  const result = { engine: engine.name, version, write: summary(measured.writes), again: summary(measured.again) };
  results.push(result);
  console.log(result.engine.padEnd(24), 'write', result.write, 'again', result.again);
}
const about = { date: new Date().toISOString().slice(0, 10), machine: cpus()[0].model, characters, step: 24 };
writeFileSync(`${root}/results/engines.json`, `${JSON.stringify({ about, results }, null, 2)}\n`);
