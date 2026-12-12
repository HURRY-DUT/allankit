import { existsSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const help = [
  'Usage: node cli/analyze.mjs [options] [file.csv|-]',
  'Build once with node web/build.mjs. Omit the file or pass - to read stdin.',
  'Input: UTF-8 CSV, optional timestamp,value header, one pair per line.',
  'Ticks are integers from 0 to 9223372036854775807. Omit missing samples.',
  'Blank lines are ignored. Only whole-step gaps are allowed. No interpolation.',
  '',
  '  --kind frequency|phase  Fractional frequency (default) or time error in seconds',
  '  --dt SECONDS            Seconds per sampling interval (default 1)',
  '  --step TICKS            Timestamp ticks per sampling interval (default 1)',
  '  --factors LIST          Distinct positive integers, comma-separated (default 1)',
  '  --format json|csv       JSON with gap details (default) or CSV estimates only',
  '  -h, --help              Show this message',
  '',
  'Results go to stdout. Missing estimates are null in JSON and empty in CSV.',
  'Errors go to stderr as JSON. Data row and file line numbers start at 1.',
  'Example: node cli/analyze.mjs --factors 1,2 cli/example.csv',
  'For 100 ms sampling with nanosecond ticks use --dt 0.1 --step 100000000.',
].join('\n');

function decimal(s, label) {
  const n = Number(s);
  if (!/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:e[+-]?\d+)?$/i.test(s) ||
      !Number.isFinite(n) || (n === 0 && /[1-9]/.test(s.split(/e/i)[0]))) {
    throw Error(label + ' must be a representable decimal number');
  }
  return n;
}

// Keep ticks as decimal strings all the way to the MoonBit adapter.
function ticks(s, label) {
  const max = '9223372036854775807';
  const digits = s.replace(/^0+(?=\d)/, '');
  if (!/^\d+$/.test(digits) || digits.length > max.length ||
      (digits.length === max.length && digits > max)) {
    throw Error(label + ' must be an integer from 0 to ' + max);
  }
  return digits;
}

function config(options) {
  const { kind, format } = options;
  if (!['frequency', 'phase'].includes(kind)) throw Error('Expected --kind frequency or phase');
  if (!['json', 'csv'].includes(format)) throw Error('Expected --format json or csv');
  const dt = decimal(options.dt, '--dt');
  const step = ticks(options.step, '--step');
  if (dt <= 0 || step === '0') throw Error('--dt and --step must both be positive');
  const factors = options.factors.split(',').map(token => {
    const s = token.trim();
    const m = Number(s);
    if (!/^\d+$/.test(s) || m < 1 || m > 2147483647 || !Number.isFinite(dt * m)) {
      throw Error('Expected --factors 1..2147483647 with finite averaging times');
    }
    return m;
  });
  if (new Set(factors).size !== factors.length) throw Error('Repeated factor in --factors');
  return { kind, dt, step, factors };
}

function readCsv(file) {
  const lines = readFileSync(file === '-' ? 0 : file, 'utf8').split(/\r\n?|\n/);
  const samples = [], timestamps = [], lineNumbers = [];
  let first = true;
  for (const [index, line] of lines.entries()) {
    if (!line.trim()) continue;
    // Neither a numeric field nor a column name can contain a comma or newline.
    const fields = line.split(',').map(s => s.trim().replace(/^"([^"]*)"$/, '$1').trim());
    const header = first && fields.join(',').toLowerCase() === 'timestamp,value';
    first = false;
    if (header) continue;
    try {
      if (fields.length !== 2) throw Error('Expected exactly two columns: timestamp,value');
      timestamps.push(ticks(fields[0], 'timestamp'));
      samples.push(decimal(fields[1], 'value'));
      lineNumbers.push(index + 1);
    } catch (error) {
      throw Object.assign(error, { row: samples.length + 1, line: index + 1 });
    }
  }
  if (!samples.length) throw Error('Expected at least one timestamp,value pair');
  return { samples, timestamps, lineNumbers };
}

function resultCsv(rows) {
  const keys = ['adev', 'oadev', 'mdev', 'tdev', 'hdev', 'ohdev'];
  const header = ['m', 'tau_s', ...keys.flatMap(k => [k === 'tdev' ? 'tdev_s' : k, k + '_terms'])];
  const data = rows.map(r => [r.m, r.tau, ...keys.flatMap(k =>
    r[k] ? [r[k].value, r[k].terms] : ['', ''])]);
  return [header, ...data].map(row => row.join(',')).join('\r\n') + '\r\n';
}

function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      help: { type: 'boolean', short: 'h' },
      kind: { type: 'string', default: 'frequency' },
      dt: { type: 'string', default: '1' },
      step: { type: 'string', default: '1' },
      factors: { type: 'string', default: '1' },
      format: { type: 'string', default: 'json' },
    },
  });
  if (values.help) return console.log(help);
  if (positionals.length > 1) throw Error('Supply one CSV file or - for stdin');
  const settings = config(values);
  const { lineNumbers, samples, timestamps } = readCsv(positionals[0] ?? '-');
  const bridge = fileURLToPath(new URL('../_build/js/release/build/bridge/bridge.js', import.meta.url));
  if (!existsSync(bridge)) throw Error('Missing MoonBit bridge. Run node web/build.mjs first');
  const { runAllan } = createRequire(import.meta.url)(bridge);
  const reply = runAllan(JSON.stringify({ ...settings, samples, timestamps }));
  const result = JSON.parse(reply);
  if (result.error) {
    const { row } = result;
    throw Object.assign(Error(result.error), { row, line: lineNumbers[row - 1] });
  }
  if (!Array.isArray(result.gaps)) throw Error('Outdated bridge. Run node web/build.mjs again');
  process.stdout.write(values.format === 'csv' ? resultCsv(result.rows) : reply + '\n');
}

try {
  main();
} catch ({ message, row, line }) {
  console.error(JSON.stringify({ error: message, row, line }));
  process.exitCode = 1;
}
