import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import {withoutVerifiedStrictDrawableResize} from './strict-drawable-history-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,readFileSync,readdirSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const policy=readFileSync('native/Sources/TailfinCore/OfflineFlightLibrary.swift','utf8');
assert(/self == \.legacy \|\| \(paired && hdr && originalCloudField\)/.test(policy));
assert(/return self == \.strictHDR \? \.withhold:\.legacy/.test(policy));
assert(/renderer == \.strictHDR \? \["--renderer","experimental-hdr","--cloud-field","original"\]/.test(policy));
const surface=readFileSync('native/Sources/TailfinMetal/LocalSurfaceInput.swift','utf8');
const liveOpening=/LocalSurfaceInput\.resolveOpening\(worldDirectory,position:geographicStart,\s*cache:tileCacheParent,atlasCoverageError:atlasFile != nil,\s*retainOpeningRGB:offlineRenderer == \.strictHDR && atlasFile==nil && framed==nil &&\s*geographicStart==nil && !pairedRebase\)/;
const sharedOpening=/static func resolveOpening\([\s\S]*?let input=try open\(directory,cache:cache\)\s*let point=try input\.origin\(position\)\s*do \{\s*let result=try await input\.initial\(position,retainOpeningRGB:retainOpeningRGB && !atlasCoverageError &&\s*cache==nil && position==nil\)\s*return Opening\(input:input,point:point,result:result\)/;
assert.match(main,liveOpening);
assert.match(main,/LocalSurfaceInput\.resolveOpening\(launch\.library\.worldDirectory,position:nil\)/);
assert.match(surface,sharedOpening);
// These are direct live-path guards, not historical snapshots.
for(const [file,re,from,to] of [
 [main,liveOpening,'resolveOpening(worldDirectory,position:geographicStart','resolveOpening(worldDirectory,position:nil'],
 [main,liveOpening,'cache:tileCacheParent,atlasCoverageError:atlasFile != nil','cache:nil,atlasCoverageError:atlasFile != nil'],
 [main,liveOpening,'cache:tileCacheParent,atlasCoverageError:atlasFile != nil','cache:tileCacheParent,atlasCoverageError:atlasFile==nil'],
 [main,liveOpening,'retainOpeningRGB:offlineRenderer == .strictHDR','retainOpeningRGB:true'],
 [main,liveOpening,'&& atlasFile==nil && framed==nil &&','&& atlasFile != nil && framed==nil &&'],
 [main,liveOpening,'&& atlasFile==nil && framed==nil &&','&& atlasFile==nil && framed != nil &&'],
 [main,liveOpening,'geographicStart==nil && !pairedRebase)','geographicStart != nil && !pairedRebase)'],
 [main,liveOpening,'geographicStart==nil && !pairedRebase)','geographicStart==nil && pairedRebase)'],
 [surface,sharedOpening,'let input=try open(directory,cache:cache)','let input=try open(otherDirectory,cache:cache)'],
 [surface,sharedOpening,'let point=try input.origin(position)','let point=try input.origin(nil)'],
 [surface,sharedOpening,'retainOpeningRGB:retainOpeningRGB && !atlasCoverageError','retainOpeningRGB:retainOpeningRGB && atlasCoverageError'],
 [surface,sharedOpening,'cache==nil && position==nil)','cache != nil && position==nil)'],
 [surface,sharedOpening,'cache==nil && position==nil)','cache==nil && position != nil)'],
 [surface,sharedOpening,'return Opening(input:input,point:point,result:result)','return Opening(input:input,point:wrongPoint,result:result)'],
]){
 assert(file.includes(from));
 assert.doesNotMatch(file.replace(from,to),re);
}
assert(/if offlineRenderer == \.strictHDR \{try view.requireStrictOfflineRenderer\(\)\}/.test(main));
assert(/guard renderer.admits\(paired:surfaceInput != nil && initialSurface != nil,\s*hdr:hdrPolicy.enabled && hdr != nil && hdrScenePSO != nil && hdrSkyPSO != nil,\s*originalCloudField:originalCloudField != nil\)/.test(main));
assert(/if offlineRenderer == \.strictHDR \{\s*guard detailField != nil,work.renderedClouds==visible.clouds,\s*strictLunarKey==nil \|\| strictLunarKey==work\.volumeKey,\s*!visible.terrain \|\| encodedSurface != nil/.test(main));
assert(/if self.offlineRenderer == \.strictHDR \{\s*guard ok else \{self.stopStrictOfflineRenderer\(failure\);return\}/.test(withoutVerifiedStrictDrawableResize(withoutVerifiedSurveyProjection(main))));
// The live completion may first acknowledge the exact resize token, but
// a failed command still stops inside this same strict arm before returning.
assert.match(main,/self.hdrPolicy\.finish\(ticket,succeeded:ok\)\s*if self.offlineRenderer == \.strictHDR \{\s*if let strictResize,let expected=strictResizePhase,\s*let phase=self.strictRenderCloudPhase\.cameraPhase\(chart:self.strictRenderCloudChart,origin:self.cloudOrigin\),\s*phase.chart==expected.chart,phase.origin==expected.origin,phase.revision==expected.revision \{\s*self.strictDrawableCloudHistory\.finish\(strictResize,completed:ok\)\s*\}\s*guard ok else \{self.stopStrictOfflineRenderer\(failure\);return\}/);

assert(/if useLegacy \{\s*if offlineRenderer.frame\(hdrEncoded:false\) == \.withhold \{[^}]*return/.test(main));
if(process.argv.includes('--source-only')) {
 const pin='522c6550e0181cd64bef41434d4a724f6037a105';
 const browser=execFileSync('git',['show',pin+':src/app/create-flight.ts'],{encoding:'utf8'});
 assert(/const atmosphere = createAtmosphereClouds\(scene, renderer, params\)/.test(browser));
 assert(/const renderPipeline = new THREE.RenderPipeline\(renderer\)/.test(browser));
 assert(/await precompileSceneAsync\(renderer, scene, camera, disposables\)/.test(browser));
 assert(/atmosphere.updateCloudPass\?\.\(renderer, camera, null\)/.test(browser));
 console.log(JSON.stringify({pinnedOriginal:pin,atmosphere:true,rendererGraph:true,nativeSourceGates:true,liveResolverMutationRefusals:14,rendered:false}));
} else {
 const binary=process.env.TAILFIN_METAL??'native/.build/debug/TailfinMetal';
 const tmp=mkdtempSync(join(tmpdir(),'tailfin-strict-offline-'));
 try {
  const lib=join(tmp,'fixture library'),world=join(lib,'world'),state=join(lib,'state');
  const flags=['--offline-renderer','strict-hdr'];
  const run=(...args)=>spawnSync(binary,['--check-offline-library',...args],{encoding:'utf8',timeout:15000});
  const read=(...args)=>JSON.parse(execFileSync(binary,['--check-offline-library',...args],{encoding:'utf8',timeout:15000}));
  const fail=(...args)=>{const r=run(...args);assert.equal(r.status,1,r.stderr);assert.equal(r.stdout,'');};
  mkdirSync(world,{recursive:true});
  fail(lib,...flags);
  writeFileSync(join(world,'surface.json'),'{}');
  const empty={world:true,atlas:false,hangar:false,album:false,preferences:false};
  const report=features=>({features,renderer:'experimental-hdr',cloudField:'original',
   fallbackAllowed:false,layoutOnly:true,rendered:false,provider:false});
  assert.deepEqual(read(lib),empty);
  assert.deepEqual(read(lib,...flags),report(empty));
  for(const name of ['hangar','album','state']) mkdirSync(join(lib,name));
  writeFileSync(join(lib,'atlas.json'),'{}');
  const present={world:true,atlas:true,hangar:true,album:true,preferences:true};
  assert.deepEqual(read(lib),present);
  assert.deepEqual(read(lib,...flags),report(present));
  assert(!run(lib,...flags).stdout.includes(tmp));
  assert.deepEqual(readdirSync(state),[]);
  for(const args of [[lib,'--offline-renderer'],[lib,'--offline-renderer','legacy'],
    [lib,...flags,'--renderer','legacy'],[lib,...flags,...flags],[lib,...flags,'--geographic-start','0,0']]) fail(...args);
  const unsafe=join(tmp,'link');
  symlinkSync(lib,unsafe);fail(unsafe,...flags);
  symlinkSync(join(tmp,'not-there'),join(state,'handling.json'));fail(lib,...flags);
  rmSync(join(state,'handling.json'));
  assert.deepEqual(readdirSync(state),[]);
  const policyCheck=JSON.parse(execFileSync(binary,['--check-offline-hdr-policy'],{encoding:'utf8',timeout:15000}));
  assert.deepEqual(policyCheck,{combinations:16,strictAdmitted:1,legacyAdmitted:8,strictWithheld:8,
    provider:false,rendered:false});
  console.log(JSON.stringify({legacyLayouts:2,strictLayouts:2,refusals:8,policyCheck,fixtureOnly:true}));
 }finally {rmSync(tmp,{recursive:true,force:true});}
}
