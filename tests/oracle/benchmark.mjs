import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { cpus, release, tmpdir } from 'node:os';
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = fileURLToPath(new URL('../../', import.meta.url));
const bin = join(repo, '_build', 'native', 'debug', 'build', 'cmd', 'moonbao');
const cli = process.env.MOONBAO || ['moonbao.exe', 'moonbao'].map(name => join(bin, name)).find(existsSync);
assert(cli, 'Build the native CLI before running the benchmark.');
const bao = process.env.BAO || 'bao';
const mib = 1024 * 1024;
const sizes = process.argv.includes('--quick') ? [1, 2] : [1, 16, 64];

function run(program, args) {
  const start = performance.now();
  const result = spawnSync(program, args.map(String), {
    encoding: 'utf8', timeout: 90_000, windowsHide: true,
  });
  if (result.error) throw result.error;
  assert.equal(result.status, 0, result.stderr);
  return { text: result.stdout.trim(), ms: Math.round(performance.now() - start) };
}

const folder = mkdtempSync(join(tmpdir(), 'moonbao-benchmark-'));
try {
  const source = join(folder, 'source.bin');
  const combined = join(folder, 'combined.bao');
  const proof = join(folder, 'slice.bao');
  const output = join(folder, 'output.bin');
  assert.equal(run(bao, ['--version']).text, '0.13.1');
  console.log(`${process.platform} ${release()} ${process.arch} | ${cpus()[0]?.model} | Node ${process.version}`);
  console.log('file_mib,full_ms,full_encoded_bytes,slice_ms,slice_bytes,source_bytes,reads,largest_read');
  for (const size of sizes) {
    const data = Buffer.alloc(size * mib);
    for (let i = 0; i < data.length; i++) data[i] = (i * 17) % 251;
    writeFileSync(source, data);
    const root = run(bao, ['hash', source]).text;
    run(bao, ['encode', source, combined]);
    const full = run(cli, ['verify-combined', '--root', root, '--input', combined, '--output', output]);
    assert.equal(statSync(output).size, data.length);
    const offset = data.length / 2 + 17;
    const count = 64 * 1024;
    const slice = run(cli, ['slice', '--input', combined, '--offset', offset, '--count', count, '--output', proof]);
    const match = /^Proof: (\d+) bytes, source: (\d+) bytes, reads: (\d+), largest read: (\d+) bytes$/.exec(slice.text);
    assert(match, slice.text);
    const [, proofSize, readsSize, readCount, largest] = match.map(Number);
    assert.equal(proofSize, statSync(proof).size);
    assert(readsSize <= 80 * 1024, '64 KiB interval read more than 80 KiB');
    assert(largest <= 1024, 'A source record exceeded one Bao chunk');
    run(cli, ['decode-slice', '--root', root, '--offset', offset, '--count', count, '--input', proof, '--output', output]);
    assert.deepEqual(readFileSync(output), data.subarray(offset, offset + count));
    console.log([size, full.ms, statSync(combined).size, slice.ms, proofSize, readsSize, readCount, largest].join(','));
  }
} finally {
  rmSync(folder, { recursive: true, force: true });
}
