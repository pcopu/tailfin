/* Existing linked local-vector route against the exact source tile exclusion. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,readFileSync,rmSync,unlinkSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes as strip} from 'node:module';
const upstream='522c6550e0181cd64bef41434d4a724f6037a105';
const get=f=>execFileSync('git',['show',upstream+':src/world/'+f+'.ts'],{encoding:'utf8'});
const body=s=>strip(s.replace(/^import .*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const n=16384,earth=40_075_016.68557849,extent=4096;
const m=lat=>earth*Math.cos(lat*Math.PI/180);
const norm=(lat,lon)=>[(lon+180)/360,(1-Math.asinh(Math.tan(lat*Math.PI/180))/Math.PI)*.5];
const projection=(lat,lon)=>{
  const [normX0,normY0]=norm(lat,lon);
  return {normX0,normY0,normPerMeter:1/m(lat)};
};
const module=get('landmarks/landmark-sites');
const {SITES,footprintExclusions}=new Function('createGlobalGeoTransform',body(module)+';return {SITES,footprintExclusions};')(projection);
const worker=get('streaming/surface.worker');
const matchesUrban=worker.match(/urban: (\(transportation\?\.length \?\? 0\) > 68)/)?.[1];
assert(matchesUrban);
const sourceDeveloped=new Function('transportation','return '+matchesUrban);
const stockSurface=get('streaming/surface-tiles');
const stockProjection=new Function('createGlobalGeoTransform','isPolarLatitude',
  body(stockSurface.slice(stockSurface.indexOf('export function surfaceProjection'),stockSurface.indexOf('export function surfaceTiles')))+
  ';return surfaceProjection;')(projection,lat=>Math.abs(lat)>85.05);
const city=get('city/city');
const update=city.slice(city.indexOf('function update(x:'),city.indexOf('function dispose('));
assert.match(update,/updateMonuments\(x, z\);[\s\S]{1,145}altitude > 9_500/);
const cutoff=Number(update.match(/altitude > ([0-9_]+)/)[1].replaceAll('_',''));
const world=get('terrain-world');
const cameraAxes=world.slice(world.indexOf('const dir = input.cameraDirection;'),world.indexOf('if (refreshLights &&'));
const lensTarget=world.slice(world.indexOf('const aim = input.lens'),world.indexOf('focusX = aim?.x'));
const cityTarget=world.slice(world.indexOf('const y = input.aircraftPos.y;'),world.indexOf('atlas.updateStreaming(acX'));
const originalCityFocus=new Function('row',`
 const input={cameraDirection:{x:row.direction[0],y:row.direction[1],z:row.direction[2]},aircraftPos:{y:row.aircraft[1]},
   lens:row.lens===undefined?undefined:{distance:row.lens,width:400}};
 const [acX,,acZ]=row.aircraft,[camX,,camZ]=row.eye;
 let point;
 const city={update:(x,z)=>{point=[x,z];}};
 ${cameraAxes}
 ${lensTarget}
 ${cityTarget}
 return point;
`);
const cli='native/.build/debug/TailfinMetal';
const v=n=>{const a=[];for(;n>=128;n=Math.floor(n/128))a.push(n%128+128);return Buffer.from([...a,n]);};
const b=(...s)=>Buffer.concat(s);
const num=(n,x)=>b(v(n*8),v(x));
const field=(n,x)=>{const data=Buffer.from(x);return b(v(n*8+2),v(data.length),data);};
const z=x=>x<0?-2*x-1:2*x;
const words=(...a)=>b(...a.map(v));
function tile(points){
 const shapes=points.map(([cx,cy],i)=>{
   const r=20,d=2*r;
   return field(2,b(num(1,i+1),num(3,3),field(2,words(0,i)),field(4,words(9,z(cx-r),z(cy-r),26,z(d),0,0,z(d),z(-d),0,15))));
 });
 return field(3,b(field(1,'building'),num(5,extent),num(15,2),field(3,'render_height'),
                  ...points.map((_,i)=>field(4,num(5,32+i))),...shapes));
}
function pond(cx,cy){
  const r=155,d=2*r;
  return field(3,b(field(1,'water'),num(5,extent),num(15,2),field(2,b(num(3,3),
    field(4,words(9,z(cx-r),z(cy-r),26,z(d),0,0,z(d),z(-d),0,15))))));
}
function roads(count){
  const features=Array.from({length:count},(_,i)=>field(2,b(num(1,i+1),num(3,2),field(2,words(0,0)),
    field(4,words(9,64,64,10,48,16)))));
  return field(3,b(field(1,'transportation'),num(5,extent),num(15,2),field(3,'class'),
    field(4,field(1,'primary')),...features));
}
function fixture(id,expected,missingAvailable=false){
 const root=mkdtempSync(join(tmpdir(),'tailfin-live-city-exclusion-'));
 try {
  const [lat,lon,radius]=SITES[id];
  const [wx,wy]=norm(lat,lon);
  const x=Math.floor(wx*n),y=Math.floor(wy*n),key='14/'+x+'/'+y,cityMeters=m(lat)/n;
  const tileLat=Math.atan(Math.sinh(Math.PI*(1-2*y/n)))*180/Math.PI;
  const cx=Math.round((wx-x/n)*m(tileLat)/cityMeters*extent)+(missingAvailable?80:0),cy=Math.round((wy-y/n)*m(tileLat)/cityMeters*extent);
  assert(cx>40 && cx<extent-40 && cy>40&&cy<extent-40);
  const delta=260,plain=cx+delta<extent-40?cx+delta:cx-delta;
  const points=[[cx,cy],[plain,cy]],circles=footprintExclusions(key,cityMeters);
  const discard=points.map(([px,py])=>circles.some(c=>Math.hypot(c.x-px*cityMeters/extent,c.z-py*cityMeters/extent)<c.radius));
  assert.deepEqual(discard,[radius>0,false]);
  for(const [layer,rgb] of [['elevation',[128,100,0]],['imagery',[100,110,120]]]){
    const path=join(root,layer,'0');mkdirSync(path,{recursive:true});
    const cell=Buffer.alloc(196608);
    for(let i=0;i<cell.length;i+=3)cell.set(rgb,i);
    writeFileSync(join(path,'0-0.rgb'),cell);
  }
  const vector=join(root,'vectors','14');mkdirSync(vector,{recursive:true});
  for(let a=x-2;a<=x+2;a++)for(let c=y-2;c<=y+2;c++)writeFileSync(join(vector,a+'-'+c+'.pbf'),tile(a===x&&c===y?points:[]));
  const common={latitude:lat,longitude:lon,spacing:missingAvailable?20:26,baseDEM:0,baseColor:0,vectorSurfaceZoom:14,
                vectorCityPriority:'original-browser'};
  const config=join(root,'surface.json');
  const stagedLon=missingAvailable?lon+Math.sign(plain-cx)*1200*360/m(lat):lon;
  const at=lat+','+stagedLon;
  function read(flag){return JSON.parse(execFileSync(cli,[flag,root,at],{maxBuffer:24*1024*1024}));}
  function measure(extra){
    writeFileSync(config,JSON.stringify({...common,...extra}));
    const pair=read('--check-world-base').surface,mats=read('--check-vector-building-materials').materials;
    const shells={},authored=[];
    for(let i=0;i<mats.length;i+=4){
      const mat=mats.slice(i,i+4);
      if(mat[2]===2)shells[mat[3]]=(shells[mat[3]]??0)+1;else authored.push(mat);
    }
    return {height:pair.heightSHA256,photo:pair.rgbaSHA256,shells,authored};
  }
  const opt={vectorCityExclusions:'original-browser'};
  const before=measure({}),after=measure(opt);
  assert.deepEqual(before.shells,{32:30,33:30});
  assert.equal(before.authored.length,expected);
  if(!expected || radius===0)assert.deepEqual(after,before);
  else assert.deepEqual(after,{...before,shells:{33:30}});
  const steps=['12000','9499.999','9500','9500.001','2000','9800','9500'];
  const draw=extra=>{
    writeFileSync(config,JSON.stringify({...common,...extra}));
    return JSON.parse(execFileSync(cli,['--check-world-city-altitude',root,at,...steps]));
  };
  const normal=draw(opt),selected=draw({...opt,vectorCityAltitude:'original-browser'});
  const shells=Object.values(after.shells).reduce((a,b)=>a+b,0);
  assert.equal(normal.enabled,false);assert.equal(selected.enabled,true);
  for(const row of [normal,selected])assert.deepEqual([row.ordinary,row.authored],[shells,expected]);
  assert.deepEqual(normal.rows,steps.map(raw=>({altitude:Number(raw),first:0,count:shells+expected})));
  assert.deepEqual(selected.rows,steps.map(raw=>{
    const altitude=Number(raw),first=altitude>cutoff?shells:0;
    return {altitude,first,count:shells+expected-first};
  }));
  assert.equal(spawnSync(cli,['--check-world-city-altitude',root,at,'NaN'],{stdio:'ignore'}).status,1);
  if(id==='towerBridge'&&!missingAvailable){
    const rows=[];
    for(const direction of [[0,-1,0],[.3,-.9,.3],[.98,-.1,.16],[.16,.04,.986],[-.7,-.55,-.45],[.2,-.4,-.89]])
      for(const height of [0,350,800,9500,12000])
        for(const [x,z] of [[0,0],[90,-60],[-450,275],[1070,600]])
          for(const lens of [undefined,52,2620]){
            const eye=[x+27,height+20,z-34],sun=rows.length%3?[0,.35,-Math.sqrt(1-.35*.35)]:[Math.sqrt(1-.035*.035),.035,0];
            rows.push({direction,aircraft:[x,height,z],eye,lens,sun});
          }
    const args=['--check-world-city-focus',root,at],input=JSON.stringify(rows);
    writeFileSync(config,JSON.stringify({...common,...opt}));
    assert.equal(spawnSync(cli,args,{input,stdio:'pipe'}).status,1);
    writeFileSync(config,JSON.stringify({...common,...opt,vectorCityShadowFocus:'original-browser'}));
    const got=JSON.parse(execFileSync(cli,args,{input,maxBuffer:1024*1024}));
    assert.equal(got.length,rows.length);
    let covered=0,unknown=0,active=0,lens=0,max=0;
    for(const [i,row] of rows.entries()){
      const point=originalCityFocus(row),r=got[i];
      max=Math.max(max,...point.map((p,j)=>Math.abs(p-r.point[j])));
      const inside=point.every(p=>Math.abs(p)<=1664);
      if(row.lens!==undefined)lens++;
      if(inside){
        covered++;
        const snap=p=>Math.round(p/6)*6;
        assert.deepEqual(r.origin.map(v=>v||0),[snap(point[0])||0,102,snap(point[1])||0]);
        assert.equal(r.active,row.sun[1]>.035);if(r.active)active++;
      } else {unknown++;assert.equal(r.origin,undefined);assert.equal(r.active,false);}
    }
    assert(covered>100&&unknown>100&&active>40&&max<1e-8);
    // Terrarium source value -12 m must never sink the projection plane.
    const wet=Buffer.alloc(196608);
    for(let i=0;i<wet.length;i+=3)wet.set([127,244,0],i);
    const depthFile=join(root,'elevation','0','0-0.rgb'),dry=readFileSync(depthFile);
    writeFileSync(depthFile,wet);
    try {
      const water=JSON.parse(execFileSync(cli,args,{input:JSON.stringify([{
        aircraft:[0,800,0],eye:[0,811,0],direction:[0,-1,0],sun:[0,1,0]
      }])}));
      assert.deepEqual(water,[{point:[0,0],origin:[0,0,0],active:true}]);
    } finally {writeFileSync(depthFile,dry);}
    console.log(got.length+' source live-city focus rows, '+lens+' optical targets, '+covered+' stage-bound + '+unknown+' outside neutral, max math delta '+max+' m; below-sea sample clamps to zero.');
  }
  if(id==='towerBridge' && !missingAvailable){
    const stock=stockProjection(lat,lon),factor=(2**stock.zoom)/n;
    const lowX=Math.floor((x+.5)*factor),lowY=Math.floor((y+.5)*factor),side=2**stock.zoom;
    const coarse=join(root,'vectors',String(stock.zoom));mkdirSync(coarse,{recursive:true});
    const shelf=join(coarse,lowX+'-'+lowY+'.pbf'),wrong=join(coarse,((lowX+1)%side)+'-'+lowY+'.pbf');
    const options={...opt,vectorCityDeveloped:'original-browser'},neutral={...after,shells:{}};
    assert.equal(sourceDeveloped(Array(68)),false);assert.equal(sourceDeveloped(Array(69)),true);
    assert.deepEqual(measure(options),neutral); // unknown
    writeFileSync(wrong,roads(90));
    assert.deepEqual(measure(options),neutral); // never borrow the neighbor
    writeFileSync(shelf,roads(68));
    assert.deepEqual(measure(options),neutral);
    writeFileSync(shelf,roads(69));
    assert.deepEqual(measure(options),after);
    writeFileSync(shelf,Buffer.from([0]));
    assert.deepEqual(measure(options),neutral); // malformed, not developed
    unlinkSync(shelf);unlinkSync(wrong);
    assert.deepEqual(measure(opt),after); // no new source required by default
    console.log('Coarse stock city development: missing, neighbor-only, 68 and malformed admit no ordinary shell; exact 69 preserves the admitted shell, bridge, DEM and RGB.');
  }
  if(id==='towerBridge'&&!missingAvailable){
    const vectorFile=join(vector,x+'-'+y+'.pbf'),prior=readFileSync(vectorFile);
    writeFileSync(vectorFile,b(prior,pond(cx,cy)));
    const tinted=measure(opt),vectorPositions=read('--check-vector-building-geometry');
    assert.notEqual(tinted.photo,after.photo);
    assert.deepEqual({...tinted,photo:after.photo},after);
    const water=join(root,'water','0');mkdirSync(water,{recursive:true});
    const mask=join(water,'0-0.r8'),r8=Buffer.alloc(65536,173);
    writeFileSync(mask,r8);
    const classified=measure({waterCoverageZoom:0,vectorSurfaceZoom:undefined,vectorCityPriority:undefined});
    assert.notEqual(classified.photo,after.photo);
    assert.deepEqual(classified.shells,{});
    assert.deepEqual(classified.authored,[]);
    const both={...opt,waterCoverageZoom:0,vectorWaterComposition:'separate-classification'};
    const composed=measure(both);
    assert.deepEqual(composed,{...tinted,photo:classified.photo});
    assert.deepEqual(read('--check-vector-building-geometry'),vectorPositions);
    const args=['--check-world-base',root,at];
    for(const invalid of [{...both,vectorWaterComposition:undefined},{...both,waterCoverageZoom:undefined},
                          {...both,vectorWaterComposition:'unknown'},{...both,waterCoverageZoom:23}]){
      writeFileSync(config,JSON.stringify({...common,...invalid}));
      assert.equal(spawnSync(cli,args,{stdio:'ignore'}).status,1);
    }
    writeFileSync(config,JSON.stringify({...common,...both}));
    writeFileSync(mask,r8.subarray(1));
    assert.equal(spawnSync(cli,args,{stdio:'ignore'}).status,1);
    unlinkSync(mask);
    assert.equal(spawnSync(cli,args,{stdio:'ignore'}).status,1);
    writeFileSync(mask,r8);
    unlinkSync(vectorFile);
    assert.equal(spawnSync(cli,args,{stdio:'ignore'}).status,1);
    writeFileSync(vectorFile,Buffer.from([0]));
    assert.equal(spawnSync(cli,args,{stdio:'ignore'}).status,1);
    writeFileSync(vectorFile,prior);
    unlinkSync(mask);
    assert.deepEqual(measure(opt),after);
    console.log('Composed local inputs use exact classifier-only photo/alpha and vector-only geometry, with 8 unknown/malformed/incompatible controls and old default unchanged.');
  }
  for(const bad of [{...opt,vectorCityPriority:undefined},{vectorCityExclusions:'unmatched'},{...opt,vectorSurfaceZoom:13},
    {vectorCityAltitude:'wrong'},{vectorCityAltitude:'original-browser',vectorCityPriority:undefined},
    {vectorCityShadowFocus:'wrong'},{vectorCityShadowFocus:'original-browser',vectorCityPriority:undefined},
    {vectorCityDeveloped:'wrong'},{vectorCityDeveloped:'original-browser',vectorCityPriority:undefined}]){
    writeFileSync(config,JSON.stringify({...common,...bad}));
    const refusal=spawnSync(cli,['--check-world-base',root,at],{encoding:'utf8'});
    assert.equal(refusal.status,1);assert.equal(refusal.stdout,'');
  }
  console.log(id+': '+expected+' original local vertices; '+(radius>0&&expected?'one real overlapping shell omitted':'no footprint removed')+'; exact paired land inputs, unchanged authored material words, seven original altitude transitions.');
 } finally {rmSync(root,{recursive:true,force:true});}
}
fixture('towerBridge',16344);
fixture('gate',70140);
fixture('towerBridge',0,true);
