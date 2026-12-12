// Run after node web/build.mjs. Use the real executable from outside the repo root.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const cwd = fileURLToPath(new URL('.', import.meta.url));
let checks = 0;
function run(args, input = '', expectedStatus = 0) {
  const result = spawnSync(process.execPath, ['analyze.mjs', ...args], {
    cwd, input, encoding: 'utf8', timeout: 10000,
  });
  if (result.error) throw result.error;
  assert.equal(result.status, expectedStatus, args.join(' ') + '\n' + result.stderr);
  assert.equal(expectedStatus ? result.stdout : result.stderr, '');
  checks++;
  return expectedStatus ? result.stderr : result.stdout;
}

function reject(args, input, row, line) {
  const failure = JSON.parse(run(args, input, 1));
  assert.ok(failure.error);
  assert.equal(failure.row, row);
  assert.equal(failure.line, line);
}

assert.match(run(['--help']), /timestamp,value/);
for (const args of [
  ['--step', '0'], ['--step', '9223372036854775808'], ['--dt', '0'],
  ['--kind', 'Hz'], ['--format', 'xls'], ['--factors', '1,01'],
  ['--factors', '0'], ['--factors', '2147483648'], ['--factors', '1.5'],
  ['--factors', '1,,2'], ['a.csv', 'b.csv'],
]) reject(args, '0,1\n1,2');
reject([], 'timestamp,value\n');
for (const bad of [
  '-1,1', '1.2,3', '1e2,3', '9223372036854775808,1',
  '1,NA', '1,', '1', '1,3,4', '1,Infinity', '1,1e-500', '1,0x10',
]) reject([], 'timestamp,value\n0,1\n\n' + bad, 2, 4);

// The squared differences are 4, 1 and 1. Ignore the jump from 2 to 100.
const sample = JSON.parse(run(['--factors', '1,2', 'example.csv']));
assert.deepEqual(sample.gaps, [{ row: 3, previous: '1', current: '4', missing: '2' }]);
assert.equal(sample.segments, 2);
assert.equal(sample.longest, 3);
assert.equal(sample.missing, '2');
assert.deepEqual(sample.rows[0].oadev, { value: 1, terms: 3 });
assert.equal(sample.rows[1].oadev, null);

// No rounding to double, even for adjacent ticks at the top of the range.
const high = JSON.parse(run(['-'], [
  '\uFEFF"timestamp","value"', '9007199254740992,0', '9007199254740993,0',
  '9007199254740996,3', '9223372036854775806,2', '9223372036854775807,2',
].join('\r\n')));
assert.equal(high.segments, 3);
assert.equal(high.longest, 2);
assert.equal(high.gaps[0].previous, '9007199254740993');
assert.equal(high.gaps[1].current, '9223372036854775806');
assert.equal(high.missing, String(9223372036854775807n - 9007199254740992n - 4n));
assert.deepEqual(high.rows[0].oadev, { value: 0, terms: 2 });
const step = JSON.parse(run(['--step', '9007199254740993'], '0,1\n9007199254740993,1'));
assert.deepEqual(step.gaps, []);

// Two phase records yield frequency pairs [0, 2] and [0, 0]. Each starts afresh.
const phase = JSON.parse(run(['--kind', 'phase', '--step', '10', '--dt', '0.5'],
  '0,0\n10,0\n20,1\n50,1e2\n60,"100"\n70,100'));
assert.equal(phase.rows[0].tau, 0.5);
assert.deepEqual(phase.rows[0].oadev, { value: 1, terms: 2 });
assert.equal(phase.missing, '2');

const csv = run(['--format', 'csv', '--factors', '2,1'], '0,4\n1,4').trim().split(/\r?\n/);
assert.deepEqual(csv, [
  'm,tau_s,adev,adev_terms,oadev,oadev_terms,mdev,mdev_terms,tdev_s,tdev_terms,hdev,hdev_terms,ohdev,ohdev_terms',
  '2,2,,,,,,,,,,,,',
  '1,1,0,1,0,1,0,1,0,1,,,,',
]);

reject([], 'timestamp,value\n0,1\n\n0,2', 2, 4);
reject([], '2,1\n1,2', 2, 2);
reject(['--step', '10'], '0,1\n10,2\n25,3', 3, 3);
console.log('Passed ' + checks + ' CLI checks using the compiled MoonBit bridge.');
