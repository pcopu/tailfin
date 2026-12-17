import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/atmosphere/atmosphere-system.ts'],{encoding:'utf8'});
const a=source.indexOf('    if (cloudsActive) {\n      const rawLocalInCloud'),b=source.indexOf('    uniforms.uLocalInCloud.value',a);
assert(a>=0&&b>a);
const original=new Function('localInCloudSmooth','raw','dt','cloudsActive',
  'const sampleCloudDensityCPU=()=>raw,_camPos={x:0,y:0,z:0},input={elapsed:0};'+source.slice(a,b)+'return localInCloudSmooth;');
const dir=mkdtempSync(join(tmpdir(),'tailfin-camera-filter-'));
try {
  const main=join(dir,'main.swift'),binary=join(dir,'probe');
  writeFileSync(main,`
import Foundation
// Synthetic transport fixtures; the complete Swift build also type-checks the real cue types.
public enum Weather:String,Sendable {case goldenCumulus, skyClear, imcStorm, clearAlpine}
public enum ShowcaseCloudPhase {
    public struct Sample {public let cloudTop:Double}
    public struct Landmark {
        public struct Conditions {public let weather:Weather;public let coverage:Double}
    }
    public struct CameraCue {
        public enum Kind {case geographicReset,settle}
        public let kind:Kind
        public let seconds:Double?
        public let sample:Sample?
        public let conditions:Landmark.Conditions?
    }
}
let cold=ShowcaseCameraCloud(),old=SIMD3<Double>(10,6000,20),new=SIMD3<Double>(480,5920,400)
let clear=ShowcaseCloudPhase.Landmark.Conditions(weather:.skyClear,coverage:0.51)
let wet=ShowcaseCloudPhase.Landmark.Conditions(weather:.goldenCumulus,coverage:0.8)
let imc=ShowcaseCloudPhase.Landmark.Conditions(weather:.imcStorm,coverage:0.8)
let base=ShowcaseCloudPhase.Sample(cloudTop:8400),draw=ShowcaseCloudPhase.Sample(cloudTop:9700)
let reset=ShowcaseCloudPhase.CameraCue(kind:.geographicReset,seconds:nil,sample:nil,conditions:nil)
let oldCues=[reset]+(0..<6).map{i in ShowcaseCloudPhase.CameraCue(kind:.settle,seconds:0.1,
    sample:.init(cloudTop:9000+Double(i)),conditions:wet)}
let early=ShowcaseCloudPhase.CameraCue(kind:.settle,seconds:0.1,sample:nil,conditions:wet)
precondition(!ShowcaseCameraCloud.admitsStartup(cues:oldCues,conditions:wet))
precondition(ShowcaseCameraCloud.admitsStartup(cues:[early,reset],conditions:wet))
precondition(ShowcaseCameraCloud.admitsStartup(cues:[reset],conditions:clear))
do {
    _=try cold.stage(ordinal:0,cues:oldCues,eye:new,sample:draw,conditions:wet,seconds:1/60,cloudsVisible:true) { _,_,_ in 0.2 }
    fatalError("unknown previous eye was accepted")
} catch ShowcaseCameraCloud.Issue.missingEvidence {}
let cleared=try cold.stage(ordinal:0,cues:[reset],eye:old,sample:base,conditions:clear,seconds:1/60,cloudsVisible:true) { _,_,_ in
    fatalError("Clear should not query textures")
}
precondition(cleared.amount==0 && cleared.lastEye==old && cold.completedOrdinal == -1)
var observations=[[Double]]()
let frame=try cleared.stage(ordinal:1,cues:oldCues,eye:new,sample:draw,conditions:wet,seconds:1/60,cloudsVisible:true) { eye,sample,_ in
    observations.append([eye.x,eye.y,eye.z,sample.cloudTop]);return eye==old ? 0.8:0.2
}
let retry=try cleared.stage(ordinal:1,cues:oldCues,eye:new,sample:draw,conditions:wet,seconds:1/60,cloudsVisible:true) { eye,_,_ in
    eye==old ? 0.8:0.2
}
precondition(retry.amount==frame.amount && cleared.completedOrdinal==0 && frame.completedOrdinal==1 && frame.lastEye==new)
do {
    _=try frame.stage(ordinal:1,cues:[],eye:new,sample:draw,conditions:wet,seconds:1/60,cloudsVisible:true){_,_,_ in 1}
    fatalError("duplicate completed ordinal")
} catch ShowcaseCameraCloud.Issue.chronology {}
let afterReset=try cold.stage(ordinal:0,cues:[early,reset],eye:new,sample:draw,conditions:wet,seconds:0.5,cloudsVisible:true){_,_,_ in 0.2}
let imcCut=try cold.stage(ordinal:0,cues:[reset,.init(kind:.settle,seconds:0.1,sample:nil,conditions:imc)],
   eye:new,sample:draw,conditions:imc,seconds:1/60,cloudsVisible:true) {_,_,_ in fatalError("IMC should not query textures")}
precondition(imcCut.amount==0.96)
let disabled=try frame.stage(ordinal:2,cues:[],eye:new,sample:draw,conditions:wet,seconds:1/60,cloudsVisible:false){_,_,_ in
   fatalError("Disabled clouds should not query textures")
}
precondition(disabled.amount==0)
struct Proof:Encodable {let amount,afterReset:Double;let eyes:[[Double]]}
let proof=Proof(amount:frame.amount!,afterReset:afterReset.amount!,eyes:observations)
FileHandle.standardOutput.write(try JSONEncoder().encode(proof))
`);
  execFileSync('swiftc',['native/Sources/TailfinCore/ShowcaseCameraCloud.swift',main,'-o',binary]);
  const actual=JSON.parse(execFileSync(binary));
  let expected=0;
  for(let i=0;i<6;i++)expected=original(expected,.8,.1,true);
  expected=original(expected,.2,1/60,true);
  assert(Math.abs(actual.amount-expected)<2e-15);
  assert(Math.abs(actual.afterReset-original(0,.2,.1,true))<2e-15);
  assert.deepEqual(actual.eyes,[...Array.from({length:6},(_,i)=>[10,6000,20,9000+i]),[480,5920,400,9700]]);
  console.log('Original camera filter: six prior-eye settles and one new-eye sample, safe reset/IMC/clear, unknown startup refusal, and rejected duplicate state. No GPU or Apple run.');
} finally {rmSync(dir,{recursive:true,force:true});}
