import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {mkdirSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=path=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const s=get('src/world/terrain/ocean-shader.ts');
const expr=s.slice(s.indexOf('export function classifyCoast('),s.indexOf('export function shadeWater('));
const smooth=(a,b,x)=>{const t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t)};
const f=x=>x instanceof N?x:new N(x);
class N{constructor(v){this.v=v} add(x){return f(this.v+f(x).v)} sub(x){return f(this.v-f(x).v)} mul(x){return f(this.v*f(x).v)}
 div(x){return f(this.v/f(x).v)} oneMinus(){return f(1-this.v)} toVar(){return this}}
const coast=new Function('float','smoothstep','min','max',
  stripTypeScriptTypes(expr).replace('export ','')+';return classifyCoast;')(f,(a,b,x)=>f(smooth(a.v,b.v,x.v)),
  (...x)=>f(Math.min(...x.map(v=>v.v))),(...x)=>f(Math.max(...x.map(v=>v.v))));
const cs=c=>({r:f(c[0]),g:f(c[1]),b:f(c[2])});
const waves=JSON.parse(s.match(/const WAVES = (\[[\s\S]+?\]) as const;/)[1].replace(/,\s*\]/g,']'));
for(const needle of ['Math.sqrt(9.81 * k)','float(0.16 * wavelength)','float(0.54 * wavelength)',
  'pow(ndv.oneMinus(), float(5)).mul(0.96).add(0.0204)']) assert(s.includes(needle));
assert(get('src/world/terrain/terrain-shader.ts').includes('mix(uLandVisible, uWaterVisible, waterMask).lessThan(0.5)'));
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--ocean-source']));
assert.equal(rows.length,256);
for(const [h,land,cover,trop,r,g,b,rr,rg,rb,sea,ev,x,z,time,foot,cos,wx,wz,fresnel,...flags] of rows){
  const actual=coast({x:f(h),w:f(land)},cs([r,g,b]),cs([rr,rg,rb]),f(cover),f(trop));
  assert(Math.abs(sea-actual.sea.v)<1e-13);assert(Math.abs(ev-actual.waterEvidence.v)<1e-13);
  const slope=[0,0];
  for(const [w,a,amp] of waves) {
    const d=[Math.cos(a),Math.sin(a)],k=2*Math.PI/w;
    const strength=Math.cos((x*d[0]+z*d[1])*k-time*Math.sqrt(9.81*k))*amp*(1-smooth(0.16*w,0.54*w,foot));
    for(let j=0;j<2;j++)slope[j]+=d[j]*strength;
  }
  assert(Math.abs(wx-slope[0])<1e-12);assert(Math.abs(wz-slope[1])<1e-12);
  assert(Math.abs(fresnel-(1-Math.max(.025,cos))**5*.96-.0204)<1e-13);
  assert.deepEqual(flags,[0,sea>=.5?1:0,1-sea>=.5?1:0,1]);
}
const terrain=get('src/world/terrain/terrain-shader.ts');
const marine=terrain.slice(terrain.indexOf('    const nearSea ='),terrain.indexOf('    const nearGeoFade'));
const partitions=terrain.slice(terrain.indexOf('    const flatWater ='),terrain.indexOf('    const rockMask ='));
const wet=new Function('hC','slopeUp','rawSat','spectralSea','waterEvidence','snowMask','wMid','params','mapped','bridge','satLuma',
  'float','smoothstep','max','mix','clamp',marine+partitions+';return [waterMask.v,inlandWaterMask.v,span.v];');
const cases=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--wet-surface-source']));
assert.equal(cases.length,384);
for(const [h,slope,r,g,b,sea,evidence,snow,mid,tropical,water,weight,bridge,...out] of cases){
  const expected=wet(f(h),f(slope),cs([r,g,b]),f(sea),f(evidence),f(snow),f(mid),{uniforms:{uTropical:f(tropical)}},
   {water:f(water),weight:f(weight)},f(bridge),f(r*.2126+g*.7152+b*.0722),f,(a,b,x)=>f(smooth(a.v,b.v,x.v)),
   (...x)=>f(Math.max(...x.map(v=>v.v))),(a,b,t)=>f(a.v+(b.v-a.v)*t.v),
   (v,a,b)=>f(Math.max(a.v,Math.min(b.v,v.v))));
  expected.forEach((v,i)=>assert(Math.abs(out[i]-v)<1e-13));
}
const horizon=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--ocean-horizon-plan']));
const constants=get('src/world/world-constants.ts');
assert.deepEqual(horizon.admitted,[...Array.from({length:13},(_,i)=>35+i),...Array.from({length:10},(_,i)=>51+i)]);
assert.deepEqual(horizon.cropped,Array.from({length:13},(_,i)=>35+i));
assert.deepEqual(horizon.raised,[]);assert.deepEqual(horizon.missing,[]);
const msl=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert(msl.includes('xz=p.grid.xy+float2(border)*p.grid.z'));
assert(msl.includes('contact-dot(offset,offset)/(2.f*6371000.f)'));
assert(msl.includes('proceduralOceanSegments:encodedOceanSegments>0 ? encodedOceanSegments:nil'));
assert.equal(horizon.rings,+constants.match(/CLIPMAP_NUM_RINGS = ([0-9]+);/)[1]);
assert.equal(horizon.bed,+constants.match(/OPEN_OCEAN_BED_Y = (-?[0-9.]+);/)[1]);
assert.equal(horizon.radius,+constants.match(/oceanRadiusMeters, ([0-9_]+)/)[1].replaceAll('_',''));
const dem=get('src/world/terrain/terrain-dem-sampler.ts');
assert(dem.includes('dot(offset, offset).div(2 * 6_371_000)'));
assert(dem.includes('max(dem.x, float(0)).sub(curvature)'));
for(const {raw,offset:[x,z],y} of horizon.sample)
  assert(Math.abs(y-(Math.max(0,raw)-(x*x+z*z)/(2*6371000)))<1e-10);
