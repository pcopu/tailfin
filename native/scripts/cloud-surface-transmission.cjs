const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const path='src/atmosphere/cloud-volume.ts';
const original=execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const code=original.slice(original.indexOf('  const layerSample ='),original.indexOf('  // A rough surface'));
const oracle=new Function('near','far','offset','u',`
 const Fn=f=>(...a)=>f(a), If=(a,f)=>{if(a.v)f()};
 const vec2=(...x)=>new N(x.length===1?[x[0],x[0]]:x);
 const vec3=(...x)=>new N(x);
 const vec4=(x)=>new N(Array(4).fill(x));
 const float=x=>new N(x);
 function unpack(x){return x instanceof N?x.v:x}
 class N {
  constructor(v){this.v=Array.isArray(v)?v.map(unpack):v;}
  get x(){return new N(this.v[0])} get y(){return new N(this.v[1])}
  get z(){return new N(this.v[2])} get xz(){return new N([this.v[0],this.v[2]])}
  get xy(){return new N(this.v.slice(0,2))} get rga(){return new N([this.v[0],this.v[1],this.v[3]])}
  op(y,f){const b=unpack(y);return new N(Array.isArray(this.v)?this.v.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):f(this.v,b))}
  add(b){return this.op(b,(x,y)=>x+y)} sub(b){return this.op(b,(x,y)=>x-y)}
  mul(b){return this.op(b,(x,y)=>x*y)} div(b){return this.op(b,(x,y)=>x/y)}
  lessThan(b){return this.op(b,(x,y)=>x<y)} greaterThan(b){return this.op(b,(x,y)=>x>y)}
  and(b){return this.op(b,(x,y)=>x&&y)}
  toVar(){return new N(this.v)} toConst(){return this} assign(x){this.v=unpack(x);}
 }
 const smoothstep=(a,b,x)=>{let t=Math.max(0,Math.min(1,(x.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t))};
 const max=(a,b)=>float(Math.max(a.v,b.v)),abs=a=>a.op(0,x=>Math.abs(x));
 const clamp=(x,a,b)=>float(Math.min(b.v,Math.max(a.v,x.v)));
 const dot=(a,b)=>float(a.v.reduce((n,x,i)=>n+x*b.v[i],0));
 const mix=(a,b,t)=>a.add(b.sub(a).mul(t));
 const texture3DLevel=(channel,v)=>new N(channel(v.v));
 near.uvw=p=>new N(near.coords(p.v));far.uvw=p=>new N(far.coords(p.v));
 offset=new N(offset);u=Object.fromEntries(Object.entries(u).map(([k,v])=>[k,new N(v)]));
 `+stripTypeScriptTypes(code,{mode:'strip'})+';return (x,z,y)=>surfaceLight(vec2(x,z),float(y)).v;');
const mode=process.argv.slice(2);
assert(mode.length===0||(mode.length===1&&mode[0]==='original-volume-key'));
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-cloud-surface-transmission',...mode]));
const moon=[-.53,.29,-.795],ln=Math.hypot(...moon);
let activeMoon=0,stagedMoon=0;
for(const {p,wind,eye,sun,base,enabled,n,f,light,nearCalls,farCalls,solarElevation} of rows){
 if(mode.length){
  assert(Number.isFinite(solarElevation));
  if(solarElevation< -4){
   assert(sun.every((v,i)=>Math.abs(v-moon[i]/ln)<1e-14));
   activeMoon++;
   if(enabled&&light<1)stagedMoon++;
  }
 }else{assert.equal(solarElevation,undefined);}
 let nc=0,fc=0;
 function cache(v,near){return {coords:p=>[(p[0]-v[0])/v[2]+.5,(p[2]-v[1])/v[2]+.5,(p[1]-v[3])/v[4]],
 light:([x,y,z])=>{if(near)nc++;else fc++;const q=(u)=>Math.min(1,Math.max(0,u));
 return [q(.14+.65*x),q(.18+.5*y),.33,q(.2+.7*z)];}}}
 const sample=oracle(cache(n,true),cache(f,false),wind,{uCameraPos:[eye[0],0,eye[1]],uLightDir:sun,uCloudBase:base,uCloudsEnabled:enabled?1:0});
 assert(Math.abs(sample(p[0],p[2],p[1])-light)<1e-12);assert.equal(nc,nearCalls);assert.equal(fc,farCalls);
}
if(mode.length){assert.equal(rows.length,792);assert.equal(activeMoon,352);assert(stagedMoon>90);}
else{assert.equal(rows.length,440);}
console.log(rows.length+' original cloud-surface receiver transmissions and precise cascade sample counts'
    +(mode.length?'; '+activeMoon+' lunar cases, '+stagedMoon+' nonneutral enabled lunar receivers':''));
