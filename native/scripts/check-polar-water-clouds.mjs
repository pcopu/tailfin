/* Pinned cloud field, quantized same-size cache, and Fresnel-weighted replacement. Not image output. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105',src=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);};
const replay='native/.build/debug/TailfinReplay',bytes=execFileSync(replay,['--cloud-texture-bytes'],{maxBuffer:8<<20}),
    base=bytes.subarray(0,96**3*4),weather=bytes.subarray(96**3*4,96**3*4+256**2*4);
const style=JSON.parse(execFileSync(replay,['--render-inputs'])).styles;
const shim=cut(readFileSync('native/scripts/water-reflection.mjs','utf8'),'class N {','const original=new Function');
const cl=(x,a,b)=>Math.max(a,Math.min(b,x)),lerp=(a,b,t)=>a+(b-a)*t,
  sm=(a,b,x)=>{const t=cl((x-a)/(b-a),0,1);return t*t*(3-2*t);};
function unormSample(raw,n,dims,U){
 const ax=U.map(t=>{const f=(t-Math.floor(t))*n-.5,q=Math.floor(f);return [(q+n)%n,(q+n+1)%n,f-q];});
 function row(channel,row,z){
  const i=4*(z*n*n+row*n+ax[0][0])+channel,j=4*(z*n*n+row*n+ax[0][1])+channel;
  return lerp(raw[i],raw[j],ax[0][2])/255;
 }
 function lay(c,z){return lerp(row(c,ax[1][0],z),row(c,ax[1][1],z),ax[1][2]);}
 return Array.from({length:4},(_,i)=>dims===2?lay(i,0):lerp(lay(i,ax[2][0]),lay(i,ax[2][1]),ax[2][2]));
}
const header=src('src/atmosphere/atmosphere-uniforms.ts');
const constants=['CLOUD_CLUSTER_SCALE','CLOUD_GOLDEN_INV','CLOUD_ROT37_COS','CLOUD_ROT37_SIN',
 'CLOUD_ROT58_COS','CLOUD_ROT58_SIN','WEATHER_WORLD_SPAN','INV_WEATHER_WORLD_SPAN']
 .map(n=>header.match(new RegExp('export const '+n+' = [^;]+;'))[0].replace('export ','')).join('\n');
const field=src('src/atmosphere/cloud-density-shader.ts').replace(/^import [^]*?;\s*$/gm,'');
const evaluate=new Function('base','weather','unorm',
 shim+`
Object.defineProperty(N.prototype,'r',{get(){return new N([this.v[0]])}});
Object.defineProperty(N.prototype,'g',{get(){return new N([this.v[1]])}});
Object.defineProperty(N.prototype,'gba',{get(){return new N(this.v.slice(1,4))}});
const Fn=f=>(...a)=>f(a),float=n,vec2=(...x)=>x.length===1?v(x[0],x[0]):v(...x),
  vec3=(...x)=>x.length===1?v(x[0],x[0],x[0]):v(...x),vec4=v;
const cos=x=>n(x).zip(0,Math.cos),sin=x=>n(x).zip(0,Math.sin),length=x=>n(Math.hypot(...n(x).v)),
 max=(a,b)=>n(a).zip(b,Math.max),min=(a,b)=>n(a).zip(b,Math.min),
 pow=(a,b)=>n(a).zip(b,Math.pow),smoothstep=smooth;
const textureLevel=(t,uv)=>n(unorm(weather,256,2,uv.v)),
 texture3DLevel=(t,uv)=>n(unorm(base,96,3,uv.v));
`+constants+'\n'+strip(field).replaceAll('export ','')+`
return (style,coverage,hero)=>{
 const f=createCloudField({uCloudBase:n(style[0]),uCloudTop:n(style[1]),uStormDarkening:n(style[7]),
  uOvercastMix:n(style[6]),uHeroClearPos:n(hero),uHeroClearance:n(style[15]),uImcCoreStrength:n(style[18]),
  uCloudCoverage:n(coverage),weatherTexture:0,noise3DTexture:0});return (x,y,z)=>f(v(x,y,z)).v[3];
}
`)(base,weather,unormSample);
const geo=src('src/world/geo-math.ts');
const elev=new Function(strip(cut(geo,'export function clampCPU','export interface ArchipelagoMasks')+
  cut(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')).replaceAll('export ','')+
  ';return evaluatePolarElevation;')();
function cache(density,s,spacing,n,layers){
 const span=n*spacing,low=s[0]-400,height=s[1]-low+280;
 const v=new Map;
 function tap(x,z,y){
  const k=(y*n+z)*n+x;let q=v.get(k);
  if(q===undefined){q=Math.round(density(((x+.5)/n-.5)*span,(y+.5)/layers*height+low,((z+.5)/n-.5)*span)*255)/255;v.set(k,q);}
  return q;
 }
 function sample(x,y,z){
  const axes=[[(x/span+.5)*n,n],[(z/span+.5)*n,n],[(y-low)/height*layers,layers]]
    .map(([t,size])=>{const q=cl(t-.5,0,size-1),i=Math.floor(q);return [i,Math.min(i+1,size-1),q-i];});
  const [a,b,c]=axes;const layer=k=>lerp(lerp(tap(a[0],b[0],k),tap(a[1],b[0],k),a[2]),
    lerp(tap(a[0],b[1],k),tap(a[1],b[1],k),a[2]),b[2]);
  return lerp(layer(c[0]),layer(c[1]),c[2]);
 }
 return {sample,span};
}
const k=.5/6371000;
const cli='native/.build/debug/TailfinMetal';
const packed=execFileSync(cli,['--check-polar-normal-bands','arctic'],{maxBuffer:4*1024*1024});
const ground=new DataView(packed.buffer,packed.byteOffset,packed.byteLength);
function knownOpen(x,z) {
 for(const [i,[span,cx,cz]] of [[220000,0,0],[64000,0,-9000],[32640,0,0]].entries()){
   const u=cl(((x-cx)/span+.5)*256-.5,0,255),v=cl(((z-cz)/span+.5)*256-.5,0,255);
   const a=Math.min(254,Math.floor(u)),b=Math.min(254,Math.floor(v));
   for(const k of [b*256+a,b*256+a+1,(b+1)*256+a,(b+1)*256+a+1])
      if(ground.getFloat16(8*(i*256*256+k)+6,true)!==0)return false;
 }
 return true;
}
const water=[],rows=[];
for(let z=-13000;z<13000;z+=1037)for(let x=-13000;x<13000;x+=1109)
 if(knownOpen(x,z)&&[[0,0],[140,0],[-140,0],[0,140],[0,-140]].every(([i,j])=>elev(88,x+i,z+j)<-5))water.push([x,z]);
for(const key of ['sky-clear','golden-cumulus','overcast-rain','thunderstorm']){
 let s=style[key];const raw=.51,coverage=cl(s[2]+s[3]*raw,0,1);
 const density=evaluate(s,coverage,[0,0]),near=cache(density,s,160,256,56),far=cache(density,s,1200,208,32);
 for(const eye of [500,1500,5000]){
  let effect=0,notable=0,maxSeen=0,total=0;
  for(const [x,z] of water){
   const norm=Math.hypot(x,eye,z),r=[x/norm,eye/norm,z/norm],y=(x*x+z*z)*k;
   if(r[1]<=.01)continue;
   const b=r[1]+(x*r[0]+z*r[2])*2*k,a4=(r[0]*r[0]+r[2]*r[2])*4*k;
   let tau=0;
   for(let i=0;i<3;i++){
    const h=lerp(s[0],s[1],i*.227+.105),dh=Math.max(0,h-y),d=dh*2/Math.max(.02,b+Math.sqrt(b*b+a4*dh));
    const px=x+r[0]*d,pz=z+r[2]*d,w=sm(11500**2,18600**2,px*px+pz*pz),
       fade=(1-sm(.33,.49,Math.max(Math.abs(px/far.span),Math.abs(pz/far.span))))*(1-sm(9000,88000,d));
    const f=lerp(w<1?near.sample(px,h,pz):0,w>0?far.sample(px,h,pz):0,w);
    tau+=f*s[4]*s[5]*fade*sm(0,80,dh)*97;
   }
   const gain=1-Math.exp(-tau),fresnel=.0204+Math.pow(1-r[1],5)*.96,weighted=gain*fresnel;
   effect+=gain>.1;notable+=weighted>.05;maxSeen=Math.max(weighted,maxSeen);total+=weighted;
  }
  rows.push({style:key,cameraAltitude:eye,actualOpenLeadSites:water.length,
    unweightedCloudReplacingOver10Percent:effect,fresnelWeightedOver5Percent:notable,
    meanWeighted:total/water.length,maxWeighted:maxSeen,shadeOnly:true,rendered:false});
 }
}
assert(rows.length===12 && water.length===210);
const clear=rows.filter(r=>r.style==='sky-clear');
assert(clear.length===3 && clear.every(r=>r.maxWeighted===0));
const golden=rows.find(r=>r.style==='golden-cumulus'&&r.cameraAltitude===1500),
      overcast=rows.find(r=>r.style==='overcast-rain'&&r.cameraAltitude===1500);
assert(golden.fresnelWeightedOver5Percent>120 && overcast.fresnelWeightedOver5Percent>190);
const flag='--check-polar-water-option',baseArgs=['--polar-surface','arctic','--polar-coverage','original-browser','--renderer','experimental-hdr'],
   waterArgs=['--polar-arctic-water','original-browser'],factor=['--polar-water-clouds','original-browser'];
const report=JSON.parse(execFileSync(cli,[flag,...baseArgs,...waterArgs,...factor]));
assert(report.water&&report.waterClouds&&!report.rendered&&!report.provider);
assert.equal(JSON.parse(execFileSync(cli,[flag,...baseArgs,...waterArgs])).waterClouds,false);
for(const a of [baseArgs,[...baseArgs.slice(0,4),...waterArgs],
   [...baseArgs.map(x=>x==='arctic'?'antarctic':x),...waterArgs],[...baseArgs,...waterArgs,...factor],
   [...baseArgs,...waterArgs,'--ocean-reflections','original-browser']]){
 const r=spawnSync(cli,[flag,...a,...factor]);assert.equal(r.status,1);assert.equal(r.stdout.length,0);
}
const swift='native/Sources/TailfinMetal/',p=swift+'main.swift',
 host=readFileSync(p,'utf8'),baseHost=execFileSync('git',['show','c4d3b4cbeea10bd0267a856f20dd2d45c1a468ee:'+p],{encoding:'utf8'});
const wet=s=>cut(s,'#ifdef TAILFIN_POLAR_WATER\n        const float2 plane=','#elif defined(TAILFIN_LOCAL_OCEAN)');
const newBranch=wet(host);
assert.equal(newBranch.replace(/        #ifdef TAILFIN_POLAR_WATER_CLOUDS\n[^]*?        #else\n([^]*?)        #endif\n/,'$1'),wet(baseHost));
assert.match(newBranch,/if\(wet\.x<=\.001f\) return [^;]+;[^]*const float3 reflectedLeadSky=waterCloudReflection\(s\.world,lead\.ray,lead\.sky,polarWaterCloud,[\s\S]*oceanComposite\(lead,reflectedLeadSky\),wet\.x/);
assert.match(host,/if polarWaterClouds \{[^]*proceduralPole == \.arctic,pairAligned,blend==nil,polarCoverage != nil[^]*cache\.volumeKey==nil,matches\(cache\.nearField,\.near\),matches\(cache\.nearLight,\.near\),[^]*matches\(cache\.farField,\.far\),matches\(cache\.farLight,\.far\)[^]*admittedPolarWaterClouds=true[^]*setFragmentTexture\(admitted\?\.nearField/);
const graph=readFileSync(swift+'CloudScenePipeline.swift','utf8');
assert(graph.indexOf('try note(.bake)')<graph.indexOf('try renderScene(buffer.pass(clear:sky),light,baked)'));
assert.match(graph,/if !env\.enabled \|\| !sceneNeedsCurrentCaches \{[^]*renderScene\(buffer\.pass\(clear:sky\),light,nil\)/);
const stock=src('src/atmosphere/cloud-volume.ts');
const expression=cut(stock,'  const reflection =','\n  return {');
for(const token of ['.mul(0.227).add(0.105)','float(0.33), float(0.49)','float(9000), float(88000)','extinction.mul(-97)'])assert(expression.includes(token),token);
assert(src('src/world/terrain/ocean-shader.ts').includes('const reflectedSky = sampleReflection(position, envRay, sky);'));
console.log(JSON.stringify({rendered:false,provider:false,admittedOpenLeadSites:water.length,
  exactPinnedFieldAndSparseCacheViews:rows.length,clearIdentities:clear.length,
  lowerFlightGolden:golden,lowerFlightOvercast:overcast,unchangedDryAndOffDefault:true,rejected:5}));
