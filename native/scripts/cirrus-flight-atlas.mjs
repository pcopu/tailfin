// License-scoped, portable acceptance. Supply private originals; the repo
// contains none of the .webp assets, and the CLI never draws or fetches them.
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,symlinkSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {createHash} from 'node:crypto';

const [model,atlas,a350]=process.argv.slice(2);
assert.ok(model&&atlas,'Usage: cirrus-flight-atlas.mjs PRIVATE_SR22T.glb PRIVATE_ATLAS_DIR [PRIVATE_A350.glb]');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=path=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const material=source('src/aircraft/models/sr22t/materials.ts');
const loader=source('src/aircraft/texture-loader.ts');
const cabin=source('src/aircraft/models/sr22t/cockpit-surface-materials.ts');
const native=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const metal=readFileSync('native/Sources/TailfinMetal/AirframePaintMetal.swift','utf8');
assert.match(material,/mat\.map = textures\.fuselageColor;[\s\S]*?normalMap = textures\.fuselageNormal;[\s\S]*?normalScale\.set\(0\.63, 0\.63\)/);
assert.match(material,/aoMap = textures\.fuselageArm;[\s\S]*?aoMapIntensity = 0\.86/);
assert.match(material,/mat\.map = textures\.propBlur;/);
assert.match(loader,/flipY = false;[\s\S]*?ClampToEdgeWrapping;[\s\S]*?anisotropy = options\?\.anisotropy \?\? 8/);
assert.match(cabin,/normalMap\(atlas\.normalNode, vec2\(0\.35, 0\.35\)\)/);
assert.match(cabin,/atlasAo = mix\(float\(1\.0\), atlasArm\.r, float\(0\.55\)\)/);
assert.match(native,/cirrus-flight-atlas[\s\S]*?authored\.prepare/);
assert.match(metal,/colorIDs\.contains\(id\)==authored\.srgb,dataIDs\.contains\(id\) != authored\.srgb/);
assert.match(metal,/d\.maxAnisotropy=8/);

const glb=readFileSync(model),doc=JSON.parse(glb.subarray(20,20+glb.readUInt32LE(12)));
const expected=[],counts={};
const disk=(node,mat)=>node==='Prop_BlurDisk'||mat==='Mat_PropBlur';
const hull=(node,parent)=>node==='Fuselage_Body'||parent==='Fuselage_Body'||node.startsWith('Fuselage_Body_');
let surface=0,start=0;
function visit(id,parent='') {
   const node=doc.nodes[id],name=node.name??'';
   for(const p of doc.meshes[node.mesh]?.primitives??[]) {
      const mat=doc.materials[p.material]?.name;
      const count=doc.accessors[p.indices??p.attributes.POSITION].count;
      const part=mat==='Mat_FuselagePaint'?'fuselage':disk(name,mat)?'propeller':
        mat==='Mat_CockpitLeather'&&!hull(name,parent)?'cockpit':null;
      if(part) {
         const color=part==='propeller'?'prop_blur':part+'_color';
         const row={surface,start,count,part,color,sampler:[9729,9987,33071,33071]};
         if(part!=='propeller') {
            row.normal=part+'_normal';row.arm=part+'_arm';row.ao=row.arm;
            row.factors=part==='fuselage'?[0.63,0.86,1,1]:[0.35,0.55,1,0];
         }
         expected.push(row);counts[part]=(counts[part]??0)+1;
      }
      surface++;start+=count;
   }
   for(const child of node.children??[])visit(child,name);
}
for(const root of doc.scenes[doc.scene??0].nodes)visit(root);
const binary='native/.build/debug/TailfinMetal';
const launch=(m,d)=>spawnSync(binary,['--check-cirrus-flight-atlas',m,d],{encoding:'utf8'});
const ok=launch(model,atlas);assert.equal(ok.status,0,ok.stderr);
const result=JSON.parse(ok.stdout);
assert.equal(result.modelSHA256,createHash('sha256').update(glb).digest('hex'));
assert.equal(result.vertices,start);
assert.equal(result.originalGeometry,true);
assert.equal(result.rendered,false);
assert.deepEqual(result.materials,expected);

const scratch=mkdtempSync(join(tmpdir(),'tailfin-flight-atlas-'));
try {
  // Seven local source payloads are required, not arbitrary same-looking maps.
  const maps=[...new Set(expected.flatMap(m=>[m.color,m.normal,m.arm]).filter(Boolean))];
  assert.equal(maps.length,7);
  assert.notEqual(launch(model,scratch).status,0);
  for(const name of maps) writeFileSync(join(scratch,name+'.webp'),readFileSync(join(atlas,name+'.webp')));
  if(a350)assert.notEqual(launch(a350,scratch).status,0);
  const filename=join(scratch,'prop_blur.webp'),original=readFileSync(filename);
  const mutated=Buffer.from(original);mutated[mutated.length-1]^=1;
  writeFileSync(filename,mutated);
  assert.notEqual(launch(model,scratch).status,0);
  rmSync(filename);symlinkSync(resolve(atlas,'prop_blur.webp'),filename);
  assert.notEqual(launch(model,scratch).status,0);
} finally {rmSync(scratch,{recursive:true,force:true})}
console.log('Seven original Cirrus flight textures: '+JSON.stringify(counts)
  +'. Color/data transfers, shared ARM, source sampler, identical geometry and refusal cases passed. No GPU.');
