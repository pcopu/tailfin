import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const located='native/Sources/TailfinMetal/';
const shader=readFileSync(located+'TerrainImageTapsMetal.swift','utf8');
const host=readFileSync(located+'main.swift','utf8');
const capture=readFileSync(located+'TerrainCascadeMetal.swift','utf8');
const original=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/terrain/terrain-imagery.ts'],{encoding:'utf8'});
for(const expr of ['dFdx(uv).mul(0.84)','dFdy(uv).mul(0.84)','max(abs(dx), abs(dy)).mul(1.15)','vec2(1.2 / texSize)','vec2(6 / texSize)','texture(tex, at).grad(dx, dy).rgb'])assert.ok(original.includes(expr),expr);
const taps=shader.slice(shader.indexOf('TerrainImageTaps terrainAtlasTaps('),shader.indexOf('float3 terrainOuterTint('));
assert.match(taps,/max_anisotropy\(16\)/);
assert.match(taps,/dx=dfdx\(uv\)\*\.84f,dy=dfdy\(uv\)\*\.84f/);
assert.match(taps,/clamp\(max\(abs\(dx\),abs\(dy\)\)\*1\.15f,1\.2f\/size,6\.f\/size\)/);
assert.match(taps,/image\.sample\(sampleAtlas,q,gradient2d\(dx,dy\)\)\.rgb/);
assert.match(taps,/BASE_TAP\(uv\),n=BASE_TAP\(uv-oy\),s=BASE_TAP\(uv\+oy\),e=BASE_TAP\(uv\+ox\),west=BASE_TAP\(uv-ox\)/);
const fragment=host.slice(host.indexOf('fragment half4 hdrLandscape('),host.indexOf('fragment half4 landscape('));
assert.match(fragment,/terrainAtlasTaps\(uv,p\.grid\.w,fixedFarPhoto\)/);
assert.ok(fragment.indexOf('terrainAtlasTaps(fixedMidUV,rings.mid.w,fixedMidPhoto)')<fragment.indexOf('if(wMid>0.f)'));
assert.ok(fragment.indexOf('terrainAtlasTaps(fixedDetailUV,rings.detail.w,fixedDetailPhoto)')<fragment.indexOf('if(wDetail>0.f)'));
assert.match(fragment,/const TerrainImageTaps mid=fixedMid;\s*#else/);
assert.match(fragment,/const TerrainImageTaps detail=fixedDetail;\s*#else/);
assert.match(fragment,/captureWaterClass\(packed,capturePhoto,far.center,baseWeight,tropical,slope,snow,mapped,wMid\)/);
assert.match(host,/let hasTierSourceArm=hasFixedSourceArm \|\| rollingTerrainNormals \|\| rollingPhotoMips/);
assert.match(host,/else if hasTierSourceArm \{\s+let staged=try makeScene\(wanted\.0,wanted\.1,true\)/);
assert.match(host,/let surface,surface.heights===samples,let terrainCascade,\s+let far=surface.photography,let mid=terrainCascade.mid\?\.photography,let detail=terrainCascade.detail\?\.photography/);
assert.match(host,/zip\(\[far,mid,detail\],TerrainImageTapsMetal.fixedMipSlots\)/);
assert.match(host,/SurfaceMetal\(rings.far.surface,gpu:gpu,sourcePhotography:self.tierPhotoMips\)/);
assert.match(host,/TerrainCascadeMetal\(rings,gpu:gpu,sourcePhotography:self.tierPhotoMips,/);
assert.match(capture,/mid=try oldMid.relocated\(nextMid.surface,gpu:gpu\)/);
assert.match(capture,/mid=try rings.mid.map \{try SurfaceMetal\(\$0.surface,gpu:gpu,sourcePhotography:sourcePhotography\)\}/);
assert.match(capture,/detail=try rings.detail.map \{try SurfaceMetal\(\$0.surface,gpu:gpu,sourcePhotography:sourcePhotography\)\}/);
const dir=mkdtempSync(join(tmpdir(),'tailfin-fixed-mips-'));
try {
  const main=join(dir,'main.swift'),probe=join(dir,'probe');
  writeFileSync(main,`precondition(TerrainImageTapsMetal.fixedMipSlots==[32,33,34])
let sizes:[Int?]=[nil,97,129,257,258]
for flags in 0..<16 {for far in sizes {for mid in sizes {for detail in sizes {
    let hdr = (flags & 1) != 0, source = (flags & 2) != 0, biome = (flags & 4) != 0, other=(flags & 8) != 0
    let selected=TerrainImageTapsMetal.admitsFixedSampling(hdr:hdr,sourceClouds:source,biome:biome,far:far,mid:mid,detail:detail,otherSource:other)
    print(selected ? "1":"0")
}}}}
`);
  execFileSync('swiftc',[located+'TerrainImageTapsMetal.swift',main,'-o',probe]);
  const seen=execFileSync(probe).toString().trimEnd().split('\n'),expected=[];
  const sizes=[null,97,129,257,258];
  for(let flags=0;flags<16;flags++)for(const far of sizes)for(const mid of sizes)for(const detail of sizes)
    expected.push(flags===7&&[far,mid,detail].every(x=>x===129||x===257)?'1':'0');
  assert.deepEqual(seen,expected);
  console.log(`${seen.length} fixed-tier admissions, ${seen.filter(x=>x==='1').length} complete valid size triplets; actual shader global gradients, source five taps and exact independent host bindings. No Apple/GPU claims.`);
} finally {rmSync(dir,{recursive:true,force:true});}
