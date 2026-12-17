import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {join} from 'node:path';
import {withoutStrictRawDepth} from './strict-raw-depth-source.mjs';

const native=fileURLToPath(new URL('../',import.meta.url));
const metal='native/Sources/TailfinMetal/';
const pin='522c6550e0181cd64bef41434d4a724f6037a105', prior='3db832cde460df2e6c8c96e09ccef119168de31d';
const git=(ref,p)=>execFileSync('git',['show',ref+':'+p],{encoding:'utf8'});
const source=p=>readFileSync(join(native,'..',p),'utf8');
const old=n=>git(prior,metal+n+'.swift');
const read=n=>source(metal+n+'.swift');
const og=git(pin,'src/atmosphere/cloud-raymarch-shader.ts');
assert.match(og,/const uvCoord = screenUV.add\(u.uCloudSubpixel.mul\(u.uCloudInvResolution\)\).toConst\(\);\s*const depthVal = float\(sceneDepthNode.sample\(uvCoord\).r\).toConst\(\);\s*const isSky = isBackgroundDepth\(depthVal\).toConst\(\);\s*const hitViewPos = getViewPosition\(uvCoord, depthVal, u.uCamProjInv\).toConst\(\);/);
assert.match(git(pin,'src/app/create-flight.ts'),/const scenePass = pass\(scene, camera\);[\s\S]+?scenePass.getTextureNode\('depth'\)/);
assert.match(git(pin,'src/atmosphere/atmosphere-uniforms.ts'),/MAX_CLOUD_DIST = 115_000;/);
const scene=read('CloudScenePipeline'),graph=read('CloudRenderGraph'),main=read('main');
assert.equal(withoutStrictRawDepth(scene),old('CloudScenePipeline'));
const mainRequest='                                     strictRawSceneDepth:offlineRenderer == .strictHDR && strictSolarPhase != nil,\n';
assert.equal(main.replace(mainRequest,''),old('main'));
assert(main.includes(mainRequest));
const raw=read('CloudRawMetal');
const off=raw.replace(/\n    #ifdef TAILFIN_STRICT_RAW_SCENE_DEPTH\n[^]*?    #endif\n {28}\)/,
 ' )').replace(/    #ifdef TAILFIN_STRICT_RAW_SCENE_DEPTH\n[^]*?    #else\n([^]*?)    #endif\n/,'$1')
  .replace(/    #ifdef TAILFIN_STRICT_RAW_SCENE_DEPTH\n    const float span=bounds\.y-bounds\.x,slab=clamp\(bounds\.x\+span\*0\.36f,40\.0f,115000\.0f\)\*0\.001f;\n    #else\n(    const float span=bounds\.y-bounds\.x,slab=clamp\(bounds\.x\+span\*0\.36f,40000\.0f,115000\.0f\)\*0\.001f;\n)    #endif\n/,'$1');
assert.equal(off.replace(/\s+/g,''),old('CloudRawMetal').replace(/\s+/g,''));
for(const n of ['SceneDistanceMetal','CloudSceneTargets','CloudTemporalMetal','CloudCompositeMetal','CloudGraphInputs'])
 assert.equal(read(n),old(n));
assert.match(read('CloudSceneTargets'),/p.depthAttachment.texture=depth\s+p.depthAttachment.clearDepth=0\s+p.depthAttachment.loadAction = .clear\s+p.depthAttachment.storeAction = .store/);
assert.match(main,/0.08f,z\);\s*return \{position,world/);
assert.match(main,/let ds = MTLDepthStencilDescriptor\(\)\s+ds.depthCompareFunction = .greater\s+ds.isDepthWriteEnabled = true/);
assert.match(source('native/Sources/TailfinCore/NativeCloudCamera.swift'),/0,0,0,1\/near\),SIMD4\(0,0,-1,0\)/);
assert.match(scene,/let pass=buffer.pass\(clear:sky\)\s+try renderScene\(pass,light,lighting\)\s+if strictRawSceneDepth/);
assert.match(scene,/let sceneDepth=pass.depthAttachment,sceneDepth.texture === buffer.depth,\s+sceneDepth.loadAction == .clear,sceneDepth.storeAction == .store,sceneDepth.clearDepth==0/);
assert.match(scene,/storedRawDepth = .init\(owner:ObjectIdentifier\(command\),attachment:buffer.depth\)/);
assert.match(graph,/stored.owner==ObjectIdentifier\(command\),\s+stored.attachment.device === gpu,stored.attachment.pixelFormat == .depth32Float/);
assert.match(graph,/rawProgram=strictRawState;storedDepth=stored.attachment\s+\} else \{rawProgram=rawState;storedDepth=nil\}/);
assert.match(raw,/storedSceneDepth.sample\(nearestClamp,uv,level\(0.0f\)\),\s+uv,u.inverseProjection/);
assert.match(raw,/constexpr sampler nearestClamp\(coord::normalized,address::clamp_to_edge,filter::nearest\)/);

