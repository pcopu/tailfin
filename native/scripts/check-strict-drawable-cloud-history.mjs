import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';

const option=process.argv.indexOf('--viewport');
assert(option>=0&&process.argv[option+1],'Pass the pinned public ThreeWebGPUViewport.tsx with --viewport.');
const original=readFileSync(process.argv[option+1]);
const hash=b=>createHash('sha1').update('blob '+b.length+'\0').update(b).digest('hex');
assert.equal(hash(original),'8511e8b85b746958f9fd15d03243b5682eeeb37b');
const git=(ref,p)=>execFileSync('git',['show',ref+':'+p]);
const pin='522c6550e0181cd64bef41434d4a724f6037a105',parent='8f58ddbd1d53aac9b4b182f13838efb482b6ce7b';
const flight=git(pin,'src/app/create-flight.ts');
assert.equal(hash(flight),'3d2fa3594add7e66d06d62d47c62f106ea21c616');
const resize=original.toString().match(/    const applyResize = \(force = false\) => \{[\s\S]*?\n    \};/)[0];
const controller=flight.toString().match(/    resize: \(\) => \{\s*atmosphere\.resetTemporalHistory\?\.\(\);\s*stepSimulation\(0, state.lastElapsed\);\s*\},/)[0];
assert.match(original.toString(),/new ResizeObserver\(\(\) => applyResize\(false\)\)/);
assert.match(original.toString(),/viewportControls\.state\.dprMode !== lastDprMode[\s\S]*?applyResize\(true\)/);
const runOriginal=new Function('events',[
 'let initialized=true,cancelled=false,currentWidth=1920,currentHeight=1080,currentDpr=1,dprValue=1;',
 'const container={clientWidth:1920,clientHeight:1080},getDpr=()=>dprValue;',
 'const report=[],observed=[],cameraFov=65,state={lastElapsed:12.345};',
 'const camera={updateProjectionMatrix(){observed.push(["projection",this.aspect]);}};',
 'const computeResponsiveFov=()=>65;',
 'const renderer={setPixelRatio(d){observed.push(["dpr",d]);},setSize(w,h){observed.push(["size",w,h]);}};',
 'const atmosphere={resetTemporalHistory(){observed.push(["reset"]);}};',
 'const stepSimulation=(dt,elapsed)=>observed.push(["tick",dt,elapsed]);',
 'const controller={'+controller+'};',resize,
 'for(const [w,h,d,force,enabled=true,disposed=false] of events) {',
 ' container.clientWidth=w;container.clientHeight=h;dprValue=d;initialized=enabled;cancelled=disposed;',
 ' const a=observed.length;applyResize(force);report.push(observed.slice(a));',
 '} return report;'
].join('\n'));
const events=[
 [1920,1080,1,false],[3840,2160,1,false],[3840,2160,1,false],
 [3840,2160,1.5,false],[3840,2160,1.5,true],[500,250,1,false,false],
 [500,250,1,false,true,true],[1920,1080,1,false]
];
const originalEvents=runOriginal(events);
assert.deepEqual(originalEvents.map(x=>x.length),[0,5,0,5,5,0,0,5]);
for(const row of originalEvents.filter(x=>x.length)){
 assert.deepEqual(row.map(x=>x[0]),['projection','dpr','size','reset','tick']);
 assert.deepEqual(row[4],['tick',0,12.345]);
}

