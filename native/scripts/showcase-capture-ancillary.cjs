const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const {mkdtempSync,mkdirSync,writeFileSync,linkSync,rmSync}=require('node:fs'),{tmpdir}=require('node:os'),{join,dirname}=require('node:path');
const pin='522c6550e0181cd64bef41434d4a724f6037a105',read=p=>execFileSync('git',['show',pin+':src/world/'+p],{encoding:'utf8'});
const cut=(s,a,b)=>s.slice(s.indexOf(a),b?s.indexOf(b):s.length);
const original=cut(read('streaming/surface-tiles.ts'),'export function surfaceProjection','const TILE_TEMPLATE')+
 cut(read('city/city-tiles.ts'),'export function cityProjection')+
 cut(read('terrain/night-lights.ts'),'export function nightLightWindow','/** VIIRS');
const ref=new Function(stripTypeScriptTypes(original,{mode:'strip'}).replaceAll('export ','')+`
const SURFACE_GRID=3, GRID=3,CITY_ZOOM=14;
const wrapTileX=(x,z)=>(x%2**z+2**z)%2**z,isValidTileY=(y,z)=>y>=0&&y<2**z,isPolarLatitude=lat=>Math.abs(lat)>85.05;
const createGlobalGeoTransform=(lat,lon)=>{let r=lat*Math.PI/180;
 return {normX0:(lon+180)/360,normY0:(1-Math.log(Math.tan(r)+1/Math.cos(r))/Math.PI)*.5,
 normPerMeter:1/(40075016.68557849*Math.cos(r))};};
return (lat,lon,x,z,bx,bz,h,sun)=>{
const p=surfaceProjection(lat,lon),cx=Math.floor(p.originX+x*p.tileScale),cy=Math.floor(p.originY+z*p.tileScale);
const surface=surfaceTiles(p.zoom,cx,cy,1/p.tileScale).map(({key,layer})=>({key,layer}));
const c=cityProjection(lat,lon);
const city=c&&h<=9500?cityWindow(c,bx,bz).filter(t=>Math.abs(Math.floor(p.originX+(t.x+t.meters/2)*p.tileScale)-cx)<=1
 &&Math.abs(Math.floor(p.originY+(t.z+t.meters/2)*p.tileScale)-cy)<=1):[];
const n=nightLightWindow(lat,lon),night=[];
if(sun<.064)for(const y of [1,0,2])if(isValidTileY(n.top+y,n.zoom))for(const x of [1,0,2])
 night.push({key:[n.zoom,wrapTileX(n.left+x,n.zoom),n.top+y].join('/'),layer:y*3+x});
return {surface,city:city.map(x=>x.key),night};
};`)();
const fixtures=[[0,179.99,0,0,270,-400,9500,.0639],[40.76,-73.98,500,-210,1300,800,9500.1,.064],
[68.16,13.84,1700,0,2300,1900,5000,-.2],[80.4,4,0,0,0,0,2000,-.3]];
const exe='native/.build/debug/TailfinMetal';
const run=(a,...root)=>JSON.parse(execFileSync(exe,['--plan-capture-ancillary',...a.map(String),...root]));
for(const a of fixtures){
 const p=run(a);assert.deepEqual({...p,city:p.city.map(x=>x.key)},ref(...a));
}
const root=mkdtempSync(join(tmpdir(),'tailfin-capture-ancillary-'));
try{
 const a=fixtures[0],p=run(a),raw=Buffer.alloc(1024*1024*4);
 for(let i=3;i<raw.length;i+=4)raw[i]=16;
 const mask=join(root,'synthetic.rgba');writeFileSync(mask,raw);
 function save(path,bytes){mkdirSync(dirname(path),{recursive:true});writeFileSync(path,bytes);}
 writeFileSync(join(root,'surface-index.json'),JSON.stringify({transportation:Object.fromEntries(p.surface.map(s=>[s.key,69]))}));
 for(const s of p.surface){const path=join(root,'surface',s.key+'.rgba');mkdirSync(dirname(path),{recursive:true});linkSync(mask,path);}
 // Valid vector tile with a genuinely empty building layer, not a missing tile placeholder.
 const bytes=(...items)=>Buffer.concat(items.map(x=>Buffer.isBuffer(x)?x:Buffer.from(x)));
 const word=n=>{const a=[];while(n>=128){a.push(128+n%128);n=Math.floor(n/128)}a.push(n);return Buffer.from(a)};
 const field=(f,x)=>{x=Buffer.from(x);return bytes(word(f*8+2),word(x.length),x)};
 const number=(f,x)=>bytes(word(f*8),word(x));
 const ring=bytes(...[9,64,64,26,128,0,0,128,127,0,15].map(word));
 const feature=bytes(number(3,3),field(2,[0,0]),field(4,ring));
 const building=field(3,bytes(field(1,'building'),number(5,256),number(15,2),field(2,feature),
                              field(3,'render_height'),field(4,field(1,'60'))));
 for(const [i,c] of p.city.entries())save(join(root,'city',c.key+'.pbf'),
     i===0?building:Buffer.concat([Buffer.from([26,10,10,8]),Buffer.from('building')]));
 for(const n of p.night)save(join(root,'night',n.key+'.alpha'),Buffer.alloc(65536,103));
 assert(p.city.length>0&&p.night.length>0);
 const loaded=run(a,root);assert.deepEqual(loaded.slice(0,3),[p.surface.length,p.city.length,p.night.length]);assert(loaded[3]>0);
 const night=join(root,'night',p.night[0].key+'.alpha');rmSync(night);
 assert.throws(()=>run(a,root));
 save(night,Buffer.alloc(65536,1));save(join(root,'city',p.city[0].key+'.pbf'),Buffer.from([255]));
 assert.throws(()=>run(a,root));
 console.log('Executed original surface slots, city altitude/latitude/budget order and night sun threshold; actual local mask + city + night inputs accepted, missing or malformed refused');
}finally{rmSync(root,{recursive:true,force:true});}
