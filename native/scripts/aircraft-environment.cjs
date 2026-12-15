const {execFileSync}=require('node:child_process');
const assert=require('node:assert/strict');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/atmosphere/'+p+'.ts'],{encoding:'utf8'});
const rig=read('atmosphere-rig');
const weatherFx=read('weather-lighting');
const planned=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--aircraft-environment-source']));
const expect=(a,b,t=3e-11)=>{assert.equal(a.length,b.length);a.forEach((x,i)=>assert(Math.abs(x-b[i])<=t*Math.max(1,Math.abs(x)),x+' vs '+b[i]));};
const due=rig.slice(rig.indexOf('    const elevationDelta ='),rig.indexOf('\n  };',rig.indexOf('    const elevationDelta =')));
const cadence=new Function('weather','sunEl','sunAz','nowSec','lastPmremWeather','lastPmremSunEl','lastPmremSunAz','lastPmremTime','rebuildSkyPMREM',due);
let old=null,hits=0;
for(const {stamp:s,began,success} of planned.events) {
 let hit=false;
 cadence(s.weather,s.elevation,s.azimuth,s.elapsed,old?.weather??null,old?.elevation??-999,old?.azimuth??-999,old?.elapsed??-10,()=>hit=true);
 assert.equal(hit,began);
 if(hit && success){old=s;hits++;}
}
assert(planned.staleRefused&&hits>30&&hits<500);
assert.match(rig,/evalSkyRadiance\(dir, float\(0\), float\(1\)\)/);
const blend=rig.match(/smoothstep\(float\(([-.\d]+)\), float\(([-.\d]+)\), dir.y\)/).slice(1).map(Number);
const weight=y=>{const t=Math.min(1,Math.max(0,(y-blend[0])/(blend[1]-blend[0])));return t*t*(3-2*t);};
const len=q=>Math.hypot(...q),unit=q=>q.map(v=>v/len(q)),dot=(q,p)=>q.reduce((v,a,i)=>v+a*p[i],0);
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const sample=(q,l)=>q.map((x,i)=>x*x+[.11,.07,.031][i]*l);
function filter({index,roughness:r,side,bias,kernel},ray) {
 const n=unit(ray),q=r**4;
 assert.equal(side,256>>index);
 assert(Math.abs(r-(1-Math.sqrt(1-index/5)))<1e-13);
 assert.equal(kernel,index===0?'mirror':index<3?'importance':'integrate');
 if(index===0)return [sample(n,0),1];
 let total=0,count=0;const result=[0,0,0];
 const push=(p,l,w)=>{sample(p,l).forEach((x,i)=>result[i]+=x*w);total+=w;count++};
 if(index<3){
  const t=unit(cross(Math.abs(n[2])<.999?[0,0,1]:[1,0,0],n)),b=cross(n,t);
  assert(Math.abs(bias-(8+.5*Math.log2(6/(256*q))+.5))<1e-12);
  for(let i=0;i<256;i++){
   const x=i/256,rev=parseInt(i.toString(2).padStart(8,'0').split('').reverse().join(''),2)/256;
   // Half-vector construction rather than the port's directly sampled reflection.
   const h2=(1-x)/(1+(q-1)*x),hs=Math.sqrt(Math.max(0,1-h2)),hc=Math.sqrt(h2);
   const h=t.map((v,j)=>n[j]*hc+(v*Math.cos(rev*2*Math.PI)+b[j]*Math.sin(rev*2*Math.PI))*hs);
   const l=n.map((v,j)=>2*hc*h[j]-v),nl=dot(n,l);
   if(nl>0)push(l,Math.max(Math.log2(q/(1+(q-1)*x))+bias,0),nl);
  }
 } else {
  // Independent six-face traversal rather than paired positive faces.
  for(let xyz=0;xyz<3;xyz++) for(const sign of [-1,1]) for(let j=0;j<16;j++) for(let i=0;i<16;i++){
   const uv=[(i+.5)/8-1,(j+.5)/8-1];const p=Array.from({length:3},(_,k)=>k===xyz?sign:uv.shift());
   const nl=dot(n,unit(p));if(nl<0)continue;
   push(p,4,nl/(len(p)**3*(1+q+(q-1)*nl)**2));
  }
 }
 return [result.map(v=>v/total),count];
}
for(const p of planned.probes){
 const t=weight(unit(p.ray)[1]);expect(p.radiance,p.ground.map((x,i)=>x+(p.clearSky[i]-x)*t));
 expect(p.constant,[.19,.7,1.3]);const [v,n]=filter(planned.levels[p.level],p.ray);
 expect(p.light,v);assert.equal(p.taps,n);
}
const transparency=new Function(strip(weatherFx.slice(weatherFx.indexOf('export function aircraftLightTransmission')).replace('export ',''))+';return aircraftLightTransmission')();
function strip(x){return require('node:module').stripTypeScriptTypes(x);}
const point=[],values=[];
for(let i=0;i<120;i++){
 const a=(i%53-18)*Math.PI/180,b=(i*59%360)*Math.PI/180;
 values.push(transparency({x:i*11,y:i*213%6800,z:-29*i},{x:Math.sin(b)*Math.cos(a),y:Math.sin(a),z:-Math.cos(b)*Math.cos(a)},3500,(x,y,z)=>{
  point.push(x,y,z);return (Math.sin(y*.0005)+1)*.019+Math.abs(Math.cos(x*.00073))*.032;
 },0));
}
expect(values,planned.transmission);
expect(point,planned.positions,2e-10);
console.log('216 radiance/filter probes across six mip levels, 541 executed pinned cadence decisions and 120 original aircraft transmission rays.');
