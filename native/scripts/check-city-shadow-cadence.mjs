import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const src=execFileSync('git',['show',pin+':src/world/city/city-shadows.ts'],{encoding:'utf8'});
const source=src.slice(src.indexOf('  let stale ='),src.indexOf('  return {\n    render,'));
const upstream=file=>execFileSync('git',['show',pin+':src/world/city/'+file],{encoding:'utf8'});
assert.match(upstream('city.ts'),/const material = createCityMaterial\(params, shadows\)[\s\S]*?shadows.render\([\s\S]*?reflections.render\(/);
assert.match(upstream('city-reflections.ts'),/renderer.render\(scene, eye\)/);
assert.match(upstream('city-material.ts'),/shadows.sample\(wp\)/);
const harbor=readFileSync('native/Sources/TailfinMetal/HarborReflectionMetal.swift','utf8');
assert.match(harbor,/sourceSolar==\(solar != nil\)/);
assert.match(harbor,/CityShadowMetal.receiver/);
assert.match(harbor,/setFragmentBytes\(&solar.params,[^\n]+index:10\)[\s\S]*?setFragmentTexture\(solar.atlas,index:15\)/);
assert.match(harbor,/cityShadowAmount\(p.world,mirrorSolar,mirrorCityAtlas\)[\s\S]*?city_facade\(p.local,n,p.paint,p.site,sun.xyz,directOcclusion/);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/CityShadowCadence\.action\(previous:completedCityShadow\?\.stamp/);
assert.match(host,/case \.reuse\(let stamp\):[\s\S]*?completedCityShadow.stamp==stamp,[\s\S]*?shadow=completedCityShadow.params/);
assert.match(host,/let cityShadowSnapshot,ok \{self.completedCityShadow=cityShadowSnapshot\}/);
assert.match(host,/cityShadow.encode\(command:buffer,[\s\S]*?readyHarbor=try prepareReflected\(\.init\(params:shadow,atlas:cityShadow.atlas\)\)[\s\S]*?buffer.makeRenderCommandEncoder\(descriptor:target\)/);
assert.match(host,/let reflected=sourcePackedHarborIrradiance==nil \? harborView:try prepareHarbor\(palette:palette\)/);
const publishedFlags=host.slice(host.indexOf('let flags:Set<String>=["--director-cloud-phase"'),host.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(publishedFlags,/"--director-harbor-solar"/);
const decl=`
class Vector {
 set(x,y,z=0){Object.assign(this,{x,y,z});return this}
 copy(o){return this.set(o.x,o.y,o.z)}
 distanceToSquared(o){return (this.x-o.x)**2+(this.y-o.y)**2+(this.z-o.z)**2}
 divideScalar(k){return this.set(this.x/k,this.y/k,this.z/k)}
}
const WIDTH=12288,PIXELS=2048,THREE={Vector3:Vector,RendererUtils:{saveRendererState(){},resetRendererState(){},restoreRendererState(){}}};
const u={uSunDir:{value:new Vector},uElapsed:{value:0}},eye={value:new Vector},origin={value:new Vector},
 incline={value:new Vector},active={value:0},focus={value:new Vector().set(357,-287)};
const scene={visible:true,children:[{}]},caster={},atlas={},facades={},camera={position:new Vector,lookAt(){}};
let current=0,latest=null,parentCut=-1, outputs=[];
const renderer={setClearColor(){},setRenderTarget(){},render(){latest=current}};
`;
const ending=`
for(const [i,v] of timeline.entries()){
 current=i;u.uElapsed.value=v.time;u.uSunDir.value.set(...v.sun);scene.visible=v.visible;scene.children=v.caster?[{}]:[];
 if(v.cut!==parentCut)stale=true;
 parentCut=v.cut;
 render(renderer,scene,facades,139.6640625,{x:i*12,z:i*-7});
 if(eye.value.x!==i*12)throw new Error('source eye not advanced');
 outputs.push(latest===i?{action:'draw',active:active.value===1,atlas:i}:
  active.value===1?{action:'reuse',active:true,atlas:latest}:{action:'dormant',active:false});
}
return outputs;
`;
const oracle=new Function('timeline',decl+strip(source,{mode:'strip'})+ending);
const cli='native/.build/debug/TailfinMetal';
const run=inputs=>JSON.parse(execFileSync(cli,['--check-city-shadow-cadence'],{input:JSON.stringify(inputs),encoding:'utf8'}));
const frames=Array.from({length:180},(_,i)=>({cut:0,time:i/60,sun:[-.4,.6,.693],visible:true,caster:true,completed:true}));
const dynamic=frames.map(v=>({...v}));
dynamic[4].sun=[-.4015,.6,.693];dynamic[5].sun=dynamic[4].sun;
for(let i=11;i<27;i++)dynamic[i].cut=1;
dynamic[12].visible=false;dynamic[15].caster=false;
dynamic[37].time=-1.2;
const dawn=frames.slice(0,4).map((r,i)=>({...r,sun:[0,.0348+i*.0002,1]}));
assert.deepEqual(oracle(dawn).map(r=>r.active),[false,false,true,true]);
assert.deepEqual(oracle(frames).filter(x=>x.action==='draw').map(x=>x.atlas),[0,26,52,78,104,130,156]);
if(process.argv[2]==='--source-only'){console.log('Pinned source replay: 7 atlas refreshes over 180 pictures; dawn activates without rewriting the already-completed atlas.');process.exit(0);}
for(const sequence of [frames,dynamic,dawn])assert.deepEqual(run(sequence),oracle(sequence));
const failed=frames.slice(0,5).map((v,i)=>({...v,completed:i!==0&&i!==3,cut:i<3?0:1}));
assert.deepEqual(run(failed).map(x=>[x.action,x.atlas]),[['draw',0],['draw',1],['reuse',1],['draw',3],['draw',4]]);
assert.notEqual(spawnSync(cli,['--check-city-shadow-cadence'],{input:JSON.stringify([{...frames[0],sun:[1,2]}])}).status,0);
console.log('364 exact pinned shadow cadence rows, seven atlases over 180 unchanged-light pictures, dawn activation, invalidated cuts and retries; no Apple GPU evidence.');
