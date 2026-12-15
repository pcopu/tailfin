// Authoring only, not part of the player. Use material you are entitled to render.
// The pinned browser's local arrangement logic supplies the notes; Swift performs them.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, realpathSync, statSync, writeFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = realpathSync(fileURLToPath(new URL('../..', import.meta.url)));
const player = join(root, 'native/.build/release/TailfinStudio');
const programs = ['first-light', 'salt-air', 'nocturne', 'driftwood'];
if (process.argv.length !== 3 || !existsSync(player)) {
  console.error('Build: swift build -c release --package-path native --product TailfinStudio\n' +
    'Usage: node native/scripts/prepare-studio.mjs --check|EXISTING_LOCAL_DIRECTORY_OUTSIDE_CHECKOUT');
  process.exit(1);
}
const directory = process.argv[2] === '--check' ? null : realpathSync(process.argv[2]);
if (directory) {
  assert(statSync(directory).isDirectory() && relative(root, directory).startsWith('..' + sep),
    'Use an existing audio directory outside the repository');
  for (const id of programs) assert(!existsSync(join(directory, id + '.studio.wav')), 'Refusing to overwrite ' + id);
}

function source(name, pin) {
  const data = readFileSync(join(root, 'src/audio', name + '.ts'), 'utf8').replaceAll('\r\n', '\n');
  assert.equal(createHash('sha256').update(data).digest('hex'), pin, 'Local source differs from pinned ' + name);
  return stripTypeScriptTypes(data.replace(/^import .+;\s*$/gm, ''), {mode: 'strip'}).replaceAll('export ', '');
}
const driftwood = new Function(source('driftwood', '0b7647008ffafa89035cebe81250ea789784135bb3f3914fee694f59ff6dd901') +
  ';return driftwood;')();
const arrange = new Function('driftwood', source('score', '227d3113d989a72e8b2c25142f10c3784921c29e1f2f3d56ddbad87f5398c429') +
  ';return arrange;')(driftwood);
const rate = 24000;

if (!directory) {
  const pluck = new Function(source('nylon', '218af71ec832bd55a120793e882abeec50752e7bbdf041188a1d48978c7238f9') +
    ';return pluck;')();
  const context = {
    sampleRate: rate,
    createBuffer(channels, size) {
      const data = new Float32Array(size);
      return {getChannelData: () => data};
    }
  };
  let max = 0, words = 0;
  for (const midi of [38, 45, 54, 66, 73]) {
    const string = pluck(context, midi).getChannelData(0);
    const result = execFileSync(player, ['--inspect-pluck', String(midi)]);
    assert.equal(result.length, string.byteLength);
    for (const [i, sample] of string.entries()) max = Math.max(max, Math.abs(sample - result.readFloatLE(i * 4)));
    words += string.length;
  }
  assert(max < 1e-6);
  console.log(words + ' string delay samples vs original, max delta ' + max);
}

for (const program of programs) {
  const bars = Array.from({length: 96}, (_, i) => arrange(program, i));
  const length = Math.round(rate * bars.reduce((sum, b) => sum + 4 * b.beatSeconds, 0));
  const notes = bars.reduce((sum, b) => sum + b.notes.length, 0);
  const wav = execFileSync(player, [], {input: JSON.stringify({program, bars}), maxBuffer: 52_000_000});
  assert.equal(wav.toString('ascii', 0, 4), 'RIFF');
  assert.equal(wav.toString('ascii', 8, 12), 'WAVE');
  assert.equal(wav.readUInt16LE(20), 1);
  assert.equal(wav.readUInt16LE(22), 2);
  assert.equal(wav.readUInt32LE(24), rate);
  assert.equal(wav.readUInt16LE(34), 16);
  assert.equal(wav.readUInt32LE(40), length * 4);
  assert.equal(wav.length, 44 + length * 4);
  let peak = 0, rms = 0, difference = 0;
  for (let i = 44; i < wav.length; i += 4) {
    const left = wav.readInt16LE(i), right = wav.readInt16LE(i + 2);
    peak = Math.max(peak, Math.abs(left), Math.abs(right));
    rms += left * left + right * right;
    difference += Math.abs(left - right);
  }
  rms = Math.sqrt(rms / (2 * length)) / 32768;
  assert(peak < 32767 && rms > 0.001 && difference > 0, 'Clipped, silent or monophonic output: ' + program);
  if (directory) writeFileSync(join(directory, program + '.studio.wav'), wav, {flag: 'wx', mode: 0o600});
  console.log(program + ': ' + notes + ' events, ' + length + ' frames, peak ' + peak + '/32768, RMS ' + rms.toFixed(4));
}
