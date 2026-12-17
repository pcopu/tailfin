import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdtempSync,symlinkSync,rmSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const volume=get('src/atmosphere/cloud-volume.ts');
const harborSource=get('src/world/city/city-reflections.ts');
const cut=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
const helpers=cut(volume,'  const offset = u.uWindOffset','  const layerSample =');
const cascade=cut(volume,'  const cascadeWeight =','  const sunlight =');
const cloud=cut(volume,'  const reflection =','\n  return {\n    update');
const city=cut(harborSource,'  const sample: HarborSample','  function render(');
const ocean=get('src/world/terrain/ocean-shader.ts');
const dirExpr=ocean.match(/const envRay = normalize\(([\s\S]+?)\n  \);/)[1];
class N {
  constructor(v){this.v=v}
  zip(b,op){const x=n(b).v;return new N(Array.from({length:Math.max(this.v.length,x.length)},(_,i)=>op(this.v[i%this.v.length],x[i%x.length])))}
  add(v){return this.zip(v,(a,b)=>a+b)} sub(v){return this.zip(v,(a,b)=>a-b)}
  mul(v){return this.zip(v,(a,b)=>a*b)} div(v){return this.zip(v,(a,b)=>a/b)}
  negate(){return this.mul(-1)} oneMinus(){return this.negate().add(1)}
  greaterThan(v){return this.zip(v,(a,b)=>a>b)} lessThan(v){return this.zip(v,(a,b)=>a<b)} and(v){return this.zip(v,(a,b)=>a&&b)}
  toConst(){return this} toVar(){return new N([...this.v])}
  assign(v){this.v=[...v.v];return this} addAssign(v){return this.assign(this.add(v))}
  mulAssign(v){return this.assign(this.mul(v))} level(){return this}
}
for(const [k,a] of Object.entries({x:[0],y:[1],z:[2],w:[3],a:[3],b:[2],xy:[0,1],xz:[0,2],rga:[0,1,3],rgb:[0,1,2]}))
 Object.defineProperty(N.prototype,k,{get(){return new N(a.map(i=>this.v[i]))}});
const n=v=>v instanceof N?v:new N(Array.isArray(v)?v:[v]),v=(...x)=>n(x.flatMap(a=>n(a).v));
const abs=x=>n(x).zip(0,Math.abs),clamp=(x,a,b)=>n(x).zip(a,Math.max).zip(b,Math.min);
const mix=(a,b,w)=>n(a).add(n(b).sub(a).mul(w)),dot=(a,b)=>n(n(a).mul(b).v.reduce((a,b)=>a+b));
const smooth=(a,b,x)=>{const t=clamp(n(x).sub(a).div(n(b).sub(a)),0,1);return t.mul(t).mul(n(3).sub(t.mul(2)))};
const normalize=x=>n(x).div(Math.hypot(...n(x).v)), reflect=(i,norm)=>n(i).sub(n(norm).mul(dot(i,norm)).mul(2));
const original=new Function('env',`const {n, v, abs, clamp, mix, dot, smooth, normalize, reflect}=env;
const float=n,vec2=v,vec3=v,vec4=v,smoothstep=smooth, sqrt=x=>n(x).zip(0,Math.sqrt), exp=x=>n(x).zip(0,Math.exp);
const max=(a,b)=>n(a).zip(b,Math.max),pow=(a,b)=>n(a).zip(b,Math.pow),Fn=f=>(...a)=>f(a);
const Loop=(count,f)=>{for(let i=0;i<count;i++)f({i:n(i)});}; const If=(x,f)=>{if(x.v[0])f()};
const EARTH_CURVATURE_FACTOR=.5/6371000,WEATHER_WORLD_SPAN=64000;
return row=>{
  const seen=[],shifts=[],uvs=[];
  let samples=0,lighting=0;
  const u={uWindOffset:n(row.wind).div(WEATHER_WORLD_SPAN),uCameraPos:n(row.camera),uCloudsEnabled:n(row.enabled?1:0),
   uCloudBase:n(row.base),uCloudTop:n(row.top),uCloudBaseAmbient:n(row.tint).div(.55),uGroundBounceColor:v(0,0,0),
   uLightColor:n(row.lightColor),uLightDir:n(row.light),uCloudDensityMult:n(row.density),uCloudSigma:n(row.sigma)};
  const far={uvw:p=>v((p.v[0]-row.placement[0])/row.span+.5,(p.v[2]-row.placement[1])/row.span+.5,0)};
  const sampleField=(p,b)=>{seen.push([p.v,b.v[0]]);return v(0,0,0,row.fields[samples++]);};
  const sampleLight=()=>n(row.lights[lighting++]);
  const active=n((row.harborEnabled ?? row.enabled)?1:0),matrix={mul:point=>{shifts.push(point.v);return n(row.screen)}};
  const map={texture:{}};
  const texture=(_t,uv)=>{uvs.push(uv.v);return n(row.reflectance);};
  `+strip(helpers+cascade+cloud+city)+`
  const view=vec3(.33,(row.sequence%55)*.013-.034,-.86),reflected=reflect(view.negate(),vec3(0,1,0));
  const ray=normalize(`+dirExpr+`);
  const sky=reflection(n(row.origin),ray,n(row.clear));
  const harbor=sample(sky,n(row.origin),n(row.normal),n(row.shore));
  return {sky:sky.v,ray:ray.v,harbor:harbor.v,seen,shifts,uvs};
  };`)({n,v,abs,clamp,mix,dot,smooth,normalize,reflect});
