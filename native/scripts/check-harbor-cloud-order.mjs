import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const git=(path)=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+path],{encoding:'utf8'});
const cloud=git('src/atmosphere/cloud-volume.ts'),flight=git('src/app/create-flight.ts');
assert.match(flight,/const render = \(\) => \{\s*terrain.renderCityLighting\(renderer, camera\);\s*atmosphere.updateCloudPass/);
const field=strip(cloud.slice(cloud.indexOf('  let initialized = false;'),cloud.indexOf('  function dispose()',cloud.indexOf('  let initialized = false;'))),{mode:'strip'});
const volume=strip(cloud.slice(cloud.indexOf('  let lastCoverage = -1;'),cloud.indexOf('  const offset = u.uWindOffset')),{mode:'strip'});
const factory=new Function('spacing',[
 'const center={value:{x:0,z:0,set(x,z){this.x=x;this.y=z;}}}, bakeField="field", bakeLight="light"; center.value.y=0;',
 'let completed=0; const actual={compute(pass){if(pass==="light")completed++;}};',
 field,
 'return {update:(_,x,z,a,b)=>update(actual,x,z,a,b),receipt:()=>({generation:completed,center:[center.value.x,center.value.y]})};'
].join('\n'));
class V {
 constructor(x=0,y=0,z=0){Object.assign(this,{x,y,z});}
 set(x,y,z=this.z){Object.assign(this,{x,y,z});}
 copy(v){this.set(v.x,v.y,v.z);}
 distanceToSquared(v){return (this.x-v.x)**2+(this.y-v.y)**2+(this.z-v.z)**2;}
 equals(v){return this.x===v.x&&this.y===v.y;}
}
const u={
 uCameraPos:{value:new V},uWindOffset:{value:new V},
 uLightDir:{value:new V(.4,.8,.4)},uHeroClearPos:{value:new V},
 ...Object.fromEntries(Object.entries({CloudsEnabled:1,CloudBase:1000,CloudTop:2200,CloudCoverage:.62,OvercastMix:.17,StormDarkening:.25,
   HeroClearance:.42,CloudDensityMult:1.1,CloudSigma:.0016}).map(([k,v])=>['u'+k,{value:v}]))
};
const near=factory(160),far=factory(1200),opt=new Function('u','near','far','THREE','WEATHER_WORLD_SPAN',volume+'\nreturn update;');
const update=opt(u,near,far,{Vector3:V,Vector2:V},64000);
const dense=(x,z,cloudy,top=2200,dx=0,sun=.8)=>{
 u.uCameraPos.value.set(x,4000,z);u.uCloudsEnabled.value=Number(cloudy);u.uCloudTop.value=top;u.uWindOffset.value.set(dx/64000,0);
 u.uLightDir.value.set(.4,sun,.4);
 const mirror=[near.receipt(),far.receipt()],active=cloudy&&sun>0;
 update({});
 return {active,top,mirror,main:[near.receipt(),far.receipt()]};
};
const steps=[
 dense(0,0,false),dense(0,0,true),dense(100,200,true),dense(1240,0,true,2281,79),
 dense(10200,0,true,2285,340),dense(14000,0,false,2285,340),dense(14000,0,true,2285,340),
 dense(14000,0,true,2410,340),dense(14000,0,true,2410,340,.8+.00009),
 dense(14000,0,true,2410,340,.803),dense(4800,800,true,2410,0,.8)];
assert.deepEqual(steps.map(s=>s.mirror.map(r=>r.generation)),[[0,0],[0,0],[1,1],[1,1],[2,1],[3,2],[3,2],[4,2],[5,3],[5,3],[6,4]]);
assert.deepEqual(steps[3].mirror[0].center,[0,0]);assert.deepEqual(steps[3].main[0].center,[2560,0]);
assert.equal(steps[3].top,2281);assert.equal(steps[5].active,false);assert.deepEqual(steps[5].mirror,steps[5].main);
assert.deepEqual(steps[4].mirror[1].center,[0,0]);assert.deepEqual(steps[4].main[1].center,[19200,0]);
const read=f=>readFileSync('native/Sources/TailfinMetal/'+f+'.swift','utf8');
const pipeline=read('CloudScenePipeline'),owner=read('CloudNativeCaches'),host=read('main'),material=read('HarborReflectionMetal');
assert.match(pipeline,/if let beforeBake \{[\s\S]*?caches.priorSurface\(\)[\s\S]*?try note\(\.bake\)[\s\S]*?caches.encode/);
assert.match(owner,/func priorSurface\(\) -> View\? \{[\s\S]*?awaiting==nil,let committed/);
assert.match(owner,/command.addCompletedHandler[\s\S]*?command.status == \.completed[\s\S]*?self.committed=admitted \? written:nil/);
assert.match(host,/beforeBake=\{ \[self\] palette,active,key,prior in[\s\S]*?near.w=base;far.w=base[\s\S]*?beforeBakeHarbor=try prepareHarbor[\s\S]*?sourceConditions:sourceConditions,beforeBake:beforeBake,renderScene:/);
assert.match(host,/beforeBakeHarbor,preparedAtlas:beforeBakeAtlas\)/);
assert.match(material,/if !fresh \{return View[\s\S]*?admitsHarborRead\(due:fresh,cloudy:cloud.params.solarActive.w>0.5,completedPrior:cloud.hasPrior\)/);
if(process.argv.includes('--linked')){
  const guards=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-harbor-cloud-read']));
  assert.deepEqual(guards,[true,true,true,false,true,true,true,true]);
  console.log('All eight actual prior-cache admission cases match; a due cloudy mirror without a completed cache refuses.');
}
assert.match(material,/cityShadowAmount\(p.world,mirrorSolar,mirrorCityAtlas\)\*clamp\(CLOUD_DIRECT_SUN\(p.world\),.2f,1.f\)/);
const dryFlags=host.slice(host.indexOf('let flags:Set<String>=["--director-cloud-phase"'),host.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dryFlags,/"--director-harbor-cloud-shadow"/);
const displaced=steps.filter(s=>JSON.stringify(s.main)!==JSON.stringify(s.mirror)).length;
assert.equal(displaced,7);
console.log(steps.length+' executed original pre-bake views; '+displaced+' frames would use a different cloud generation if the mirror were moved after the current bake.');
