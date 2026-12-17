import {withoutVerifiedStormCue} from './strict-cloud-storm-source.mjs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

// Reverse only the exact Survey projection deltas for prior historical
// snapshot comparisons. A changed hunk OR any outside byte must fail.
const parent='826b0338c3a850ddba6a8c2092850d43c789353b';
const layouts={
 host:["main.swift",[
  [2993,0,2993,1,"0ac7b24e1121cdbd59339eb09d42ba4a0b7ddb58a9fc6d823603a5182e4a5231"],
  [3028,1,3029,1,"7e9c191ed32fb2fcf56c5b609c99a631d9d3f4b0e9af588f65fa1a828764a584"],
  [3430,1,3431,1,"2995071d61fca500d776b773e9eed67787d032223c0892c7c6c16a17fc28795b"],
  [3496,1,3497,1,"f9d748b82310b12d22f04b98571c6d2ecf57705febd075206b8469d69f6ac8a0"],
  [4748,0,4749,2,"cbe0e8f5b1df495a9eba293ad6ee5b7e2ab824df32b2f7346651209957c49c21"],
  [5459,1,5462,3,"9ef62583c83dfc25499db30ac7ce9335ab91d335fd2aff73c0d6c2cfb3de4917"],
  [5474,0,5479,1,"c6b64c05d3997ad74d881da1e263574f1df2b452917b50fffbc21c73dc577fe5"],
  [5481,1,5487,2,"50e4d83908ea5ce985f3daea25b14f169e89eef25949d42c76cd0b7554c9f3bb"],
  [5484,0,5491,22,"319317d497eb232db6f99e68a80648cc3969b3ca9ed252372d397110ed08b075"],
  [5513,0,5542,6,"4d2fd4e0eb3cf2f1e58c4328ff073c76335fccc8cd6ab9da7401d427dcd92def"],
  [7688,1,7723,7,"883823fe862075ecba9b9e9ad64062c4dab4f19b636204f677d5fce504360fcd"],
  [8018,1,8059,1,"2cb9c0749488568c0f370f7c7851660471abf5229a19dc5f08d2212980044bcd"],
  [9004,1,9045,2,"c7d486fa2caa13b6a3136612a5d40bd83ab78ab91e16068a26acfe3595d7d386"],
  [9217,0,9259,1,"f03dea5ddb8ef98cd4e67af0f5edf7126e04451a34b754fa21d258b9d7c9334e"],
 ]],
 reader:["CloudScenePipeline.swift",[
  [155,1,155,2,"df235024afccae2500a35e2ded55f5e04431ead0873c2302f0284b7da6b85648"],
  [233,1,234,2,"3f5aaecaa146ad1042491a624e683553f57856144cbfe029cdaccb05c8a3eff3"],
 ]],
};
// A later, independently tested opening/reset solar default changes only
// these three host sections. Undo only their exact known bytes before
// the Survey comparison; the entire restored host is still required.
const solarSpans=[
 [4536,0,4536,1,"9afab263c72ce42c08e01ff4617f3b45ee75f39b50699278c17bf8b55ee941f8"],
 [4544,0,4545,5,"7c00f31579eaa8556aaa921593955b215c85cf76434f5438b9d449b1e9a2ed8e"],
 [6658,1,6664,4,"d360987254cdb41a6b2ac63a3377850f85608e2d845cdea2efe1de63a99a5177"],
];
let solarBaseline;
function withoutVerifiedSolarDefault(text){
 if(!text.includes('    private func seedStrictOfflineSolarDefault() {\n'))return text;
 const prior=solarBaseline??=execFileSync('git',['show',
  '99b424ad9d9d566c4271555bc8e352e809b42eb3:native/Sources/TailfinMetal/main.swift'],{encoding:'utf8'});
 const lines=text.split('\n'),old=prior.split('\n');
 for(const [a,ac,b,bc,seal] of [...solarSpans].reverse()){
  assert.equal(createHash('sha256').update(lines.slice(b,b+bc).join('\n')).digest('hex'),seal,'Unexpected bytes in verified Solar default host hunks');
  lines.splice(b,bc,...old.slice(a,a+ac));
 }
 const result=lines.join('\n');
 assert(result===prior,'Unexpected bytes outside verified Solar default host hunks');
 return result;
}
// The Golden window changes only these certified camera-reader spans;
// keep exact historical resize/depth/terrain assertions rather than skip them.
const turretSpans=[
 [119,0,119,2,"1a82924a0ddbc76731351b11331abf158087fdd67f805137db27278589b38dcc"],
 [121,1,123,1,"10e23a403f3c5d1ceac62c49168f92bc9a6ccd85a1c5c4b4b187e3bc6deec37b"],
 [123,1,125,1,"e929942ed0cb91ddb5a93129b625a0673fa7ecc692c175b8b41f6f7d4d456264"],
 [183,1,185,10,"251ac2ec5c7bb9b1eea48889a8de7e2bb930e41984e1195d88bf2a1126ead52a"],
 [188,1,199,1,"cb43f0f7f2d0193af88f9042c9ed2ff38893ade4ba4c62629ba744a5dc0255aa"],
];
const turretFiles={
 reader:['CloudScenePipeline.swift','let column=phase.certifiedTop.map {settings.weather.style.withCloudTop($0)}',turretSpans],
 phase:['StrictRenderCloudPhase.swift','var certifiedTop:Double?=nil',[
  [12,0,12,2,"4e9b19cbd94ab581e3f07caf125e9c1898e6dea77d8458cc9994dfced80bcd20"],
  [110,0,112,17,"ea4ad70bebbbb979331ad1d5b23c0765ad3e2e19d5ec0c8e8866fb07b0fec581"],
  [122,1,141,1,"fb75c28962c409feebc667f4e73f769eaf3d39786a2a5b09d9b8ea94a7c41173"],
  [132,1,151,1,"8852f2aa3778127f5ffb4303ea3cc640467dd09dd27338778a7193e61bec54b8"],
  [157,1,176,1,"e282e53235aa8bc42043b26d4eb43112f56a024c26418bd216d5dcef93c6fa1e"],
 ]],
 observer:['StrictRenderExposureObserver.swift','columnTop:graph.columnTop',[
  [53,1,53,1,"04e1ef99e8d51945de9343b2ec8a1d1e0c26dafdadfb39ccd04a31dba15005b6"],
 ]],
};
const turretBaselines=new Map();
export function withoutVerifiedTurretReader(text,kind='reader'){
 if(kind==='reader')text=withoutVerifiedStormCue(text,'reader');
 assert(Object.hasOwn(turretFiles,kind),'Unknown turret snapshot path');
 const [name,marker,spans]=turretFiles[kind];
 if(!text.includes(marker))return text;
 let prior=turretBaselines.get(kind);
 if(prior===undefined){
   prior=execFileSync('git',['show','3134bc037af7a36e7a1f41925b2486bfb524e039:native/Sources/TailfinMetal/'+name],{encoding:'utf8'});
   turretBaselines.set(kind,prior);
 }
 const lines=text.split('\n'),old=prior.split('\n');
 for(const [a,ac,b,bc,seal] of [...spans].reverse()){
  assert.equal(createHash('sha256').update(lines.slice(b,b+bc).join('\n')).digest('hex'),seal,'Unexpected bytes in verified turret '+kind+' spans');
  lines.splice(b,bc,...old.slice(a,a+ac));
 }
 const result=lines.join('\n');
 assert(result===prior,'Unexpected bytes outside verified turret '+kind+' spans');
 return result;
}
const baselines=new Map();
export function withoutVerifiedSurveyProjection(text,kind='host'){
 if(kind==='host')text=withoutVerifiedSolarDefault(withoutVerifiedStormCue(text,'host'));
 if(kind==='reader')text=withoutVerifiedTurretReader(text);
 assert(Object.hasOwn(layouts,kind),'Unknown Survey snapshot path');
 const [file,spans]=layouts[kind];
 let prior=baselines.get(kind);
 if(prior===undefined){
  prior=execFileSync('git',['show',parent+':native/Sources/TailfinMetal/'+file],{encoding:'utf8'});
  baselines.set(kind,prior);
 }
 if(text===prior)return text;
 const lines=text.split('\n'),old=prior.split('\n');
 for(const [a,ac,b,bc,seal] of [...spans].reverse()){
  const current=lines.slice(b,b+bc).join('\n');
  assert.equal(createHash('sha256').update(current).digest('hex'),seal,'Unexpected Survey '+kind+' hunk');
  lines.splice(b,bc,...old.slice(a,a+ac));
 }
 const result=lines.join('\n');
 assert(result===prior,'Unexpected bytes outside verified Survey '+kind+' hunks');
 return result;
}
