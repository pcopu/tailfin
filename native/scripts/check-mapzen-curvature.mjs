/* Original terrain position math using the literal scoped native vertex helper. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const code=execFileSync('git',['show',pin+':src/world/terrain/terrain-dem-sampler.ts'],{encoding:'utf8'});
const a=code.indexOf('    const offset = vec2(wx, wz).sub(cameraPosition.xz);');
const b=code.indexOf('  })();',a);
assert(a>=0&&b>a);
const source=new Function('h','wx','wz','eyeX','eyeZ',
'class V {constructor(x){this.x=x} div(y){return new V(this.x/y)} sub(y){return new V(this.x-y.x)}} '+
'const cameraPosition={xz:[eyeX,eyeZ]},dem={x:h},float=x=>x; '+
'const vec2=(x,z)=>({sub:p=>[x-p[0],z-p[1]]}),dot=(x,y)=>new V(x[0]*y[0]+x[1]*y[1]); '+
'const vec3=(x,y,z)=>[x,y.x,z],max=(x,y)=>new V(Math.max(x,y));\n'+code.slice(a,b));
const shader=readFileSync('native/Sources/TailfinMetal/MapzenCurvatureMetal.swift','utf8').split('"""')[1];
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/#elif defined\(TAILFIN_MAPZEN_CURVATURE\)\s+lead=mapzenCurvedHeight\(h,xz,p\.eye\.xz\);\s+#endif\s+float coast=smoothstep\(-1\.f,1\.f,h\);/);
assert.match(host,/guard !mapzenCurvature \|\| MapzenCurvatureMetal\.admits\(mapzen:true,hasMesh:terrain != nil,hasStream:terrainStream != nil/);
assert.match(host,/var uniform=Uniforms\(eye:SIMD4\(eye,0\)/);
const sequence=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-mapzen-curvature-admission'],{encoding:'utf8'}));
assert.deepEqual(sequence,Array.from({length:16},(_,i)=>i===7));
const rows=[];
const eyes=[[0,0],[8133.25,-7381.5],[-8821.5,7174.75],[-211.125,-47.5]];
for(const eye of eyes){
 for(const h of [-450,-22,-1.25,0,1,5.5,962.5,2417,9238])for(const x of [-8000,-7500,-4000,0,4000,8000])
   for(const z of [-8000,-4812.5,-4000,0,4000,8000]){
    const shift=[33_123.25,-41_013.125];
    rows.push([h,x,z,eye[0],eye[1]],[h,x+shift[0],z+shift[1],eye[0]+shift[0],eye[1]+shift[1]]);
   }
}
const dir=mkdtempSync(join(tmpdir(),'tailfin-curvature-'));
try {
 const src=join(dir,'curve.cpp'),exe=join(dir,'check');
 const cpp='#include <iostream>\n#include <iomanip>\n#include <algorithm>\nusing std::max;\n'+
  'struct float2{float x,z;}; float2 operator-(float2 a,float2 b){return {a.x-b.x,a.z-b.z};}\n'+
  'float dot(float2 a,float2 b){return a.x*b.x+a.z*b.z;}\n'+shader+
  '\nint main(){float h,x,z,a,b;while(std::cin>>h>>x>>z>>a>>b)std::cout<<std::setprecision(10)<<mapzenCurvedHeight(h,{x,z},{a,b})<<std::endl;}';
 writeFileSync(src,cpp);execFileSync('c++',['-std=c++17','-O2',src,'-o',exe],{stdio:'inherit'});
 const actual=execFileSync(exe,[],{encoding:'utf8',input:rows.map(x=>x.join(' ')).join('\n')}).trim().split('\n').map(Number);
 assert.equal(actual.length,rows.length);
 let worst=0;
 for(const [i,row] of rows.entries()){
   const expected=source(...row);
   assert.equal(expected[0],row[1]);assert.equal(expected[2],row[2]);
   const delta=Math.abs(expected[1]-actual[i]);assert(delta<0.0006,JSON.stringify([row,expected,actual[i],delta]));
   worst=Math.max(worst,delta);
   if(i%2)assert.equal(actual[i],actual[i-1]);
 }
 const diagonalSag=-source(0,8000,8000,0,0)[1];
 assert(diagonalSag>10 && diagonalSag<10.1);
 console.log(JSON.stringify({rendered:false,provider:false,sourcePositions:rows.length,translatedPairs:rows.length/2,
    maximumErrorMetres:worst,diagonalSagMetres:diagonalSag,scopeOptions:16}));
}finally{rmSync(dir,{recursive:true,force:true});}
