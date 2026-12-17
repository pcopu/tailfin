import {withoutVerifiedSurveyProjection,withoutVerifiedTurretReader} from './strict-survey-projection-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {stripTypeScriptTypes} from 'node:module';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url)),src=join(native,'Sources','TailfinMetal');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=path=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const atmosphere=read('src/atmosphere/atmosphere-system.ts'),scene=read('src/app/scene-director.ts');
const rig=read('src/atmosphere/atmosphere-rig.ts');
const filter=atmosphere.slice(atmosphere.indexOf('    if (cloudsActive) {\n      const rawLocalInCloud'),
                              atmosphere.indexOf('    uniforms.uLocalInCloud.value = localInCloudSmooth;'));
const time=atmosphere.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)[0];
const step=new Function('localInCloudSmooth','sampleCloudDensityCPU','cloudsActive','input',time+
  'const _camPos={x:0,y:input.eye,z:0};'+filter+'return localInCloudSmooth;');
const smoothstep=(v,lo,hi)=>{const t=Math.min(1,Math.max(0,(v-lo)/(hi-lo)));return t*t*(3-2*t);};
const tone=rig.match(/renderer\.toneMappingExposure =\s*([^;]+);/)[1];
const transfer=new Function('interior','localInCloud','input','uniforms','THREE',
  'const ceilingCompensation=uniforms.uSkyCover.value*THREE.MathUtils.smoothstep(input.sunElevation,-5,11);return '+tone);
const settle=scene.slice(scene.indexOf('  const settleWeather ='),scene.indexOf('  const setWeather ='));
assert.match(settle,/i < 6/);assert.match(settle,/dt: 0\.45,/);
assert.match(settle,/camera,[\s\S]+?stepSimulation\(0, state.lastElapsed\)/);
assert.match(atmosphere,/localInCloudSmooth = isImcStorm \? 0\.96 : 0\.0/);
assert.match(atmosphere,/localInCloudSmooth = 0;\s*resetTemporalHistory\(\);/);