// The stock reference reprojects a finite forward-Z WebGPU depth via the
// pinned Three r187 homogeneous inverse, using a top-left jittered UV even
// though the depth code comes from a nearby discrete full-size texel.
// Run native shader text's branches, not a separately written candidate.
const shader=read('StrictRawSceneDepth').match(/float tailfinStrictRawSceneDepth\([^)]*\) \{([\s\S]*?)\n    \}/)[1];
const nativeDepth=new Function('baseline','reversedDepth','uv','project','length','isfinite',
 shader.replace(/(\d+)\.f\b/g,'$1').replaceAll('const float4 ','const ').replaceAll('const float ','const ')
       .replace('inverseProjection*float4(','project(').replace('homogeneous.xyz/homogeneous.w','homogeneous.xyz.map(x=>x/homogeneous.w)'));
const simulate=(baseline,d,uv,project)=>nativeDepth(baseline,d,uv,project,v=>Math.hypot(...v),Number.isFinite);
const taps=[[1,-3],[-1,3],[5,1],[-3,-5],[-5,5],[-7,-1],[3,7],[7,-7]];
const jitterSource=source('native/Sources/TailfinCore/CloudSampling.swift').split('public static let subpixel:')[1].split('].map { $0/16 }')[0];
assert.deepEqual([...jitterSource.matchAll(/SIMD2\((-?\d+),(-?\d+)\)/g)].map(m=>m.slice(1).map(Number)),taps);
const near=.08,far=280000;
const nearest=(u,n)=>Math.min(n-1,Math.max(0,Math.floor(u*n)));
const sizeCases=[[2000,1300,1280,832,32],[2000,1300,1280,832,65],[1391,907,720,470,65],[137,91,101,67,65]];
const maxBySize=[];let rows=0,edgeRows=0,changed=0,max=0;
for(const [w,h,rw,rh,fov] of sizeCases){
 const Y=1/Math.tan(fov*Math.PI/360),X=Y*h/w;
 const browserC=-far/(far-near),browserD=-far*near/(far-near);
 const nativeInverse=(x,y,z,w)=>({xyz:[x/X,y/Y,-w],w:z/near});
 const rawBaseline=(z,u,v)=>z*Math.hypot(1,(2*u-1)/X,(1-2*v)/Y);
 const indexes=(n,s)=>[...new Set([0,n-1,...Array.from({length:s},(_,i)=>Math.floor(i*n/s))])].sort((a,b)=>a-b);
 let maxOld=0;
 for(const i of indexes(rw,53))for(const j of indexes(rh,39))for(const [jx,jy] of taps) {
  const uv={x:(i+.5+jx/16)/rw,y:(j+.5+jy/16)/rh};
  assert(uv.x>0&&uv.x<1&&uv.y>0&&uv.y<1);
  const x=nearest(uv.x,w),y=nearest(uv.y,h);
  // Nonuniform depths distinguish which texel is selected, including edges.
  const z=[.085,2.56,5.79,50,620,3000,10000,30000][(x+3*y)%8];
  const hardwareReverse=near/z,hardwareForward=((-browserC)*z+browserD)/z;
  const browserInverseW=(hardwareForward+browserC)/browserD;
  const expected=Math.hypot((2*uv.x-1)/X,(1-2*uv.y)/Y,-1)/browserInverseW;
  const baseline=rawBaseline(z,(x+.5)/w,(y+.5)/h);
  const output=simulate(baseline,hardwareReverse,uv,nativeInverse);
  max=Math.max(max,Math.abs(output-expected));
  // Inverting a finite forward depth near 1 loses Z-proportional precision even in Double.
  const forwardRoundoff=8*Number.EPSILON*z/near;
  assert(Math.abs(output-expected)<=Math.max(5e-9,expected*forwardRoundoff),JSON.stringify({output,expected,uv,z}));
  maxOld=Math.max(maxOld,Math.abs(output-baseline));rows++;
  if(Math.abs(output-baseline)>.001)changed++;
  if(i===0||j===0||i===rw-1||j===rh-1)edgeRows++;
 }
 maxBySize.push(maxOld);
}
assert(changed>5000&&edgeRows>1200&&maxBySize.every(x=>x>1));
assert.equal(nearest(-.3,1280),0);assert.equal(nearest(1.3,1280),1279);
const uv={x:.6,y:.4};
const invalid=[
 [115000,.003,1200],[115001,.003,1200],[0,.003,1200],[-1,.003,1200],[Infinity,.003,1200],
 [115000,0,1200],[103,0,1200],[103,-.01,1200],[103,1.003,1200],[103,NaN,1200],[103,Infinity,1200],
 [103,.003,115000],[103,.003,130000],[103,.003,Infinity],[103,.003,NaN],[103,.003,0]
];
for(const [b,d,z] of invalid) assert(Object.is(simulate(b,d,uv,()=>({xyz:[0,0,-1],w:1/z})),b));
console.log(JSON.stringify({pinnedJitterRows:rows,edgeRows,refusalRows:invalid.length,changed,maxSourceDeltaMetres:max,largestOldDistancesMetres:maxBySize,rendered:false}));
