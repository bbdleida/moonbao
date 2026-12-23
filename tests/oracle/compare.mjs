import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = fileURLToPath(new URL('../../', import.meta.url));
const bin = join(repo, '_build', 'native', 'debug', 'build', 'cmd', 'moonbao');
const cli = process.argv[2]
  ? resolve(process.argv[2])
  : ['moonbao.exe', 'moonbao'].map(name => join(bin, name)).find(existsSync);
assert(cli, 'Build the native CLI with moon build --target native first.');
const bao = process.env.BAO || 'bao';

function run(program, args, expectedFailure = false) {
  const result = spawnSync(program, args.map(String), {
    encoding: 'utf8',
    timeout: 30_000,
    windowsHide: true,
  });
  if (result.error) throw result.error;
  assert.equal(result.signal, null, `${program} ended with a signal`);
  const message = `${program} ${args.join(' ')}\n${result.stdout}${result.stderr}`;
  if (expectedFailure) {
    assert(result.status > 0, message);
  } else {
    assert.equal(result.status, 0, message);
  }
  return result.stdout.trim();
}

function moonbaoArgs(root, offset, count, input, output) {
  return [
    'decode-slice', '--root', root, '--offset', offset, '--count', count,
    '--input', input, '--output', output,
  ];
}

assert.equal(run(bao, ['--version']), '0.13.1', 'Tests require Bao 0.13.1');
const temporary = mkdtempSync(join(tmpdir(), 'moonbao-oracle-'));
const sizes = [0, 1, 1023, 1024, 1025, 2048, 2049, 4097, 1024 * 1024 + 13];
let matched = 0;

