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
console.log(JSON.stringify({directAtNight:compare(-12).color,amplitudeAtMinus8:compare(-8).moonlight,
  terminator:-4,strictCloudOnly:true,unchangedSolarShafts:true,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const temp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-lunar-')));
  try {
    const exe=join(temp,'run');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),join(src,'StrictRenderLunarKey.swift'),
      join(native,'scripts','strict-render-lunar-key-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
    const {rows,wiringCombinations,admitted,refusals,lightOnlyRefreshes,cacheFailures,busyControls,rendered}=JSON.parse(
      execFileSync(exe,{encoding:'utf8',timeout:45000}));
    assert.deepEqual([rows.length,wiringCombinations,admitted,refusals,lightOnlyRefreshes,cacheFailures,busyControls,rendered],
      [17,256,1,11,3,1,2,false]);
    let maxError=0,moonCases=0;
    for(const row of rows){
      const expected=compare(row.elevation);
      assert.equal(row.direction!==undefined,expected.moonlight>0);
      if(expected.moonlight>0){
        const source=[expected.moonlight,...expected.direction,...expected.color];
        moonCases++;
        [row.amplitude,...row.direction,...row.color].forEach((v,i)=>{
          maxError=Math.max(maxError,Math.abs(v-source[i]));assert(Math.abs(v-source[i])<1e-15);
        });
      }
    }
    assert.equal(moonCases,10);
    console.log(JSON.stringify({cases:rows.length,wiringCombinations,admitted,refusals,moonCases,maxError,
      lightOnlyRefreshes,cacheFailures,busyControls,rendered:false}));
  }finally{rmSync(temp,{recursive:true,force:true});}
}
