import {withoutVerifiedStormCue} from './strict-cloud-storm-source.mjs';
import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url));
const src=join(native,'Sources','TailfinMetal');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=(p,revision=pin)=>execFileSync('git',['show',revision+':'+p],{encoding:'utf8'});
const file=p=>readFileSync(join(src,p+'.swift'),'utf8');
const sky=source('src/atmosphere/atmosphere-system.ts');
const rawSource=source('src/atmosphere/cloud-raymarch-shader.ts');
const resolveSource=source('src/atmosphere/cloud-resolve-shader.ts');
const raw=file('CloudRawMetal'),resolve=file('CloudTemporalMetal');
const marshaling=file('CloudGraphInputs'),observer=file('StrictRenderExposureObserver'),pipeline=file('CloudScenePipeline'),main=file('main');
const previous=source('native/Sources/TailfinMetal/main.swift','0472abc6a2db7d901064441fd4c285a1e05b9a45');
const section=(file,a,b)=>file.slice(file.indexOf(a),file.indexOf(b,file.indexOf(a)));
assert.match(sky,/const rawLocalInCloud = sampleCloudDensityCPU\(_camPos\.x, _camPos\.y, _camPos\.z, input\.elapsed\);/);
assert.match(sky,/u\.uLocalInCloud|uniforms\.uLocalInCloud\.value = localInCloudSmooth/);
assert.match(main,/if offlineRenderer == \.strictHDR,visible\.clouds,let phase=strictSolarPhase \{\s*strictCloudPreview=\{ \[self\] graph,density in/);
assert.match(main,/strictExposureObserver\.previewCloud\(graph:graph,command:ObjectIdentifier\(command\),\s*drawable:ObjectIdentifier\(drawable\.texture\),camera:StrictRenderCameraExposure\.Camera\(bridge\),\s*before:strictExposureBefore,after:phase,elapsed:elapsed,seconds:dt,density:density/);
assert.match(withoutVerifiedStormCue(pipeline,'reader'),/var rawResolve=c\s*if let strictCloudPreview,targets\.transform == \.nativeLinear,bloom==nil,\s*let graph=strictExposureGraph\(consume:false\),let density=strictCameraDensity\(for:graph\),\s*let witnessed=strictCloudPreview\(graph,density\) \{\s*rawResolve\.inCloud=witnessed\.rawResolveAmount\(for:graph,baseline:c\.inCloud\)\s*\}\s*let \(raw,resolve,_\)=CloudRenderGraph\.uniforms\(camera:camera,conditions:rawResolve/);
assert.equal((pipeline.match(/rawResolve\.inCloud\s*=/g)||[]).length,1);
assert.match(pipeline,/if consume \{strictCameraSerial=graph\.serial\}/);
assert.equal((pipeline.match(/strictExposure:strictExposureGraph\(\)/g)||[]).length,2);
assert.match(observer,/func previewCloud\(/);
assert.doesNotMatch(section(observer,'    func previewCloud(','    @discardableResult mutating func finish'),/\bmutating\b|\.finish\(|\.complete\(|\binvalidate\(/);
assert.match(observer,/current==graph,current.admitted,current.settings.enabled,\s*\(0\.\.\.1\)\.contains\(amount\) else \{return baseline\}/);
assert.match(observer,/guard check\.graph==graph,let value=check\.candidate\?\.cameraAmount/);
assert.match(marshaling,/nearSpecial:SIMD4\(Float\(c.inCloud\)/);
assert.match(marshaling,/atmosphere:SIMD4\(Float\(c.inCloud\)/);
for(const [a,b] of [
  ['    private func settleLiveCloudWeather(', '    private func liveCameraCloud('],
  ['        let rawCoverage=flybyCoverage ?? 0.51','            func encodeStrictBackdrop()->Bool {'],
  ['            encoder.setDepthStencilState(skyDepth)','                    boundCloud=shadow'],
  ['                if cloudBound,let basis=strictDryShadowBasis,let shadow=boundCloud {','        if let hdr,let hdrScenePSO,let hdrSkyPSO,let visualCloud,case .experimental(let ticket)=hdrPolicy.begin() {'],
  ['            let displayLocalCloud:Double?','            var strictSolarAttempt:'],
  ['                let strictExposureAttempt:', '                        if let stagedCameraCloud {']
]){
  assert(section(previous,a,b).length>0);
  assert.equal(section(withoutVerifiedSurveyProjection(main),a,b),section(previous,a,b));
}
const stockFilters=[
  rawSource.match(/ElseIf\(u\.uLocalInCloud\.greaterThan\(([\d.]+)\)\.and\(sceneDist\.greaterThan\(([\d.]+)\)\)/).slice(1).map(Number),
  raw.match(/else if\(localCloud>([\d.]+)f && scene>([\d.]+)\)/).slice(1).map(Number)
];
assert.deepEqual(...stockFilters);
const stockPairs=rawSource.match(/const fringeDists:[^=]+=\s*\[([\s\S]+?)\];/)[1];
const nativePairs=raw.match(/constexpr float2 taps\[\]=\{([^\n;]+)\};/)[1];
assert.deepEqual(stockPairs.match(/\d+\.?\d*/g).map(Number),nativePairs.match(/\d+\.?\d*/g).map(Number));
const w=x=>({x,mul:t=>w(x*(t.x??t)),add:t=>w(x+(t.x??t)),negate:()=>w(-x),oneMinus:()=>w(1-x),toConst:()=>w(x)});
const wrappedMin=(a,b)=>w(Math.min(a.x,b.x)),wrappedMax=(a,b)=>w(Math.max(a.x,b.x));
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x)),mix=(x,y,r)=>x+(y-x)*r;
const wrappedClamp=(x,a,b)=>w(clamp(x.x,a.x,b.x));
const wrappedMix=(a,b,f)=>w(mix(a.x,b.x,f.x));
const ogRaw=new Function('u','nearDet','dStep','float','exp',
 rawSource.match(/const nearExt = u\.uLocalInCloud[^;]+;\s*const nearT = [^;]+;/)[0]+'return nearT.x;');
const mslRaw=new Function('localCloud','d','taps','i','exp',
 'return '+raw.match(/tailfinNearAccumulate\(result,color,(exp\(-localCloud[^)]+\)),t\);/)[1].replaceAll(/(\d+\.?\d*)f\b/g,'$1')+';');
const ogTemporal=new Function('u','confidence','isFgDepthEdge','fgBypass','clamp','max','float','mix',
 [resolveSource.match(/const flashRelax = clamp\([\s\S]+?\);/)[0],
  resolveSource.match(/const imcLiveMotion = u\.uLocalInCloud[^;]+;/)[0],
  resolveSource.match(/const baseAlpha = mix\([\s\S]+?\.toConst\(\);/)[0],
  'return temporalAlpha.x;'].join('\n'));
const mslTemporal=new Function('u','motion','confidence','edge','fg','clamp','max','mix',
  [resolve.match(/const float flash=clamp\(max\(u\.windAndEffects[^;]+;/)[0],
   resolve.match(/const float base=mix\(confidence[^;]+;/)[0],
   resolve.match(/const float blend=base[^;]+;/)[0],'return blend;'].join('\n')
   .replaceAll('const float ','const ').replaceAll(/(\d+\.?\d*)f\b/g,'$1'));
const amounts=[0,0.013,0.049,0.05,0.051,0.31,0.96],taps=[{y:16},{y:32},{y:58}];
let rawRows=0,temporalRows=0,marginRows=0,maxRaw=0,maxTemporal=0;
for(const local of amounts)for(const scene of [3,6,6.01,120]) {
 const a=local>stockFilters[0][0]&&scene>stockFilters[0][1], b=local>stockFilters[1][0]&&scene>stockFilters[1][1];
 assert.equal(a,b);marginRows++;
}
for(const local of amounts)for(const r of [0,0.027,0.5,1])for(const [i,tap] of taps.entries()) {
 const a=ogRaw({uLocalInCloud:w(local)},{r:w(r)},tap.y,w,v=>w(Math.exp(v.x)));
 const b=mslRaw(local,{r},taps,i,Math.exp);
 maxRaw=Math.max(maxRaw,Math.abs(a-b));rawRows++;
}
for(const local of amounts)for(const motion of [0,.07,.48,1])for(const confidence of [0,.19,1])
for(const edge of [0,.25,1])for(const fg of [0,.62,1])for(const flash of [0,.14,1])for(const strobe of [0,.23,1]){
 const a=ogTemporal({uLocalInCloud:w(local),uLightningIntensity:w(flash),uStrobePulse:w(strobe),uMotionFactor:w(motion)},
  w(confidence),w(edge),w(fg),wrappedClamp,wrappedMax,w,wrappedMix);
 const b=mslTemporal({windAndEffects:{z:flash,w:strobe},atmosphere:{x:local}},motion,confidence,edge,fg,clamp,Math.max,mix);
 maxTemporal=Math.max(maxTemporal,Math.abs(a-b));temporalRows++;
}
assert.equal(stockFilters[0][0],.05);
assert(.013<=stockFilters[0][0]&&.31>stockFilters[0][0]);
assert(maxRaw===0&&maxTemporal<=1e-15);
console.log(JSON.stringify({rawRows,temporalRows,marginRows,maxRaw,maxTemporal,
  unmodifiedBodySensorAndDisplayPaths:true,proofOnly:true,rendered:false}));
