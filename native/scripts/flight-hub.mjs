import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes} from 'node:module';
import {values} from './emit-flight-hub-locales.mjs';
const read=p=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+p],{encoding:'utf8'});
const bare=s=>stripTypeScriptTypes(s,{mode:'strip'}).replace(/^import\b[^;]*;\s*$/gm,'').replaceAll('export ','');
const original=new Function(bare(read('src/i18n/language.ts'))+';return {LANGUAGE_NAMES,resolveLocale,isLocale};')();
const weather=new Function(bare(read('src/config/weather.presets.ts'))+';return {WEATHER_OPTIONS,TIME_OF_DAY_PRESETS};')();
const replay='native/.build/debug/TailfinReplay',metal='native/.build/debug/TailfinMetal';
const result=JSON.parse(execFileSync(replay,['--flight-hub-source']));
assert.deepEqual(result.strings,values());
assert.deepEqual(result.tags,Object.keys(original.LANGUAGE_NAMES));assert.deepEqual(result.names,Object.values(original.LANGUAGE_NAMES));
const tabs=read('src/ui/menu/FlightMenu.tsx').match(/const tabs = \[([\s\S]*?)\] as const;/)[1];
assert.deepEqual(result.tabs,[...tabs.matchAll(/\['([^']+)'/g)].map(m=>m[1]));
assert.deepEqual(result.surfaces,[['flight','conditions','graphics'],['flight','conditions','audio','graphics','album']]);
assert.deepEqual(result.weather,weather.WEATHER_OPTIONS.map(v=>v.id));
assert.deepEqual(result.daylight,Object.fromEntries(weather.TIME_OF_DAY_PRESETS.map(v=>[v.id,[v.sunElevation,v.sunAzimuth]])));
const flight=read('src/ui/menu/FlightOptions.tsx');
assert.deepEqual(result.rates,JSON.parse(flight.match(/const speeds = (\[[^\]]+\])/)[1]));
assert(flight.includes('viewportControls.setTimeScale(1)'));
const clock=read('src/engine/three/ThreeWebGPUViewport.tsx').match(/const dt = (vp.paused[^;]+);/)[1];
const originalStep=new Function('vp','rawDeltaMs','return '+clock);
assert.equal(result.rateSteps.length,110);
for(const [seconds,timeScale,paused,dt] of result.rateSteps)
  assert.equal(dt,originalStep({paused:!!paused,timeScale},seconds*1000));
const cases=[[],['zh'],['zh-HK'],['zh-MO'],['zh-Hant-CN'],['zh-Hans-TW'],['pt-PT','es'],
  ['en_US','fr-FR'],['ru-u-ca-gregory'],['zh-u-ca-gregory'],['de-de','fr'],['??','ko-KR'],
  ['de-1901-1901','ja'],['en-a-ab-a-aa','ko'],['zh-x-test'],['eng','pl'],['zho-TW'],['cmn-Hant'],
  ['iw','fr'],['no','it'],['zh-latn-MO'],['x-private','ja'],['en-','nl']];
for(const tag of result.tags)cases.push([tag],[tag+'-x-tailfin']);
let count=0;
for(const list of cases)for(const saved of ['auto','ja','invalid']){
  const result=execFileSync(replay,['--flight-hub-language',saved,...list],{encoding:'utf8'}).trim();
  assert.equal(result,original.isLocale(saved)?saved:original.resolveLocale(list),`${saved} / ${list}`);
  count++;
}
const at=read('src/app/scene-director.ts');
const originalSun=at.slice(at.indexOf('  const setTimeOfDay ='),at.indexOf('  const setCloudCoverage ='));
const getSun=new Function('THREE','SOLAR_MIN_DEG','SOLAR_MAX_DEG','syncParams','stepSimulation','state',
  bare(originalSun)+';return setTimeOfDay;');
const solar=[];const setter=getSun({MathUtils:{clamp:(x,m,M)=>Math.max(m,Math.min(M,x))}},-12,65,p=>solar.push([p.sunElevation,p.sunAzimuth]),()=>{}, {lastElapsed:0});
for(const x of [-100,-12,0,12,65,320])for(const y of [-721,-360,-60,0,359,360,720.5])setter(x,y);
assert.equal(result.solar.length,solar.length);
for(let i=0;i<solar.length;i++)for(let j=0;j<2;j++)assert.equal(result.solar[i][j],solar[i][j]);
const folder=mkdtempSync(join(tmpdir(),'tailfin-hub-language-')),file=join(folder,'settings.json');
try {
  writeFileSync(file,'{"turnResponse":"quick","autoLevel":false,"reduceFlashes":true}');
  assert.equal(execFileSync(metal,['--flight-language',file,'zh-TW'],{encoding:'utf8'}).trim(),'zh-TW');
  assert.deepEqual(JSON.parse(readFileSync(file)),{turnResponse:'quick',autoLevel:false,reduceFlashes:true,language:'zh-TW',version:1});
  assert.notEqual(spawnSync(metal,['--flight-language',file,'unsupported']).status,0);
  assert.equal(execFileSync(metal,['--flight-language',file,'auto'],{encoding:'utf8'}).trim(),'auto');
  assert.equal(JSON.parse(readFileSync(file)).language,undefined);
  const choice=(...args)=>execFileSync(metal,['--flight-render-quality',file,...args],{encoding:'utf8'}).trim();
  assert.equal(choice(),'default');
  for(const mode of ['auto','performance','balanced','high','ultra']) {
    assert.equal(choice(mode),mode);assert.equal(choice(),mode);
    assert.equal(JSON.parse(readFileSync(file)).quality,mode);
  }
  assert.notEqual(spawnSync(metal,['--flight-render-quality',file,'unknown']).status,0);
  assert.equal(choice(),'ultra');
  assert.equal(choice('default'),'default');
  assert.equal(JSON.parse(readFileSync(file)).quality,undefined);
}finally{rmSync(folder,{recursive:true,force:true});}
console.log(`Native Flight Hub: ${count} pinned language decisions, ${Object.values(result.strings).reduce((n,v)=>n+Object.keys(v).length,0)} exact menu strings, 42 solar choices, 110 simulation clock cases and original tab/weather order.`);
