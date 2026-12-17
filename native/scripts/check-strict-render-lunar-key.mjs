import {beforeVerifiedStrictWetNight} from './strict-wet-night-source.mjs';
import {beforeVerifiedStrictLunarShafts} from './strict-lunar-shaft-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url)),src=join(native,'Sources','TailfinMetal');
const proof=readFileSync(join(native,'scripts','check-cloud-volume-key.mjs'),'utf8');
const end=proof.indexOf('const marcher=');
assert(end>0);
const script=proof.slice(0,end).replace("const native=fileURLToPath(new URL('../',import.meta.url)),root=join(native,'..');",
  "const native=join(process.cwd(),'native'),root=process.cwd();");
const {runOriginal,unit,moon,smoothstep}=await import('data:text/javascript;base64,'+Buffer.from(
    script+'\nexport {runOriginal,unit,moon,smoothstep};').toString('base64'));
const compare=(el)=>runOriginal({MathUtils:{smoothstep}},unit(moon),{sunElevation:el},
    [Math.cos(el*Math.PI/180),Math.sin(el*Math.PI/180),0],{sunColor:[.55,.34,.23]});
assert.deepEqual(compare(-12).color,[.006,.0115,.021]);
assert(Math.abs(compare(-8).moonlight-0.6064139941690962)<1e-15);
assert.equal(compare(-4).moonlight,0);
const raw=readFileSync(join(src,'CloudRawMetal.swift'),'utf8');
const uniforms=readFileSync(join(src,'CloudGraphInputs.swift'),'utf8');
const pipeline=readFileSync(join(src,'CloudScenePipeline.swift'),'utf8');
const main=readFileSync(join(src,'main.swift'),'utf8');
assert.match(raw,/const float3 amber=u\.solarColor.xyz/);
assert.match(raw,/const float cosine=dot\(dir,u\.sun.xyz\)/);
assert.match(uniforms,/volumeLightDirection:volumeKey\.map \{vec\(\$0\.direction,1\)\}/);
assert.match(pipeline,/let volumeDirection=sourceKey\?\.direction \?\? sun/);
assert.match(pipeline,/shape:shape, sun:volumeDirection/);
assert.match(main,/sourceVolumeKey:sourceCloudVolumeKey \|\| sourcePackedLunarCloudShadow \|\| strictLunarKey != nil/);
assert.match(main,/sharedCache:wantsWaterReflection \|\| wantsCloudSurface \|\| localOcean \|\| harborRenderer != nil/);
assert.match(main,/strictLunarKey==nil \|\| strictLunarKey==work\.volumeKey/);
const parent='9aa519decdfa43c4bf4e5b6e9bfce9ef26352b52';
const older=n=>execFileSync('git',['show',parent+':native/Sources/TailfinMetal/'+n+'.swift'],{encoding:'utf8'});
assert.equal(beforeVerifiedStrictLunarShafts(main),older('main'));
for(const [from,to] of [
 ['weatherEffects:layers.weatherEffects,cockpit:cockpit,rawCoverage:rawCoverage,altitude:bridge.eye.y',
  'weatherEffects:false,cockpit:cockpit,rawCoverage:rawCoverage,altitude:bridge.eye.y'],
 ['rainColumn:Float(shaftAtmosphere.rain),imc:Float(shaftAtmosphere.imc)',
  'rainColumn:0,imc:Float(shaftAtmosphere.imc)'],
 ['var presentedLight=0.0','var presentedLight=0.1'],
]) {
 assert(main.includes(from));
 assert.throws(()=>assert.equal(beforeVerifiedStrictLunarShafts(main.replace(from,to)),older('main')));
}
for(const name of ['CloudRawMetal','CloudGraphInputs','CloudScenePipeline','CloudRenderGraph','CloudNativeCaches',
 'CloudTemporalMetal','CloudCompositeMetal','PrecipitationMetal','StrictCloudStormGlow']){
 const actual=readFileSync(join(src,name+'.swift'),'utf8');
 const historical=['CloudScenePipeline','CloudNativeCaches'].includes(name)?beforeVerifiedStrictWetNight(actual,name):actual;
 assert.equal(historical,older(name));
}
const strict=readFileSync(join(src,'StrictRenderLunarKey.swift'),'utf8');
assert.match(raw,/const float span=end-start,rainColumn=u.history.y;\s*if\(span<=240 \|\| \(u.sun.y<= -0.07f && rainColumn<=0\)\) return float4\(0,0,0,1\)/);
assert.match(raw,/if\(u.optical.x>0 && airEnd>airStart\+240 && u.history.w<0.05f\)/);
assert.match(raw,/float4 tailfinAirShafts[\s\S]+?const float3 key=tailfinVolumeLightDir\(u\)/);
assert.match(uniforms,/sun:vec\(sun,env.skyCover\)/);
assert.match(uniforms,/history:SIMD4\(0,Float\(env.rain\),Float\(c.lightning\),Float\(env.imc\)\)/);
assert.match(main,/let shaftAtmosphere=FlightAtmosphere\(weather:weather,cloudsVisible:layers.clouds,\s*weatherEffects:layers.weatherEffects,cockpit:cockpit,rawCoverage:rawCoverage,altitude:bridge.eye.y,\s*sunElevation:solarAngles.x,styleOverride:renderCloudStyle\)/);
assert.match(main,/return \.init\(sunY:Float\(Daylight.direction\(for:solarAngles\).y\),\s*rainColumn:Float\(shaftAtmosphere.rain\),imc:Float\(shaftAtmosphere.imc\)\)/);
assert.match(main,/coverage:rawCoverage,visible:layers.clouds,cockpit:cockpit,weatherEffects:layers.weatherEffects,inCloud:visualCloud,[\s\S]+?styleOverride:renderCloudStyle/);
assert.match(strict,/words.sunY==Float\(Daylight.direction\(for:solar\).y\),words.excludesShafts/);
assert.match(strict,/return imc>=0.05 \|\| \(sunY<=\(-0.07\) && rainColumn<=0\)/);
const F=Math.fround,sunY=e=>F(Math.sin(e*Math.PI/180));
assert(sunY(-4.01)>F(-0.07) && sunY(-4.02)<=F(-0.07));
const shaftVisible=(e,rain,imc)=>F(imc)<F(0.05) && !(sunY(e)<=F(-0.07)&&F(rain)<=0);
assert(shaftVisible(-4.01,0,0) && shaftVisible(-8,0.74,0) && shaftVisible(-8,0.92,0));
assert(!shaftVisible(-4.02,0,0) && !shaftVisible(-8,0,0) && !shaftVisible(-8,1,1));

