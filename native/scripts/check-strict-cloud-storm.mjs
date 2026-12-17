import {beforeVerifiedStormWords} from './strict-cloud-storm-words-source.mjs';
import {withoutVerifiedStormCue} from './strict-cloud-storm-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {stripTypeScriptTypes} from 'node:module';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';

const pin='522c6550e0181cd64bef41434d4a724f6037a105',parent='fdd74a2ee7d1a937f39b046d91f0b425b46caf1b';
const fetch=(revision,path)=>execFileSync('git',['show',revision+':'+path]);
const inputs=[
 ['lightning-pass.ts','0fb77748f0aea44dc8602359887273e1e4dce6f3','TAILFIN_STORM_PASS_B64'],
 ['weather-lighting.ts','86229193f26f16fb48dc183d68e4d899b08ad6a9','TAILFIN_STORM_TIMING_B64'],
 ['leader.ts','5cc4797d7488239092e95bbc02fcee65bfd427e1','TAILFIN_STORM_AXIS_B64'],
];
function pinned(name,hash,variable){
 const bytes=process.env[variable]?Buffer.from(process.env[variable],'base64'):fetch(pin,'src/atmosphere/'+name);
 assert.equal(createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex'),hash);
 return bytes.toString();
}
const [source,timing,leader]=inputs.map(row=>pinned(...row));
const bare=s=>stripTypeScriptTypes(s,{mode:'strip'}).replace(/^import .*$/gm,'').replaceAll('export ','');
const atmosphere=fetch(pin,'src/atmosphere/atmosphere-system.ts').toString();
assert.match(atmosphere,/const electric = input.weatherFxVisible && \(weatherKey === 'thunderstorm' \|\| isImcStorm\)/);
assert.match(atmosphere,/lightning\.reset\(\);\s*localInCloudSmooth = 0;/);
assert.match(source,/enabled !== active \|\| inside !== imc \|\| input.elapsed < stormStart/);
assert.match(source,/time.age >= -0.42 && time.id !== previous/);
assert.match(source,/cell.center.addScaledVector\(input.aircraftVel, Math.max\(0, -time.age\)\)/);
assert.match(source,/subVectors\(spine\[2 \* span\]!.position, spine\[span\]!.position\)/);
const root='native/Sources/TailfinMetal/',p=n=>readFileSync(root+n+'.swift','utf8');
const main=p('main'),graph=p('CloudScenePipeline'),proof=p('StrictCloudStormGlow'),raw=p('CloudRawMetal');
let snapshotRefusals=0;
for(const [kind,name,text,mutations] of [
 ['host','main',main,[['strictCloudStormGlow.manualStorm','strictCloudStormGlow.invalidate'],
   ['!photographRequested,!photographInFlight','photographRequested,!photographInFlight'],
   ['let solarAngles=flybySun ?? daylight.anglesDegrees','let solarAngles=daylight.anglesDegrees'],
   ['private var strictCloudStormGlow=StrictCloudStormGlow()','private var removedGlow=StrictCloudStormGlow()']]],
 ['reader','CloudScenePipeline',graph,[['strictCloudScatter:boundStorm?.light.intensity','strictCloudScatter:strictStormGlow?.light.intensity'],
   ['!c.sourceVolumeKey,!waterReflection,!cloudSurfaceShadow','!c.sourceVolumeKey,waterReflection,!cloudSurfaceShadow'],
   ['let wantsSurfaceShadow=cloudSurfaceShadow && volumeDirection.y>0','let wantsSurfaceShadow=cloudSurfaceShadow'],
   ['var strictStormGlow:StrictCloudStormGlow.Binding?=nil','var removedGlow:StrictCloudStormGlow.Binding?=nil']]],
]){
 const old=fetch(parent,root+name+'.swift').toString();
 assert.equal(withoutVerifiedStormCue(text,kind),old);
 for(const [from,to] of mutations){
  assert(text.includes(from));assert.throws(()=>assert.equal(withoutVerifiedStormCue(text.replace(from,to),kind),old));snapshotRefusals++;
 }
}
for(const name of ['CloudRawMetal','CloudTemporalMetal','CloudGraphInputs','CloudSceneTargets','LightningMetal','StrictRenderCloudColumn','StrictRenderExposureObserver']){
 const path=root+name+'.swift';
 const live=readFileSync(path);
 const unchanged=['CloudRawMetal','CloudGraphInputs'].includes(name)
   ?Buffer.from(beforeVerifiedStormWords(live.toString(),name)):live;
 assert.deepEqual(unchanged,fetch(parent,path));
}
assert.match(main,/guard !hdrPolicy.inFlight,!\(hdrPolicy.enabled && hdr\?\.canEncode==false\) else \{return\}/);
assert.match(main,/case \.settleWeather:\s*weather=current.weather\s*settleLiveCloudWeather\(\)/);
assert.equal((main.match(/settleLiveCloudWeather\(\)/g)||[]).length,2);
assert.match(main,/strictRenderCloudPhase.settle[\s\S]+?strictCloudStormGlow.manualStorm\(from:sourceBefore,to:sourceAfter,elapsed:elapsed/);
assert.match(main,/openingFlyby==nil,sourceAlpineEntry==nil,strictSolarPhase != nil,\s*!photographRequested,!photographInFlight/);
assert.match(main,/if offlineRenderer == \.strictHDR,layer == \.clouds \|\| layer == \.weatherEffects \{\s*strictCloudStormGlow.invalidate\(\)/);
assert.match(main,/if offlineRenderer == \.strictHDR \{strictCloudStormGlow.invalidate\(\)\}\s*flashOverride=nil/);
assert.match(main,/strictStormGlow:stormAttempt\?\.binding,strictStormReduced:stormAttempt == nil \? nil:reducedFlashes/);
assert.match(main,/let strictSolarCompletion=strictSolarAttempt,stormBound=work.strictStormGlow/);
assert.match(main,/let ok=result.status == \.completed[\s\S]+?ObjectIdentifier\(result\):nil[\s\S]+?strictCloudStormGlow.finish\(stormAttempt,command:completedCommand,drawable:stormDrawable,\s*phase:phase,bound:stormBound,ok:ok/);
assert.match(graph,/var rawResolve=c[\s\S]+?targets.transform == \.nativeLinear,bloom==nil,flash==nil,wet==nil,[\s\S]+?strictStormGlow.matches[\s\S]+?scene:\.init\(weather:c.weather,coverage:c.coverage,[\s\S]+?presetStyle:c.styleOverride==nil,base:s.cloudBase,top:s.cloudTop/);
for(const f of ['flashPosition','flashAxis'])assert.equal((graph.match(new RegExp('rawResolve\\.'+f+'=', 'g'))||[]).length,1);
assert.doesNotMatch(graph,/rawResolve\.lightning\s*=/);
assert.match(graph,/strictCloudScatter:boundStorm\?\.light\.intensity/);
assert.match(graph,/rawSerial:graphTicket,cacheSerial:baked.ticket,strictStormGlow:boundStorm/);
assert.match(graph,/let flashActive=discharge != nil && \(flash\?\.intensity \?\? 0\)>0.0005/);
assert.match(proof,/prior.phase==before,prior.elapsed==elapsed,!prior.scene.electrical/);
assert.match(proof,/settled.after==after,[\s\S]+?after.knownTop\(for:scene.weather\)==style.cloudTop/);
assert.match(proof,/attempt.binding==bound else \{invalidate\(\);return false\}/);
assert.match(proof,/Light\(position:\.zero,axis:\.zero,intensity:0\):nil/);
assert.match(proof,/LightningChannel.visual\(clock.state,enabled:true,reduced:scene.reduced\).intensity/);
assert.doesNotMatch(proof,/LightningMetal|FlightAudio|shutter\.|write\(|fetch\(/);
assert.match(raw,/float3 tailfinFlash[\s\S]+?const float intensity=u\.flashAxis\.w>0\.f \? u\.flashAxis\.w:u\.history\.z;\s*if\(intensity<=0.001f\)/);
console.log(JSON.stringify({onlyCloudGraph:true,linkedStormRendererUnmodifiedInOtherModes:true,
 verifiedOriginalBlobs:inputs.map(x=>x[1]),snapshotRefusals,rendered:false}));

class V{
 constructor(x=0,y=0,z=0){Object.assign(this,{x,y,z});}
 clone(){return new V(this.x,this.y,this.z);}
 copy(p){return Object.assign(this,{x:p.x,y:p.y,z:p.z});}
 addScaledVector(p,s){this.x+=p.x*s;this.y+=p.y*s;this.z+=p.z*s;return this;}
 add(p){return this.addScaledVector(p,1);}
 sub(p){return this.addScaledVector(p,-1);}
 subVectors(a,b){return this.copy(a).sub(b);}
 lerp(p,t){this.x+=(p.x-this.x)*t;this.y+=(p.y-this.y)*t;this.z+=(p.z-this.z)*t;return this;}
 distanceTo(p){return Math.hypot(this.x-p.x,this.y-p.y,this.z-p.z);}
 normalize(){const k=1/(Math.hypot(this.x,this.y,this.z)||1);this.x*=k;this.y*=k;this.z*=k;return this;}
 words(){return [this.x,this.y,this.z]}
}
const flash=new Function(bare(timing)+';return sampleStormFlash;')();
const build=new Function('Vector3',bare(leader)+';return buildDischarge;')(V);
const control=bare(source.slice(source.indexOf('  function update('),source.indexOf('  function project(')));
const make=new Function('sampleStormFlash','buildDischarge','V','inside',`
 const u={uLightningIntensity:{value:0},uAircraftFwd:{value:new V()},uCloudBase:{value:inside?1400:2500},
 uCloudTop:{value:inside?18500:15800},uLightningPos:{value:new V()},uLightningAxis:{value:new V()}},energy={value:0};
 let cell,previous=-1,played=-1,stormStart=0,strikeCount=0,enabled=false,imc=false,time=sampleStormFlash(0),prepare=false;
 ${control}
 return (elapsed,active,reduced,position,velocity)=>{
   const speed=Math.hypot(velocity.x,velocity.z);
   u.uAircraftFwd.value= speed>1?new V(velocity.x/speed,0,velocity.z/speed):new V(-.25,0,-.968);
   update({elapsed,aircraftPos:position,aircraftVel:velocity},active,active&&inside,reduced);
   return {id:previous,center:cell?.center.words()??[0,0,0],axis:cell?u.uLightningAxis.value.words():[0,0,0],
     intensity:u.uLightningIntensity.value,energy:energy.value};
 };
`);
if(process.argv.includes('--linked')){
 const buildFolder=resolve(process.env.TAILFIN_BUILD??'native/.build/debug'),objects=join(buildFolder,'TailfinCore.build');
 const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-cloud-storm-')));
 try {
  const exe=join(tmp,'fixture');
  execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(buildFolder,'Modules'),'-I','native/Sources/CZlib',
    '-o',exe,...['StrictCloudStormGlow','StrictRenderCloudPhase','StrictRenderCloudColumn','StrictRenderCameraExposure'].map(n=>root+n+'.swift'),
    'native/scripts/strict-cloud-storm-fixture.swift',
    ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
  const reports=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:15000}));
  let samples=0,refusals=0,turns=0,maxDiff=0;
  for(const run of reports){
   const inside=run.weather==='imc-storm',clock=make(flash,build,V,inside);
   assert.equal(run.rows.length,1100);assert.equal(run.refusals,67);
   const pos=new V(9,5100,12),vel=new V(72,4,-63);
   clock(run.start,false,run.reduced,pos,vel);
   for(let i=0;i<6;i++)clock(run.start,true,run.reduced,pos,vel);
   const discharges=new Set();
   for(const row of run.rows){
    const r=clock(row.elapsed,true,run.reduced,new V(...row.position),new V(...row.velocity));
    if(run.reduced)assert.equal(r.energy,0);
    const error=Math.max(...[r.intensity,...r.center,...r.axis].map((x,i)=>Math.abs(x-[row.intensity,...row.center,...row.axis][i])));
    maxDiff=Math.max(maxDiff,error);assert(error<1e-9);
    if(row.intensity>0)discharges.add(r.id);
    samples++;
   }
   assert.equal(discharges.size,2);turns+=discharges.size;refusals+=run.refusals;
  }
  assert.equal(samples,3300);assert.equal(refusals,201);
  console.log(JSON.stringify({scenarios:reports.length,samples,glowingDischarges:turns,maxDiff,refusals,rendered:false}));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
