import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../..',import.meta.url));
const strip=p=>stripTypeScriptTypes(readFileSync(new URL('../../'+p,import.meta.url),'utf8')
  .replace(/^import [^]*?;\s*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const detail=new Function('const WORLD_ATLAS_BOUNDS={minX:0,minZ:0,maxX:1,maxZ:1};\n'+
  strip('src/world/world-constants.ts')+'\n'+strip('src/world/streaming/tile-layout.ts')+';return detailProfile;')();
const run=flag=>execFileSync('swift',['run','--package-path','native','TailfinReplay',flag],{cwd:root,encoding:'utf8'});
const expected=[1000,4500,4500.01,6500,6500.01,15000].flatMap(h=>
  [0,520,520.01,1070,1070.01,2120,2120.01,3970,3970.01,1e9].map(w=>{
    const p=detail(h,w);return [p.window,p.bias,p.recenter,p.zoom];
  }));
assert.deepEqual(JSON.parse(run('--surface-detail-profiles')),expected);
console.log('60 exact pinned upstream terrain LOD/view thresholds.');
console.log(run('--world-surface-streaming').trim());

const {mkdtempSync,mkdirSync,rmSync,writeFileSync}=await import('node:fs');
const {tmpdir}=await import('node:os');
const {join}=await import('node:path');
const directory=mkdtempSync(join(tmpdir(),'tailfin-surface-'));
function put(layer,z,x,y,color) {
  const path=join(directory,layer,String(z));mkdirSync(path,{recursive:true});
  const data=Buffer.alloc(256*256*3);
  for(let i=0;i<data.length;i+=3)for(let c=0;c<3;c++)data[i+c]=color[c];
  writeFileSync(join(path,x+'-'+y+'.rgb'),data);
}
function check(){
  const {spawnSync}=requireSpawn;
  return spawnSync('swift',['run','--package-path','native','TailfinMetal','--check-world-surface',directory,'2,179.999'],{cwd:root,encoding:'utf8'});
}
const requireSpawn=await import('node:child_process');
try {
  writeFileSync(join(directory,'surface.json'),JSON.stringify({
    latitude:2,longitude:179.999,spacing:450,baseDEM:0,baseColor:0,detailDEM:1,detailColor:1,
  }));
  put('elevation',0,0,0,[132,0,0]);put('imagery',0,0,0,[80,150,30]);
  for(const x of [0,1])for(const y of [0,1])put('elevation',1,x,y,[136,0,0]);
  const low=check();assert.equal(low.status,0,low.stderr);
  assert.deepEqual(JSON.parse(low.stdout),{status:'base',elevationZoom:0,imageryZoom:0,count:129,elevation:1024,rgba:[80,150,30,255]});
  for(const x of [0,1])for(const y of [0,1])put('imagery',1,x,y,[180,90,210]);
  const high=check();assert.equal(high.status,0,high.stderr);
  assert.deepEqual(JSON.parse(high.stdout),{status:'detail',elevationZoom:1,imageryZoom:1,count:129,elevation:2048,rgba:[180,90,210,255]});
  rmSync(join(directory,'imagery'),{recursive:true});
  assert.equal(check().status,1);
  const planOut=requireSpawn.spawnSync('swift',['run','--package-path','native','TailfinMetal','--plan-world-surface',directory,'2,179.999'],{cwd:root,encoding:'utf8'});
  assert.equal(planOut.status,0,planOut.stderr);
  const plan=JSON.parse(planOut.stdout);
  assert.deepEqual(plan.base,['elevation/0/0-0.rgb','imagery/0/0-0.rgb']);
  assert.equal(plan.detail.length,4);
  assert(plan.detail.includes('imagery/1/0-0.rgb')&&plan.detail.includes('imagery/1/1-0.rgb'));
  console.log('Local RGB seam fixture: detail image absent → real paired base; complete detail → elevation and image at z1; no images → refusal.');
} finally {rmSync(directory,{recursive:true,force:true});}
