import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
import {createHash} from 'node:crypto';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=file=>execFileSync('git',['show',pin+':src/'+file],{encoding:'utf8'});
class Geometry {
 constructor(){this.a={};}
 setAttribute(name,n){this.a[name]=n;}
 setIndex(z){this.i=z;}
}
class BufferAttribute {constructor(a){this.array=a;}}
const fake={BufferGeometry:Geometry,BufferAttribute,Sphere:class {},Vector3:class {}};
const constants=get('world/world-constants.ts').match(/^export const CLIPMAP_.*;$/gm).map(s=>s.replace('export ','')).join('\n');
const geom=get('world/terrain/terrain-geometry.ts');
const build=Function('THREE',constants+types(geom.slice(geom.indexOf('export function createClipmapGeometry'))).replace('export ','')+';return createClipmapGeometry;')(fake);
const src=build();
const digest=x=>createHash('sha256').update(Buffer.from(x.buffer,x.byteOffset,x.byteLength)).digest('hex');
const actual=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--terrain-clipmap-source']));
assert.equal(actual.grid,digest(src.a.aGridPos.array));assert.equal(actual.meta,digest(src.a.aRingMeta.array));
assert.equal(actual.indices,digest(src.i.array));assert.equal(actual.indexCount,src.i.array.length);
assert.equal(actual.vertexCount,src.a.aGridPos.array.length/2);
const vert=get('world/terrain/terrain-dem-sampler.ts');
const block=vert.slice(vert.indexOf('    const gPos ='),vert.indexOf('    const dem = sampleTerrainDemTSL(vec2(wx, wz));'));
class Scalar {
 constructor(n){this.n=n;}
 plus(s,f){return new Scalar(f(this.n,s instanceof Scalar?s.n:s));}
 add(s){return this.plus(s,(a,b)=>a+b);}sub(s){return this.plus(s,(a,b)=>a-b);}
 mul(s){return this.plus(s,(a,b)=>a*b);}div(s){return this.plus(s,(a,b)=>a/b);}
 toVar(){return new Scalar(this.n);}oneMinus(){return new Scalar(1-this.n);}
 addAssign(s){this.n+=s.n;}
}
const fl=n=>new Scalar(n),max=(a,b)=>fl(Math.max(a.n,b.n)),abs=a=>fl(Math.abs(a.n)),floor=a=>fl(Math.floor(a.n));
const smooth=(a,b,c)=>{const t=Math.max(0,Math.min(1,(c.n-a.n)/(b.n-a.n)));return fl(t*t*(3-2*t));};
const run=new Function('attribute','uCamXZ','float','floor','clamp','step','mix','abs','max','smoothstep',
 constants+';const OCEAN_RADIUS=325000;'+block+';return [wx.n,wz.n];');
for(const [g,m,focus,expected] of actual.samples) {
 const [x,z]=run((name)=>name==='aGridPos'?{x:fl(g[0]),y:fl(g[1])}:{x:fl(m[0]),y:fl(m[1]),z:fl(m[2]),w:fl(m[3])},
 {x:fl(focus[0]),y:fl(focus[1])},fl,floor,(x,a,b)=>fl(Math.max(a.n,Math.min(b.n,x.n))),
 (a,b)=>fl(b.n>=a.n?1:0),(a,b,t)=>fl(a.n+(b.n-a.n)*t.n),abs,max,smooth);
 assert(Math.abs(x-expected[0])<1e-8 && Math.abs(z-expected[1])<1e-8);
}
console.log(`Clipmap: ${actual.vertexCount} vertices and ${actual.indexCount} indices byte-identical to upstream; ${actual.samples.length} exact trimmed, snapped and morphed positions.`);