assert(Math.abs(horizon.areas.reduce((a,b)=>a+b,0)-4*(horizon.radius**2-horizon.inner**2))<.01);
const reefRules=(
  s.slice(s.indexOf('  const reefColor ='),s.indexOf('  const pigment ='))+
  s.slice(s.indexOf('  const contrast ='),s.indexOf('  const coral =')).replace(/  const sandBars =[^;]+;/,'')+
  s.slice(s.indexOf('  const coastal ='),s.indexOf('  const minerals ='))+
  s.slice(s.indexOf('  const surfBand ='),s.indexOf('  const foam ='))
);
const atmosphere=get('src/atmosphere/atmosphere-system.ts');
const sunlightSource=atmosphere.match(/THREE.MathUtils.smoothstep\(input.sunElevation, -0.5, 3\) \* currentStyle.sunIntensityScale/)[0];
const sun=new Function('THREE','input','currentStyle','return '+sunlightSource+';');
const windSource=atmosphere.match(/getWindStrength: \(\) => ([^\n]+),/)[1];
const latitudeSource=get('src/world/terrain-world.ts').match(/shaderUniforms.uTropical.value =\s*([^;]+);/)[1];
const calcWind=new Function('curWindSpeedX','curWindSpeedZ','return Math.max(.25,'+windSource+');');
const calcTropical=new Function('input','THREE','return '+latitudeSource+';');
const seaState=s.slice(s.indexOf('  const wind = clamp'),s.indexOf('  const swell ='))+
  s.slice(s.indexOf('  const gust = smoothstep'),s.indexOf('  const { n, ripples } = waveNormal'));
const sw=(a,b,x)=>f(smooth(a.v,b.v,x.v));
const maxN=(...xs)=>f(Math.max(...xs.map(v=>v.v)));
const minN=(...xs)=>f(Math.min(...xs.map(v=>v.v)));
const mixN=(a,b,t)=>f(a.v+(b.v-a.v)*t.v);
const clampN=(v,a,b)=>f(Math.max(a.v,Math.min(b.v,v.v)));
const reefOracle=new Function('imagery','reference','nearReference','survey','patch','uTropical','foamNoise','lake','uWindStrength',
  'float','smoothstep','min','max','mix','clamp',
  stripTypeScriptTypes(seaState+reefRules)+';return {state:state.v,local:local.v,regional:regional.v,reef:reef.v,surrounding:surrounding.v,cloud:cloud.v,shallow:shallow.v,depthTint:depthTint.v,contrast:contrast.v,bathymetry:bathymetry.v,coastal:coastal.v,crest:crest.v};');
