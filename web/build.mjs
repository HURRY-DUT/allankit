// Compile core and adapter together. The browser needs no server, CDN or npm packages.
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { homedir } from 'node:os';
import { join } from 'node:path';

const root = fileURLToPath(new URL('../', import.meta.url));
process.chdir(root);
execFileSync('moon', ['build', '--target', 'js', '--release', 'bridge'], { stdio: 'inherit' });
const source = readFileSync('_build/js/release/build/bridge/bridge.js', 'utf8');
const template = readFileSync('web/index.template.html', 'utf8');
const marker = '/*__MOONBIT__*/';
if (template.split(marker).length !== 2 || !source.includes('exports.runAllan')) {
  throw new Error('Expected one template marker and the runAllan CommonJS export');
}
if (/<\/script/i.test(source)) throw new Error('Unexpected script end tag in generated JavaScript');
const script = [
  'const runAllan = (() => {',
  'const exports = {};',
  source,
  'return exports.runAllan;',
  '})();',
].join('\n');
const core = join(process.env.MOON_HOME || join(homedir(), '.moon'), 'lib', 'core');
const notices = [
  'AllanKit · HURRY-DUT · Apache-2.0',
  readFileSync('LICENSE', 'utf8'),
  'MoonBit Core · https://github.com/moonbitlang/core',
  readFileSync(join(core, 'LICENSE'), 'utf8'),
  readFileSync(join(core, 'NOTICE'), 'utf8'),
].join('\n').replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const html = template.replace('__LICENSES__', () => notices).replace(marker, () => script);
writeFileSync('_build/AllanKit.html', html);
console.log('Open _build/AllanKit.html in a browser.');
