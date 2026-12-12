// Exercise the built page's event handlers and compiled kernel without a browser.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createContext, runInContext } from 'node:vm';

const html = readFileSync('_build/AllanKit.html', 'utf8');
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
assert.equal(scripts.length, 2);

function element() {
  return {
    clientWidth: 480, clientHeight: 310, value: '', children: [], dataset: {},
    set textContent(value) { this.children = []; this.innerHTML = ''; this.text = String(value); },
    get textContent() { return this.text ?? ''; },
    setAttribute(key, value) { this[key] = value; },
    appendChild(child) { this.children.push(child); },
    click() {},
  };
}
const el = Object.fromEntries([...html.matchAll(/\bid="(\w+)"/g)].map(m => [m[1], element()]));
el.kind.children = ['frequency', 'phase'].map(kind => {
  const button = element();
  button.dataset.kind = kind;
  return button;
});
let download;
const context = createContext({
  document: { getElementById: id => el[id], createElement: element },
  ResizeObserver: class { observe() {} }, Blob, TextDecoder, setTimeout() {},
  URL: { createObjectURL(blob) { download = blob; return 'blob:csv'; } },
});
for (const script of scripts) runInContext(script, context);

function update(field, value) {
  el[field].value = value;
  el[field].oninput();
}
function paste(text) {
  update('samples', text);
  el.run.onclick();
}
function success() {
  assert.equal(el.error.textContent, '');
  assert.equal(el.csv.disabled, false);
  assert.doesNotMatch(el.plot.innerHTML, /NaN|Infinity/);
}
function rejected(message) {
  assert.match(el.error.textContent, message);
  assert.equal(el.csv.disabled, true);
  assert.equal(el.rows.innerHTML, '');
  assert.equal(el.gapRows.children.length, 0);
}
const firstGap = () => el.gapRows.children[0].children.map(cell => cell.textContent);
const load = file => { el.file.files = [file]; return el.file.onchange(); };
const pick = id => { el.example.value = id; el.example.onchange(); };
const csv = async () => {
  download = undefined;
  el.csv.onclick();
  return (await download.text()).trim().split('\r\n').map(line => line.split(','));
};

success();
pick('29');
success();
paste('2 2 NA 6 6');
success();
assert.deepEqual((await csv())[1].slice(4, 6), ['0', '2']);
paste('1,2\n3,4');
rejected(/时间戳 CSV/);
el.flatten.checked = true;
el.flatten.oninput();
el.run.onclick();
success();

pick('gaps');
success();
assert.match(el.summary.textContent, /5 个样本.*2 段/);
assert.match(el.gapSummary.textContent, /1 处缺口.*缺失 2 点.*最长连续段 3 点/);
assert.deepEqual(firstGap(), ['4', '1', '4', '2']);
const result = await csv();
assert.equal(result.length, 2); // the longest continuous run only supports m=1
assert.deepEqual(result[1].slice(4, 6), ['1', '3']);
paste('"timestamp","value"\n"0","0"\n"1","2"\n"4","100"\n"5","101"\n"6","102"');
success();
assert.deepEqual(firstGap(), ['4', '1', '4', '2']);
assert.deepEqual((await csv())[1].slice(4, 6), ['1', '3']);
el.time.onclick();
assert.match(el.plot.innerHTML, /时间偏差/);
el.relative.onclick();
el.legend.children[0].onclick();
success();

update('step', '10');
assert.equal(el.csv.disabled, true);
download = undefined;
el.csv.onclick();
assert.equal(download, undefined);
update('dt', '.25');
await load(new Blob(['\uFEFF Timestamp, VALUE\r\n 0,1e-8\r\n10,0\r\n\r\n40,2\r\n50,3']));
success();
assert.deepEqual(firstGap(), ['5', '10', '40', '2']);
assert.equal((await csv())[1][1], '0.25');
paste('0,0\n10,1\n21,2');
rejected(/第 3 行.*整数倍/);
update('step', '1');
paste('0,0\n1,1\n9223372036854775806,2\n9223372036854775807,3');
success();
assert.deepEqual(firstGap(), ['3', '1', '9223372036854775806', '9223372036854775804']);
assert.match(el.gapSummary.textContent, /9223372036854775804/);
for (const [line, reason] of [
  ['1,1', /重复/], ['0,2', /倒序/], ['1.5,3', /时间戳/], ['9223372036854775808,1', /时间戳/],
  [',3', /留空/], ['2,', /留空/], ['2,NA', /NA/], ['2,1e-400', /数值/],
  ['2,Infinity', /数值/], ['2,1,2', /两列/], ['2,<svg>', /数值/],
]) {
  paste('timestamp,value\n0,0\n1,1\n\n' + line);
  rejected(/第 5 行/);
  assert.match(el.error.textContent, reason);
}
for (const value of ['0', '-1', '1e3', '9223372036854775808']) {
  update('step', value);
  paste('0,0\n1,1');
  rejected(/步长/);
}
update('step', '1');
el.kind.children[1].onclick();
paste('0,0\n1,1\n3,0\n4,1');
assert.match(el.error.textContent, /3 个连续/);
assert.deepEqual(firstGap(), ['3', '1', '3', '1']);
assert(el.csv.disabled);
paste('0,0\n1,1\n2,2\n4,100\n5,101\n6,102');
success();
assert.deepEqual((await csv())[1].slice(4, 6), ['0', '2']);
paste('0,0\n1,1\n2,2');
success();
assert.match(el.gapSummary.textContent, /0 处缺口/);
assert.equal(el.gapRows.children.length, 0);

paste(Array.from({ length: 12 }, (_, i) => [0,1,2].map(j => (4*i+j)+',1').join('\n')).join('\n'));
success();
assert.equal(el.gapRows.children.length, 10);
el.next.onclick();
assert.equal(el.gapRows.children.length, 1);
assert.deepEqual(firstGap(), ['34', '42', '44', '1']);
el.prev.onclick();
assert.equal(el.gapRows.children.length, 10);

await load({ size: 16 * 1024 * 1024 + 1 });
rejected(/16 MiB/);
await load(new Blob([Uint8Array.of(255)]));
rejected(/UTF-8/);
let finish;
const pending = load({ size: 1, arrayBuffer: () => new Promise(resolve => { finish = resolve; }) });
assert(el.run.disabled);
pick('31');
finish(new ArrayBuffer(1));
await pending;
success();
assert(el.diagnosis.hidden);
assert.equal(el.samples.value.split('\n').length, 1000);
console.log('Passed offline UI checks for examples, CSV, gap diagnostics, errors and export.');
