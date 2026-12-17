const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const {mkdtempSync,rmSync,readFileSync,writeFileSync}=require('node:fs'),{tmpdir}=require('node:os'),{join}=require('node:path');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/world/terrain/'+p+'.ts'],{encoding:'utf8'});
const cut=(s,a,b)=>s.slice(s.indexOf(a),b?s.indexOf(b):s.length), terrain=read('terrain-shader');
const ocean=stripTypeScriptTypes(cut(read('ocean-shader'),'export function classifyCoast','export function shadeWater'),{mode:'strip'}).replace('export ','');
const lit=stripTypeScriptTypes(cut(read('night-lights'),'export function nightWaterReflection'),{mode:'strip'}).replace('export ','');
const shim=`
 class V {
   constructor(v){this.v=v}
   op(y,f){const a=this.v,b=y instanceof V?y.v:y;return new V(Array.isArray(a)?a.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):Array.isArray(b)?b.map(x=>f(a,x)):f(a,b))}
   add(y){return this.op(y,(a,b)=>a+b)} sub(y){return this.op(y,(a,b)=>a-b)} mul(y){return this.op(y,(a,b)=>a*b)} div(y){return this.op(y,(a,b)=>a/b)}
   oneMinus(){return this.op(0,a=>1-a)} toVar(){return new V(this.v)} addAssign(y){this.v=this.add(y).v}
   get x(){return float(this.v[0])} get y(){return float(this.v[1])} get z(){return float(this.v[2])} get w(){return float(this.v[3])}
   get r(){return this.x} get g(){return this.y} get b(){return this.z} get a(){return this.w}
   get rgb(){return vec3(this.x,this.y,this.z)} get xz(){return vec2(this.x,this.z)} get xy(){return vec2(this.x,this.y)}
 }
 const float=x=>new V(x),vec2=(...a)=>new V(a.map(x=>x instanceof V?x.v:x)),vec3=vec2;
 const max=(a,b)=>a.op(b,Math.max),min=(a,b)=>a.op(b,Math.min),clamp=(x,a,b)=>min(max(x,a),b);
 const mix=(a,b,t)=>a.add(b.sub(a).mul(t));
 const smoothstep=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t));};
`;
const classify=new Function('o',shim+ocean+`
 const hC=float(o.h),tropical=float(o.tropical),slopeUp=float(o.slope),satLuma=float(o.luma),snowMask=float(o.snow),
       rawSat=vec3(...o.raw),wMid=float(o.mid),xz=vec2(0,0);
 const spectral=classifyCoast(vec3(o.h,0,0,o.coverage),rawSat,vec3(...o.reference),float(o.base),tropical);
 const {sea:spectralSea,waterEvidence}=spectral;
 const params={uniforms:{uTropical:tropical},
       surface:{sample:()=>({water:float(o.water),weight:float(o.trust),bridge:float(o.bridge)})}};
 `+cut(terrain,'    const mapped = params.surface.sample(xz);','    const nearGeoFade =')+
 cut(terrain,'    const flatWater =','    const rockMask =')+`
return [sea,inlandWaterMask,span,waterMask,dryDeck,waterEvidence].map(x=>x.v);`);
const expect=(x,y)=>{assert.equal(x.length,y.length);x.forEach((r,i)=>assert(Math.abs(r-y[i])<2e-11,`${r} vs ${y[i]}`));};
const reflection=new Function('o','expect',shim+lit+`
 if(o.sun>=.025 || o.weight<=.001) {expect(o.sampled,[]);return [0,0,0];}
 const midMap={},amp={};let k=0;
 const texture=(tex,p)=>({level:lod=>{
   const s=o.sampled[k];
   if(tex===midMap){expect(p.v,s.slice(2,4));assertNumber(lod.v,0.5);return vec3(s[4],s[5],0);}
   expect(p.v,s.slice(0,2));assertNumber(lod.v,0);return vec3(0,0,0,(s[2]<0||s[2]>1||s[3]<0||s[3]>1)?0:s[6]);
 }});
 const assertNumber=(a,b)=>expect([a],[b]),vnoise2TSL=()=>float(o.ripple);
 const surface={sample:(p,lod)=>{
   const s=o.sampled[k++];expect(p.v,s.slice(0,2));assertNumber(lod,1.6);
   return {water:float(s[7]),weight:float(s[8]),lamps:float(s[9])};
 }};
 const got=nightWaterReflection({surface,lights:{texture:amp,bounds:vec3(0,0,1)},xz:vec2(...o.world),
   view:vec3(...o.view),sunY:float(o.sun),midMap,midUV:vec2(...o.mid),midScale:float(o.scale),weight:float(o.weight)}).v;
 expect([k],[4]);return got;`);
