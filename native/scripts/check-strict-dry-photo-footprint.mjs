import {beforeExactDryOpening} from './strict-dry-opening-photo-snapshot-source.mjs';
import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import {withoutStrictRawDepth} from './strict-raw-depth-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url)),folder=join(native,'Sources','TailfinMetal');
const file=name=>readFileSync(join(folder,name+'.swift'),'utf8');
const git=(revision,path)=>execFileSync('git',['show',revision+':'+path],{encoding:'utf8'});
const original=git('522c6550e0181cd64bef41434d4a724f6037a105','src/world/terrain/terrain-imagery.ts');
const host=file('main'),shader=file('TerrainImageTapsMetal'),binding=file('StrictDryPhotoFootprint');
const strictBase=git('fbaca4694a63ff0aab7706e69a5856f9b32647ea','native/Sources/TailfinMetal/main.swift');
const sample=shader.slice(shader.indexOf('TerrainImageTaps terrainAtlasTaps('),shader.indexOf('float3 terrainOuterTint('));
for(const term of ['dFdx(uv).mul(0.84)','dFdy(uv).mul(0.84)','max(abs(dx), abs(dy)).mul(1.15)',
 'vec2(1.2 / texSize)','vec2(6 / texSize)','texture(tex, at).grad(dx, dy).rgb'])assert(original.includes(term));
for(const term of ['address::clamp_to_edge','mip_filter::linear','max_anisotropy(16)','gradient2d(dx,dy)',
 'dfdx(uv)*.84f','dfdy(uv)*.84f','1.2f/size,6.f/size','BASE_TAP(uv-oy)','BASE_TAP(uv+oy)','BASE_TAP(uv+ox)','BASE_TAP(uv-ox)'])assert(sample.includes(term));
