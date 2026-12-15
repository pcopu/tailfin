const assert=require('node:assert/strict');
const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/atmosphere/atmosphere-uniforms.ts'],{encoding:'utf8'});
const c=source.slice(source.indexOf('export const WEATHER_WORLD_SPAN'),source.indexOf('export interface AtmosphereUniforms')).replaceAll('export ','');
const sample=source.slice(source.indexOf('function samplePeriodicRgba'),source.indexOf('export type SkyRadianceEvalFn')).replaceAll('export ','');
const call=new Function('THREE',c+';const WEATHER_TEX_SIZE=256;'+stripTypeScriptTypes(sample)+';return sampleCloudDensityOnCpu;')({MathUtils:{
 clamp:(x,a,b)=>Math.min(b,Math.max(a,x)),lerp:(a,b,t)=>a+(b-a)*t,
 smoothstep:(x,a,b)=>{const t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t);}
}});
const cli='native/.build/debug/TailfinReplay';
const packed=execFileSync(cli,['--cloud-texture-bytes'],{maxBuffer:10*1024*1024});
const b=96**3*4,w=256**2*4,m=64**3*4;
assert.equal(packed.length,b+w+m);
const base=packed.subarray(0,b),weather=packed.subarray(b,b+w),detail=packed.subarray(b+w);
const rows=JSON.parse(execFileSync(cli,['--aircraft-density-source']));
let sampleCount=0,imc=0,positive=0,min=1;
for(const {values,density} of rows){
 const [x,y,z,dx,dz,hx,hz,enabled,baseY,topY,storm,overcast,core,coverage,hero]=values;
 const u={uWindOffset:{x:dx/64000,y:dz/64000},uHeroClearPos:{x:hx,y:hz},uCloudsEnabled:enabled,uCloudBase:baseY,uCloudTop:topY,
  uStormDarkening:storm,uOvercastMix:overcast,uImcCoreStrength:core,uCloudCoverage:coverage,uHeroClearance:hero};
 for(const k of Object.keys(u))u[k]={value:u[k]};
 u.noise3DTexture={image:{data:base,width:96}};u.detail3DTexture={image:{data:detail,width:64}};
 const match=call(u,{bytes:weather},x,y,z);
 assert(Math.abs(match-density)<3e-11,JSON.stringify({values,density,match}));
 if(!enabled)assert.equal(density,0);
 if(match>.0001&&match!==.96){positive++;min=Math.min(min,match);}
 if(core>.85&&enabled){assert.equal(match,.96);imc++;}
 sampleCount++;
}
assert(positive>10 && imc>100 && min<.1);
console.log(sampleCount+' executed original CPU sensor cases with real generated textures; '+positive+' heterogeneous cloud hits and '+imc+' IMC admissions.');
