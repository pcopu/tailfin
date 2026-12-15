// Offline GLB adapter for the native importer. No transport or asset lookup;
// run from a private directory containing the decoder and your own inputs.
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { lstatSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const [source, target] = process.argv.slice(2);
const khr = 'KHR_draco_mesh_compression';
const cap = 32 * 1024 * 1024;
function check(ok, why) {
  if (!ok) throw new Error(why);
}
function uint(n) {
  return Number.isSafeInteger(n) && n >= 0;
}
function word(value) {
  const bytes = Buffer.alloc(4);
  bytes.writeUInt32LE(value);
  return bytes;
}
function sha256(data) {
  return createHash('sha256').update(data).digest('hex');
}
check(source && target && process.argv.length === 4, 'Usage: node prepare-airframe.mjs INPUT.glb OUTPUT.glb');
const stat = lstatSync(source);
check(stat.isFile() && stat.size >= 28 && stat.size <= cap, 'Invalid input size or type.');
const input = readFileSync(source);
const at = offset => input.readUInt32LE(offset);
check(at(0) === 0x46546c67 && at(4) === 2 && at(8) === input.length && input.length <= cap, 'Expected one GLB v2.');
const header = at(12);
const start = header + 28;
check(header <= 1500000 && header % 4 === 0 && start <= input.length && at(16) === 0x4e4f534a &&
  at(start - 4) === 0x004e4942 && at(start - 8) === input.length - start, 'Invalid GLB chunks.');
const doc = JSON.parse(input.subarray(20, start - 8));
const bin = doc.buffers?.[0];
check(doc.asset?.version === '2.0' && doc.buffers.length === 1 && !('uri' in bin) && uint(bin.byteLength) &&
  bin.byteLength <= input.length - start && !doc.images?.length && !doc.animations?.length && !doc.skins?.length &&
  doc.extensionsRequired?.length === 1 && doc.extensionsRequired[0] === khr &&
  doc.accessors.every(a => a.bufferView === undefined && a.sparse === undefined && !a.byteOffset),
  'Expected a self-contained geometry-only Draco GLB without animation tracks.');
const require = createRequire(resolve('package.json'));
check(require('draco3d/package.json').version === '1.5.7', 'Use draco3d@1.5.7 in the private working directory.');
const draco = await require('draco3d').createDecoderModule({});
const decoder = new draco.Decoder();
function readBytes(size, decode) {
  check(uint(size) && size > 0 && size <= cap, 'Invalid decoded byte count.');
  const ptr = draco._malloc(size);
  check(ptr, 'Draco allocation failed.');
  try {
    check(decode(ptr), 'Could not extract a Draco stream.');
    return Buffer.from(draco.HEAPU8.subarray(ptr, ptr + size));
  } finally {
    draco._free(ptr);
  }
}

const views = [], chunks = [], originals = new Map();
let total = 0, vertices = 0, triangles = 0, draws = 0;
function store(id, bytes, kind) {
  // Exporters can share the original index accessor between primitives. Draco
  // reorders vertices independently. Only share a decoded stream if identical.
  const saved = originals.get(id);
  if (saved?.equals(bytes)) return id;
  if (saved) id = doc.accessors.push({ ...doc.accessors[id] }) - 1;
  originals.set(id, bytes);
  doc.accessors[id].bufferView = views.push({ buffer: 0, byteOffset: total, byteLength: bytes.length, target: kind }) - 1;
  const pad = (4 - bytes.length % 4) % 4;
  chunks.push(bytes, Buffer.alloc(pad));
  total += bytes.length + pad;
  check(total <= cap, 'Decoded geometry exceeds the native import limit.');
  return id;
}
try {
  for (const mesh of doc.meshes) for (const p of mesh.primitives) {
    const ext = p.extensions?.[khr];
    const view = doc.bufferViews[ext?.bufferView];
    const offset = view?.byteOffset ?? 0;
    check((p.mode ?? 4) === 4 && !p.targets && view?.buffer === 0 && uint(offset) && uint(view.byteLength) &&
      offset + view.byteLength <= bin.byteLength && Object.keys(p.extensions).length === 1,
      'Expected a local Draco triangle primitive.');
    const compressed = input.subarray(start + offset, start + offset + view.byteLength);
    const model = new draco.Mesh();
    let status;
    try {
      status = decoder.DecodeArrayToMesh(compressed, compressed.length, model);
      check(status.ok() && model.ptr, 'Invalid Draco triangle mesh.');
      const count = model.num_points(), indices = model.num_faces() * 3;
      check(count > 0 && count <= 65535 && indices > 0 && indices <= 500000 &&
        Object.keys(p.attributes).length === model.num_attributes() &&
        p.attributes.POSITION !== undefined && p.attributes.NORMAL !== undefined, 'Unsupported primitive layout.');
      for (const [key, id] of Object.entries(p.attributes)) {
        const a = doc.accessors[id], unique = ext.attributes[key];
        check(uint(unique) && a?.count === count, 'Invalid point accessor.');
        const attribute = decoder.GetAttributeByUniqueId(model, unique);
        const n = { VEC2: 2, VEC3: 3, VEC4: 4 }[a.type];
        const type = a.componentType === 5126 ? draco.DT_FLOAT32 : a.componentType === 5123 ? draco.DT_UINT16 : null;
        check(type && attribute?.ptr && attribute.data_type() === type && attribute.num_components() === n &&
          attribute.normalized() === (a.normalized ?? false), 'Draco attribute differs from its declared type.');
        const size = count * n * (type === draco.DT_FLOAT32 ? 4 : 2);
        const bytes = readBytes(size, ptr => decoder.GetAttributeDataArrayForAllPoints(model, attribute, type, size, ptr));
        if (type === draco.DT_FLOAT32) {
          const values = new Float32Array(bytes.buffer, bytes.byteOffset, count * n);
          check(values.every(Number.isFinite), 'Non-finite vertex.');
          if (key === 'POSITION') {
            a.min = [Infinity, Infinity, Infinity];
            a.max = [-Infinity, -Infinity, -Infinity];
            for (let i = 0; i < values.length; i++) {
              a.min[i % 3] = Math.min(a.min[i % 3], values[i]);
              a.max[i % 3] = Math.max(a.max[i % 3], values[i]);
            }
          }
        }
        p.attributes[key] = store(id, bytes, 34962);
      }
      const index = doc.accessors[p.indices];
      check(index?.count === indices && index.type === 'SCALAR' && index.componentType === 5123, 'Expected uint16 indices.');
      const data = readBytes(indices * 2, ptr => decoder.GetTrianglesUInt16Array(model, indices * 2, ptr));
      check(new Uint16Array(data.buffer, data.byteOffset, indices).every(i => i < count), 'Index exceeds vertex count.');
      p.indices = store(p.indices, data, 34963);
      delete p.extensions;
      draws++; vertices += count; triangles += indices / 3;
    } finally {
      if (status) draco.destroy(status);
      draco.destroy(model);
    }
  }
} finally {
  draco.destroy(decoder);
}
check(draws > 0 && originals.size === doc.accessors.length, 'Unresolved or unused geometry data.');
doc.bufferViews = views;
bin.byteLength = total;
for (const key of ['extensionsRequired', 'extensionsUsed']) {
  doc[key] = (doc[key] ?? []).filter(name => name !== khr);
  if (!doc[key].length) delete doc[key];
}
const json = Buffer.from(JSON.stringify(doc));
const padding = Buffer.alloc((4 - json.length % 4) % 4, 0x20);
const length = json.length + padding.length;
check(length <= 1500000 && length + total + 28 <= cap, 'Native GLB limit exceeded.');
const result = Buffer.concat([word(0x46546c67), word(2), word(length + total + 28), word(length), word(0x4e4f534a),
  json, padding, word(total), word(0x004e4942), ...chunks]);
writeFileSync(target, result, { flag: 'wx', mode: 0o600 });
console.log(JSON.stringify({ draws, vertices, triangles, sourceSHA256: sha256(input), sha256: sha256(result), bytes: result.length }));