const dir='native/Sources/TailfinMetal/',core='native/Sources/TailfinCore/';
const path=dir+'main.swift',host=readFileSync(path,'utf8'),old=git(parent,path).toString();
assert.match(old,/func mtkView\(_ view: MTKView, drawableSizeWillChange size: CGSize\) \{\}/);
assert.match(host,/offlineRenderer == \.strictHDR && scenery==nil && showcase==nil &&\s*framedWarmup==nil && framedMotion==nil && framedDrawable==nil/);
assert.match(host,/guard view === self,tracksStrictDrawableHistory,\s*strictDrawableCloudHistory\.resized\(\.init\(width:Double\(size.width\),height:Double\(size.height\)\)\)\s*else \{return\}[\s\S]{0,120}if hdrPolicy\.inFlight \{hdr\?\.resetHistory\(\)\}/);
assert.match(host,/let drawable = currentDrawable,[\s\S]{0,570}strictDrawableCloudHistory\.seed\(strictRaster\)/);
assert.match(host,/case \.hold:\s*\/\/ Flight state[\s\S]{0,450}?return[\s\S]{0,240}?case \.experimental\(let ticket\)=hdrPolicy\.begin\(\)/);
assert.match(host,/strictResizePending=tracksStrictDrawableHistory && strictDrawableCloudHistory.needsReset\s*strictResizePhase=strictResizePending \? strictRenderCloudPhase\.cameraPhase\(chart:strictWeatherChart,origin:cloudOrigin\):nil\s*strictResize=strictResizePhase == nil \? nil:strictDrawableCloudHistory\.stage\(actual:strictRaster\)\s*strictBaseHistoryReset=invalidateLayerHistory \|\| reset \|\| strictResizePending/);
assert.match(host,/\}\) else \{throw CloudRenderGraph.Issue.encoder\}\s*if strictResizePending,strictResize==nil \{[\s\S]{0,240}hdr\.resetHistory\(\)/);
assert.match(host,/command\.addCompletedHandler \{ \[weak self\] result in\s*let ok=result\.status == \.completed[\s\S]*?phase\.chart==expected\.chart,phase\.origin==expected\.origin,phase\.revision==expected\.revision \{\s*self\.strictDrawableCloudHistory\.finish\(strictResize,completed:ok\)/);
for(const p of ['CloudRenderGraph','CloudScenePipeline','CloudRawMetal','CloudTemporalMetal','CloudGraphInputs','StrictRenderCloudPhase','StrictRenderExposureObserver']){
 const file=dir+p+'.swift',current=readFileSync(file,'utf8');
 assert.equal(p==='CloudScenePipeline'?withoutVerifiedSurveyProjection(current,'reader'):current,git(parent,file).toString());
}
for(const p of ['CloudFrameSchedule','CloudHistory','LiveHDRPolicy','FlightQuality']){
 const file=core+p+'.swift';assert.deepEqual(readFileSync(file),git(parent,file));
}
const policy=readFileSync(core+'CloudFrameSchedule.swift','utf8');
assert.match(policy,/func reset\(\) \{\s*invalidation &\+= 1\s*valid=false/);
assert.match(policy,/valid=pendingInvalidation==invalidation/);
const unchanged=(start,end)=>{
 const section=s=>s.slice(s.indexOf(start),s.indexOf(end,s.indexOf(start)));
 assert(section(old).length>200);assert.equal(section(withoutVerifiedSurveyProjection(host)),section(old));
};
unchanged('        let now = ProcessInfo.processInfo.systemUptime','        var submitted=command');
unchanged('        let strictExposureBefore=offlineRenderer', '        if let hdr,let hdrScenePSO,let hdrSkyPSO,let visualCloud,case .experimental(let ticket)');
console.log(JSON.stringify({originalResizeCalls:4,originalNoOpOrUnavailable:4,resetBeforeZeroTick:true,
 physicalDrawableOnly:true,existingHistoryAndRenderProgramsUnchanged:true,rendered:false}));

if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??'native/.build/debug'),objects=join(build,'TailfinCore.build');
 const temp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-drawable-history-')));
 try {
  const executable=join(temp,'fixture');
  execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I','native/Sources/CZlib',
   '-o',executable,dir+'StrictDrawableCloudHistory.swift','native/scripts/strict-drawable-cloud-history-fixture.swift',
   ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
  const report=JSON.parse(execFileSync(executable,{encoding:'utf8',timeout:15000}));
  assert.deepEqual(report,{invalidSizes:7,refusals:9,resets:6,samples:[1,2,3,4,5,6,7,8,9],
   cloudScene:[1517,853],cloudRaw:[720,405],cloudResolve:[1440,810],rendered:false});
  console.log(JSON.stringify(report));
 }finally{rmSync(temp,{recursive:true,force:true});}
}
