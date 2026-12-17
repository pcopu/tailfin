import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/terrain/night-lights.ts'],{encoding:'utf8'});
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);};
const shim=cut(readFileSync('native/scripts/water-reflection.mjs','utf8'),'class N {','const original=new Function');
const expression=cut(source,'  const uv = xz.mul(lights.bounds.z).add(lights.bounds.xy);','\n}\n\nexport function nightWaterReflection');
const compute=new Function(shim+`
const float=n,vec2=v,vec3=v,smoothstep=smooth,max=(a,b)=>n(a).zip(b,Math.max);
return r=>{
 const xz=v(1900,-4300),gradient=v(...r.grad),footprint=n(5),luma=n(r.luma),chroma=n(r.chroma),slope=n(r.slope),sunY=n(r.sun);
 const lights={bounds:v(.4,.8,1e-6),texture:null};
 const texture=()=>({level:()=>v(0,0,0,r.radiance)});
 const input={mapped:{lamps:n(r.road*r.trust),bridge:n(r.bridge*r.trust),weight:n(r.trust)},
   surface:{sample:()=>({lamps:n(r.network)})}};
 let c=0,d=0;
 const vnoise2TSL=()=>n([r.district,r.white][c++]);
 const lamps=()=>n([r.street,r.window][d++]);
`+expression.replace(/return (mix\([^;]*);/s,'return ($1).v;')+'\n};')();
const msl=readFileSync('native/Sources/TailfinMetal/AlpineNightMetal.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
for(const token of ['-.125f,.025f,sunY','.007f,.033f,network.g','*.51f','(.69f,.95f,slope)',
  '(.046f,.25f,luma)','(.24f,.58f,chroma)','masonry*.61f+boundaries*.38f+.012f',
  'bridge=mapped.b*mapped.a','(b*.78f+a*.14f)*developed+lanes','mapped.a)*strength'])assert(msl.includes(token),token);
assert.match(host,/level\(0.f\)\)\.r;\s*land\+=alpineGroundLamps/);
const sm=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x-a)/(b-a)));return t*t*(3-2*t);};
const mix=(a,b,w)=>a+(b-a)*w;
function translated(r){
 const dusk=1-sm(-.125,.025,r.sun),strength=Math.max(r.radiance,sm(.007,.033,r.network)*.51)*dusk*sm(.69,.95,r.slope),
       masonry=sm(.046,.25,r.luma)*(1-sm(.24,.58,r.chroma)),
       developed=masonry*.61+sm(.018,.12,Math.abs(r.grad[0])+Math.abs(r.grad[1]))*.38+.012;
 const warm=[1,.76,.52],street=warm.map((v,i)=>mix([1,.405,.092][i],v,sm(.18,.82,r.district))),
       windows=warm.map((v,i)=>mix(v,[.51,.75,1][i],sm(.54,.82,r.white)));
 const road=r.road*r.trust,bridge=r.bridge*r.trust;
 return street.map((v,i)=>{
    const a=v*(r.street*2.45+.036),b=windows[i]*(r.window*2.2+.024)*masonry;
    const lanes=mix(v,[1,.59,.27][i],bridge*.78)*road*(road+.38)*mix(.55,1.12,r.district);
    return mix((a+b)*developed,(b*.78+a*.14)*developed+lanes,r.trust)*strength;
 });
}
let rows=0,identity=0,visible=0,max=0;
for(const sun of [-.2,-.125,-.08,0,.025,.16])for(const slope of [.6,.69,.82,.95,1])
for(const trust of [0,.2,1])for(let i=0;i<9;i++){
 const r={sun,slope,trust,road:i*.045,bridge:i%2,grad:[i*.014,-i*.011],
   luma:.054+i*.032,chroma:.08+i*.034,radiance:i%3===0?0:.1+i*.047,network:i*.009,
   district:.1+i*.097,white:.09+i*.102,street:.051+i*.043,window:.011+i*.067};
 const actual=compute(r),want=translated(r);
 actual.forEach((x,j)=>{const d=Math.abs(x-want[j]);max=Math.max(max,d);assert(d<1e-13)});
 rows++;
 if(sun>=.025||slope<=.69){assert(actual.every(v=>v===0));identity++;}
 else if(actual.some(v=>v>.001))visible++;
}
assert.equal(rows,810);assert(visible>160&&identity===486);
console.log(JSON.stringify({rows,unlitDayOrSlope:identity,visibleNight:visible,maxDifference:max,rendered:false,provider:false}));

{
 let rows=0,shown=0,zero=0,max=0;
 for(const sun of [-.4,-.125,-.06,0,.025,.2])for(const slope of [.62,.69,.76,.93,1])
 for(const radiance of [0,.03,.18,.55])for(const luma of [.045,.076,.125,.23,.4]){
   const r={sun,slope,trust:0,road:0,bridge:0,network:0,radiance,luma,
     grad:[.033,-.022],chroma:.082,district:.38,white:.74,street:.14,window:.26};
   const expect=sun<.025&&slope>.69&&radiance>0;
   const actual=compute(r),want=translated(r);
   for(let i=0;i<3;i++){const d=Math.abs(actual[i]-want[i]);max=Math.max(max,d);assert(d<1e-13);}
   assert.equal(actual.some(v=>v>0),expect);
   if(expect)shown++;else zero++;rows++;
 }
 console.log(JSON.stringify({mapWeightZero:true,alphaOnlyRows:rows,groundLampsShown:shown,confirmedUnlit:zero,max,rendered:false,provider:false}));
}

const shader=execFileSync('git',['show',pin+':src/world/terrain/terrain-shader.ts'],{encoding:'utf8'});
assert.match(shader,/If\(uSunDir.y.lessThan\(0.025\), \(\) => \{\s*resolved.addAssign\(\s*nightEmission/);
assert.match(msl,/#ifdef TAILFIN_ALPINE_UNMAPPED_NIGHT\s+bool alpineNightAtlasSupport/);
assert.match(msl,/land>.5f && far==1.f && mid==1.f &&\s*all\(u>=.0005f\) && all\(u<=.9995f\) && all\(v>=.0008f\) && all\(v<=.9992f\)/);
assert.match(host,/const bool alphaPair=actualPair && alpineNightAtlasSupport\(inputs.farMask,inputs.midMask,p.ocean.x,/);
assert.match(host,/if\(\(mappedPair \|\| alphaPair\) && alpineNightView.w>.5f && p.sun.y<.025f && all\(nightUV>=0.f\) && all\(nightUV<=1.f\)\) \{\s+float4 receiver=float4\(0.f\),network=float4\(0.f\);/);
assert.match(host,/#ifdef TAILFIN_ALPINE_MAPPED_WATER\s*if\(mappedPair\) \{\s*float unusedBank;\s*receiver=mapped;\s*network=alpineMapSampleLevel/);
assert.match(host,/#ifdef TAILFIN_ALPINE_NIGHT_SHORE\s*if\(mappedPair\) waterColor\+=alpineNightWater/);