function close(a,b,t=1e-11){assert.equal(a.length,b.length);a.forEach((x,i)=> assert(Math.abs(x-b[i])<=t*Math.max(1,Math.abs(x)), x+' != '+b[i]));}
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--water-reflection-source']));
assert.equal(rows.length,256);
for(const [sequence,row] of rows.entries()){
  const result=original({...row,sequence});close(row.sky,result.sky);close(row.ray,result.ray);close(row.harbor,result.harbor);
  assert.equal(row.bands.length,result.seen.length);
  for(const [i,band] of row.bands.entries()){ close(band.position,result.seen[i][0]);close([band.blend],[result.seen[i][1]]); }
  if(result.shifts.length){close(row.shift,result.shifts[0]);close(row.uv,result.uvs[0]);}
}
const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert(main.includes('const float3 rgb=pairedPhoto;')&&!main.includes('rgb=pairedPhoto('));
const oceanMetal=readFileSync('native/Sources/TailfinMetal/OceanMetal.swift','utf8');
const scene=readFileSync('native/Sources/TailfinMetal/CloudScenePipeline.swift','utf8');
const cache=readFileSync('native/Sources/TailfinMetal/HarborReflectionMetal.swift','utf8');
const opaqueBlend=oceanMetal.match(/return (mix\(mix\(water\.body,[^;]+);/)[1];
const nativeBlend=new Function('water','environment','mix','add','return '+opaqueBlend.replace(')+water.glint', '),water.glint)').replace('mix(mix(', 'mix(add(mix('));
const originalOrder=[
 'const reflectedSky = sampleReflection(position, envRay, sky)',
 'const environment = sampleHarbor(reflectedSky, position, n, bank)',
 'const surface = mix(body, environment, fresnel)',
 'surface.addAssign(reflectedLight',
 'return mix(surface, upLight.mul(0.78), foam)',
];
assert(originalOrder.every((token,i,all)=>ocean.indexOf(token)>=0 && (!i || ocean.indexOf(token)>ocean.indexOf(all[i-1]))));
const nativeOrder=['const float3 clouded=waterCloudReflection','harborEnvironment(clouded,s.world,water.normal,mappedBank','mappedWaterColor=oceanComposite(water,environment)','mappedWaterColor*=1.f-cast','mappedWaterColor+=shore'];
assert(nativeOrder.every((token,i,all)=>main.indexOf(token)>=0 && (!i || main.indexOf(token)>main.indexOf(all[i-1]))));
assert(scene.indexOf('try note(.bake)')<scene.indexOf('try renderScene(buffer.pass(clear:sky),light,baked)'));
assert.match(main,/waterReflection:\(waterReflections \|\| livePairedWaterReflection \|\| goldenReflection \|\| directedAncillary != nil \|\| polarWaterClouds(?: \|\| alpineReflection)?\) && layers.ocean/);
assert.match(main,/admitted == nil \? 0:1/);
assert.match(main,/indexed:\.init\(cut:stagedShowcaseCut,vertices:capture.buildings,count:capture.count\)/);
assert.match(cache,/if previousGeometry != key \{invalidate\(\);previousGeometry=key\}/);
assert.match(cache,/indexed == nil \? surface\?\.buildingVertices:indexed\?\.vertices/);
assert.match(cache,/if !active \{invalidate\(\);return View\(matrix:last,state:\.zero\)\}/);
for(const [sequence,base] of rows.entries()) for (const enabled of [false,true]) for (const harborEnabled of [false,true]) {
 const row={...base,sequence,enabled,harborEnabled};
 const optical=original(row), sky=n(optical.harbor);
 if(!enabled) {close(optical.sky,row.clear);assert.equal(optical.seen.length,0);}
 if(!harborEnabled) {close(optical.harbor,optical.sky);assert.equal(optical.uvs.length,0);}
 const w={body:v(.008,.021,.033),glint:v(.1,.05,.01),foamLight:v(.24,.42,.69),fresnel:(sequence%25)/25,foam:(sequence%11)/20};
 const upstream=mix(mix(w.body,sky,w.fresnel).add(w.glint),w.foamLight,w.foam);
 close(nativeBlend(w,sky,mix,(a,b)=>a.add(b)).v,upstream.v);
}
console.log('1,024 covered-water blend paths with independently enabled cloud and harbor resources, including no-resource identity and admission wiring.');
console.log('Water reflection: 256 pinned cloud/harbor shader-expression replays, same-scene band and cache coordinates, sky composition, and projected sample UV/alpha.');
const cam=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--harbor-camera-source']));
assert.equal(cam.rows.length,128);
for(const q of ['eye.position.y *= -1', 'eye.quaternion.set(-q.x, q.y, -q.z, q.w)', 'eye.zoom = camera.zoom * 0.86',
  'Math.abs(elapsed - last) < 1 / 24','camera.position.y < 9600'])assert(harborSource.includes(q));
const dot3=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0);
for(const row of cam.rows){
  const [x0,y,z0,w]=row.rotation,x=-x0,z=-z0;
  const r=[1-2*(y*y+z*z),2*(x*y+w*z),2*(x*z-w*y)];
  const u=[2*(x*y-w*z),1-2*(x*x+z*z),2*(y*z+w*x)];
  const f=[-2*(x*z+w*y),-2*(y*z-w*x),-1+2*(x*x+y*y)];
  const eye=[row.eye[0],-row.eye[1],row.eye[2]];
  const rel=eye.map((e,i)=>row.point[i]-e);
  close(row.clip,[dot3(rel,r)*row.lens[0]*.86,dot3(rel,u)*row.lens[1]*.86,row.near,dot3(rel,f)]);
}
let last=-Infinity,oldFov,oldAspect;
for(const [t,h,fov,aspect,visible,success,admit] of cam.events){
  if(!visible||h>=9600){last=-Infinity;assert.equal(admit,0);continue;}
  const repaint=!(Math.abs(t-last)<1/24&&Math.abs(fov-oldFov)<.5&&Math.abs(aspect-oldAspect)<.01);
  assert.equal(admit,+repaint);
  if(repaint){last=success?t:-Infinity;oldFov=fov;oldAspect=aspect;}
}
const root=mkdtempSync(join(tmpdir(),'tailfin-local-harbor-'));
try {
  const file=join(root,'scene.json'),world=join(root,'surface.json');
  const triangles=[{points:[[180,0,-130],[180,24,-130],[210,0,-130]],linearRGB:[.15,.22,.4]},
                   {points:[[185,7,-118],[211,7,-132],[211,8,-132]],linearRGB:[.7,.1,.04]}];
  writeFileSync(world,JSON.stringify({latitude:35,longitude:-83,spacing:450,baseDEM:0,baseColor:0}));
  const scene={version:1,latitude:35,longitude:-83,triangles};
  writeFileSync(file,JSON.stringify(scene));
  const shell='native/.build/debug/TailfinMetal',inspect=(path=file)=>[shell,['--inspect-harbor',path,root]];
  assert.deepEqual(JSON.parse(execFileSync(...inspect())),{triangles:2,latitude:35,longitude:-83});
  const fail=path=>assert.notEqual(spawnSync(...inspect(path)).status,0);
  const link=join(root,'link.json');symlinkSync(file,link);fail(link);
  for(const invalid of [{...scene,latitude:34},{...scene,triangles:[]},{...scene,triangles:[{...triangles[0],points:Array(3).fill([0,0,0])}]},
    {...scene,triangles:[{...triangles[0],linearRGB:[-1,0,3]}]},
    {...scene,triangles:[{...triangles[0],points:[[0,0,217000],...triangles[0].points.slice(1)]}]}]){
    writeFileSync(file,JSON.stringify(invalid));fail();
  }
  console.log('Local harbor: 128 exact original reflected camera projections, 500 pass/cadence decisions, and bounded georeferenced fixture admission.');
}finally{rmSync(root,{recursive:true,force:true});}