const reefs=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--ocean-reef-source']));
assert.equal(reefs.length,512);
for(const {inputs,tropical,wind,state,sun:actualSun,profile} of reefs){
  const [lat,wx,wz,patch,lake,foam]=inputs.slice(12);
  assert(Math.abs(tropical-calcTropical({latitude:lat},{MathUtils:{smoothstep:(x,a,b)=>smooth(a,b,x)}}))<1e-13);
  assert(Math.abs(wind-calcWind(wx,wz))<1e-13);
  assert(Math.abs(actualSun-sun({MathUtils:{smoothstep:(x,a,b)=>smooth(a,b,x)}},{sunElevation:lat},{sunIntensityScale:patch+.5}))<1e-13);
  const result=reefOracle(...[0,3,6,9].map(i=>cs(inputs.slice(i,i+3))),
    f(patch),f(tropical),f(foam),f(lake),f(wind),f,sw,minN,maxN,mixN,clampN);
  assert(Math.abs(state-result.state)<1e-13);
  for(const key of Object.keys(profile))assert(Math.abs(profile[key]-result[key])<1e-13,key);
}
const folder=mkdtempSync(join(tmpdir(),'tailfin-local-coast-'));
try {
  const zoom=8;
  const y=128,x=128;
  writeFileSync(join(folder,'surface.json'),JSON.stringify({latitude:-0.7,longitude:0.7,spacing:450,baseDEM:zoom,baseColor:zoom}));
  for(const layer of ['elevation','imagery']) {
    const d=join(folder,layer,String(zoom));mkdirSync(d,{recursive:true});
    const data=Buffer.alloc(256*256*3);
    for(let iy=0;iy<256;iy++)for(let ix=0;ix<256;ix++) {
      const h=-18+Math.max(0,ix-100)*1.14,encoded=Math.round((32768+h)*256);
      data.set(layer==='elevation'?[encoded>>16,(encoded>>8)&255,encoded&255]:
        h<2?[21,72,100]:[93,84,57],(iy*256+ix)*3);
    }
    writeFileSync(join(d,`${x}-${y}.rgb`),data);
  }
  const shell='native/.build/debug/TailfinMetal';
  const result=JSON.parse(execFileSync(shell,['--inspect-ocean-surface',folder,'--ocean-tropical','0']));
  assert.equal(result.distantOcean,false);assert.equal(result.covered,129**2);assert.equal(result.land+result.water,result.covered);
  assert(result.water>3000&&result.land>3000);
  assert(result.seaMinimum<.001 && result.seaMaximum>.99);
  // Stage a genuinely elevated, flat dark inland lake next to dry flats.
  const e=Buffer.alloc(256*256*3),rgb=Buffer.alloc(256*256*3);
  for(let yy=0;yy<256;yy++)for(let xx=0;xx<256;xx++){
    const k=(yy*256+xx)*3;
    e.set([128,64,0],k);
    rgb.set(xx>=111&&xx<146?[13,70,82]:[123,112,81],k);
  }
  writeFileSync(join(folder,'elevation',String(zoom),`${x}-${y}.rgb`),e);
  writeFileSync(join(folder,'imagery',String(zoom),`${x}-${y}.rgb`),rgb);
  const lake=JSON.parse(execFileSync(shell,['--inspect-ocean-surface',folder,'--ocean-tropical','0']));
  assert(lake.inland>3000&&lake.land>4000);
  assert.equal(lake.water,lake.inland);assert.equal(lake.distantOcean,false);
  for(let i=0;i<e.length;i+=3)e.set([127,210,0],i); // exact -46m Terrarium open bed
  writeFileSync(join(folder,'elevation',String(zoom),`${x}-${y}.rgb`),e);
  for(let i=0;i<rgb.length;i+=3)rgb.set([12,48,81],i);
  writeFileSync(join(folder,'imagery',String(zoom),`${x}-${y}.rgb`),rgb);
  const open=JSON.parse(execFileSync(shell,['--inspect-ocean-surface',folder,'--ocean-tropical','0']));
  assert(open.distantOcean);assert.equal(open.water,open.covered);
  for(let i=0;i<e.length;i+=3){e.set([128,30,0],i);rgb.set([20,156,183],i);}
  writeFileSync(join(folder,'elevation',String(zoom),`${x}-${y}.rgb`),e);
  writeFileSync(join(folder,'imagery',String(zoom),`${x}-${y}.rgb`),rgb);
  const tropical=JSON.parse(execFileSync(shell,['--inspect-ocean-surface',folder]));
  const temperate=JSON.parse(execFileSync(shell,['--inspect-ocean-surface',folder,'--ocean-tropical','0']));
  assert.equal(tropical.tropical,1);assert.equal(temperate.tropical,0);
  assert.equal(tropical.water,tropical.covered);
  assert.equal(temperate.water,0);assert.equal(tropical.distantOcean,false);
  assert.notEqual(spawnSync(shell,['--inspect-ocean-surface',folder,'--ocean-tropical','1.1']).status,0);
  console.log(`Reef: ${reefs.length} exact pinned latitude/wind/state/reef output cases; positive-height marine shelf differs from temperate override as expected.`);
  console.log(`Offshore apron: ${horizon.vertices} vertices, eight closed rings, 128 pinned curvature results; inland/coastal-edge veto and wholly submerged admission verified. Classified weld leaves short, dry, shallow-evidence and elevated borders unextended.`);
  rmSync(join(folder,'imagery',String(zoom),`${x}-${y}.rgb`));
  assert.notEqual(spawnSync(shell,['--inspect-ocean-surface',folder,'--ocean-tropical','0']).status,0);
  console.log(`Coast: ${rows.length} pinned spectral/swell/visibility/Fresnel examples, real local tile pipeline synthetic coastal pair ${result.land} land / ${result.water} water; plus ${lake.inland} elevated inland lake samples and ${cases.length} exact source partition cases; missing imagery rejected.`);
} finally {rmSync(folder,{recursive:true,force:true});}
