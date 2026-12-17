import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url)),src=join(native,'Sources','TailfinMetal');
const read=name=>readFileSync(join(src,name+'.swift'),'utf8');
const source=file=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+file],{encoding:'utf8'});
const og=source('src/atmosphere/cloud-volume.ts'),terrain=source('src/world/terrain/terrain-shader.ts');
const nativeShadow=read('CloudSurfaceShadowMetal');
const cache=read('CloudNativeCaches'),graph=read('CloudScenePipeline'),main=read('main');
const terrainBody=read('TerrainBiomeMetal');

assert(terrain.includes('sampleCloudShadow(xz, max(hC, float(0)))'));
assert.match(terrain,/directDiffuse = albedo\s+\.mul\(uSunColor\)\s+\.mul\(effectiveNdotL\)\s+\.mul\(cloudTransmittance\)/);
assert.match(terrainBody,/return \(diffuse\+ambient\+spec\*u.sun.xyz\*shadow\+flash\)/);
assert.match(main,/const float directDrySun=dryAdmitted \? drySun\*cloudSurfaceSun\(float3\(s.world.x,max\(dryHeight,0.f\),s.world.z\)/);
assert.match(main,/#undef CLOUD_DIRECT_SUN\\n#define CLOUD_DIRECT_SUN\(world\) 1.f/);
assert.match(main,/proof.matches\(command:ObjectIdentifier\(buffer\),near:ObjectIdentifier\(shadow.nearLight\),/);
assert.match(main,/windTop:SIMD4\(Float\(basis.wind.x\),Float\(basis.wind.y\),Float\(basis.top\),0\)/);
assert.match(main,/let basis=StrictDryCloudShadow.Basis\(eye:bridge.eye,wind:settings.wind,/);
assert.match(graph,/volumeKey:sourceKey,\s*strictDryBasis:strictDryBasis\)/);
assert.match(graph,/if sceneNeedsCurrentCaches \{\s*try note\(\.scene\)\s*try renderScene\(buffer.pass\(clear:sky\),light,baked\)/);
assert.match(cache,/self.strictDryHistory=admitted \? recorded:StrictDryCloudShadow.History\(\)/);
assert.match(cache,/awaiting==nil[\s\S]+?priorSurface|priorSurface\(\) -> View\?[\s\S]+?strictDry:nil/);
const obs=og.match(/const through = dot\(visibility.rga, vec3\(([^)]+)\)\);/)[1].split(',').map(Number);
const metalWeights=nativeShadow.match(/const float through=dot\(visibility.rga,float3\(([^)]+)\)\);/)[1]
    .split(',').map(v=>Number(v.replace(/f$/,'')));
assert.deepEqual(obs,metalWeights);
const assignment=og.match(/surface.assign\((float\(0\.24\)\.add\(sunlight\(pos\)\.mul\(0\.76\)\))\);/)[1];
const body=nativeShadow.match(/return (clamp\(\.24f\+\.76f\*mix\(through,1.f,fade\),0.f,1.f\));/)[1];
const nativeMath=new Function('through','fade','mix','clamp','return '+body.replaceAll(/(\d+\.?\d*)f\b/g,'$1')+';');
const wrap=x=>({x,mul:y=>wrap(x*y),add:b=>wrap(x+b.x)});
const orig=new Function('float','sunlight','pos','return ('+assignment+').x;');
const mix=(x,y,t)=>x+(y-x)*t,clamp=(x,l,h)=>Math.min(h,Math.max(x,l));
const dot=(a,b)=>a.reduce((s,t,i)=>s+t*b[i],0);
const dry=read('StrictOfflineDryMaterial');
const expr=dry.match(/return (a\.x==[^;]+);/)[1].replaceAll(/(\d+\.?\d*)f\b/g,'$1');
const vote=new Function('a','b','c','d','return '+expr+';');
let scalar=0,max=0,outside=0,positive=0;
for(const red of [0,.13,.41,.89,1])for(const g of [0,.31,.74,1])for(const a of [0,.2,.9,1])for(const fade of [0,.01,.32,.65,1]){
  const through=dot([red,g,a],obs);
  const stock=clamp(orig(wrap,()=>wrap(mix(through,1,fade)),null),0,1);
  const actual=nativeMath(through,fade,mix,clamp);
  max=Math.max(max,Math.abs(actual-stock));scalar++;
  assert(actual>=.24&&actual<=1);
  const tags=[{x:0,y:1},{x:1,y:1},{x:0,y:0},{x:.5,y:1}];
  for(let i=0;i<256;i++){
    const cells=[i&3,(i>>2)&3,(i>>4)&3,i>>6].map(k=>tags[k]);
    const attached=vote(...cells);
    const drySun=.67,ambient=.18;
    const selected=attached?drySun*actual:drySun;
    if(attached){assert.equal(i,0);assert(selected<=drySun);positive++;}
    else {assert.equal(selected,drySun);outside++;}
    assert.equal(ambient,.18);
  }
}
assert(max<1e-15);assert.deepEqual([scalar,positive,outside],[400,400,102000]);
console.log(JSON.stringify({pinnedTransmittance:scalar,max,outsideDryUnchanged:outside,positiveDry:positive,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-dry-cloud-')));
  try {
    const exe=join(tmp,'fixture');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),
      join(src,'StrictDryCloudShadow.swift'),join(native,'scripts','strict-dry-cloud-shadow-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
    const actual=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:45000}));
    assert.deepEqual(actual,{requestArms:128,admitted:1,phaseRefusals:6,cacheControls:12,receiptRefusals:5,rendered:false});
    console.log(JSON.stringify(actual));
  }finally{rmSync(tmp,{recursive:true,force:true});}
}
