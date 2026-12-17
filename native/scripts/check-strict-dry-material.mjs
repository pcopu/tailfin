import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url)),src=join(native,'Sources','TailfinMetal');
const read=f=>readFileSync(join(src,f),'utf8');
const main=read('main.swift'),dry=read('StrictOfflineDryMaterial.swift');

// Resolve the only macros at issue without starting a compiler. Compare
// the earlier staged semantics to the proposed single-definition assembly.
const normals=read('PairedTerrainNormalMetal.swift');
const normalSource=normals.match(/static let source="""\n([\s\S]+?)\n    """/)[1].split('\n').map(x=>x.replace(/^    /,''));
const disabled=normals.match(/static let disabled="([^"\\]+)\\n"/)[1];
assert(normals.includes('.prefix {!$0.hasPrefix("#define ")}'));
const newSampling=normalSource.slice(0,normalSource.findIndex(x=>x.startsWith('#define ')));
const assemble=lines=>{
  const macros=new Map(),body=[];let duplicate=0;
  for(const line of lines){
    const m=line.match(/^#(define|undef) (\w+)(?: (.*))?$/);
    if(!m){body.push(line);continue;}
    if(m[1]==='undef'){macros.delete(m[2]);continue;}
    if(macros.has(m[2]) && macros.get(m[2])!==(m[3]??'')) duplicate++;
    macros.set(m[2],m[3]??'');
  }
  return {macros:[...macros],body,duplicate};
};
const oldAssembly=assemble([disabled,...normalSource,'#undef TAILFIN_PAIRED_TERRAIN_NORMALS','#undef PAIRED_TERRAIN_NORMAL_ARGS',disabled]);
const strictAssembly=assemble([disabled,...newSampling]);
assert.equal(oldAssembly.duplicate,1);
assert.deepEqual(strictAssembly,{...oldAssembly,duplicate:0});
assert.deepEqual(strictAssembly.macros,[['PAIRED_TERRAIN_NORMAL_ARGS','']]);
const dryArm=main.match(/else if strictDryMaterial \{([\s\S]+?)\n        \} else if sourcePairedLand/)[1];
assert(dryArm.includes('PairedTerrainNormalMetal.samplingOnly'));
assert(!dryArm.includes('PAIRED_TERRAIN_NORMAL_ARGS'));
assert(/else if sourcePairedLand \|\| ridgeWaterReceiver \{\s*normals=PairedTerrainNormalMetal.source/.test(main));
assert(/else if sourceTerrainNormals \{normals=PairedTerrainNormalMetal.source\}/.test(main));
const shade=main.slice(main.indexOf('float3 land=landPhoto*light;'),main.indexOf('#ifdef TAILFIN_POLAR_LAND_MATERIAL',main.indexOf('float3 land=landPhoto*light;')));
const gate=shade.match(/const bool dryAdmitted=(p\.surface\.x>[^;]+);/)?.[1];
assert(gate);
const transport=read('TerrainAerialMetal.swift');
const material=shade.slice(shade.indexOf('&& strictDryPositive'));
assert(/strictDryPositive[\s\S]+?land=dryLand;\s*#ifdef TAILFIN_STRICT_DRY_AERIAL[\s\S]+?land=terrainAerial\(land,s.world,strictDryAir,s.coastal.z\);\s*#endif\s*\}/.test(material));
assert.equal(shade.match(/terrainAerial\(land,s.world,strictDryAir,s.coastal.z\)/g).length,1);
assert(/let dryAerial=strictDryMaterial && strictDryAerial && !sourceTerrainAerial/.test(main));
assert(/let aerial=sourceTerrainAerial \? TerrainAerialMetal.enabled : TerrainAerialMetal.disabled/.test(main));
assert(/static let strictDrySource = math/.test(transport));
assert(/#define TERRAIN_AERIAL\(color,s\) \(color\)/.test(transport));
assert(/strictDryPSO != nil,!sourceTerrainAerial,\s*let haze=try\? makeScene\(false,false,strictDry:true,strictAerial:true\)/.test(main));
assert(/if let strictDryAerialPSO,let atmosphere=strictBackground,[\s\S]+?globalAerial:sourceTerrainAerial,[\s\S]+?else \{bindDry\(strictDryAerialPSO,photoOption:strictDryPhotoAerialPSO\)\}\s*TerrainAerialMetal.bind\(encoder,sky:atmosphere.radiance\)[\s\S]+?else \{bindDry\(strictDryPSO,photoOption:strictDryPhotoPSO\)\}/.test(main));
const positive=dry.match(/return (a\.x==[^;]+);/)?.[1];
assert(positive);
assert(dry.includes('const float2 q=uv*size-.5f;'));
assert(dry.includes('if(any(q<0.f)||any(q>=size-1.f)) return false;'));
assert(dry.includes('const uint2 lo=uint2(floor(q));'));
assert(dry.includes('a=mask.read(lo).rg,b=mask.read(lo+uint2(1,0)).rg;'));
assert(dry.includes('c=mask.read(lo+uint2(0,1)).rg,d=mask.read(lo+uint2(1,1)).rg;'));
const js=s=>s.replaceAll(/(\d+\.?\d*)f\b/g,'$1');
const vote=new Function('a','b','c','d','return '+js(positive)+';');
const eligible=new Function('p','s','dryHeight','strictDryPositive','strictDryMask','return '+js(gate)+';');
const tags=[{x:0,y:1},{x:1,y:1},{x:0,y:0},{x:.0001,y:1}];
let dryChanged=0,baselineRetained=0,aerialApplied=0,aerialExcluded=0;
const dryCases=tags.length**4;
for(let q=0;q<dryCases;q++){
  const t=[q%4,(q>>2)%4,(q>>4)%4,(q>>6)%4].map(i=>tags[i]);
  const seen=vote(...t);assert.equal(seen,q===0);
  for (const bounds of [[-1,10],[1023,1],[1,1023],[2,8],[19,31]]) {
    const valid=bounds.every(x=>x>=0&&x<1023);
    for (const [paired,visible,apron,h] of [[1,1,0,90],[1,1,0,38],[1,1,0,37.999],[0,1,0,110],[1,0,0,110],[1,1,1,110]]) {
      const on=eligible({surface:{x:paired},ocean:{x:visible},grid:null},{coastal:{z:apron},world:{xz:bounds}},
        h,()=>valid&&seen,null),want=valid&&q===0&&paired===1&&visible===1&&apron===0&&h>=38;
      assert.equal(on,want);
      // An abstract source dry radiance witness is changed only if the actual
      // emitted branch selects it. This is not a numeric material or GPU test.
      const base=0.125,source=0.28;
      if(on){assert.notEqual(on?source:base,base);dryChanged++;}
      else{assert.equal(on?source:base,base);baselineRetained++;}

      for(let flags=0;flags<8;flags++){
        const requested=(flags&1)!==0,hasInputs=(flags&2)!==0,broad=(flags&4)!==0;
        const compilerOwnsDryAerial=requested&&!broad;
        const shaderHasAerial=compilerOwnsDryAerial&&hasInputs;
        let times=0,value=on?source:base;
        if(on&&shaderHasAerial){times++;value*=.81;}
        // The older broad pass, when selected, remains the sole pass.
        assert((broad?1:0)+times<=1);
        if(times){assert.equal(flags,3);assert.notEqual(value,source);aerialApplied++;}
        else{assert.equal(value,on?source:base);aerialExcluded++;}
      }
    }
  }
}
assert.deepEqual([dryChanged,baselineRetained],[4,7676]);
assert.deepEqual([aerialApplied,aerialExcluded],[4,61436]);
assert(/if offlineRenderer == \.strictHDR,let folder=worldDirectory,let source=worldInput,let opening=worldInitial/.test(main));
assert(/StrictOfflineDryMaterial\.load\(folder,anchor:source\.anchor,snapshot:opening\)/.test(main));
assert(/strictDryPair != nil,let material=try\? makeScene\(false,false,strictDry:true\)/.test(main));
assert(main.includes('strictDryPSO=try? pso("terrain","hdrLandscape",in:material.0)'));
assert(main.includes('hdrScenePSO=try pso("terrain","hdrLandscape")'));
assert(/strictHDR:offlineRenderer == \.strictHDR,[\s\S]+?sameResources:dry\.heights === samples && dry\.heights === surface\.heights && dry\.photo === surface\.color,[\s\S]+?matchesGrid\(anchor:anchor,mesh:surface\.snapshot\.mesh\)/.test(main));
assert(/if useLegacy \{\s*if offlineRenderer.frame\(hdrEncoded:false\) == \.withhold \{[^}]*return/.test(main));
assert.match(main,/func bindDry\(_ baseline:MTLRenderPipelineState,photoOption:MTLRenderPipelineState\?\)[\s\S]+?else \{encoder.setRenderPipelineState\(baseline\)\}/);
console.log(JSON.stringify({classificationArms:dryCases,exactMaskBranchDryChanged:dryChanged,exactBaselineSelections:baselineRetained,singleAerialSelections:aerialApplied,untouchedOrDryOnlyAerialControls:aerialExcluded,layoutAndRendererSeparation:true,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const dir=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-dry-')));
  try{
    const exe=join(dir,'fixture');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),
      '-I',join(native,'Sources','CZlib'),'-o',exe,join(src,'StrictOfflineDryMaterial.swift'),
      join(native,'scripts','strict-dry-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:45000});
    const result=JSON.parse(execFileSync(exe,[dir],{encoding:'utf8',timeout:45000}));
    assert.deepEqual(result,{exactSyntheticPair:true,preservesInputFiles:true,unsafeOrIncompatibleRefused:28,drawArms:64,admitted:1,aerialArms:16,aerialAdmitted:1,aerialInputRefusals:5,rendered:false});
    console.log(JSON.stringify(result));
  }finally{rmSync(dir,{recursive:true,force:true});}
}
