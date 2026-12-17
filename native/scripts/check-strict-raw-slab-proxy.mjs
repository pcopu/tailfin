import {beforeVerifiedStrictCockpitWisps} from './strict-cockpit-wisps-source.mjs';
import {beforeVerifiedStormWords} from './strict-cloud-storm-words-source.mjs';
import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import {withoutVerifiedStrictDrawableResize} from './strict-drawable-history-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';

const baseline='468fe671aec4a35f64169c53136adf4599ff2aa3';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const metal='native/Sources/TailfinMetal/';
const git=(r,path)=>execFileSync('git',['show',r+':'+path]);
const original=(path,sha)=>{
 const bytes=git(pin,path);
 assert.equal(createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex'),sha);
 return bytes.toString();
};
const ray=original('src/atmosphere/cloud-raymarch-shader.ts','4fb582dbdca2cf028577c9a3cc5bc4b2bb74c692');
const resolve=original('src/atmosphere/cloud-resolve-shader.ts','952dec9339251ecf2342f363d9ec0c76ef6f3777');
const uniform=original('src/atmosphere/atmosphere-uniforms.ts','133836fd4e0b3b8feb139e49aab2717e056f912e');
const weather=original('src/config/weather.presets.ts','1ac6d51e6f5cebe9cb9f73a4da3c1d5c105d1832');
const match=ray.match(/const slabHitKm = clamp\(tStart\.add\(marchSpan\.mul\(([\d.]+)\)\), float\(([\d.]+)\), float\(MAX_CLOUD_DIST\)\)\s*\.mul\(([\d.]+)\)/);
assert(match);
const [,ogFraction,ogMin,ogKM]=match.map(Number);
const cap=Number(uniform.match(/MAX_CLOUD_DIST = ([\d_]+);/)[1].replaceAll('_',''));
assert.equal(cap,115000);
assert.match(ray,/const hitDist = length\(hitViewPos\).*[\s\S]*const tStart = min\(layer\.x, sceneDist\).*[\s\S]*const tEnd = min\(layer\.y, sceneDist\).*[\s\S]*const marchSpan = tEnd\.sub\(tStart\)/);
assert.match(ray,/const front = mix\(min\(sceneDist, float\(51_000\)\), hitDistKm\.mul\(1000\), finalT\.oneMinus\(\)\);\s*const airEnd = min\(airExit, min\(sceneDist, min\(front, float\(51_000\)\)\)\)/);
assert.match(resolve,/const hitDistM = hitKmAccum\s*\.div\(max\(hitKmWeight, float\(0\.0001\)\)\)\s*\.mul\(1000\)/);
assert.match(resolve,/u\.uCameraPos\s*\.add\(rdWorld\.mul\(hitDistM\)\)/);

const rawPath=metal+'CloudRawMetal.swift',oldRaw=git(baseline,rawPath).toString(),raw=readFileSync(rawPath,'utf8');
const arm=/    #ifdef TAILFIN_STRICT_RAW_SCENE_DEPTH\n(    const float span=[^\n]+,slab=[^\n]+;\n)    #else\n(    const float span=[^\n]+,slab=[^\n]+;\n)    #endif\n/g;
const arms=[...raw.matchAll(arm)];
assert.equal(arms.length,1);
const [,strictLine,legacyLine]=arms[0];
assert.equal(beforeVerifiedStormWords(raw,'CloudRawMetal').replace(arm,'$2'),oldRaw); // All ordinary/capture/fallback Metal bytes unchanged.
assert.equal(strictLine.replace(',40.0f,',',40000.0f,'),legacyLine);
assert.equal(legacyLine.match(/40000\.0f/g)?.length,1);
assert.match(raw,/const float front=mix\(min\(scene,51000\.0f\),hit\*1000,alpha\);\s*const float airEnd=min\(airExit,min\(scene,min\(front,51000\.0f\)\)\)/);
assert.match(raw,/meta\.write\(float4\(hit,log2\(scene\+1\)/);
for(const f of ['CloudRenderGraph','CloudScenePipeline','SceneDistanceMetal','StrictRawSceneDepth',
 'CloudTemporalMetal','CloudCompositeMetal','CloudSceneTargets','CloudGraphInputs','main']) {
 const path=metal+f+'.swift';
 const current=readFileSync(path),previous=git(baseline,path);
 if(f==='CloudScenePipeline')assert.equal(withoutVerifiedSurveyProjection(current.toString(),'reader'),previous.toString());
 else if(f==='CloudRenderGraph')assert.equal(beforeVerifiedStrictCockpitWisps(current.toString(),f),previous.toString());
 else if(f==='CloudGraphInputs')assert.equal(beforeVerifiedStormWords(current.toString(),f),previous.toString());
 else if(f!=='main')assert.deepEqual(current,previous);
 else {
  const text=withoutVerifiedSurveyProjection(current.toString()),old=previous.toString();
  assert(withoutVerifiedStrictDrawableResize(text)===old,'Unexpected bytes outside the verified resize changes');
  if(text!==old){
   for(const [from,to] of [
    ['strictDrawableCloudHistory.finish(strictResize,completed:ok)','strictDrawableCloudHistory.finish(strictResize,completed:true)'],
    ['strictDrawableCloudHistory.seed(strictRaster)','strictDrawableCloudHistory.seed(nil)'],
    ['if hdrPolicy.inFlight {hdr?.resetHistory()}','if !hdrPolicy.inFlight {hdr?.resetHistory()}'],
   ]) {
    assert(text.includes(from));
    assert.throws(()=>withoutVerifiedStrictDrawableResize(text.replace(from,to)),/Unexpected resize source/);
   }
   for(const [from,to] of [
    ['    private var elapsed = 0.0','    private var elapsed = 1.0'],
    ['strictRawSceneDepth:offlineRenderer == .strictHDR','strictRawSceneDepth:offlineRenderer == .legacy']
   ]) {
    assert(text.includes(from));
    assert.throws(()=>withoutVerifiedStrictDrawableResize(text.replace(from,to)),/Unexpected bytes outside/);
   }
   const anchor='    private var invalidateLayerHistory=false\n';
   assert(text.includes(anchor));
   assert.throws(()=>withoutVerifiedStrictDrawableResize(text.replace(anchor,anchor.repeat(2))),/Resize source anchors changed/);
   console.log(JSON.stringify({verifiedResizeSections:6,mutatedResizeAndUnrelatedBytesRefused:6}));
  }
 }
}
const scene=readFileSync(metal+'CloudScenePipeline.swift','utf8'),graph=readFileSync(metal+'CloudRenderGraph.swift','utf8');
const host=readFileSync(metal+'main.swift','utf8'),temporal=readFileSync(metal+'CloudTemporalMetal.swift','utf8');
assert.match(host,/strictRawSceneDepth:offlineRenderer == \.strictHDR && strictSolarPhase != nil/);
assert.match(scene,/strictRawSceneDepth,strictCameraSource != nil,env.enabled,\s*targets.transform == \.nativeLinear,bloom==nil,\s*StrictSurveyProjection\.admitsStoredDepth\(near:camera.near,selection:strictSurveyProjection\)/);
const projection=readFileSync(metal+'StrictSurveyProjection.swift','utf8');
assert.match(projection,/var near:Double \{source \? 55:0\.08\}/);
assert.match(projection,/func admitsStoredDepth\(near:Double,selection:Selection\)->Bool \{\s*near==selection\.near\s*\}/);
for(const [text,kind,from,to] of [
 [host,'host','TAILFIN_VIEW_NEAR(p.eye,0.08f)','TAILFIN_VIEW_NEAR(p.eye,1.0f)'],
 [host,'host','    private var elapsed = 0.0','    private var elapsed = 1.0'],
 [host,'host','survey:camera.mode == .survey','survey:camera.mode == .formation'],
 [scene,'reader','selection:strictSurveyProjection','selection:.init(source:false)'],
 [scene,'reader','targets.transform == .originalBrowser','targets.transform == .nativeLinear']
]){
 assert(text.includes(from));
 assert.throws(()=>withoutVerifiedSurveyProjection(text.replace(from,to),kind),/Unexpected Survey|Unexpected bytes outside/);
}
console.log(JSON.stringify({surveyHunkAndOutsideMutationsRefused:5}));
assert.match(scene,/sceneDepth.texture === buffer.depth,\s*sceneDepth.loadAction == \.clear,sceneDepth.storeAction == \.store,sceneDepth.clearDepth==0,\s*sceneDepth.level==0,sceneDepth.slice==0/);
assert.match(scene,/storedRawDepth = \.init\(owner:ObjectIdentifier\(command\),attachment:buffer.depth\)/);
assert.match(graph,/stored.owner==ObjectIdentifier\(command\),\s*stored.attachment.device === gpu,stored.attachment.pixelFormat == \.depth32Float,\s*stored.attachment.textureType == \.type2D,stored.attachment.sampleCount==1,\s*stored.attachment.usage.contains\(\.shaderRead\),stored.attachment.width==inputs.distance.width,\s*stored.attachment.height==inputs.distance.height\s*\{\s*rawProgram=strictRawState;storedDepth=stored.attachment\s*\} else \{rawProgram=rawState;storedDepth=nil\}/);
assert.match(temporal,/const float metres=hit\/max\(hitWeight,0.0001f\)\*1000;\s*const float3 parcel=u.position.xyz\+ray\*metres\+/);

const F=Math.fround,clamp=(x,a,b)=>Math.min(b,Math.max(a,x));
const smooth=(a,b,x)=>{const t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)};
const mix=(a,b,t)=>a*(1-t)+b*t;
function executeLiteral(line) {
 const m=line.match(/span=bounds\.y-bounds\.x,slab=clamp\(bounds\.x\+span\*([\d.]+)f,([\d.]+)f,([\d.]+)f\)\*([\d.]+)f/);
 assert(m);
 const [fraction,floor,ceiling,km]=m.slice(1).map(v=>F(Number(v)));
 // Both separately rounded and fused multiply-add can appear on Metal.
 return ([start,end],fused=false)=>{
  const a=F(start),b=F(end),span=F(b-a);
  const value=fused?F(a+span*fraction):F(a+F(span*fraction));
  return F(clamp(value,floor,ceiling)*km);
 };
}
const strict=executeLiteral(strictLine),legacy=executeLiteral(legacyLine);
const source=([start,end])=>clamp(start+(end-start)*ogFraction,ogMin,cap)*ogKM;
const toleranceKm=2e-5;
const boundary=[
 [[39.999,39.999],.04,40],[[40,40],.04,40],[[40.001,40.001],.040001,40],
 [[39999.999,39999.999],39.999999,40],[[40000,40000],40,40],
 [[40000.001,40000.001],40.000001,40.000001],[[0,0],.04,40],
 [[600,0],.384,40],[[-5,0],.04,40],[[116000,117000],115,115],
 [[0,115000],41.4,41.4]
];
for(const [bounds,expected,old] of boundary){
 assert(Math.abs(source(bounds)-expected)<1e-10);
 assert(Math.abs(strict(bounds)-expected)<toleranceKm);
 assert(Math.abs(legacy(bounds)-old)<toleranceKm);
}

const golden=weather.match(/'golden-cumulus': \{\s*cloudBase: (\d+),\s*cloudTop: (\d+)/);
assert(golden);
const bottom=Number(golden[1])-360,top=Number(golden[2])+160,R=6371000;
const bounds=(height,dy,scene)=>{
 const a=(1-dy*dy)/(2*R),d=level=>dy*dy+4*a*(level-height);
 const hi=Math.sqrt(Math.max(0,d(top))),lo=Math.sqrt(Math.max(0,d(bottom))),eps=1e-9;
 const start=height>top?2*(height-top)/Math.max(eps,hi-dy):
  height<bottom?2*(bottom-height)/Math.max(eps,lo+dy):3.6;
 const end=dy<0&&height>=bottom&&d(bottom)>0?2*(height-bottom)/Math.max(eps,lo-dy):
  dy<0?(hi-dy)/Math.max(eps,2*a):2*(top-height)/Math.max(eps,hi+dy);
 return [Math.min(start,cap,scene),d(top)>0&&(height<=top||dy<0)?Math.min(end,cap,scene):0];
};
function consumers(km,pair,scene,altitude,dy,opacity,acceptedHit){
 const trusted=opacity>0,weighted=trusted?mix(km,clamp(acceptedHit,6,cap)*.001,smooth(.06,.45,opacity)):km;
 const start=altitude>top?pair[0]:0,exit=dy>0?pair[1]:cap;
 const end=Math.min(exit,scene,51000,mix(Math.min(scene,51000),weighted*1000,opacity));
 return {metres:weighted*1000,airEnd:end,shaft:end>start+240};
}
let rows=0,changed=0,dense=0,transparent=0,refusals=0,maxProxy=0,maxShaft=0,maxNumeric=0;
for(const altitude of [100,1800,3000,6000,8400,10000,11500])
for(let rayIndex=0;rayIndex<=120;rayIndex++)
for(const scene of [100,2800,8500,24000,115000]){
 const dy=(rayIndex-60)/60,pair=bounds(altitude,dy,scene),span=pair[1]-pair[0];
 const actual=strict(pair),actualFused=strict(pair,true),reference=source(pair),before=legacy(pair);
 maxNumeric=Math.max(maxNumeric,Math.abs(reference-actual),Math.abs(reference-actualFused));
 assert(Math.abs(reference-actual)<toleranceKm&&Math.abs(reference-actualFused)<toleranceKm);
 if(span<=4){
   const a=consumers(actual,pair,scene,altitude,dy,0,0),b=consumers(before,pair,scene,altitude,dy,0,0);
   assert.equal(a.airEnd,b.airEnd);assert.equal(a.shaft,b.shaft);
   refusals++;continue;
 }
 for(const opacity of [0,.04,.075,.10,.20,.44,.45,.5,.8,1]) {
   const hit=pair[0]+span*.52;
   const a=consumers(actual,pair,scene,altitude,dy,opacity,hit),b=consumers(before,pair,scene,altitude,dy,opacity,hit);
   if(Math.abs(a.metres-b.metres)>1e-8)changed++;
   if(opacity===0){assert.equal(a.airEnd,b.airEnd);assert.equal(a.shaft,b.shaft);transparent++;}
   if(opacity>=.45){assert.deepEqual(a,b);dense++;}
   maxProxy=Math.max(maxProxy,Math.abs(a.metres-b.metres));maxShaft=Math.max(maxShaft,Math.abs(a.airEnd-b.airEnd));
   rows++;
 }
}
assert.equal(rows,25540);
assert.equal(dense,10216);
assert.equal(transparent,2554);
assert.equal(refusals,1681);
assert(changed>15000&&maxProxy>39000&&maxShaft>5500);
const example=[6000,-.56,12000,.10,4100],pair=bounds(...example.slice(0,3));
const [height,direction,dist,opacity,hit]=example;
const values=[strict(pair),legacy(pair)].map(km=>consumers(km,pair,dist,height,direction,opacity,hit));
console.log(JSON.stringify({pinnedMinimumMetres:ogMin,legacyMinimumMetres:40000,boundaryRows:boundary.length,
 validMarchRows:rows,changedHit:changed,denseUnchanged:dense,transparentShaftUnchanged:transparent,
 noSlabOrClippedUnchangedShaft:refusals,maxProxyMetres:maxProxy,maxShaftEndpointMetres:maxShaft,
 maxFloat32DeltaMetres:maxNumeric*1000,stockGoldenSyntheticExample:{conditions:example,new:values[0],old:values[1]},
 unchangedDepthAndScheduling:true,rendered:false}));
