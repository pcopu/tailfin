import {beforeVerifiedStrictLunarShafts} from './strict-lunar-shaft-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url)),src=join(native,'Sources','TailfinMetal');
const existing=readFileSync(join(native,'scripts','check-cloud-turrets.mjs'),'utf8');
const sourceEnd=existing.indexOf('const rows=[];');assert(sourceEnd>0);
const base=existing.slice(0,sourceEnd)+'\nexport {factory};';
const {factory}=await import('data:text/javascript;base64,'+Buffer.from(base).toString('base64'));
const guide=(coverage,n)=>Array.from({length:n},()=>['golden-cumulus',coverage,0.45]);
const top=factory([['golden-cumulus',0.51,0],...guide(.95,6),...guide(.95,100),...guide(.51,6)]).map(row=>row[1]);
const observed=[top[0],top[6],top[106],top[112]];
assert(Math.abs(observed[1]-11009.913867364721)<1e-10);
assert(Math.abs(observed[2]-11400)<1e-9);
assert(Math.abs(observed[3]-8790.086132635279)<1e-10);
const main=readFileSync(join(src,'main.swift'),'utf8');
const phase=readFileSync(join(src,'StrictRenderCloudPhase.swift'),'utf8');
const pipeline=readFileSync(join(src,'CloudScenePipeline.swift'),'utf8');
assert.match(main,/var renderCloudStyle=adjustedStyle/);
assert.match(main,/renderCloudStyle=strictRenderCloudPhase.renderStyle\(chart:strictWeatherChart,origin:cloudOrigin,weather:weather\)/);
assert.match(main,/styleOverride:renderCloudStyle,cockpitWispsForward/);
assert.equal((beforeVerifiedStrictLunarShafts(main).match(/renderCloudStyle/g)||[]).length,3);
assert.equal((main.match(/renderCloudStyle/g)||[]).length,4);
assert.match(main,/let shaftAtmosphere=FlightAtmosphere\(weather:weather,[\s\S]+?sunElevation:solarAngles.x,styleOverride:renderCloudStyle\)\s*return \.init\(sunY:[^\n]+\s*rainColumn:Float\(shaftAtmosphere.rain\),imc:Float\(shaftAtmosphere.imc\)\)/);
assert.match(phase,/guard !held\(chart:chart,origin:origin\) else \{return \.hold\}/);
assert.match(phase,/old.column.advance\(column,seconds:seconds,wind:wind\)/);
assert.match(pipeline,/drawable.device === base.device,strictCameraSerial<UInt64.max/);
assert.match(pipeline,/if c.weather == \.goldenCumulus,c.styleOverride != nil \|\| c.coverage>0.72 \{\s*guard targets.transform == \.nativeLinear,bloom==nil,\s*let top=StrictRenderCloudColumn\.encodedGoldenTop\(c.style\) else \{return nil\}\s*columnTop=top\s*\} else \{\s*guard c.styleOverride==nil else \{return nil\}/);
console.log(JSON.stringify({pinnedTop:observed,strictRenderOnly:true,otherOverridesStillRefused:true,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const temporary=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-turret-')));
  try {
    const exe=join(temporary,'runner');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),
      join(native,'scripts','strict-render-cloud-column-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
    const {operations,holds,heldSettles,untouchedWind,disableControls,rendered}=JSON.parse(
      execFileSync(exe,{encoding:'utf8',timeout:45000}));
    assert.deepEqual([operations.length,holds,heldSettles,untouchedWind,disableControls,rendered],[131,20,20,112,6,false]);
    const ref=factory(operations.map(r=>[r.weather,r.raw,r.seconds]));
    let checked=0,max=0;
    for(const [i,row] of operations.entries()){
      if(row.top===0)continue;
      const error=Math.abs(row.top-ref[i][1]);max=Math.max(max,error);assert(error<1e-8);
      checked++;
    }
    assert.equal(checked,111);
    console.log(JSON.stringify({checked,ticks:operations.length,maxMetres:max,holds,heldSettles,untouchedWind,disableControls,rendered:false}));
  }finally{rmSync(temporary,{recursive:true,force:true});}
}
