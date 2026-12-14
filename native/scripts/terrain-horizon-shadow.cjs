const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/terrain/terrain-dem-sampler.ts'],{encoding:'utf8'});
const body=source.slice(source.indexOf('  const sampleTerrainSunTSL ='),source.indexOf('  return { computeMidWeightTSL'));
const {stripTypeScriptTypes}=require('node:module');
const run=new Function('r',`
 class N {
  constructor(v){this.v=v} get x(){return new N(this.v[0])} get y(){return new N(this.v[1])}
  get z(){return new N(this.v[2])} get xy(){return new N(this.v.slice(0,2))}
  get xz(){return new N([this.v[0],this.v[2]])}
  op(arg,f){const x=arg instanceof N?arg.v:arg;return new N(Array.isArray(this.v)?this.v.map((v,i)=>f(v,Array.isArray(x)?x[i]:x)):f(this.v,x))}
  add(b){return this.op(b,(a,b)=>a+b)} sub(b){return this.op(b,(a,b)=>a-b)}
  mul(b){return this.op(b,(a,b)=>a*b)} div(b){return this.op(b,(a,b)=>a/b)}
  toVar(){return new N(this.v)} assign(n){this.v=n.v}
 }
 const Fn=f=>(...args)=>f(args),float=x=>new N(x),max=(a,b)=>float(Math.max(a.v,b.v));
 const mix=(a,b,c)=>a.add(b.sub(a).mul(c));
 const smoothstep=(a,b,x)=>{let t=Math.min(1,Math.max(0,(x.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t));};
 const MID_DEM_SIZE=257,midDemTex={},uMidBounds=new N([0,0,r.inv,1]),demUv=(p,n)=>p.mul(n-1).add(.5).div(n);
 const texture=(_t,uv)=>({level:()=>{const [x,y]=uv.v;return {r:float(x*1460+y*240+950*Math.sin(x*24)*Math.cos(y*14)-250)};}});
 `+stripTypeScriptTypes(body,{mode:'strip'})+
 ';return sampleTerrainSunTSL(new N([r.x/r.inv,r.y/r.inv]),new N([r.sx,r.sy,r.sz]),float(r.weight)).v;');
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-terrain-horizon-shadow']));
for(const r of rows){assert(Math.abs(run(r)-r.light)<1e-12);assert.equal(r.calls,r.weight===0?0:9);}
console.log(rows.length+' pinned direct terrain horizon samples; zero-weight receivers do not access the mid grid');
