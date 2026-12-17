import {withoutVerifiedSurveyProjection,withoutVerifiedTurretReader} from './strict-survey-projection-source.mjs';
import {withoutStrictRawDepth} from './strict-raw-depth-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url));
const folder=join(native,'Sources','TailfinMetal');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=(path,ref=pin)=>execFileSync('git',['show',ref+':'+path],{encoding:'utf8'});
const precipitation=read('src/atmosphere/flight-precipitation.ts');
const constants=read('src/atmosphere/precipitation.ts');
const atmosphere=read('src/atmosphere/atmosphere-system.ts');
const director=read('src/app/scene-director.ts');
const stock=precipitation.slice(precipitation.indexOf('    const RAIN_FALL_MPS'),precipitation.indexOf('    const exteriorPrecipMask'));
const nativeClock=readFileSync(join(folder,'StrictExteriorRainClock.swift'),'utf8');
assert.match(atmosphere,/const dt = Math\.min\(Math\.max\(input\.dt, 0\), 0\.1\);/);
assert.match(atmosphere,/precipitation\.reset\(\);\s*lightning\.reset/);
assert.match(precipitation,/function reset\(\) \{[\s\S]+?_rainScroll\.set\(0, 0, 0\);/);
assert.match(director,/const settleWeather = [\s\S]+?i < 6;[^]+?dt: 0\.45,[\s\S]+?stepSimulation\(0, state\.lastElapsed\)/);
assert(stock.length>100&&stock.includes('RAIN_WRAP_Y'));
assert(nativeClock.includes('let dt=min(seconds,0.1),span=FlightPrecipitation.rainBox*8'));
assert(nativeClock.includes('let next=Self.next(start,seconds:0.45,wind:wind)'));
assert.match(nativeClock,/guard ok,after==candidate\.after else \{return false\}\s*completed=candidate/);
const paths=[
 'native/Sources/TailfinMetal/main.swift','native/Sources/TailfinMetal/CloudScenePipeline.swift',
 'native/Sources/TailfinMetal/PrecipitationMetal.swift','native/Sources/TailfinMetal/StrictRenderCloudPhase.swift',
 'native/Sources/TailfinMetal/StrictRenderExposureObserver.swift','native/Sources/TailfinCore/FlightPrecipitation.swift'
];
for(const path of paths){
 const live=readFileSync(join(native,'../',path),'utf8');
 const now=path.endsWith('/CloudScenePipeline.swift') ? withoutStrictRawDepth(withoutVerifiedSurveyProjection(live,'reader')):
   path.endsWith('/main.swift') ? withoutVerifiedSurveyProjection(live):
   path.endsWith('/StrictRenderCloudPhase.swift') ? withoutVerifiedTurretReader(live,'phase'):
   path.endsWith('/StrictRenderExposureObserver.swift') ? withoutVerifiedTurretReader(live,'observer'):live;
 const old=read(path,'2521e99b175e6c94a3fa760803b05aaa3a8237e9');
 if(path.endsWith('/main.swift')){
   for(const [a,b] of [
    ['        var rainFrame:FlightPrecipitation.Frame?', '        let horizontal=SIMD2(Double(forward.x),Double(forward.z))'],
    ['            let rainOrigin=(pendingPrecipitation ?? precipitation).particleOrigin','        var submitted=command'],
    ['        let strictExposureBefore=offlineRenderer == .strictHDR ?', '        if let hdr,let hdrScenePSO,let hdrSkyPSO,let visualCloud,case .experimental(let ticket)=hdrPolicy.begin() {']
   ]){
    const block=(s)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
    assert(block(old).length>0);assert.equal(block(now),block(old));
   }
 } else {assert.equal(now,old);}
 assert(!now.includes('StrictExteriorRainClock'));
}
const get=k=>Number(constants.match(new RegExp('const '+k+' = ([\\d.]+);'))[1]);
const xz=get('RAIN_BOX_XZ'),y=get('RAIN_BOX_Y'),wrap=get('RAIN_SCROLL_WRAP_MULT');
assert.deepEqual([xz,y,wrap],[48,24,8]);
class V {
 constructor(x,y,z){this.set(x,y,z)}
 set(x,y,z){this.x=x;this.y=y;this.z=z;return this}
 addScaledVector(a,d){return this.set(this.x+a.x*d,this.y+a.y*d,this.z+a.z*d)}
 array(){return [this.x,this.y,this.z]}
}
const step=new Function('input','curWindSpeedX','curWindSpeedZ','_rainScroll','_rainWorldVel','RAIN_BOX_XZ','RAIN_BOX_Y','RAIN_SCROLL_WRAP_MULT',
  atmosphere.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)[0]+stock+'return _rainScroll.array();');
const orig=(start,dt,wind)=>step({dt},...wind,new V(...start),new V(0,0,0),xz,y,wrap);
const integrate=(start,dt,wind)=>start.map((x,k)=>{
 const n=[384,192,384][k];
 return (((x-([wind[0],9,wind[1]][k])*Math.min(dt,.1))%n)+n)%n;
});
const rows=[];
for(const wind of [[10,-6],[20,-14],[14,-9],[30,-20],[42,-28],[52,-34],[-0.01,31],[-38,0]])
for(const dt of [0,.00001,1/60,.045,.099,.1,.45,3])
for(const z of [0,1,99,-50,383.99,383.9999,384])for(const dx of [0,0.001,63,250,383.99999,384])for(const dy of [0,.9,191.9999]){
 const start=[dx,dy,z],expect=orig(start,dt,wind);
 assert.deepEqual(integrate(start,dt,wind),expect);
 rows.push({start,dt,wind,expect});
}
const warm=Array.from({length:8}).reduce(x=>orig(x,.1,[10,-6]),[0,0,0]);
const six=Array.from({length:6}).reduce(x=>orig(x,.45,[30,-20]),warm);
const zero=Array.from({length:6}).reduce(x=>orig(x,.45,[30,-20]),[0,0,0]);
assert.deepEqual(warm,[376,184.80000000000007,4.800000000000182]);
assert.deepEqual(six,[358,179.4000000000002,16.800000000000182]);
assert.deepEqual(zero,[366,186.60000000000002,12]);
console.log(JSON.stringify({sourceScrollRows:rows.length,sourceArithmeticError:0,hiddenClearWrap:warm,
 weatherSettlesWithoutReset:six,geographicResetAndSettle:zero,rainHostUnchanged:true,rendered:false}));
if(process.argv.includes('--linked')) {
 const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
 const tmp=mkdtempSync(join(tmpdir(),'tailfin-strict-exterior-rain-clock-'));
 try {
   const exe=join(tmp,'fixture');
   execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
    '-o',exe,join(folder,'StrictRenderCloudPhase.swift'),join(folder,'StrictRenderCloudColumn.swift'),
    join(folder,'StrictExteriorRainClock.swift'),join(native,'scripts','strict-exterior-rain-clock-fixture.swift'),
    ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
   const got=JSON.parse(execFileSync(exe,{input:JSON.stringify(rows),encoding:'utf8',timeout:45000}));
   assert.equal(got.rows,rows.length);assert(got.maxError<1e-12);
   assert.deepEqual([got.completedSteps,got.heldOrFailedRefusals,got.geographicResets,got.settles,got.rendered],[12,13,2,2,false]);
   console.log(JSON.stringify(got));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
