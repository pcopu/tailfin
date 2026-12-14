import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const original=get('avionics/synthetic-vision.ts');
const style=get('config/weather.presets.ts');
const presets={};
for(const id of ['overcast-rain','thunderstorm']){
 const fields=style.match(new RegExp((id.includes('-')?"'"+id+"'":id)+': \\{([^}]+)\\}'))[1];
 presets[id]=Function('return ({'+fields+'});')();
}
presets['sky-clear']={rainIntensity:0};
const alpha=new Uint8ClampedArray(64*64*4);
const make=new Function('resolveWeatherStyle','createBuffer','clamp','RADAR_SIZE','RADAR_RADIUS_M',
  types(original.slice(original.indexOf('export function createWeatherSweep')).replace('export ','')).replace('function createWeatherSweep','return function createWeatherSweep'));
const radar=make(w=>presets[w],()=>{
 const canvas={},image={data:new Uint8ClampedArray(64*64*4)};
 const ctx={clearRect(){alpha.fill(0);},putImageData(b,_x,_y,_sx,row,_w,n){alpha.set(b.data.subarray(row*256,(row+n)*256),row*256);}};
 return {canvas,image,ctx};
},(x,a,b)=>Math.max(a,Math.min(b,x)),64,35*1852);
const getRadar=()=>radar((x,y,z)=>0.62+0.54*Math.sin(x*0.00019+y*0.00043)*Math.cos(z*0.00027));
let state=getRadar();
const actual=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--cirrus-radar-source'],{maxBuffer:2_000_000}));
assert.equal(actual.length,84);
for(let i=0;i<84;i++){
 let present=false;
 if(i===35){assert.equal(actual[i],null);alpha.fill(0);state=getRadar();continue;}
 state.draw({drawImage(){present=true;}},{
  weather:i>=60?'sky-clear':i>=23?'thunderstorm':'overcast-rain',locationLabel:i<40?'a':'b',posX:i*56,posZ:i*(-15)
 },i<49?i*0.07:(i-49)*0.08,1);
 if(present)assert.deepEqual(Buffer.from(actual[i],'base64'),Buffer.from(alpha),`scan ${i}`);
 else assert.equal(actual[i],null);
}
console.log('Cirrus radar: 84 original RGBA sweep/cadence/reset frames; sterile and missing data hidden.');
