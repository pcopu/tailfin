import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {beforeVerifiedStrictCockpitWisps} from './strict-cockpit-wisps-source.mjs';

const root='native/Sources/TailfinMetal/',pin='522c6550e0181cd64bef41434d4a724f6037a105';
const parent='82227d7cdbf4b62064d851c94c7780df26b0e9f1';
const old=n=>execFileSync('git',['show',parent+':'+root+n+'.swift'],{encoding:'utf8'});
const live=n=>readFileSync(root+n+'.swift','utf8');
const original=process.env.TAILFIN_WISPS_COMPOSITE_B64 ? Buffer.from(process.env.TAILFIN_WISPS_COMPOSITE_B64,'base64') :
 execFileSync('git',['show',pin+':src/atmosphere/cloud-composite-shader.ts']);
assert.equal(createHash('sha1').update('blob '+original.length+'\0').update(original).digest('hex'),
 '344b6f2267d3b9ba644bd06cc5f2576d2943e858');
const source=original.toString();
assert.match(source,/u.uLocalInCloud\s*\.greaterThan\(0.16\)\s*\.and\(u.uImcNearStart.lessThan\(6.0\)\)\s*\.and\(sceneDist.greaterThan\(3.2\)\)/);
assert.match(source,/u.uWindOffset.mul\(WEATHER_WORLD_SPAN\)[\s\S]+?u.uCameraPos.add\(rdW.mul\(effShell\)\)/);
assert(source.indexOf('finalRadiance')<source.indexOf('const tunnelActive'));
assert(source.indexOf('const tunnelActive')<source.indexOf('const path = clamp(sceneDist.div'));
assert(source.indexOf('const tunnelActive')<source.indexOf('const withRain = applyWindscreenRain('));
const main=live('main'),pipeline=live('CloudScenePipeline'),graph=live('CloudRenderGraph'),gate=live('StrictCockpitCloudWisps');
for(const n of ['CloudCockpitWispsMetal','CloudRawMetal','CloudTemporalMetal','CloudGraphInputs','CloudCompositeMetal',
 'CloudSceneTargets','StrictRenderExposureObserver','StrictCloudStormGlow','StrictExteriorRainClock','PrecipitationMetal','WindshieldMetal']){
 assert.equal(live(n),old(n));
}
for(const [n,code,mutations] of [
 ['main',main,[['strictWispsVelocity=flight.velocity','strictWispsVelocity=camera.velocity'],
  ['strictCockpitWispsVelocity:strictWispsVelocity','strictCockpitWispsVelocity:nil'],
  ['var presentedLight=0.0','var presentedLight=1.0']]],
 ['CloudScenePipeline',pipeline,[['baseline:-1','baseline:c.inCloud'],
  ['storedRawDepth.attachment === buffer.depth','storedRawDepth.attachment !== buffer.depth'],
  ['sky=MTLClearColor(red:light.horizon.x','sky=MTLClearColor(red:light.horizon.y']]],
 ['CloudRenderGraph',graph,[['encodedStrictWisps=true','encodedStrictWisps=false'],
  ['} else if !encodedStrictWisps {','} else if encodedStrictWisps {'],
  ['raw.history.x=Float(history.sample)','raw.history.x=0']]],
]){
 assert.equal(beforeVerifiedStrictCockpitWisps(code,n),old(n));
 for(const [a,b] of mutations){
  assert(code.includes(a));
  assert.throws(()=>assert.equal(beforeVerifiedStrictCockpitWisps(code.replace(a,b),n),old(n)));
 }
}
assert.match(main,/if strictCloudPreview != nil,cockpit,scenery==nil,showcase==nil,framedWarmup==nil,framedMotion==nil,\s*openingFlyby==nil,sourceAlpineEntry==nil,!photographRequested,!photographInFlight \{\s*strictWispsVelocity=flight.velocity/);
assert.match(pipeline,/strictCockpitWisps:retainStrictCameraSource/);
assert.match(pipeline,/strictCockpitWispsVelocity:SIMD3<Double>\?=nil/);
assert.match(pipeline,/if let strictCloudPreview,targets.transform == \.nativeLinear,bloom==nil,\s*let graph=strictExposureGraph\(consume:false\),let density=strictCameraDensity\(for:graph\),\s*let witnessed=strictCloudPreview\(graph,density\)/);
assert.match(pipeline,/c.cockpit,c.cockpitWispsForward==nil,c.lightning==0,\s*strictStormGlow==nil,flash==nil,glass==nil,wet==nil,\s*storedRawDepth.attachment === buffer.depth/);
assert.match(pipeline,/cameraAmount:witnessed.rawResolveAmount\(for:graph,baseline:-1\),rawAmount:rawResolve.inCloud,\s*velocity:velocity,wind:c.wind,elapsed:elapsed/);
assert.match(pipeline,/strictCockpitWispsForward:strictWispsForward,notify:note/);
assert.match(gate,/graph.command==command,graph.drawable==drawable,depthOwner==command,\s*graph.textures.detail==detail,graph.camera==camera,graph.settings.enabled,graph.settings.cockpit/);
assert.match(gate,/rawAmount==cameraAmount,\s*Float\(cameraAmount\)>Float\(0.16\)/);
assert.match(graph,/if strictCockpitWisps \{\s*\/\/ [^\n]+\s*let strictComposite=[^\n]+\s*if let library=try\? gpu.makeLibrary[\s\S]+?strictCockpitWispsState=try\? gpu.makeComputePipelineState/);
assert.match(graph,/try notify\(\.raw\)[\s\S]+?try notify\(\.resolve\)[\s\S]+?try notify\(\.composite\)/);
assert.equal((graph.match(/try notify\(\.composite\)/g)||[]).length,1);
assert.match(graph,/if enabled,cockpitWispsForward==nil,let forward=strictCockpitWispsForward,\s*let strictCockpitWispsState,rawUniform.nearSpecial.x>Float\(0.16\),rawUniform.nearSpecial.y<6/);
assert.match(graph,/try stage\(command,strictCockpitWispsState,\s*\[inputs.scene,inputs.distance,textures.accum\[work.writeSlot\],target,inputs.detail\]/);
assert.match(graph,/\} catch Issue.encoder \{\}[\s\S]+?\} else if !encodedStrictWisps \{\s*var enable:Float=enabled \? 1 : 0/);
const stage=graph.slice(graph.indexOf('    private func stage('));
assert.equal((stage.match(/\bthrow\b/g)||[]).length,1);
assert.match(stage,/guard let e=command.makeComputeCommandEncoder\(\) else \{throw Issue.encoder\}\s*e.setComputePipelineState/);
console.log(JSON.stringify({pinnedComposite:true,historicalMutationsRefused:9,rendererCompositeOnly:true,rendered:false}));

if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??'native/.build/debug'),objects=join(build,'TailfinCore.build');
 const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-cockpit-wisps-')));
 try {
  const exe=join(tmp,'fixture');
  execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I','native/Sources/CZlib',
    '-o',exe,...['StrictCockpitCloudWisps','StrictRenderCloudPhase','StrictRenderCloudColumn','StrictRenderCameraExposure',
      'StrictRenderExposureProof'].map(n=>root+n+'.swift'),
    'native/scripts/strict-cockpit-wisps-fixture.swift',
    ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
  const check=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:10000}));
  assert.deepEqual(check,{admissions:6,refusals:28,rendered:false});
  console.log(JSON.stringify(check));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