const dir=mkdtempSync(join(tmpdir(),'tailfin-shore-optics-'));
try {
 const source=readFileSync('native/Sources/TailfinMetal/PackedSpectralWaterMetal.swift','utf8');
 const body=source.match(/bool packedSpectralSupport[^]*?\n    \}/)[0];
 const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
 assert.match(host,/hasFineAtlas && atlas && \(surveyedEnvelope \|\| heldSpectral\)/);
 assert.match(host,/mappedBridgeReceiver=mapped\.a>\.001f/);
 assert.match(host,/packedSpectralBound=sourcePackedSpectralWater && boundPackedGeometricBump/);
 const cpp=join(dir,'spectral.cpp'),kernel=join(dir,'spectral');
 writeFileSync(cpp,'#include <iostream>\nstruct float2 {float x,y;};struct yes {bool x,y;};\n'
   +'bool all(yes a){return a.x&&a.y;} yes operator>=(float2 a,float b){return {a.x>=b,a.y>=b};}\n'
   +'yes operator<=(float2 a,float b){return {a.x<=b,a.y<=b};}\n'+body+
   '\nint main(){float w;float2 uv;while(std::cin>>w>>uv.x>>uv.y)std::cout<<packedSpectralSupport(w,uv)<<"\\n";}');
 execFileSync(process.env.CXX||'c++',['-std=c++17','-O2',cpp,'-o',kernel]);
 const rows=[];
 for(const w of [0,.5,.9999,1])for(const u of [-.01,0,.00049,.0005,.15,.5,.9995,.99951,1.01])for(const v of [-.01,.0005,.5,.9995,1.01])rows.push([w,u,v]);
 const admitted=execFileSync(kernel,[],{input:rows.map(o=>o.join(' ')).join('\n'),encoding:'utf8'}).trim().split('\n').map(Number);
 assert.equal(admitted.length,rows.length);
 for(const [i,[w,u,v]] of rows.entries())assert.equal(admitted[i],Number(w===1 && [u,v].every(x=>x>=.0005&&x<=.9995)));
 let wet=0,dry=0;
 for(let seed=0;seed<4096;seed++){
   const [h,coverage,raw,reference]=[
     [-82,0,[.03,.08,.11],[.012,.03,.056]],[-3,.21,[.041,.07,.085],[.02,.051,.089]],
     [5,1,[.06,.1001,.112],[.015,.05,.07]],[460,1,[.16,.12,.059],[.082,.083,.065]]
   ][seed%4];
   const o={h:h+(seed%37)*.095,tropical:(seed%63)/62,slope:1-(seed%14)*.0002,
     luma:.07+(seed%17)*.003,snow:0,raw,reference,coverage,base:1,water:0,trust:0,bridge:0,mid:(seed%18)/17};
   if(classify(o)[3]>.001)wet++;else dry++;
 }
 assert.equal(wet,3072);assert.equal(dry,1024);
 console.log(rows.length+' compiled packed boundaries; original classifier had '+wet+' wet and '+dry+' dry full-source cases without vector trust. No missing-data skirt or GPU claim.');
 const exe=join(dir,'fixture');
 execFileSync('swiftc',['native/Sources/TailfinCore/MappedWaterOptics.swift','native/scripts/mapped-water-optics-fixture.swift','-o',exe]);
 const {classify:records,shore}=JSON.parse(execFileSync(exe,{maxBuffer:2*1024*1024}));
 for(const o of records)expect(classify(o),[o.got.sea,o.got.inland,o.got.span,o.got.mask,o.got.dryDeck,o.got.evidence]);
 assert(records.some(o=>o.got.inland>.7));assert(records.some(o=>o.got.span>.45));
 for(const o of shore)expect(reflection(o,expect),o.values);
 assert(shore.some(o=>o.values[0]>.001)&&shore.some(o=>o.sampled.length&&o.sampled.every(a=>a[2]<0)));
 console.log(records.length+' original mapped sea, inland, dry deck and bridge responses; '+shore.length+' directional shore samples including real tap positions, source bounds and dusk cutoff');
}finally{rmSync(dir,{recursive:true,force:true});}