try {
  const source = join(temporary, 'source.bin');
  const combined = join(temporary, 'combined.bao');
  const proof = join(temporary, 'slice.bao');
  const oracleOutput = join(temporary, 'oracle.bin');
  const moonOutput = join(temporary, 'moon.bin');

  for (const size of sizes) {
    const original = Buffer.alloc(size);
    for (let i = 0; i < size; i++) original[i] = i % 251;
    writeFileSync(source, original);
    const hash = run(bao, ['hash', source]);
    run(bao, ['encode', source, combined]);

    const requests = [
      [0, 0], [0, 1], [0, size], [size, 0], [size + 7, 11],
      [Math.max(0, size - 1), 8], [Math.floor(size / 2), 1],
      [1023, 4], [1024, 0], [2047, 7], [3071, 31],
    ];
    for (const [offset, count] of requests) {
      run(bao, ['slice', offset, count, combined, proof]);
      run(bao, ['decode-slice', hash, offset, count, proof, oracleOutput]);
      const summary = run(cli, moonbaoArgs(hash, offset, count, proof, moonOutput));
      const decoded = readFileSync(moonOutput);
      const context = `length=${size}, offset=${offset}, count=${count}`;
      assert.deepEqual(decoded, readFileSync(oracleOutput), context);
      assert.deepEqual(decoded, original.subarray(offset, offset + count), context);
      const lastChunk = Math.max(0, Math.ceil(size / 1024) - 1);
      const reachesLast = Math.floor((offset + Math.max(1, count) - 1) / 1024) >= lastChunk;
      assert.equal(
        summary,
        `Verified ${decoded.length} bytes at offset ${offset}` +
          (reachesLast ? `; authenticated file length: ${size}` : ''),
        context,
      );
      matched++;
    }
  }

  const offset = 1023;
  const count = 4;
  const root = run(bao, ['hash', source]);
  run(bao, ['slice', offset, count, combined, proof]);
  const valid = readFileSync(proof);
  const badParent = Buffer.from(valid);
  badParent[8] ^= 1;
  const badChunk = Buffer.from(valid);
  // The final byte in this proof belongs to the second of the included chunks.
  badChunk[badChunk.length - 1] ^= 1;
  const wrongRoot = `${root[0] === '0' ? '1' : '0'}${root.slice(1)}`;

  const rejected = [
    [wrongRoot, valid], [root, badParent], [root, badChunk], [root, valid.subarray(0, -1)],
  ];
  for (const [index, [hash, encoded]] of rejected.entries()) {
    writeFileSync(proof, encoded);
    const missingOutput = join(temporary, `rejected-${index}.bin`);
    run(bao, ['decode-slice', hash, offset, count, proof, oracleOutput], true);
    run(cli, moonbaoArgs(hash, offset, count, proof, missingOutput), true);
    assert.equal(existsSync(missingOutput), false, 'Rejected proof created an output file');
  }

  writeFileSync(moonOutput, 'previous output');
  run(cli, moonbaoArgs(root, offset, count, proof, moonOutput), true);
  assert.equal(readFileSync(moonOutput, 'utf8'), 'previous output');
  console.log(`Bao 0.13.1: ${matched} matching ranges; ${rejected.length} invalid proofs rejected by both CLIs.`);
  console.log('Rejected proofs created no output and preserved an existing output file.');
  let fullMatches = 0;
  let sliceMatches = 0;
  for (const size of [0, 1, 1024, 1025, 2049, 4097]) {
    const original = Buffer.from(Uint8Array.from({ length: size }, (_, i) => (i * 37) % 251));
    writeFileSync(source, original);
    const hash = run(bao, ['hash', source]);
    for (const format of ['combined', 'outboard']) {
      const upstream = join(temporary, `reference-${format}.bao`);
      const generated = join(temporary, `moonbao-${format}.bao`);
      const outboard = format === 'outboard';
      run(bao, ['encode', source, ...(outboard ? ['--outboard'] : []), upstream]);
      assert.equal(run(cli, [`encode-${format}`, '--input', source, '--output', generated]), hash);
      assert.deepEqual(readFileSync(generated), readFileSync(upstream));
      run(bao, ['decode', hash, ...(outboard ? [source, '--outboard', generated] : [generated]), oracleOutput]);
      assert.deepEqual(readFileSync(oracleOutput), original);
      run(cli, [`verify-${format}`, '--root', hash, '--input', outboard ? source : upstream,
        ...(outboard ? ['--outboard', upstream] : []), '--output', moonOutput]);
      assert.deepEqual(readFileSync(moonOutput), original);
      fullMatches++;

      for (const [offset, count] of [[0, 0], [1023, 5], [Math.max(0, size - 1), 4], [size + 1, 1]]) {
        const oracleProof = join(temporary, 'oracle.slice');
        run(bao, ['slice', offset, count, ...(outboard ? [source, '--outboard', upstream] : [upstream]), oracleProof]);
        run(cli, ['slice', '--offset', offset, '--count', count,
          '--input', outboard ? source : generated, ...(outboard ? ['--outboard', generated] : []),
          '--output', proof]);
        assert.deepEqual(readFileSync(proof), readFileSync(oracleProof));
        run(bao, ['decode-slice', hash, offset, count, proof, oracleOutput]);
        assert.deepEqual(readFileSync(oracleOutput), original.subarray(offset, offset + count));
        run(cli, moonbaoArgs(hash, offset, count, oracleProof, moonOutput));
        assert.deepEqual(readFileSync(moonOutput), readFileSync(oracleOutput));
        sliceMatches++;
      }

      const corrupt = Buffer.from(readFileSync(upstream));
      corrupt[corrupt.length - 1] ^= 1;
      writeFileSync(upstream, corrupt);
      writeFileSync(moonOutput, 'keep');
      run(cli, [`verify-${format}`, '--root', hash, '--input', outboard ? source : upstream,
        ...(outboard ? ['--outboard', upstream] : []), '--output', moonOutput], true);
      assert.equal(readFileSync(moonOutput, 'utf8'), 'keep');
    }
  }
  console.log(`Bidirectional Bao: ${fullMatches} whole encodings and ${sliceMatches} extracted slices matched.`);
  // Usage errors (2) and format/IO errors (1) must never truncate output.
  const sentinel = Buffer.from([0, 0xff, 0x42]);
  const input = ['--input', source];
  const trusted = ['--root', root];
  const range = ['--offset', '0', '--count', '1'];
  const tooBig = '18446744073709551616';
  const max = '18446744073709551615';
  const cases = [
    [2, 'slice', ...input, '--offset', '0'],
    [2, 'slice', ...input, '--offset', tooBig, '--count', '1'],
    [2, 'slice', ...input, '--offset', '0', '--count', '1.5'],
    [1, 'slice', ...input, '--offset', max, '--count', '1'],
    [2, 'slice', ...input, ...range, '--outboard', temporary],
    [2, 'slice', '--input', temporary, ...range],
    [1, 'slice', '--input', proof, ...range],
    [1, 'decode-slice', ...input, ...range, '--root', 'xyz'],
    [1, 'decode-slice', ...trusted, ...input, '--offset', max, '--count', '1'],
    [2, 'decode-slice', ...trusted, ...input, '--offset', 'abc', '--count', '1'],
    [2, 'decode-slice', ...trusted, ...input, '--offset', '0', '--count', tooBig],
    [2, 'verify-outboard', ...trusted, ...input],
    [1, 'verify-outboard', ...trusted, ...input, '--outboard', proof],
    [1, 'verify-combined', ...trusted, '--input', join(temporary, 'missing')],
    [1, 'verify-combined', ...input, '--root', '0'.repeat(63) + 'z'],
    [2, 'encode-combined', '--input', temporary],
    [2, 'encode-outboard', '--input', temporary],
  ];
  writeFileSync(proof, Buffer.alloc(7));
  for (const [code, ...args] of cases) {
    writeFileSync(moonOutput, sentinel);
    const result = spawnSync(cli, [...args, '--output', moonOutput], {
      timeout: 30_000, windowsHide: true, encoding: 'utf8',
    });
    if (result.error) throw result.error;
    const context = args.join(' ') + '\n' + result.stderr;
    assert.equal(result.status, code, context);
    assert.ok(result.stderr.trim(), context);
    assert.deepEqual(readFileSync(moonOutput), sentinel, context);
  }
  console.log(`CLI: ${cases.length} failure paths preserved output and returned the expected exit code.`);
} finally {
  rmSync(temporary, { recursive: true, force: true });
}
