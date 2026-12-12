// Run from the project root after building the offline page.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const html = readFileSync('_build/AllanKit.html', 'utf8');
const script = html.match(/<script>([\s\S]*?)<\/script>/i);
assert(script, 'Missing inline MoonBit script');
const runAllan = runInNewContext(script[1] + '\n;runAllan');

function estimate(values, divisor) {
  const terms = values.length;
  if (!terms) return null;
  const squares = values.reduce((sum, x) => sum + x * x, 0);
  return { terms, value: Math.sqrt(squares / (divisor * terms)) };
}

// Use phase differences directly, with a fresh time origin for each run.
function reference({ kind, samples, dt }, m) {
  const runs = [[]];
  for (const s of samples) {
    if (s === null) runs.push([]);
    else runs.at(-1).push(s);
  }
  const tau = m * dt;
  const adev = [], oadev = [], hdev = [], ohdev = [], smooth = [];
  for (const run of runs) {
    const x = kind === 'phase' ? run : [0];
    if (kind === 'frequency') for (const y of run) x.push(x.at(-1) + y * dt);
    const second = i => x[i + 2*m] - 2*x[i + m] + x[i];
    for (let i = 0; i + 2*m < x.length; i++) {
      oadev.push(second(i) / tau);
      if (i % m === 0) adev.push(second(i) / tau);
      if (i + 3*m < x.length) {
        const third = x[i + 3*m] - 3*x[i + 2*m] + 3*x[i + m] - x[i];
        ohdev.push(third / tau);
        if (i % m === 0) hdev.push(third / tau);
      }
      if (i + 3*m <= x.length) {
        let sum = 0;
        for (let j = 0; j < m; j++) sum += second(i + j);
        smooth.push(sum / m);
      }
    }
  }
  return {
    adev: estimate(adev, 2), oadev: estimate(oadev, 2),
    hdev: estimate(hdev, 6), ohdev: estimate(ohdev, 6),
    mdev: estimate(smooth.map(x => x / tau), 2), tdev: estimate(smooth, 6),
  };
}

let seed = 0x41a11;
function random() {
  seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
  return seed / 2**32;
}

const factors = [3, 1, 2, 4, 5, 7, 11, 16, 64];
let cases = 0;
for (let trial = 0; trial < 64; trial++) {
  const scale = trial % 2 ? 1e-10 : 1;
  const sample = () => scale * (2 * random() - 1);
  // Sweep the window boundaries, then pool unequal runs with repeated gaps.
  const samples = Array.from({ length: 3 + trial }, trial === 12 ? () => scale : sample);
  if (trial >= 24) {
    for (let r = 0; r < 4; r++) {
      samples.push(null, ...Array.from({ length: Math.floor(random() * 60) }, sample));
    }
    samples.push(null, null, sample(), null);
  }
  for (const kind of ['frequency', 'phase']) {
    for (const dt of [0.125, 0.3, 1, 2.5]) {
      const input = { kind, dt, factors, samples };
      const id = `trial=${trial} kind=${kind} dt=${dt}`;
      const { rows, error } = JSON.parse(runAllan(JSON.stringify(input)));
      assert.equal(error, undefined, `${id} error=${error}`);
      assert.deepEqual(rows?.map(row => row.m), factors, id);
      // Keep the original array as an independent, explicit-break reference.
      // Drop missing observations from a second copy with nanosecond ticks.
      const timestamps = [], observed = [], gaps = [];
      const step = 100000000n;
      const start = 1700000000000000001n;
      let previous = -1, length = 0, longest = 0, missing = 0;
      samples.forEach((v, i) => {
        if (v === null) return;
        const current = String(start + BigInt(i) * step);
        if (previous >= 0 && i > previous + 1) {
          gaps.push({ row: observed.length + 1, previous: timestamps.at(-1),
            current, missing: String(i - previous - 1) });
          missing += i - previous - 1;
          length = 0;
        }
        longest = Math.max(longest, ++length);
        previous = i;
        timestamps.push(current);
        observed.push(v);
      });
      const timed = JSON.parse(runAllan(JSON.stringify({
        kind, dt, factors, timestamps, step: String(step), samples: observed,
      })));
      assert.deepEqual(timed, { rows, gaps, longest, segments: gaps.length + 1,
        missing: String(missing) }, id + ' automatic vs explicit gaps');
      for (const row of rows) {
        const tag = `${id} m=${row.m}`;
        assert.equal(row.tau, row.m * dt, `${tag} tau`);
        for (const [key, want] of Object.entries(reference(input, row.m))) {
          const got = row[key];
          const label = `${tag} ${key}`;
          if (want === null) {
            assert.equal(got, null, label);
            continue;
          }
          assert.equal(got?.terms, want.terms, `${label} terms`);
          const tolerance = 2e-13 * scale + 2e-11 * want.value;
          assert(Number.isFinite(got.value) && got.value >= 0 &&
            Math.abs(got.value - want.value) <= tolerance,
            `${label} expected ${want.value}, got ${got.value}`);
        }
      }
      cases++;
    }
  }
}
console.log(`Passed ${cases} paired inputs, ${cases * factors.length} rows per mode, gap reports, six deviations and term counts.`);
