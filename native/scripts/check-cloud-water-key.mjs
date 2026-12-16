// Audit the actual source reflection key in the existing 3-band solver.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const ref='522c6550e0181cd64bef41434d4a724f6037a105';
const native=fileURLToPath(new URL('../',import.meta.url));
const read=p=>readFileSync(join(native,'Sources/TailfinMetal',p+'.swift'),'utf8');
const src=execFileSync('git',['show',ref+':src/atmosphere/cloud-volume.ts'],{cwd:join(native,'..'),encoding:'utf8'});
const local=src.slice(src.indexOf('  const reflection ='));
const take=(a,b)=>{const i=local.indexOf(a),j=local.indexOf(b,i+a.length);assert(i>=0&&j>i);return local.slice(i,j);};
const kit=readFileSync(join(native,'scripts','terrain-biome.cjs'),'utf8');
const shim=kit.slice(kit.indexOf(' const unpack=x'),kit.indexOf(' const xz=new'))
 .replace('vec3=(...a)=>new N(a)','vec3=(...a)=>new N(a.length===1?Array(3).fill(a[0]):a)');
const oracle=new Function('o',shim+'N.prototype.toConst=N.prototype.toVar;'+
 'const exp=x=>x.op(0,Math.exp),rd=vec3(...o.ray),tint=vec3(...o.tint),u={uLightDir:vec3(...o.key),uLightColor:vec3(...o.color)};'+
 take('      const sun =','      Loop(3')+
 'for(let i=0;i<o.extinction.length;i++){const extinction=float(o.extinction[i]),l=o.light[i];const light={b:float(l[2]),rga:vec3(l[0],l[1],l[3])};'+
 take('        const alpha =','        const light =')+take('        const scatter =','      });\n      sky.assign')+
 '}\nreturn vec3(...o.clear).mul(trans).add(cloud).v;');
const host=read('main'),pipeline=read('CloudScenePipeline'),cache=read('CloudNativeCaches');
assert.match(host,/reflectedVolumeKey=admittedLiveWaterReflection \? admitted\?\.volumeKey:nil/);
assert.match(host,/lightColor:v\(reflectedVolumeKey\?\.color \?\? palette\?\.sun \?\? \.zero\),\s+lightDir:v\(reflectedVolumeKey\?\.direction \?\? light\)/);
assert.match(host,/pairedVolumeWater:sourceCloudVolumeKey && livePairedWaterReflection && layers.ocean/);
assert.match(host,/p\.sun\.xyz,p\.waterSun\.xyz,p\.waterHorizon\.xyz/);
assert.match(pipeline,/!pairedVolumeWater \|\| \(c\.sourceVolumeKey && waterReflection && !cloudSurfaceShadow\)/);
assert.match(pipeline,/sun:sourceKey\?\.direction \?\? sun,[\s\S]+?volumeKey:sourceKey/);
assert.match(cache,/\$0\.direction==sun/);
const build=resolve(process.argv[2]??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
const temp=mkdtempSync(join(tmpdir(),'tailfin-moon-reflection-'));
try {
 const sw=join(temp,'reflect');
 execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),
  '-I',join(native,'Sources','CZlib'),'-o',sw,join(native,'scripts','cloud-water-key-fixture.swift'),
  ...readdirSync(objects).filter(x=>x.endsWith('.swift.o')).map(x=>join(objects,x))],{stdio:'inherit'});
 const rows=JSON.parse(execFileSync(sw,[],{encoding:'utf8',maxBuffer:4*1024*1024}));
 let e=0,n=0,clear=0,moonStrength=0;
 for(const row of rows) {
  const a=oracle(row);
  e=Math.max(e,...a.map((x,i)=>Math.abs(x-row.result[i])));
  if(!row.extinction.length) {clear++;assert.deepEqual(row.result,row.clear);}
  if(row.sourceKey==='moon'){
   n++;
   const noDirect=oracle({...row,color:[0,0,0]});
   moonStrength=Math.max(moonStrength,...a.map((x,i)=>x-noDirect[i]));
  }
 }
 assert(rows.length===2592&&e<2e-15&&clear===648&&n===1728&&moonStrength>.003,JSON.stringify({rows:rows.length,e,clear,n,moonStrength}));
 console.log(JSON.stringify({rendered:false,sourceRays:rows.length,moonRays:n,unchangedNoIntersection:clear,
   maxLinearError:e,maxMoonContributedLinearChannelInFixture:moonStrength}));
} finally {rmSync(temp,{recursive:true,force:true});}