assert.match(host,/#ifdef TAILFIN_STRICT_DRY_PHOTO\s+const TerrainImageTaps dryTap=terrainAtlasTaps\(dryUV,p\.grid\.w,strictDryPhoto\);\s+#else\s+const TerrainImageTaps dryTap=terrainTaps\(dryUV,p\.grid\.w,current,current,1\.f\);/);
assert.match(host,/if strictDry && strictDryMips \{inletPrefix\+="#define TAILFIN_STRICT_DRY_PHOTO 1\\n"\}/);
assert.match(host,/if strictDryPhotograph != nil,strictDryPSO != nil \{[\s\S]+?strictDryPhotoCloudAerialPSO=filtered\(strictDryCloudAerialPSO,aerial:true,cloud:true\)/);
assert.match(host,/if let dryPhotograph,let photoOption \{\s*encoder\.setRenderPipelineState\(photoOption\)\s*encoder\.setFragmentTexture\(dryPhotograph,index:StrictDryPhotoFootprint\.textureSlot\)\s*\} else \{encoder\.setRenderPipelineState\(baseline\)\}/);
assert.match(binding,/if bytes\[i\] != 0 \|\| bytes\[i\+1\] != 255 \{return false\}/);
assert.match(binding,/snapshot\.mixedLevels==nil,whollyObserved\(dry\.mask\),\s*let actual=StrictOfflineDryMaterial\.Pair\(anchor:anchor,snapshot:snapshot\),actual==dry\.pair/);
assert.match(binding,/for \(index,level\) in levels\.enumerated\(\) \{\s*let width=max\(count>>index,1\)/);
assert.match(binding,/source === surface\.color,heights === surface\.heights,heights === samples/);
assert.match(binding,/texture\.mipmapLevelCount==StrictDryPhotoFootprint\.expectedLevels\(side:count\)/);
const range=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
for(const [a,b] of [
 ['    vertex Surface terrain(uint','    fragment half4 hdrLandscape'],
 ['        const float dryDistance=length(s.world-p.eye.xyz);','        #ifdef TAILFIN_ALPINE_MATERIAL'],
 ['        let rawCoverage=flybyCoverage ?? 0.51','            func encodeStrictBackdrop()->Bool {'],
 ['            if let pairedPhoto {','            if livePhotoMips,palette != nil {'],
 ['                if cloudBound,let basis=strictDryShadowBasis,let shadow=boundCloud {','            if let pairedPhoto {']
]) {
 assert(range(strictBase,a,b).length>0);
 assert.equal(range(withoutVerifiedSurveyProjection(host),a,b),range(strictBase,a,b));
}
assert.equal(beforeExactDryOpening(file('PairedPhotographyFootprint'),'PairedPhotographyFootprint'),git('fbaca4694a63ff0aab7706e69a5856f9b32647ea','native/Sources/TailfinMetal/PairedPhotographyFootprint.swift'));
assert.equal(withoutStrictRawDepth(withoutVerifiedSurveyProjection(file('CloudScenePipeline'),'reader')),git('fbaca4694a63ff0aab7706e69a5856f9b32647ea','native/Sources/TailfinMetal/CloudScenePipeline.swift'));

function rgb(n) {
 const out=Buffer.alloc(n*n*4);
 for(let y=0;y<n;y++)for(let x=0;x<n;x++){
  const i=(y*n+x)*4;
  out[i]=x%2?235:19;out[i+1]=(x*19+y*53+73)%256;out[i+2]=(x*13+y*37+11)%256;out[i+3]=(x+3*y)%256;
 }
 return out;
}
const lin=x=>{const s=x/255;return s<=.04045?s/12.92:((s+.055)/1.055)**2.4};
const code=x=>Math.max(0,Math.min(255,Math.floor((x<=.0031308?12.92*x:1.055*x**(1/2.4)-.055)*255+.5)));
function independent(n,key) {
 let bytes=Buffer.from(key),levels=[],pop=0,oddEdges=0;
 for(let i=3;i<bytes.length;i+=4)bytes[i]=255;
 while(n){
  levels.push({n,bytes});if(n===1)break;
  const m=n>>1,next=Buffer.alloc(m*m*4,255),taps=[];
  for(let a=0;a<m;a++){
   // r187's mip transfer passes sample the prior single-level view at
   // a normalized raster center; odd sizes must visit their true edge.
   const at=(a+.5)/m*n-.5,lo=Math.floor(at),hi=lo+1;
   assert(lo>=0&&hi<n);taps.push([lo,hi,at-lo]);
  }
  if(n%2){assert.equal(taps[0][0],0);assert.equal(taps.at(-1)[1],n-1);oddEdges+=2;}
  for(let y=0;y<m;y++)for(let x=0;x<m;x++) {
   const [l,h,u]=taps[x],[b,t,v]=taps[y];
   for(let k=0;k<3;k++) {
    const a=(p,q)=>lin(bytes[(q*n+p)*4+k]);
    next[(y*m+x)*4+k]=code(a(l,b)*(1-u)*(1-v)+a(h,b)*u*(1-v)+a(l,t)*(1-u)*v+a(h,t)*u*v);
   }
   pop++;
  }
  n=m;bytes=next;
 }
 return {levels,pop,oddEdges};
}
const layouts=[129,257].map(n=>independent(n,rgb(n)));
assert.deepEqual(layouts.map(x=>x.levels.map(y=>y.n)),[[129,64,32,16,8,4,2,1],[257,128,64,32,16,8,4,2,1]]);
const rms=l=>{const y=Array.from({length:l.n},(_,x)=>lin(l.bytes[x*4]));
 const mean=y.reduce((a,b)=>a+b,0)/y.length;return Math.sqrt(y.reduce((a,b)=>a+(b-mean)**2,0)/y.length);};
const proxy=layouts.map(x=>[rms(x.levels[0]),rms(x.levels[3])]);
for(const [base,filtered] of proxy)assert(base>.3&&filtered<.65*base,JSON.stringify(proxy));
console.log(JSON.stringify({sizes:[129,257],oddBoundaryParents:layouts.reduce((n,x)=>n+x.oddEdges,0),
 independentDerivedTexels:layouts.reduce((n,x)=>n+x.pop,0),checkerRMS:proxy,completeSourceRequired:true,rendered:false}));
if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
 const tmp=mkdtempSync(join(tmpdir(),'tailfin-strict-dry-photo-'));
 try{
   const exe=join(tmp,'fixture');
   execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
    '-o',exe,join(folder,'PairedPhotographyFootprint.swift'),join(folder,'StrictOfflineDryMaterial.swift'),
    join(folder,'StrictDryPhotoFootprint.swift'),join(native,'scripts','strict-dry-photo-footprint-fixture.swift'),
    ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
   const got=JSON.parse(execFileSync(exe,{encoding:'utf8',maxBuffer:2*1024*1024,timeout:45000}));
   assert.equal(got.refusals,18);assert.equal(got.rendered,false);
   let texels=0,delta=0;
   for(const [i,row] of got.chains.entries()){
    assert.equal(row.length,layouts[i].levels.length);
    for(const [j,b64] of row.entries()){
     const actual=Buffer.from(b64,'base64'),expected=layouts[i].levels[j].bytes;
     assert.equal(actual.length,expected.length);
     if(j===0)assert.deepEqual(actual,expected);
     for(let k=0;k<actual.length;k++) {
       delta=max(delta,Math.abs(actual[k]-expected[k]));
       if(k%4===3)assert.equal(actual[k],255);
     }
     texels+=actual.length/4;
    }
   }
   assert(delta<=1);
   console.log(JSON.stringify({returnedTexels:texels,maxRGB8CodeDifference:delta,refusals:got.refusals,
    exactOpaqueBaseRGB:true,rendered:false}));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
function max(a,b){return Math.max(a,b);}
