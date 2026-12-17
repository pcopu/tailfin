import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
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
console.log(JSON.stringify({pinnedSteps:manual,clearResets:manual,imcReset,previousEyeSettleOrdering:true,windAndCameraBinding:true,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-exposure-')));
  try{
    const exe=join(tmp,'fixture');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),join(src,'StrictRenderCameraExposure.swift'),join(src,'StrictRenderExposureProof.swift'),join(src,'StrictRenderExposureObserver.swift'),
      join(native,'scripts','strict-camera-exposure-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:45000});
    const {rows,negatives,bindingRefusals,observerRefusals,observerCompletions,observerBytes,attemptBytes,cloudPreviews,cloudPreviewRefusals,cloudBindingFallbacks,rendered}=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:45000}));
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
    console.log(JSON.stringify({accepted:rows.length,negativeControls:negatives,bindingRefusals,observerRefusals,observerCompletions,observerBytes,attemptBytes,cloudPreviews,cloudPreviewRefusals,cloudBindingFallbacks,maxAmount,maxExposure,rendered:false}));
  }finally{rmSync(tmp,{recursive:true,force:true});}
}
