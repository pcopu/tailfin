const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{readFileSync}=require('node:fs');
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-cloud-shadow-schedule']));
assert.equal(rows.length,32);
for(const {flags,order,preflight,refusedEarlyScene} of rows){
 const cloudy=!!(flags&1),reorder=!!(flags&6),flash=!!(flags&8),wet=!!(flags&16);
 const passes=cloudy?[...(reorder?['bake','scene']:['scene','bake']),'depth','raw','resolve','composite']:
  ['scene',...(flash||wet?['depth']:[])];
 if(flash)passes.push('lightning');if(wet)passes.push('windshield');
 passes.push('display');
 assert.deepEqual(order,passes);assert(preflight&&refusedEarlyScene);
}
const shader=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
for(const name of ['hdrLandscape','hdrHarborLandscape','hdrReflectiveLandscape']){
 const f=shader.slice(shader.indexOf('fragment half4 '+name+'('));const head=f.slice(0,f.indexOf('{'));
 assert.match(head,/CLOUD_SURFACE_SHADOW_ARGS/);
 const terms=f.slice(f.indexOf('{'),f.indexOf('float3 grass='));
 assert.match(terms,/CLOUD_DIRECT_SUN\(float3\(s\.world\.x,max\(s\.world\.y,0\.f\),s\.world\.z\)\)/);
 assert.match(terms,/\.38f\+\.62f\*max\([^;]+\)/);
}
const landscape=shader.slice(shader.indexOf('fragment half4 landscape('));
assert.doesNotMatch(landscape.slice(0,landscape.indexOf('float3 grass=')),/CLOUD_DIRECT_SUN/);
const city=readFileSync('native/Sources/TailfinMetal/VectorBuildingsMetal.swift','utf8');
assert.match(city,/shade\*=clamp\(CLOUD_DIRECT_SUN\(p\.world\),\.2f,1\.f\)/);
const common=readFileSync('native/Sources/TailfinMetal/CloudSurfaceShadowMetal.swift','utf8');
assert.match(common,/if\(u\.solarActive\.w<\.5f \|\| u\.solarActive\.y<=0\.f\) return 1\.f/);
console.log('32 same-frame pass schedules and guarded direct-light-only shader wiring');

assert.match(shader,/let wanted=\(\(cloudSurfaceShadows \|\| startingAncillary != nil\) && experimentalHDR/);
assert.match(shader,/if let capture=directedAncillary \{\s*caster=capture.buildings;casterCount=capture.count\s*\} else \{/);
assert.match(shader,/var shadow=CityShadowMetal.Params\(\)[\s\S]*if cityShadow.encode\(command:buffer,positions:caster,count:casterCount,params:params\) \{shadow=params\}/);
assert.match(shader,/clamp\(CLOUD_DIRECT_SUN\(float3\(s.world.x,max\(materialHeight,0.f\),s.world.z\)\),.24f,1.f\)\s*\*terrainSun\*CITY_SUN/);
assert.match(shader,/sourcePackedCloudShadow && packedDEM && biome \? "#define TAILFIN_DIRECTOR_PACKED_CLOUD_SHADOW/);
assert.match(shader,/packedCloudShadowActive==\(work.renderedClouds && expectedKeyY>0\)/);
assert.match(shader,/work.volumeKey==\(work.renderedClouds \? coveredVolumeKey:nil\)/);
assert.match(shader,/sourceReceiver=livePairedWaterSun \|\| sourcePackedLunarCloudShadow/);
assert.match(shader,/pairedVolumeSurface:\(\(sourceCloudVolumeKey && livePairedWaterSun\) \|\| sourcePackedLunarCloudShadow\) && wantsCloudSurface/);
const pipeline=readFileSync('native/Sources/TailfinMetal/CloudScenePipeline.swift','utf8');
assert.match(pipeline,/caches:baked,volumeKey:baked.volumeKey/);
assert.match(pipeline,/volumeKey:baked.volumeKey,cloudTemporal:encoded.temporal/);
assert.match(shader,/cloudSurfaceShadows:rendering.sourceCloudShadow/);
assert.match(shader,/sourcePackedCloudShadow:rendering.sourceCloudShadow/);
assert.match(shader,/sourcePackedMappedCloudKey:rendering.sourceLunarCloudShadow && !take.ancillary.isEmpty/);
assert.match(shader,/pairedVolumeWater:\(\(sourceCloudVolumeKey && livePairedWaterReflection\) \|\| sourcePackedMappedCloudKey\) && layers.ocean/);
assert.match(shader,/packedMappedReflectionActive==\(work.renderedClouds && layers.ocean\)/);
assert.match(shader,/mappedBank,mapped.a,sunTransmission,true/);
assert.match(shader,/p.waterWarm.xyz,biomeSky.sky.xyz/);
console.log('Covered indexed scene: cloud/city direct-only admission, no prior geometry on empty cut, upstream water attenuation order.');
