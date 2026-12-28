// Checks commit messages. AGENTS.md describes them.
// Usage: node scripts/check-commits.mjs <range>, with TITLE for the title of a pull request
import { execFileSync } from 'node:child_process';

const scopes =
  'angular bench build ci demo doc dom lexer meta native package packages react release repo solid svelte syntax tags test view vue website'.split(
    ' ',
  );

/** @param {string} subject */
function checkSubject(subject) {
  const scope = /^([a-z]+): [^\sA-Z]/.exec(subject)?.[1];
  return [
    !scope && 'must look like "lexer: resume text at word boundaries"',
    scope && !scopes.includes(scope) && `"${scope}" is none of ${scopes.join(', ')}`,
    subject.length > 50 && `has ${subject.length} characters, 50 are allowed`,
    subject.endsWith('.') && 'must not end with a period',
  ].filter(Boolean);
}

/** @param {string} message */
function check(message) {
  const [subject = '', gap, ...body] = message.trimEnd().split('\n');
  return [
    // GitHub adds the number of the pull request.
    ...checkSubject(subject.replace(/ \(#\d+\)$/, '')),
    !body.length && 'needs a body that says what changes and why',
    gap && 'needs an empty line after the subject',
    // A link cannot be broken.
    body.some((line) => line.length > 72 && !line.includes('://')) &&
      'has a line in the body with more than 72 characters',
  ].filter(Boolean);
}

const [range] = process.argv.slice(2);
if (!range) throw new Error('Usage: node scripts/check-commits.mjs <range>');
const log = execFileSync('git', ['log', '--no-merges', '--format=%h%n%B%x00', range], {
  encoding: 'utf8',
});
const commits = log
  .split('\0')
  .map((entry) => entry.trimStart())
  .filter(Boolean)
  .map((entry) => {
    const end = entry.indexOf('\n');
    const message = entry.slice(end + 1);
    return {
      name: `${entry.slice(0, end)} ${message.split('\n', 1)[0]}`,
      problems: check(message),
    };
  });
// GitHub makes the title the subject when it squashes.
const { TITLE: title } = process.env;
if (title) commits.unshift({ name: `Pull request: ${title}`, problems: checkSubject(title) });

for (const { name, problems } of commits)
  for (const problem of problems) console.error(`${name}\n  ${problem}`);
const wrong = commits.filter(({ problems }) => problems.length).length;
console.log(`${commits.length} messages, ${wrong} wrong`);
process.exitCode = wrong ? 1 : 0;
