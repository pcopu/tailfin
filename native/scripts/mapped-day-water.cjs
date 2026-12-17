const assert=require('node:assert/strict');
const fs=require('node:fs');
const {execFileSync}=require('node:child_process');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const orig=path=>execFileSync('git',['show',pin+':src/'+path+'.ts'],{encoding:'utf8'});
const core=orig('world/terrain/ocean-shader');
const source=fs.readFileSync('native/Sources/TailfinMetal/OceanMetal.swift','utf8');
const host=fs.readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const sample=fs.readFileSync('native/Sources/TailfinMetal/CaptureAncillaryMetal.swift','utf8');
const stm=(src,name)=>{const m=src.match(new RegExp('const (?:float3? )?'+name+'\\s*=([\\s\\S]*?);'));assert(m,name);return m[1]};
const run=(src,names,prefix,convert,scope)=>new Function(...Object.keys(scope),
 prefix+names.map(n=>'const '+n+'='+convert(stm(src,n))+';').join('\n')+'return ['+names+']')(...Object.values(scope));
const smoothstep=(a,b,x)=>{const t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t)};
const mix=(a,b,t)=>a+(b-a)*t;
const shim=`
class V {
 constructor(v){this.v=v} op(y,f){return new V(f(this.v,y instanceof V ? y.v:y))}
 add(y){return this.op(y,(a,b)=>a+b)} sub(y){return this.op(y,(a,b)=>a-b)} mul(y){return this.op(y,(a,b)=>a*b)}
 negate(){return new V(-this.v)} oneMinus(){return new V(1-this.v)} toVar(){return this}
 get x(){return this} get y(){return this}
}
const float=x=>new V(x),max=(a,b)=>float(Math.max(a.v,b.v)),
 smoothstep=(a,b,x)=>float(ss(a.v,b.v,x.v)),mix=(a,b,t)=>float(mm(a.v,b.v,t.v)),cos=x=>float(Math.cos(x.v));
const {h,bank,trust,tropical,patch,lake,foamNoise,ripples,time,state,footprint}=
 Object.fromEntries(Object.entries(o).map(([k,v])=>[k,float(v)]));
const dem=h,uTropical=tropical,uElapsed=time;
`;
const names=['depth','bed','nearLand','shoalScatter','runup','cresting','breaker'];
const mslPrefix=`
const {h,bank,trust,tropical,patch,lake,foamNoise,ripples,time,state,footprint}=o;
const mapped=true,max=Math.max,cos=Math.cos;
`;
const msl=expr=>expr.replace(/(?<=[\d.])f\b/g,'').replace(/\.(?=\s|\)|,|;|$)/g,'.0');
const toMSL=source.replace('const float nearBank','const float nearLand')
 .replace('const float3 scatter=', 'const float shoalScatter=(1.f-smoothstep(50.f,520.f,bank))*trust*(1.f-lake);\nconst float3 scatter=')
 .replace('const float breaker=', 'const float cresting=cos(runup*.35f+time*1.25f)*.38f+.62f;\nconst float breaker=');
assert.match(source,/\(1\.f-smoothstep\(50\.f,520\.f,bank\)\)\*trust\*\(1\.f-lake\)\*\.19f\+\.13f/);
assert.match(source,/cos\(runup\*\.35f\+time\*1\.25f\)\*\.38f\+\.62f/);
assert.match(source,/float3\(-\.32f,-\.145f,-\.105f\)\*bed/);
const terrain=orig('world/terrain/terrain-shader');
assert.match(terrain,/level\(float\(1\.8\)\)\.rgb, wMid/);
assert.match(terrain,/level\(float\(5\.05\)\)\.rgb, wMid/);
assert.match(host,/mix\(far\.center,atlasMid\.sample\(waterTap,uvMid,level\(1\.8f\)\)\.rgb,wMid\)/);
assert.match(host,/mix\(far\.center,atlasMid\.sample\(waterTap,uvMid,level\(5\.05f\)\)\.rgb,wMid\)/);
assert.match(host,/const bool surveyedEnvelope=wMid>\.001f && mapped\.a>\.001f && all\(oceanUV>=0\.f\) && all\(oceanUV<=1\.f\)/);
assert.match(host,/if\(hasFineAtlas && atlas && \(surveyedEnvelope \|\| heldSpectral\)\)/);
assert.match(orig('world/streaming/surface-map'),/value\.a\.mul\(255\)\.sub\(SHORE_OFFSET\)/);
assert.match(sample,/bank=max\(0\.f,raw\.a\*255\.f-16\.f\)/);
let state=31,n=0,wetBreakers=0,shore=0;
const random=()=>((state=(Math.imul(state,1664525)+1013904223)>>>0)/4294967296);
for (const a of [0,4,15,16,17,27,63,140,255]) for(const edge of [0,.31,.96,1.2,1.47,1.6])
for (const lake of [0,.31,1]) for(let k=0;k<20;k++) {
 const bank=Math.max(0,a-16);
 const trust=(1-smoothstep(.96,1.47,edge))*smoothstep(0,16/255,a/255);
 const o={lake,bank,trust,h:180*random()-100,tropical:random(),patch:random(),foamNoise:random(),ripples:random(),
  time:20*random(),state:.1+2.2*random(),footprint:75*random()};
 const x=run(core,names,shim,x=>x,{o,ss:smoothstep,mm:mix}).map(v=>v.v);
 const y=run(toMSL,names,mslPrefix,msl,{o,smoothstep,mix});
 x.forEach((v,i)=>assert(Math.abs(v-y[i])<1e-11,names[i]+': '+v+' vs '+y[i]));
 if(trust===0)assert.equal(y[0],Math.max(-o.h,10));
 if(lake===1)assert.equal(y.at(-1),0);
 if(y.at(-1)>0)wetBreakers++;
 if(trust>0 && Math.abs(y[0]-Math.max(-o.h,10))>1e-9)shore++;
 n++;
}
assert(wetBreakers>100 && shore>100);
console.log(n+' pinned daytime optical records: depth/bed, shore reef, turbidity and breakers; checked dual mid mip and native admission bindings');
