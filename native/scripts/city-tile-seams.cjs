const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),assert=require('node:assert/strict');
const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/city/city-geometry.ts'],{encoding:'utf8'}).replace(/^import .*$/gm,'').split('interface Footprint')[0];
const build=new Function(stripTypeScriptTypes(source,{mode:'strip'}).replaceAll('export ','')+';return cityGeometry')();
const reference=build();
const ring=[[-4,12],[6,12],[6,22],[-4,22]],n=[0,1,0],hi=70,lo=1;
for(const [x,z] of ring)reference.vertex([x,hi,z],n,1,17,hi,0);
reference.indices.push(0,2,1,0,3,2);
for(let i=0;i<4;i++){
 const [x,z]=ring[i],[q,r]=ring[(i+1)%4],d=Math.hypot(q-x,r-z);
 reference.quad([x,lo,z],[x,hi,z],[q,hi,r],[q,lo,r],[(r-z)/d,0,-(q-x)/d],1,17,hi,0);
}
const m=reference.finish(),expected=m.indices.length;
const root=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-seam-'));
const b=(...parts)=>Buffer.concat(parts.map(x=>Buffer.from(x)));
function v(n){const q=[];while(n>=128){q.push((n%128)|128);n=Math.floor(n/128)}q.push(n);return Buffer.from(q);}
const num=(f,x)=>b(v(f*8),v(x));
const field=(f,bytes)=>b(v(f*8+2),v(bytes.length),bytes);
const words=(...values)=>b(...values.map(v));
const zig=x=>x<0?-2*x-1:2*x;
function tile(start,mid,rect=true) {
 const g=words(9,zig(start),zig(mid),26,20,0,0,20,19,0,15);
 return field(3,b(field(1,Buffer.from('building')),num(5,256),num(15,2),field(3,Buffer.from('render_height')),
    field(4,num(5,hi)),field(3,Buffer.from('render_min_height')),field(4,num(5,1)),...(rect?[field(2,b(num(3,3),field(2,words(0,0,1,1)),field(4,g)))]:[])));
}
try{
fs.writeFileSync(path.join(root,'surface.json'),JSON.stringify({latitude:-1.3,longitude:0,spacing:125,baseDEM:0,baseColor:0,vectorSurfaceZoom:8}));
for(const [name,v] of [['elevation',[128,100,0]],['imagery',[100,110,120]]]){
 const dir=path.join(root,name,'0');fs.mkdirSync(dir,{recursive:true});const rgb=Buffer.alloc(196608);
 for(let i=0;i<rgb.length;i+=3)rgb.set(v,i);fs.writeFileSync(path.join(dir,'0-0.rgb'),rgb);
}
const dir=path.join(root,'vectors','8');fs.mkdirSync(dir,{recursive:true});
const projection=(1-Math.asinh(Math.tan(-1.3*Math.PI/180))/Math.PI)*128;
// The launch is near the south seam. Center the footprint within its own tile.
const mid=Math.floor((projection-Math.floor(projection))*256)-5, y=Math.floor(projection);
for(let r=y-1;r<=y+1;r++)for(let c=127;c<=128;c++)fs.writeFileSync(path.join(dir,c+'-'+r+'.pbf'),tile(0,0,false));
const east=path.join(dir,'128-'+y+'.pbf'),west=path.join(dir,'127-'+y+'.pbf');
const run=()=>JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-vector-building-geometry',root,'-1.3,0']));
fs.writeFileSync(east,tile(-4,mid)); fs.writeFileSync(west,tile(252,mid));
const scene=run();assert.equal(scene.positions.length,3*expected);assert.deepEqual(scene.normals.map(x=>x||0),Array.from(m.indices).flatMap(i=>Array.from(m.vertices.slice(i*10+3,i*10+6))).map(x=>x||0));
assert(scene.positions.some((x,i)=>i%3===0&&x<0));assert(scene.positions.some((x,i)=>i%3===0&&x>0));
fs.writeFileSync(east,tile(0,0,false));assert.deepEqual(run(),{positions:[],normals:[]});
console.log('Cross-tile buffered ring: one complete 30-vertex structure across seam, upstream winding/normals, no duplicate or non-owner fallback');
}finally{fs.rmSync(root,{recursive:true,force:true});}
