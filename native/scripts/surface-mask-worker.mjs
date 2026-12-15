import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {existsSync,mkdtempSync,mkdirSync,writeFileSync,readFileSync,rmSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105',read=p=>execFileSync('git',['show',pin+':src/world/'+p],{encoding:'utf8'});
const cut=(s,a,b)=>s.slice(s.indexOf(a),b?s.indexOf(b):s.length);
const worker=cut(read('streaming/surface.worker.ts'),'const streets =','let endpoint');
const sites=cut(read('landmarks/landmark-sites.ts'),'export const SITES','export function footprintExclusions');
const shore=cut(read('streaming/surface-tiles.ts'),'export function encodeShoreDistance','export interface SurfaceTile');
const chromium=resolve('../cloud-lab-tools/chrome-headless-shell-linux64/chrome-headless-shell');
assert(existsSync(chromium),'offline fixture browser missing');
const bin='native/.build/debug/TailfinMetal',scratch=mkdtempSync(join(tmpdir(),'tailfin-1024-mask-'));
const cat=(...p)=>Buffer.concat(p.map(q=>Buffer.isBuffer(q)?q:Buffer.from(q)));
function v(n){const a=[];while(n>=128){a.push(128+n%128);n=Math.floor(n/128)}a.push(n);return Buffer.from(a)}
const field=(f,x)=>{x=Buffer.from(x);return cat(v(f*8+2),v(x.length),x)};
const num=(f,x)=>cat(v(f*8),v(x));
const zig=x=>x<0?-2*x-1:2*x;
const patch=(x,y,w,h)=>[[x,y],[x+w,y],[x+w,y+h],[x,y+h]];
const way=(x,y,end)=>[[x,y],[end,y]];
const features=[
 {type:3,properties:{},paths:[patch(80,80,864,820),patch(460,470,120,120)]},
 {type:3,properties:{intermittent:'yes'},paths:[patch(8,8,52,52)]},
 {type:2,properties:{class:'motorway',oneway:'yes'},paths:[way(140,224,880)]},
 {type:2,properties:{class:'primary',brunnel:'bridge'},paths:[way(110,448,900)]},
 {type:2,properties:{class:'primary',brunnel:'tunnel'},paths:[way(110,694,900)]},
 {type:2,properties:{class:'foo'},paths:[way(110,715,900)]},
];
function encode(rows) {
 const keys=[],values=[];
 const block=rows.map(o=>{
  const tags=[],g=[];let x=0,y=0;
  for(const [k,val] of Object.entries(o.properties)){
   if(!keys.includes(k))keys.push(k);if(!values.includes(val))values.push(val);tags.push(keys.indexOf(k),values.indexOf(val));
  }
  for(const p of o.paths){
   g.push(9,zig(p[0][0]-x),zig(p[0][1]-y));[x,y]=p[0];g.push(((p.length-1)<<3)|2);
   for(const q of p.slice(1)){g.push(zig(q[0]-x),zig(q[1]-y));[x,y]=q;}
   if(o.type===3)g.push(15);
  }
  return cat(num(3,o.type),field(2,cat(...tags.map(v))),field(4,cat(...g.map(v))));
 });
 return [keys,values,block];
}
function layer(name,rows){
 const [keys,values,block]=encode(rows);
 return field(3,cat(field(1,name),num(5,1024),num(15,2),...block.map(x=>field(2,x)),
        ...keys.map(x=>field(3,x)),...values.map(x=>field(4,field(1,x)))));
}
const tile=(a)=>cat(layer('water',a.filter(x=>x.type===3)),layer('transportation',a.filter(x=>x.type===2)));
const transpile=(s)=>stripTypeScriptTypes(s,{mode:'strip'}).replaceAll('export ','');
const bridgeZ=12,bridgeLat=37.820107,bridgeLon=-122.47861;
const xy=(lat,lon,z)=>[(lon+180)/360*2**z,(1-Math.asinh(Math.tan(lat*Math.PI/180))/Math.PI)/2*2**z];
const [gx,gy]=xy(bridgeLat,bridgeLon,bridgeZ),bridgeMeters=40_075_016.685_578_49*Math.cos(bridgeLat*Math.PI/180)/2**bridgeZ;
const bridgeRoadY=Math.round((gy%1)*1024);
const gate=[{type:3,properties:{},paths:[patch(0,0,1024,1024)]},
 {type:2,properties:{class:'motorway',brunnel:'bridge'},paths:[way(0,bridgeRoadY,1024)]}];
try {
 const reports=[];
 const spec=[...worker.matchAll(/\['([a-z]+)', \[([\d.]+), ([\d.]+)\]\]/g)];
 assert.equal(spec.length,7);
 for(const [,street,w,p] of spec)for(const bridge of [0,1])for(const oneWay of [0,1]){
  const meters=5500,scale=1024/meters,width=Number(w),power=Number(p);
  const raw=execFileSync(bin,['--plan-surface-stroke',w,p,String(bridge),String(oneWay),String(meters)]);
  const stroke=JSON.parse(raw);
  assert.deepEqual(stroke,{width:Math.max(1.1,width*(oneWay&&!bridge?.6:1)*scale),
    dotWidth:Math.max(1.06,(bridge?16:12)*scale),gap:scale*(bridge?51:36+23*(1-power)),
    road:Math.round(power*47),dots:Math.round(power*202),deck:bridge?255:0},street);
 }
 for(const [i,rows,key,meters] of [[0,features,'12/2048/2048',5500],[1,gate,[12,Math.floor(gx),Math.floor(gy)].join('/'),bridgeMeters]]){
  const p=join(scratch,'x.pbf'),raw=join(scratch,`mask-${i}.rgba`),html=join(scratch,`fixture-${i}.html`);
  writeFileSync(p,tile(rows));
  assert.equal(Number(execFileSync(bin,['--bake-surface-mask',p,key,String(meters),raw],{encoding:'utf8'})),rows.filter(x=>x.type===2).length);
  const image=readFileSync(raw);assert.equal(image.length,1024*1024*4);
  assert.throws(()=>execFileSync(bin,['--bake-surface-mask',p,key,String(meters),raw],{stdio:'pipe'}));
  writeFileSync(html,`<!doctype html><pre id="out"></pre><script>
const SURFACE_SIZE=1024, SHORE_OFFSET=16;
const createGlobalGeoTransform=(lat,lon)=>{const r=lat*Math.PI/180;
 return {normX0:(lon+180)/360,normY0:(1-Math.log(Math.tan(r)+1/Math.cos(r))/Math.PI)*.5,normPerMeter:1/(40075016.68557849*Math.cos(r))};};
const canvas=new OffscreenCanvas(1024,1024),ctx=canvas.getContext('2d',{alpha:false,willReadFrequently:true});
const fixture=${JSON.stringify(rows)},baked=Uint8Array.from(atob('${image.toString('base64')}'),s=>s.charCodeAt(0));
function fake(rows){return {length:rows.length,feature(i){const r=rows[i];
 return {...r,extent:1024,loadGeometry:()=>r.paths.map(p=>p.map(([x,y])=>({x,y})))};}};}
class PbfReader{};class VectorTile{constructor(){this.layers={water:fake(fixture.filter(r=>r.type===3)),transportation:fake(fixture.filter(r=>r.type===2))};}}
${transpile(sites+shore+worker.replace("const canvas = new OffscreenCanvas(SURFACE_SIZE, SURFACE_SIZE);","").replace("const ctx = canvas.getContext('2d', { alpha: false, willReadFrequently: true });",""))}
globalThis.postMessage=({pixels,urban})=>{
 let diff=[0,0,0,0],maximum=[0,0,0,0],total=[0,0,0,0];
 for(let p=0;p<pixels.length;p++){const d=Math.abs(pixels[p]-baked[p]),c=p%4;
 if(d)diff[c]++;maximum[c]=Math.max(maximum[c],d);total[c]+=d;}
 const interior=[ [200,100],[12,12],[500,500],[240,694],[30,400] ].map(([x,y])=>{const p=(y*1024+x)*4;return [Array.from(pixels.slice(p,p+4)),Array.from(baked.slice(p,p+4))];});
 const row=${i===0?448:bridgeRoadY},at=(x)=>{const p=(row*1024+x)*4;return [pixels[p+2],baked[p+2]];};
 const deck=Array.from({length:1024},(_,x)=>at(x));
 const stripe=Array.from({length:700},(_,x)=>{const p=(224*1024+150+x)*4+1;return [pixels[p],baked[p]];});
 document.querySelector('#out').textContent=JSON.stringify({diff,maximum,total,interior,deck,stripe,urban});
};
rasterize({key:${JSON.stringify(key)},meters:${meters}},new ArrayBuffer(0));</script>`);
  const page=execFileSync(chromium,['--no-sandbox','--disable-dev-shm-usage','--disable-background-networking','--dump-dom','file://'+html],{encoding:'utf8',maxBuffer:24*1024*1024,stdio:['ignore','pipe','ignore']});
  const match=page.match(/<pre id="out">([^<]+)<\/pre>/);
  assert(match,'offline Canvas oracle failed');
  const r=JSON.parse(match[1]);assert(r.interior.every(([a,b])=>a.every((x,k)=>x===b[k])));
  assert(r.diff[0]===0&&r.diff[3]===0,'water and chamfer must match for axis-aligned fixtures');
  assert(r.deck.filter(([a,b])=>a===255&&b===255).length>500);
  if(i===0)assert(r.stripe.filter(([a,b])=>a>26&&b>26).length>30);
  else assert(r.deck.filter(([a,b],x)=>x>20&&x<1000&&a===0&&b===0).length>1);
  reports.push({rgbaDiffering:r.diff,rgbaMaxDelta:r.maximum,rgbaTotalDelta:r.total});
 }
 const archive=join(scratch,'pbf-archive');mkdirSync(archive);
 const args=['--plan-capture-ancillary','0','0','0','0','0','0','12000','.4'];
 const need=JSON.parse(execFileSync(bin,args));
 writeFileSync(join(archive,'surface-index.json'),'{"surfaceFormat":"pbf"}');
 for(const {key} of need.surface){
  const parts=key.split('/'),leaf=parts.pop(),folder=join(archive,'surface',...parts);
  mkdirSync(folder,{recursive:true});writeFileSync(join(folder,leaf+'.pbf'),tile(features));
 }
 assert.deepEqual(JSON.parse(execFileSync(bin,[...args,archive])),[9,0,0,0]);
 rmSync(join(archive,'surface',need.surface[0].key+'.pbf'));
 assert.throws(()=>execFileSync(bin,[...args,archive],{stdio:'pipe'}));
 console.log('Executed original OffscreenCanvas surface worker on two full 1024² fixtures; exact R/A and stable interiors, actual bridge darken and dotted lanes; antialias deltas '+JSON.stringify(reports));
}finally{rmSync(scratch,{recursive:true,force:true});}