const witness=readFileSync(join(src,'StrictRenderCameraExposure.swift'),'utf8');
const phase=readFileSync(join(src,'StrictRenderCloudPhase.swift'),'utf8');
assert.match(witness,/for sample in settle.samples \{measure\(last.frame.camera,phase:sample/);
assert.match(witness,/for sample in samples \{measure\(nil,phase:sample/);
assert.match(witness,/after==frame.after/);
assert.match(witness,/candidate.frame.after==phase,candidate.frame.camera==camera/);
assert.match(phase,/func cameraPhase\(chart:Chart\?,origin:SIMD2<Double>\)->CameraPhase\? \{\s*guard let active=committed,!held/);
assert(!/aircraftMoisture|flight\.step|rainLocalCloud|weatherTravel|windshield/.test(witness));
const main=readFileSync(join(src,'main.swift'),'utf8');assert(/strictDryInput:strictDry,retainStrictCameraExposure:offlineRenderer == \.strictHDR/.test(main));
assert.equal((main.match(/retainStrictCameraSource:/g)||[]).length,1);
assert(/strictExposureObserver\.stage\(graph:graph,command:ObjectIdentifier\(command\)/.test(main));
assert(/strictExposureObserver\.finish\(attempt,command:completedCommand,drawable:image,phase:phase,gpuCompleted:ok\)/.test(main));
assert(!main.includes('strictExposureObserver.available'));
const graph=readFileSync(join(src,'CloudScenePipeline.swift'),'utf8');
const proof=readFileSync(join(src,'StrictRenderExposureProof.swift'),'utf8');
const columnSource=readFileSync(join(src,'StrictRenderCloudColumn.swift'),'utf8');
const oldCurrent=execFileSync('git',['show','3134bc037af7a36e7a1f41925b2486bfb524e039:native/Sources/TailfinMetal/CloudScenePipeline.swift'],{encoding:'utf8'});
assert.equal(withoutVerifiedTurretReader(graph),oldCurrent);
let rejectedSnapshots=0;
for (const [old,newer] of [
 ['phase.certifiedTop.map','phase.certifiedTop.flatMap'],
 ['columnTop=top','columnTop=nil'],
 ['bloom==nil,\n                      let top','bloom != nil,\n                      let top'],
 ['var rawResolve=c','var rawResolve=conditions'],
 ['columnTop:columnTop)','columnTop:nil)'],
 ['drawable.device === base.device','drawable.device !== base.device'],
]) {
 assert(graph.includes(old),old);
 assert.throws(()=>withoutVerifiedSurveyProjection(graph.replace(old,newer),'reader'));
 rejectedSnapshots++;
}
assert.match(proof,/graph.settings==frame.settings,graph.elapsed==frame.elapsed,graph.columnTop==frame.columnTop/);
assert.match(witness,/frame.after.knownTop\(for:weather\)==top,\s*frame.before.replayTops\(settings.columnCue,seconds:frame.seconds,wind:settings.wind,count:1\)==\[top\]/);
assert.match(witness,/let tops=source.replayTops\(settled.columnCue,seconds:period,wind:settled.wind,count:count\),\s*let lastTop=tops.last,frame.before.knownTop\(for:weather\)==lastTop/);
assert.match(witness,/case \.geographic:\s*guard frame.columnTop==nil else \{return nil\}/);
assert.match(witness,/if let top=candidate.frame.columnTop,phase\?\.knownTop\(for:candidate.frame.settings.weather\) != top \{return false\}/);
assert.match(graph,/let column=phase\.certifiedTop\.map \{settings\.weather\.style\.withCloudTop\(\$0\)\}\s*let style=column \?\? settings\.weather\.style/);
assert.match(graph,/guard targets.transform == \.nativeLinear,bloom==nil,\s*let top=StrictRenderCloudColumn\.encodedGoldenTop\(c.style\)/);
assert.match(graph,/styleOverride:column\)\s*return source.field.flightDensity[\s\S]*?style:style,coverage:env.coverage/);
assert.match(columnSource,/\(p.cloudTop\.\.\.p.cloudTop\+3000\).contains\(s.cloudTop\)/);
for(const [kind,path,text,mutations] of [
 ['phase','StrictRenderCloudPhase.swift',phase,[['count<=6','count<=5'],['guard !held(chart:chart,origin:origin) else {return .hold}','guard held(chart:chart,origin:origin) else {return .hold}']]],
 ['observer','StrictRenderExposureObserver.swift',readFileSync(join(src,'StrictRenderExposureObserver.swift'),'utf8'),
  [['columnTop:graph.columnTop','columnTop:nil'],['guard attempt.revision==revision','guard attempt.revision != revision']]],
]){
 const prior=execFileSync('git',['show','3134bc037af7a36e7a1f41925b2486bfb524e039:native/Sources/TailfinMetal/'+path],{encoding:'utf8'});
 assert.equal(withoutVerifiedTurretReader(text,kind),prior);
 for(const [from,to] of mutations){
  assert(text.includes(from));assert.throws(()=>assert.equal(withoutVerifiedTurretReader(text.replace(from,to),kind),prior));rejectedSnapshots++;
 }
}

const turretTest=readFileSync(join(native,'scripts','check-cloud-turrets.mjs'),'utf8');
const sourceEnd=turretTest.indexOf('const rows=[];');assert(sourceEnd>0);
const {factory}=await import('data:text/javascript;base64,'+Buffer.from(turretTest.slice(0,sourceEnd)+'\nexport {factory};').toString('base64'));

assert(graph.includes('retainStrictCameraSource:Bool=false'));
assert(graph.includes('guard let source=strictCameraSource,let view=StrictRenderCameraExposure.Camera(camera)'));
assert.equal((graph.match(/strictExposure:strictExposureGraph\(\)/g)||[]).length,2);
assert(proof.includes('graph.settings==frame.settings,graph.elapsed==frame.elapsed'));
assert(proof.includes('observed==graph,graph.command==command,graph.drawable==drawable,graph.textures==textures'));
assert(proof.includes('previous==last'));
const oldGraph=execFileSync('git',['show','0f1e2a1d322dd3948855315e65d6da0592ca5ed1:native/Sources/TailfinMetal/CloudScenePipeline.swift'],{encoding:'utf8'});
const oldUploads=oldGraph.match(/    +self.base=try volume[\s\S]+?CloudSampling.rankRGBA\(\)\)/)[0].trim();
const defaultUploads=graph.slice(graph.indexOf('        } else {\n            self.base=try volume'),
    graph.indexOf('    /// Only this graph')).match(/    +self.base=try volume[\s\S]+?CloudSampling.rankRGBA\(\)\)/)[0].trim();
assert.equal(defaultUploads.replaceAll('\n    ','\n'),oldUploads);
let manual=0;
for(let i=0;i<360;i++){
  const start=(i%13)/13,raw=(i%31)/31,seconds=[0,1/60,0.09,0.1,0.45,0.9][i%6];
  const got=step(start,()=>raw,true,{dt:seconds,eye:4200,elapsed:0});
  const expected=start+(raw-start)*(1-Math.exp(-Math.min(0.1,seconds)*5.8));
  assert.equal(got,expected);
  assert.equal(step(start,()=>{throw Error('Clear shortcut called sampler');},false,{dt:seconds,eye:4200,elapsed:0}),0);
  manual++;
}
const imcReset=Array.from({length:6}).reduce((old)=>step(old,()=>0.96,true,{dt:0.45,eye:0,elapsed:0}),0);
assert(Math.abs(imcReset-0.9304248854085589)<1e-12);
console.log(JSON.stringify({pinnedSteps:manual,clearResets:manual,imcReset,previousEyeSettleOrdering:true,windAndCameraBinding:true,rejectedSnapshots,rendered:false}));
if(process.argv.includes('--density')){
  // Existing compiled bytes are procedural noise only. This is source CPU
  // density/raymarch eligibility, never an image or a GPU comparison.
  const raw=Buffer.from(read('src/atmosphere/atmosphere-uniforms.ts'));
  assert.equal(createHash('sha1').update('blob '+raw.length+'\0').update(raw).digest('hex'),
    '133836fd4e0b3b8feb139e49aab2717e056f912e');
  const source=raw.toString();
  const c=source.slice(source.indexOf('export const WEATHER_WORLD_SPAN'),source.indexOf('export interface AtmosphereUniforms')).replaceAll('export ','');
  const code=source.slice(source.indexOf('function samplePeriodicRgba'),source.indexOf('export type SkyRadianceEvalFn')).replaceAll('export ','');
  const clamp=(x,a,b)=>Math.min(b,Math.max(a,x));
  const density=new Function('THREE',c+';const WEATHER_TEX_SIZE=256;'+stripTypeScriptTypes(code)+';return sampleCloudDensityOnCpu;')
    ({MathUtils:{clamp,lerp:(a,b,t)=>a+(b-a)*t,smoothstep}});
  const replay=process.env.TAILFIN_REPLAY??join(native,'.build','debug','TailfinReplay');
  const pixels=execFileSync(replay,['--cloud-texture-bytes'],{maxBuffer:10*1024*1024});
  const b=96**3*4,w=256**2*4,m=64**3*4;
  assert.equal(pixels.length,b+w+m);
  const base=pixels.subarray(0,b),weather=pixels.subarray(b,b+w),detail=pixels.subarray(b+w);
  const rawRay=read('src/atmosphere/cloud-raymarch-shader.ts');
  const threshold=Number(rawRay.match(/ElseIf\(u\.uLocalInCloud\.greaterThan\(([\d.]+)\)/)[1]);
  assert.equal(threshold,0.05);
  function field(top,cover){
    const u={uWindOffset:{x:12/64000,y:-8.4/64000},uHeroClearPos:{x:0,y:0},uCloudsEnabled:1,uCloudBase:2800,uCloudTop:top,
      uStormDarkening:0,uOvercastMix:.02,uImcCoreStrength:0,uCloudCoverage:clamp(cover*.92+.24,.06,.98),
      uHeroClearance:.62*(1-smoothstep(cover,.62,.89))};
    for(const k of Object.keys(u))u[k]={value:u[k]};
    u.noise3DTexture={image:{data:base,width:96}};u.detail3DTexture={image:{data:detail,width:64}};
    return (x,y,z)=>density(u,{bytes:weather},x,y,z);
  }
  const lifted=Array.from({length:48},()=>['golden-cumulus',0.95,0.45]);
  const records=[];
  for(const [sequence,coverage,expected] of [[lifted.slice(0,6),.95,452],
    [[...lifted,...Array.from({length:4},()=>['golden-cumulus',0.72,0.45])],.72,3]]){
    const top=factory(sequence).at(-1)[1],current=field(top,coverage),fixed=field(8400,coverage);
    let rows=0,crossings=0,peak=0;
    for(let x=-11000;x<=11000;x+=1250)for(let z=-11000;z<=11000;z+=1250)for(let y=8500;y<=10600;y+=70){
      const a=current(x,y,z),b=fixed(x,y,z);rows++;peak=Math.max(peak,Math.abs(a-b));
      if((a>threshold)!==(b>threshold))crossings++;
    }
    assert.equal(rows,10044);assert.equal(crossings,expected);assert(peak>.75);
    records.push({coverage,top,rows,crossings,maxDensityChange:peak});
  }
  console.log(JSON.stringify({pinnedCPU:true,proceduralTexturesOnly:true,localNearThreshold:threshold,records,rendered:false}));
}
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-exposure-')));
  try{
    const exe=join(tmp,'fixture');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),join(src,'StrictRenderCameraExposure.swift'),join(src,'StrictRenderExposureProof.swift'),join(src,'StrictRenderExposureObserver.swift'),
      join(native,'scripts','strict-camera-exposure-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:45000});
    const {rows,negatives,bindingRefusals,observerRefusals,observerCompletions,observerBytes,attemptBytes,cloudPreviews,cloudPreviewRefusals,cloudBindingFallbacks,column,rendered}=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:45000}));
    assert.deepEqual([rows.length,negatives,bindingRefusals,observerRefusals,observerCompletions,rendered],
                     [5,29,84,35,5,false]);
    assert(observerBytes>0&&observerBytes<4096&&attemptBytes>0&&attemptBytes<4096);
    assert.deepEqual([cloudPreviews,cloudPreviewRefusals,cloudBindingFallbacks],[4,41,32]);
    assert.deepEqual(rows.map(r=>r.settleSamples),[0,6,0,6,6]);
    assert.deepEqual(rows[1].sampleEyeY,[4200,4200,4200,4200,4200,4200,9650]);
    assert.deepEqual(rows[2].sampleEyeY,[4200]);
    let expected=0,prior='sky-clear',maxAmount=0,maxExposure=0;
    for(const [i,r] of rows.entries()){
      if(i>=3) expected=0;
      if(r.settings!==prior){prior=r.settings;expected=r.settings==='imc-storm'?0.96:0;}
      for(let k=0;k<r.settleSamples;k++){
        expected=step(expected,()=>r.settings==='imc-storm'?0.96:r.measured[k],true,{dt:0.45,eye:r.oldEye,elapsed:r.elapsed});
      }
      expected=step(expected,()=>r.settings==='imc-storm'?0.96:r.measured.at(-1),r.settings!=='sky-clear',
                    {dt:r.seconds,eye:r.newEye,elapsed:r.elapsed});
      const [top,overcast]=r.settings==='imc-storm'?[18500,.98]:r.settings==='overcast-rain'?[7150,.88]:[6800,0];
      const sky=overcast*(1-.95*smoothstep(r.newEye,top-1800,top+300));
      const expectedExposure=transfer(r.cockpit,expected,{sunElevation:r.sun},{uSkyCover:{value:sky}},{MathUtils:{smoothstep}});
      maxAmount=Math.max(maxAmount,Math.abs(expected-r.amount));maxExposure=Math.max(maxExposure,Math.abs(expectedExposure-r.exposure));
    }
    assert(maxAmount<1e-12&&maxExposure<1e-12);
    assert.deepEqual([column.rows.length,column.refusals,column.rawFallbacks,column.completions],[12,128,33,12]);
    const operations=[],locations=[];
    for(const row of column.rows){
      const six=row.kind==='settled'?6:0;
      for(let i=0;i<six;i++)operations.push(['golden-cumulus',row.coverage,0.45]);
      operations.push(['golden-cumulus',row.coverage,row.seconds]);
      locations.push([operations.length-1,six]);
    }
    const tops=factory(operations).map(row=>row[1]);
    let amount=0,columnMax=0;
    for(const [i,row] of column.rows.entries()){
      const [end,six]=locations[i];
      assert(Math.abs(row.top-tops[end])<1e-9);
      assert.deepEqual(row.eyes,i===0?[]:six?[8950,8950,8950,8950,8950,8950,9650]:[i<7?8950:9650]);
      assert.equal(row.samples.length,row.eyes.length);
      for(let j=0;j<row.samples.length;j++){
        const top=tops[end-six+j];
        assert(Math.abs(row.samples[j]-top)<1e-9);
        const density=()=>Math.min(1,Math.max(0,(top-row.eyes[j])/1800));
        amount=step(amount,density,true,{dt:j<six?0.45:row.seconds,eye:row.eyes[j],elapsed:0});
      }
      columnMax=Math.max(columnMax,Math.abs(amount-row.local));
    }
    assert(columnMax<1e-12);
    assert(column.rows[6].top>11000&&column.rows[7].top>column.rows[6].top&&
      column.rows[11].top>8400&&column.rows[11].top<column.rows[7].top);
    console.log(JSON.stringify({columnFrames:column.rows.length,pinnedColumnUpdates:tops.length,
      refusals:column.refusals,rawFallbacks:column.rawFallbacks,completed:column.completions,columnMax,rendered:false}));
    console.log(JSON.stringify({accepted:rows.length,negativeControls:negatives,bindingRefusals,observerRefusals,observerCompletions,observerBytes,attemptBytes,cloudPreviews,cloudPreviewRefusals,cloudBindingFallbacks,maxAmount,maxExposure,rendered:false}));
  }finally{rmSync(tmp,{recursive:true,force:true});}
}
