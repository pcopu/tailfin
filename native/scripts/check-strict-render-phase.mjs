import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url)),src=join(native,'Sources','TailfinMetal');
const main=readFileSync(join(src,'main.swift'),'utf8'),phase=readFileSync(join(src,'StrictRenderCloudPhase.swift'),'utf8');
const stock=readFileSync(join(native,'scripts','cloud-launch-phase.mjs'),'utf8');
const start=stock.indexOf('const moveOriginal='),end=stock.indexOf('const operations=',start);
const prefix=stock.indexOf("const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay'");
assert(start>prefix&&prefix>0&&end>start);
const oracle=await import('data:text/javascript;base64,'+Buffer.from(
  stock.slice(0,prefix)+stock.slice(start,end)+'\nexport {reset,styles,moveOriginal,count,requested};'
).toString('base64'));
const {reset,styles,moveOriginal,count,requested}=oracle;
assert.equal(count,6);assert.equal(requested,0.45);
const direct=reset(51.12,9.25,[0,0],styles['golden-cumulus']);
assert(Math.abs(direct.wind[0]-direct.geographic[0]-12)<1e-8);
assert(Math.abs(direct.wind[1]-direct.geographic[1]+8.4)<1e-8);
assert.equal(direct.timePerStep,0.1);
assert(phase.includes('anchor==installed'));
assert(phase.includes('guard !held(chart:chart,origin:origin) else {return .hold}'));
assert(phase.includes('guard needsHistoryReset,!held(chart:chart,origin:origin) else {return false}'));
assert(/let location=anchor\.coordinates\(at:local\),[\s\S]+?LiveCloudCoordinates\(location:location,local:local,renderOrigin:origin,/.test(phase));
assert(/var renderWeatherWind=weatherTravel,renderWeatherHero=weatherHero/.test(main));
assert(/if offlineRenderer != \.strictHDR && invalidateLayerHistory/.test(main));
assert(/if offlineRenderer == \.strictHDR \{invalidateLayerHistory=true\}\s+else \{hdr\?\.resetHistory\(\)\}/.test(main));
assert(/case \.hold:[\s\S]+?return[\s\S]+?if let hdr,let hdrScenePSO[\s\S]+?takeHistoryReset\(chart:strictWeatherChart/.test(main));
// Enumerate the renderer-only consumers of phase-dependent wind and hero.
// A new body or sensor consumer cannot be hidden in these narrow calls.
const lunar=main.match(/strictLunarKey=StrictRenderLunarKey\.select\([\s\S]+?wind:renderWeatherWind,hero:renderWeatherHero,solar:solarAngles\)/);
assert(lunar);
const dryShadow=main.match(/StrictDryCloudShadow\.request\([\s\S]+?hero:renderWeatherHero,basis:basis\)/);
assert(dryShadow);
const strictSolar=main.match(/strictSolarCloudHistory\.stage\(serial:ticket,command:ObjectIdentifier\(command\),[^\n]*[\s\S]+?wind:settings\.wind,hero:renderWeatherHero,solar:appliedSolar\)/);
assert(strictSolar);
const wetNight=main.match(/strictWetNight = \.init\(command:ObjectIdentifier\(command\),drawable:stormDrawable,camera:bridge,\s*solar:solarAngles,phase:strictSolarPhase,chart:strictRenderCloudChart,origin:cloudOrigin,\s*wind:settings\.wind,hero:renderWeatherHero,elapsed:elapsed\)/);
assert(wetNight);
const priorConsumers=main.replace(lunar[0],'').replace(dryShadow[0],'').replace(strictSolar[0],'').replace(wetNight[0],'');
assert.equal((priorConsumers.match(/renderWeatherWind/g)||[]).length,5);
assert.equal((priorConsumers.match(/renderWeatherHero/g)||[]).length,3);
assert(/wind:renderWeatherWind,flashPosition:/.test(main));
assert(/hero:renderWeatherHero,quality:quality/.test(main));
assert(/strictArrival:\.restoredWeather/.test(main));
assert(/strictRenderCloudPhase\.settle\(chart:strictRenderCloudChart,origin:cloudOrigin/.test(main));
assert(/let sample=flight\.position\+SIMD3\(weatherTravel\.x,0,weatherTravel\.y\)[\s\S]+?inCloud=alpineBody \?\? \(coverage>0 \? originalCloudField\.sample\(sample,style:style,coverage:coverage,hero:weatherHero\)/.test(main));
assert(/flight\.step\(\.init\(dt:dt,elapsed:elapsed,weather:weather,inCloud:inCloud,/.test(main));
assert(/case \.hold:[\s\S]+?return\s*\}\s*\}\s*if let hdr,let hdrScenePSO/.test(main));
console.log(JSON.stringify({pinnedResetAndClamp:true,scope:'strict-visual-only',sixClampedWeatherSteps:count,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-render-phase-')));
  try{
    const exe=join(tmp,'fixture');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),join(native,'scripts','strict-render-phase-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:45000});
    const {cases,held,invalidInstall,weatherOnlySettle,baseline,resetConsumedExactlyOnce,restoredChart,rendered}=JSON.parse(
      execFileSync(exe,{encoding:'utf8',timeout:45000}));
    assert.deepEqual([cases.length,held,invalidInstall,weatherOnlySettle,baseline,resetConsumedExactlyOnce,restoredChart,rendered],
                     [24,48,48,24,24,24,24,false]);
    let max=0,windFrames=0;
    const match=(a,b)=>a.forEach((v,i)=>{max=Math.max(max,Math.abs(v-b[i]));assert(Math.abs(v-b[i])<1e-8);});
    for(const row of cases){
      const O=reset(row.latitude,row.longitude,[0,0],styles['golden-cumulus']);
      const phase=row.arrival==='restoredWeather'?O.wind:O.geographic;
      const observed=global=>global.map((x,i)=>x-row.local[i]);
      match(row.initial,observed(phase));match(row.hero,O.hero);
      const operations=row.stepTimes.map((seconds,i)=>({seconds,wind:row.stepWinds.slice(i*2,i*2+2),count:1}));
      operations.push({seconds:requested,wind:[-31.3,17.4],count});
      const steps=moveOriginal(phase,operations);
      steps.slice(0,-1).forEach((x,i)=>match(row.frames.slice(2*i,2*i+2),observed(x)));
      windFrames+=steps.length-1;
      match(row.settleFrame,observed(steps.at(-1)));
    }
    console.log(JSON.stringify({syntheticArrivals:24,windFrames,weatherOnlySettle,baseline,invalidInstall,held,
      resetConsumedExactlyOnce,restoredChart,maxAbsoluteMetres:max,rendered:false}));
  }finally{rmSync(tmp,{recursive:true,force:true});}
}
