/* Run the original rank function and native MVT decode on identical synthetic tiles. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const src=execFileSync('git',['show',pin+':src/world/city/city-geometry.ts'],{encoding:'utf8'});
const open=src.indexOf('function readFootprints('),close=src.indexOf('export function cityBlocks(');
const reference=Function('features',stripTypeScriptTypes(src.slice(open,close))+`
  const footprintExclusions=()=>[]; // Existing native authored exclusions stay in the renderer.
  class PbfReader {}
  class VectorTile {layers={building:{length:features.length,feature:i=>features[i]}};}
  return readFootprints;
`);
const v=n=>{const a=[]; for(;n>=128;n=Math.floor(n/128))a.push(n%128+128);return Buffer.from([...a,n]);};
const b=(...s)=>Buffer.concat(s);
const num=(n,x)=>b(v(n*8),v(x));
const field=(n,x)=>{const data=Buffer.from(x);return b(v(n*8+2),v(data.length),data);};
const zz=x=>x<0?-2*x-1:2*x;
const words=(...a)=>b(...a.map(v));
function make(extent,rows) {
  const values=[];
  const encode=row=>{
    const [id,type,x,y,w,h,height,base,hidden]=row;
    const at=values.length;
    values.push(height,base,hidden);
    const geometry=type===3
      ? words(9,zz(x),zz(y),26,zz(w),0,0,zz(h),zz(-w),0,15)
      : words(9,zz(x),zz(y),10,zz(w),zz(h));
    return field(2,b(num(1,id),num(3,type),field(2,words(0,at,1,at+1,2,at+2)),field(4,geometry)));
  };
  const entries=rows.map(encode);
  return field(3,b(field(1,'building'),num(5,extent),num(15,2),field(3,'render_height'),
    field(3,'render_min_height'),field(3,'hide_3d'),...values.map(n=>field(4,num(5,n))),...entries));
}
const covered=readFileSync('native/Sources/TailfinMetal/LocalCaptureAncillary.swift','utf8');
assert.match(covered,/sourceCityPriority \? CityFootprintPriority.order\(shapes,meters:tile.meters\):shapes/);
assert.match(covered,/features: for shape in ordered[\s\S]*?sourceCityPriority && !logical.fits\(ringVertices:points.count\) \{[\s\S]*?truncated=true;break features/);
assert.match(covered,/let points=polygon.flatMap[\s\S]*?logical.include\(ringVertices:points.count\)/);
const driver=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const dryFlags=driver.slice(driver.indexOf('let flags:Set<String>=["--director-cloud-phase"'),driver.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dryFlags,/"--director-city-priority"/);
if(process.argv[2]==='--source-only'){
  const rows=Array.from({length:1101},(_,i)=>({id:i,type:3,extent:256,bbox:()=>[32,32,96,96],
    properties:{render_height:i===1100?210:60}}));
  const rank=reference(rows)(new ArrayBuffer(0),1850,'tile without authored sites');
  assert.equal(rank[0].height,210);assert.equal(rank[1].feature.id,0);
  const cap=Number(src.match(/const MAX_VERTICES = ([0-9_]+);/)[1].replaceAll('_',''));
  const allowed=Math.floor(cap/(4*5));
  assert.equal(allowed,1100);assert.equal(rank[allowed].feature.id,1099);
  console.log('Pinned 1,101-feature source fixture keeps the last-but-tallest first, then 1,099 stable ties at the exact 22,000 logical-vertex limit.');
  process.exit(0);
}
const temp=mkdtempSync(join(tmpdir(),'tailfin-city-order-'));
try {
  const swift=join(temp,'main.swift'),exe=join(temp,'check');
  writeFileSync(swift,`
import Foundation
for i in stride(from:1,to:CommandLine.arguments.count,by:2) {
    let bytes=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[i]))
    let shapes=try VectorSurfaceTile.decode(bytes)
    let ranked=CityFootprintPriority.order(shapes,meters:Double(CommandLine.arguments[i+1])!)
    print(String(decoding:try JSONEncoder().encode(ranked.compactMap(\\.featureID)),as:UTF8.self))
}
let latitudes:[Double]=[-85,-75,-74,-66,-23.5,0,23.5,46.58,67.98178,74,74.01,89]
print(String(decoding:try JSONEncoder().encode(latitudes.map(CityFootprintPriority.tileMeters)),as:UTF8.self))
let budgets=(0..<90).map { lane in
    var budget=CityFootprintPriority.TileBudget()
    var accepted=0
    for i in 0..<1200 {
        let count=3+(lane*47+i*199)%510
        guard budget.include(ringVertices:count) else {break}
        accepted+=1
    }
    return [accepted,budget.indexedVertices]
}
print(String(decoding:try JSONEncoder().encode(budgets),as:UTF8.self))

`);
  execFileSync('swiftc',[swift,'native/Sources/TailfinCore/VectorSurfaceTile.swift','native/Sources/TailfinCore/CityFootprintPriority.swift','-o',exe]);
  const requests=[],expected=[];
  for(let i=0;i<32;i++) {
    const extent=[255,4096,8191,65536][i%4],m=[145,662,1510,2770,4188,9800,14000,21200][i%8^Math.floor(i/8)];
    const rows=Array.from({length:288},(_,j)=>{
      const id=j+1,type=j%19===7?2:3;
      const x=Math.round((j*139+(i%9)*11)%extent*1.31-extent*0.14);
      const y=Math.round((j*201+(i%7)*19)%extent*1.32-extent*0.15);
      const w=Math.max(1,Math.round(extent*(1+(j%13))/1050)),h=Math.max(1,Math.round(extent*(1+(j%11))/940));
      const height=[15,18,30,55,71,110,111,235,999,1000,1001][j%11],base=j%23?j%4:height;
      return [id,type,x,y,w,h,height,base,j%17===4?1:0];
    });
    // Equal physical boxes at different raw tile offsets must remain tied.
    rows.push([289,3,3,12,9,9,220,0,0],[290,3,62,64,9,9,220,0,0],[291,3,12,10,9,9,220,0,0]);
    const fixtures=rows.map(([id,type,x,y,w,h,height,base,hidden])=>({id,type,extent,
      bbox:()=>[x,y,x+w,y+h],properties:{render_height:height,render_min_height:base,hide_3d:hidden}}));
    const want=reference(fixtures)(new ArrayBuffer(0),m,'tile without authored sites').map(x=>x.feature.id);
    assert.ok(want.length>50);
    const file=join(temp,i+'.pbf');
    writeFileSync(file,make(extent,rows));
    requests.push(file,String(m));expected.push(want);
  }
  const got=execFileSync(exe,requests,{encoding:'utf8'}).trim().split('\n').map(JSON.parse);
  const actualBudgets=got.pop(),actualMeters=got.pop();
  const cap=Number(src.match(/const MAX_VERTICES = ([\d_]+);/)[1].replaceAll('_',''));
  const stride=Number(src.match(/export const CITY_STRIDE = (\d+);/)[1]);
  const stockLimit=src.match(/if \((mesh\.vertices\.length \/ CITY_STRIDE \+ count \* 5 > MAX_VERTICES)\) break buildings/)[1];
  const blocked=Function('mesh','CITY_STRIDE','count','MAX_VERTICES','return '+stockLimit);
  const expectedBudgets=Array.from({length:90},(_,lane)=>{
    let included=0,indexed=0;
    for(let i=0;i<1200;i++){
      const count=3+(lane*47+i*199)%510;
      if(blocked({vertices:{length:indexed*stride}},stride,count,cap))break;
      included++;indexed+=count*5;
    }
    return [included,indexed];
  });
  assert.deepEqual(actualBudgets,expectedBudgets);
  assert.deepEqual(got,expected);
  const city=execFileSync('git',['show',pin+':src/world/city/city-tiles.ts'],{encoding:'utf8'});
  const projection=Function('createGlobalGeoTransform','isPolarLatitude',stripTypeScriptTypes(
    city.slice(city.indexOf('export const CITY_ZOOM'),city.indexOf('export function cityWindow'))).replaceAll('export ','')+
    ';return cityProjection;')((lat)=>({normPerMeter:1/(40_075_016.685_578_49*Math.cos(lat*(Math.PI/180))),normX0:0,normY0:0}),lat=>Math.abs(lat)>85);
  actualMeters.forEach((value,i)=>{
    const lat=[-85,-75,-74,-66,-23.5,0,23.5,46.58,67.98178,74,74.01,89][i];
    const expected=projection(lat,0)?.meters;
    if(expected===undefined)assert.equal(value,null);
    else assert.ok(Math.abs(value-expected)<1e-10);
  });
  const inversions=got.reduce((n,rank)=>{
    const raw=[...rank].sort((a,b)=>a-b);
    return n+rank.filter((id,i)=>id!==raw[i]).length;
  },0);
  assert.ok(inversions>3000,'The fixture must exercise genuine changes to priority');
  const local=readFileSync('native/Sources/TailfinCore/LocalVectorSurface.swift','utf8');
  assert.ok(/sourceCityMeters\.map \{CityFootprintPriority\.order\(shapes,meters:\$0\)\} \?\? shapes/.test(local));
  assert.ok(/CityTileSeams\.owner/.test(local)&&/buildingBudget=60_000/.test(local));
  console.log(`${got.flat().length} exact source-ranked PBF building candidates in ${got.length} dense tiles, ${inversions} reordered vs file order, ${actualBudgets.length} original first-overflow cuts. No real city or render asserted.`);
  const mode=process.argv[2];
  if(mode==='--local-scene') {
    const binary=resolve(process.argv[3]??'native/.build/debug/TailfinMetal');
    const world=join(temp,'world'),n=16384,tileX=8194,tileY=8192;
    const latitude=Math.atan(Math.sinh(Math.PI*(1-2*(tileY+.5)/n)))*180/Math.PI;
    const longitude=360*(tileX+.5)/n-180;
    const common={latitude,longitude,spacing:20,baseDEM:0,baseColor:0,vectorSurfaceZoom:14};
    const xyz=latitude+','+longitude, manifest=join(world,'surface.json');
    for(const [layer,rgb] of [['elevation',[128,100,0]],['imagery',[100,110,120]]]) {
      const dir=join(world,layer,'0');mkdirSync(dir,{recursive:true});
      const cell=Buffer.alloc(196608);
      for(let i=0;i<cell.length;i+=3)cell.set(rgb,i);
      writeFileSync(join(dir,'0-0.rgb'),cell);
    }
    const low=Array.from({length:2050},(_,i)=>[1+i,3,1600+i%50*17,1600+Math.floor(i/50)*17,12,12,24,0,0]);
    const high=Array.from({length:260},(_,i)=>[5000+i,3,1660+i%30*20,2495+Math.floor(i/30)*8,12,12,110,0,0]);
    const vector=join(world,'vectors','14');
    mkdirSync(vector,{recursive:true});
    for(let y=tileY-1;y<=tileY+1;y++)for(let x=tileX-1;x<=tileX+1;x++) {
      writeFileSync(join(vector,x+'-'+y+'.pbf'),make(4096,x===tileX&&y===tileY?[...low,...high]:[]));
    }
    const query=flag=>JSON.parse(execFileSync(binary,[flag,world,xyz],{encoding:'utf8',maxBuffer:14_000_000,timeout:20000}));
    function measure(priority) {
      writeFileSync(manifest,JSON.stringify({...common,...priority}));
      const pair=query('--check-world-base');
      const materials=query('--check-vector-building-materials').materials;
      let tall=0;
      for(let i=0;i<materials.length;i+=4) if(materials[i+2]===2&&materials[i+3]===110)tall++;
      return {land:pair.surface.heightSHA256,photo:pair.surface.rgbaSHA256,vertices:materials.length/4,tall};
    }
    const base=measure({}),ranked=measure({vectorCityPriority:'original-browser'});
    const bounded=measure({vectorCityPriority:'original-browser',vectorCityBudget:'original-browser'});
    assert.deepEqual(base,{...ranked,tall:0});
    assert.equal(ranked.vertices,60_000);
    assert.equal(ranked.tall,260*30);
    assert.deepEqual(bounded,{...ranked,vertices:33_000});
    for(const bad of [{vectorCityPriority:'unknown'},{vectorCityPriority:'original-browser',vectorSurfaceZoom:13},
      {vectorCityPriority:'original-browser',vectorSurfaceZoom:null},{vectorCityBudget:'original-browser'},
      {vectorCityPriority:'original-browser',vectorCityBudget:'unknown'}]) {
      writeFileSync(manifest,JSON.stringify({...common,...bad}));
      assert.throws(()=>execFileSync(binary,['--check-world-base',world,xyz],{stdio:'pipe'}),{status:1});
    }
    console.log('Actual native local CLI: identical terrain/imagery. Ranked cap retains all 260 tall structures where PBF order retains none; optional source budget draws 33,000 shell vertices vs 60,000, still retaining all tall structures. Five invalid admissions refused. No GPU or provider call.');
  } else assert.equal(mode,undefined,'Unknown fixture lane');
}finally{rmSync(temp,{recursive:true,force:true});}