console.log(JSON.stringify({directAtNight:compare(-12).color,amplitudeAtMinus8:compare(-8).moonlight,
  sourceTerminator:-4,firstDryCounterexamples:[-4.01,-4.02],wetMoonNegative:[-8,0.74,0.92],
  strictCloudOnly:true,unchangedSolarShafts:true,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const temp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-lunar-')));
  try {
    const exe=join(temp,'run');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),join(src,'StrictRenderLunarKey.swift'),
      join(native,'scripts','strict-render-lunar-key-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
    const {rows,wiringCombinations,admitted,refusals,lightOnlyRefreshes,cacheFailures,busyControls,shaftWordRows,weatherEffectRows,assemblyRefusals,rendered}=JSON.parse(
      execFileSync(exe,{encoding:'utf8',timeout:45000}));
    assert.deepEqual([rows.length,wiringCombinations,admitted,refusals,lightOnlyRefreshes,cacheFailures,busyControls,shaftWordRows,weatherEffectRows,assemblyRefusals,rendered],
      [17,256,1,11,4,1,2,512,120,3,false]);
    let maxError=0,moonCases=0;
    for(const row of rows){
      const expected=compare(row.elevation);
      const eligible=expected.moonlight>0&&sunY(row.elevation)<=F(-0.07);
      assert.equal(row.direction!==undefined,eligible);
      if(eligible){
        const source=[expected.moonlight,...expected.direction,...expected.color];
        moonCases++;
        [row.amplitude,...row.direction,...row.color].forEach((v,i)=>{
          maxError=Math.max(maxError,Math.abs(v-source[i]));assert(Math.abs(v-source[i])<1e-15);
        });
      }
    }
    assert.equal(moonCases,8);
    console.log(JSON.stringify({cases:rows.length,wiringCombinations,admitted,refusals,moonCases,maxError,
      lightOnlyRefreshes,cacheFailures,busyControls,shaftWordRows,weatherEffectRows,assemblyRefusals,rendered:false}));
  }finally{rmSync(temp,{recursive:true,force:true});}
}
