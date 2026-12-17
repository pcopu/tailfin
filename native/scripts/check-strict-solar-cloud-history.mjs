import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import {withoutVerifiedStrictDrawableResize} from './strict-drawable-history-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url));
const metal=join(native,'Sources','TailfinMetal');
const main=readFileSync(join(metal,'main.swift'),'utf8');
const state=readFileSync(join(metal,'StrictSolarCloudHistory.swift'),'utf8');
const core=readFileSync(join(native,'Sources','TailfinCore','LiveCloudHistoryConditions.swift'),'utf8');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=(commit,file)=>execFileSync('git',['show',commit+':'+file],{encoding:'utf8'});
const original=read(pin,'src/atmosphere/atmosphere-system.ts');
const director=read(pin,'src/app/scene-director.ts');
const before=read('56e92e1ab1fc670fc38c49b6403e3f984010c0f0','native/Sources/TailfinMetal/main.swift');
const stock=original.match(/if \(\s*(Math\.abs\(lastSunEl - input\.sunElevation\)[\s\S]+?)\s*\) \{\s*resetTemporalHistory\(\);\s*\}\s*lastSunEl = input\.sunElevation;\s*lastSunAz = input\.sunAzimuth;/)[1];
assert.match(director,/const setTimeOfDay[\s\S]+?\(sunAzimuth % 360\)[\s\S]+?syncParams\(patch\);\s*stepSimulation\(0, state\.lastElapsed\);/);
const expected=new Function('lastSunEl','lastSunAz','input','return '+stock+';');
const nativeMath=new Function('old','next','return '+core.match(/abs\(old\.x[^}\n]+/)[0].trim().replaceAll('abs(','Math.abs(').replaceAll('new.','next.')+';');
const moves=[];
for(const old of [0,.25,14,52,-12])for(const heading of [0,1,180,358,359]) {
 for(const up of [-2,-1,-.999,-.5,0,.5,.999,1,2])for(const turn of [-3,-2,-1,0,1,2,3,358]){
  moves.push([[old,heading],[old+up,(heading+turn+360)%360]]);
 }
}
let resets=0;
for(const [old,next] of moves){
 const reset=expected(...old,{sunElevation:next[0],sunAzimuth:next[1]});
 assert.equal(nativeMath({x:old[0],y:old[1]},{x:next[0],y:next[1]}),reset);
 resets+=Number(reset);
}
assert.equal(moves.length,1800);
assert.equal(expected(14,359,{sunElevation:14,sunAzimuth:1}),true);
const subthreshold=[[14,30],[14.5,32],[15,34],[15.5,36]];
for(let i=1;i<subthreshold.length;i++)assert.equal(expected(...subthreshold[i-1],{sunElevation:subthreshold[i][0],sunAzimuth:subthreshold[i][1]}),false);
assert.equal(expected(...subthreshold[0],{sunElevation:15.5,sunAzimuth:36}),true);
assert.match(state,/LiveCloudHistoryConditions\.solarReset\(from:\$0,to:angles\)/);
assert.match(state,/guard strict,originalClouds,!controlled,cloudy,retry,staged==nil,last==solar,\s*let chart,let phase,phase\.chart==chart,phase\.origin==origin,\s*phase\.sample\.wind==wind,phase\.sample\.hero==hero/);
assert.match(state,/guard attempt==staged,attempt\.serial==serial,attempt\.command==command/);
assert.match(state,/let consumed=gpuCompleted && samePhase[\s\S]*?retry = retry \|\| !consumed/);
assert.match(main,/case \.sun:\s*if offlineRenderer == \.strictHDR,scenery==nil,showcase==nil,framedWarmup==nil,framedMotion==nil \{\s*strictSolarCloudHistory\.observe\(previousSun\)\s*strictSolarCloudHistory\.observe\(current\.sun\)\s*\}\s*flybySun=current\.sun/);
assert.match(main,/guard !hdrPolicy\.inFlight,[^\n]+/);
assert.match(main,/let appliedSolar=settings\.solarOverride \?\? settings\.daylight\.anglesDegrees[\s\S]+?strictSolarCloudHistory\.stage\(serial:ticket,command:ObjectIdentifier\(command\),[\s\S]+?if strictSolarAttempt != nil,!strictBaseHistoryReset \{hdr\.resetHistory\(\)\}\s*\} else \{strictSolarPhase=nil\}\s*let strictCloudPreview:CloudScenePipeline\.StrictCloudPreview\?[\s\S]+?guard let work=try hdr\.encode\(command:command/);
assert.match(main,/let ok=result\.status == \.completed[\s\S]+?let completedCommand=\(strictExposureAttempt != nil \|\| strictSolarCompletion != nil \|\| stormAttempt != nil\) \?\s*ObjectIdentifier\(result\):nil[\s\S]+?strictSolarCloudHistory\.finish\(attempt,serial:ticket,command:completedCommand,\s*gpuCompleted:ok,samePhase:phase==strictSolarPhase\)/);
assert.match(main,/strictSolarCloudHistory\.finish\(attempt,serial:ticket,command:ObjectIdentifier\(command\),\s*gpuCompleted:false,samePhase:false\)\s*\}\s*hdrPolicy\.finish/);
function same(start,end){
 const section=s=>s.slice(s.indexOf(start),s.indexOf(end,s.indexOf(start)));
 assert(section(before).length>0);
 assert.equal(section(withoutVerifiedStrictDrawableResize(withoutVerifiedSurveyProjection(main))),section(before));
}
same('    private func settleLiveCloudWeather(', '    private func liveCameraCloud(');
same('    func draw(in view: MTKView)', '        let rawCoverage=flybyCoverage ?? 0.51');
same('        let rawCoverage=flybyCoverage ?? 0.51','            func encodeStrictBackdrop()->Bool {');
same('            encoder.setDepthStencilState(skyDepth)', '                    boundCloud=shadow');
same('                if cloudBound,let basis=strictDryShadowBasis,let shadow=boundCloud {',
     '        if let hdr,let hdrScenePSO,let hdrSkyPSO,let visualCloud,case .experimental(let ticket)=hdrPolicy.begin() {');
same('    private func restartStrictRenderCloudPhase(', '    private func prepareLiveCameraPrelude(');
console.log(JSON.stringify({pinnedSolarMoves:moves.length,resets,batchedSubthreshold:3,strictOnly:true,rendered:false}));
if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
 const tmp=mkdtempSync(join(tmpdir(),'tailfin-strict-solar-'));
 try{
   const exe=join(tmp,'fixture');
   execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
    '-o',exe,join(metal,'StrictRenderCloudPhase.swift'),join(metal,'StrictRenderCloudColumn.swift'),
    join(metal,'StrictSolarCloudHistory.swift'),join(native,'scripts','strict-solar-cloud-history-fixture.swift'),
    ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
   const actual=JSON.parse(execFileSync(exe,{input:JSON.stringify(moves.map(([a,b])=>[...a,...b])),
     encoding:'utf8',timeout:45000}));
   assert.deepEqual(actual.numeric,moves.map(([a,b])=>expected(...a,{sunElevation:b[0],sunAzimuth:b[1]})));
   assert.deepEqual(actual.summary,{optionArms:16,admitted:1,phaseRefusals:6,completionRefusals:6,
      coexistingReset:1,successfulConsumptions:3,sampleSequence:[1,2,3],rendered:false});
   console.log(JSON.stringify(actual.summary));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
