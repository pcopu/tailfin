const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),assert=require('node:assert/strict');
const {execFileSync}=require('node:child_process');
function call(...args){return JSON.parse(execFileSync('native/.build/debug/TailfinMetal',args,{maxBuffer:12*1024*1024}));}
for(const [id,lat,lon] of [['skytree',35.710045,139.810719],['taipei',25.033668,121.56481],['ifc',22.285299,114.159276]]){
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-skyline-'));
 try{
  fs.writeFileSync(path.join(root,'surface.json'),JSON.stringify({latitude:lat,longitude:lon,spacing:125,baseDEM:0,baseColor:0,vectorSurfaceZoom:4}));
  for(const [name,v] of [['elevation',[128,100,0]],['imagery',[100,110,120]]]){
   const dir=path.join(root,name,'0');fs.mkdirSync(dir,{recursive:true});const rgb=Buffer.alloc(196608);
   for(let i=0;i<rgb.length;i+=3)rgb.set(v,i);fs.writeFileSync(path.join(dir,'0-0.rgb'),rgb);
  }
  const dir=path.join(root,'vectors','4');fs.mkdirSync(dir,{recursive:true});
  const actual=()=>call('--check-vector-building-geometry',root,lat+','+lon);
  assert.deepEqual(actual(),{positions:[],normals:[]});
  const x=Math.floor((lon+180)/360*16),y=Math.floor((1-Math.asinh(Math.tan(lat*Math.PI/180))/Math.PI)*8);
  for(let j=y-1;j<=y+1;j++)for(let i=x-1;i<=x+1;i++)fs.writeFileSync(path.join(dir,i+'-'+j+'.pbf'),Buffer.from([26,5,10,1,120,120,2]));
  const mesh=call('--check-city-landmark',id),vertices=actual();assert.equal(vertices.positions.length,mesh.length/10*3);
  for(let i=0;i<vertices.positions.length;i++){
   const axis=i%3,j=Math.floor(i/3)*10+axis;
   assert.equal(Math.fround(vertices.positions[i])||0,Math.fround(Math.fround(mesh[j])+(axis===1?100:0))||0);
  }
  console.log(id+': every admitted position, exact Float32 datum shift; omitted when coverage is missing');
 }finally{fs.rmSync(root,{recursive:true,force:true});}
}
