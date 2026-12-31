import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const bin = fileURLToPath(new URL('../_build/native/debug/build/cmd/moonbao/', import.meta.url));
const cli = process.env.MOONBAO || ['moonbao.exe', 'moonbao'].map(file => join(bin, file)).find(existsSync);
assert(cli, 'Run moon build --target native first.');

// Pinned independently with Bao 0.13.1 (bao hash source.bin).
const root = '30da6097d3743118ab033c363f90aac1fd73f6ae2e5a5282b9bfe6da07cdf9a8';
const data = Buffer.alloc(1024 * 1024);
for (let i = 0; i < data.length; i++) data[i] = (i * 17) % 251;
const offset = data.length / 2 + 17;
const count = 64 * 1024;
const range = ['--offset', String(offset), '--count', String(count)];

function run(args, status = 0) {
  const result = spawnSync(cli, args, { encoding: 'utf8', timeout: 30000, windowsHide: true });
  if (result.error) throw result.error;
  assert.equal(result.status, status, result.stderr);
  return result.stdout.trim();
}

const dir = mkdtempSync(join(tmpdir(), 'moonbao-resume-'));
try {
  const source = join(dir, 'source.bin');
  const encoded = join(dir, 'source.bao');
  const proof = join(dir, 'part.bao');
  const part = join(dir, 'verified.bin');
  const download = join(dir, 'download.bin');
  writeFileSync(source, data);
  assert.equal(run(['encode-combined', '--input', source, '--output', encoded]), root);
  // Simulate a downloader that already verified the prefix under this root.
  const prefix = data.subarray(0, offset);
  writeFileSync(download, prefix);
  console.log(run(['slice', ...range, '--input', encoded, '--output', proof]));
  const valid = readFileSync(proof);
  const damaged = Buffer.from(valid);
  damaged[damaged.length - 1] ^= 1;
  writeFileSync(proof, damaged);
  const decode = ['decode-slice', '--root', root, ...range, '--input', proof, '--output', part];
  run(decode, 1);
  assert.equal(existsSync(part), false);
  assert.deepEqual(readFileSync(download), prefix);
  console.log('Corrupt slice rejected. Saved prefix intact.');

  writeFileSync(proof, valid);
  console.log(run(decode));
  const next = readFileSync(part);
  assert.equal(next.length, count);
  assert.equal(readFileSync(download).length, offset);
  writeFileSync(download, next, { flag: 'a' });
  assert.deepEqual(readFileSync(download), data.subarray(0, offset + count));
  console.log(`Resume offset: ${offset} -> ${offset + next.length}`);
} finally {
  rmSync(dir, { recursive: true, force: true });
}
