import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:scripts/record-showcase.mjs'],{encoding:'utf8'});
const evenLine=source.split('\n').find(line=>line.includes('if (![opts.width, opts.height].every(')).trim();
assert.ok(evenLine.endsWith('))'));
const even=evenLine.slice(4,-1);
const max=source.match(/if \((opts.width \* opts.height > \d+ \* \d+)\)/)[1];
const original=new Function('opts',`return !(${even})&&!(${max});`);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8'),writer=readFileSync('native/Sources/TailfinMetal/ShowcaseVideoMetal.swift','utf8');
assert.match(host,/quality:FlightQuality=framedDrawable != nil \? \.high:\(showcaseWriter\?\.sceneQuality \?\? renderQuality.level\)/);
assert.match(host,/!writer\.admitsHDR\(scene:target.colorAttachments\[0\]\.texture,depth:target.depthAttachment\.texture,[\s\S]+?throw ShowcaseExportPolicy.Issue.sequence/);
assert.match(host,/if showcase\?\.capturedTerrain != nil \{showcaseWriter\?\.fail/);
assert.match(host,/if outputTransform == \.originalBrowser,showcase != nil \{[\s\S]*?guard let amount=stagedCameraCloud\?\.amount[\s\S]*?displayLocalCloud=amount/);
assert.match(host,/guard let outputTransfer,let amount=stagedCameraCloud\?\.amount,outputTransfer.settledCameraDensity==amount/);
assert.match(host,/outputTransform:rendering.sourceDisplay \? \.originalBrowser:\.nativeLinear,sourceBloom:rendering.sourceBloom/);
assert.match(host,/!writer\.admitsBloom\(work\.bloomMipSizes\)[\s\S]*?throw ShowcaseExportPolicy.Issue.sequence/);
const bloomWitness=writer.match(/func admitsBloom\(_ actual:\[SIMD2<Int>\]\?\)->Bool \{[^\n]+\}/)?.[0];
assert(bloomWitness);
assert.match(writer,/scene.pixelFormat == \.rgba16Float,depth.pixelFormat == \.depth32Float/);
assert.match(host,/if showcase != nil,liveSourceSky,skyProof==nil \{\s*throw CloudRenderGraph.Issue.layout/);
assert.match(host,/sourceTerrainAerial:rendering.sourceAerial,liveSourceSky:rendering.sourceSky,\s+showcaseCamera:rendering.sourceCamera/);
assert.match(host,/guard aerialProof != nil,coveredShowcaseReady,rollingAtlas\?\.values.count==3,\s*terrainCascade\?\.mid != nil,terrainCascade\?\.detail != nil/);
assert.match(host,/if admittedAerial,let encodedSurface \{\s*aerialProof=FlightCapture.TerrainAerial/);
assert.match(host,/showcaseCamera:rendering.sourceCamera,sourcePackedTerrainSun:rendering.sourceTerrainSun/);
assert.match(host,/if showcase != nil,sourcePackedTerrainSun,!packedTerrainSunBound \{throw CloudRenderGraph.Issue.layout\}/);
assert.match(host,/if showcase != nil,sourcePackedLandClimate,!packedLandClimateBound \{throw CloudRenderGraph.Issue.layout\}/);
assert.match(host,/sourcePackedLandClimate:rendering.sourceLandClimate,sourcePackedGroundLight:rendering.sourceGroundLight/);
assert.match(host,/if showcase != nil,sourcePackedGroundLight \{\s*guard packedGroundLightBound,coveredShowcaseReady,encodedSurface != nil,blend==nil,\s*rollingAtlas\?\.values.count==3/);
assert.match(writer,/guard size.width==CGFloat\(policy.width\),size.height==CGFloat\(policy.height\)/);
assert.match(writer,/CMSampleBufferGetPresentationTimeStamp\(frame\)/);
const values=[0,1,2,15,16,640,720,1080,1082,1440,1920,1922,2160,2162,2560,3840,4096,8192,8194];
const rows=values.flatMap(w=>values.flatMap(h=>[0,1].map(mode=>[w,h,mode])));
const tmp=mkdtempSync(join(tmpdir(),'tailfin-showcase-raster-'));
try {
  const probe=join(tmp,'main.swift'), exe=join(tmp,'probe');
  writeFileSync(probe,`
public struct AirframeMesh { func admitsSwitch(to:FlightAirframe,optics:Bool)->Bool {true} }
public enum FlightAirframe {case light}
struct MovieBloomWitness {
    let expectedBloom:[SIMD2<Int>]?
    ${bloomWitness}
}
let normal=try ShowcaseRendering(options:[],director:false)
precondition(normal.raster == .nativeDefault && !normal.hdr && !normal.sourceDisplay && !normal.sourceBloom && !normal.sourceSky && !normal.sourceAerial && !normal.sourceTerrainSun && !normal.sourceLandClimate && !normal.sourceGroundLight && !normal.sourceCloudShadow)
let ultra=try ShowcaseRendering(options:["/local/held-archive","--renderer","experimental-hdr","--video-raster","original-ultra"][...],director:false)
precondition(ultra.raster == .originalUltra && ultra.hdr && !ultra.sourceCamera)
let camera=try ShowcaseRendering(options:["/local/held-archive","--director-cloud-phase","original-browser",
                                         "--director-camera-cloud","original-browser"][...],director:true)
precondition(camera.hdr && camera.sourcePhase && camera.sourceCamera && !camera.sourceDisplay)
let phase=["--director-cloud-phase","original-browser"], eye=["--director-camera-cloud","original-browser"]
let raster=["--video-raster","original-ultra"], display=["--director-display","original-browser"]
let held=["/local/held-archive"]
let sourceDisplay=try ShowcaseRendering(options:(held+display+raster+phase+eye)[...],director:true)
let displayPolicy=try ShowcaseExportPolicy(fps:60,frames:3,width:2000,height:1300,raster:sourceDisplay.raster)
precondition(sourceDisplay.sourceDisplay && !sourceDisplay.sourceBloom && displayPolicy.raster == .originalUltra)
precondition(sourceDisplay.summary(displayPolicy).contains("display=original-browser ACES/sRGB drawable"))
precondition(!camera.summary(displayPolicy).contains("display="))
let bloom=["--director-bloom","original-browser"]
let originalBloom=try ShowcaseRendering(options:(held+bloom+display+raster+phase+eye)[...],director:true)
precondition(originalBloom.sourceBloom && originalBloom.sourceDisplay)
precondition(originalBloom.summary(displayPolicy).contains("bloom=original-browser (five mips)"))
precondition(!sourceDisplay.summary(displayPolicy).contains("bloom="))
let sky=["--director-sky","original-browser"]
let originalSky=try ShowcaseRendering(options:(held+sky+raster+phase)[...],director:true)
precondition(originalSky.sourceSky && !originalSky.sourceDisplay && !originalSky.sourceCamera && !originalSky.sourceBloom)
let originalScenic=try ShowcaseRendering(options:(held+sky+bloom+display+raster+phase+eye)[...],director:true)
precondition(originalScenic.sourceSky && originalScenic.sourceDisplay && originalScenic.sourceCamera && originalScenic.sourceBloom)
precondition(originalSky.summary(displayPolicy).contains("sky=original-browser"))
precondition(!originalBloom.summary(displayPolicy).contains("sky="))
let aerial=["--director-terrain-aerial","original-browser"]
let originalAerial=try ShowcaseRendering(options:(held+aerial+raster+phase)[...],director:true)
precondition(originalAerial.sourceAerial && !originalAerial.sourceSky && !originalAerial.sourceDisplay &&
             !originalAerial.sourceCamera && !originalAerial.sourceBloom)
precondition(originalAerial.summary(displayPolicy).contains("terrain-aerial=original-browser"))
precondition(!originalScenic.sourceAerial && !originalScenic.summary(displayPolicy).contains("terrain-aerial="))
let terrainSun=["--director-terrain-sun","original-browser"]
let originalTerrainSun=try ShowcaseRendering(options:(held+terrainSun+raster+phase)[...],director:true)
precondition(originalTerrainSun.sourceTerrainSun && !originalTerrainSun.sourceAerial && !originalTerrainSun.sourceSky &&
             !originalTerrainSun.sourceDisplay && !originalTerrainSun.sourceCamera && !originalTerrainSun.sourceBloom)
precondition(originalTerrainSun.summary(displayPolicy).contains("terrain-sun=original-packed-middle"))
precondition(!originalAerial.sourceTerrainSun && !originalAerial.summary(displayPolicy).contains("terrain-sun="))
let land=["--director-land-climate","original-browser"]
let originalLand=try ShowcaseRendering(options:(held+land+raster+phase)[...],director:true)
precondition(originalLand.sourceLandClimate && !originalLand.sourceTerrainSun && !originalLand.sourceAerial &&
             !originalLand.sourceDisplay && !originalLand.sourceCamera && !originalLand.sourceBloom && !originalLand.sourceSky)
precondition(originalLand.summary(displayPolicy).contains("land-climate=original-geographic"))
precondition(!originalTerrainSun.sourceLandClimate && !originalTerrainSun.summary(displayPolicy).contains("land-climate="))
let ground=["--director-ground-light","original-browser"]
let originalGround=try ShowcaseRendering(options:(held+ground+raster+phase)[...],director:true)
precondition(originalGround.sourceGroundLight && !originalGround.sourceTerrainSun && !originalGround.sourceSky &&
             !originalGround.sourceAerial && !originalGround.sourceDisplay && !originalGround.sourceCamera &&
             !originalGround.sourceBloom && !originalGround.sourceLandClimate)
precondition(originalGround.summary(displayPolicy).contains("ground-light=original-surface-sun"))
precondition(!originalLand.sourceGroundLight && !originalLand.summary(displayPolicy).contains("ground-light="))
let bump=["--director-geometric-bump","original-browser"]
let originalBump=try ShowcaseRendering(options:(held+bump+raster+phase)[...],director:true)
precondition(originalBump.sourceGeometricBump && !originalBump.sourceTerrainSun &&
             !originalBump.sourceAerial && !originalBump.sourceDisplay && !originalBump.sourceCloudShadow)
precondition(originalBump.summary(displayPolicy).contains("geometric-bump=original-triangle-normal"))
precondition(!originalGround.sourceGeometricBump && !originalGround.summary(displayPolicy).contains("geometric-bump="))
for (options,director) in [(held+bump+raster,true),(held+bump+phase,true),(held+bump+raster+phase,false),
                           (held+bump+bump+raster+phase,true),(held+["--director-geometric-bump","true"]+raster+phase,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected covered bump option accept")}catch{}
}
let cloudShadow=["--director-cloud-shadow","original-daylight"]
let originalCloudShadow=try ShowcaseRendering(options:(held+cloudShadow+raster+phase)[...],director:true)
precondition(originalCloudShadow.sourceCloudShadow && !originalCloudShadow.sourceLunarCloudShadow && !originalCloudShadow.sourceGroundLight &&
             !originalCloudShadow.sourceTerrainSun && !originalCloudShadow.sourceSky && !originalCloudShadow.sourceAerial &&
             !originalCloudShadow.sourceDisplay && !originalCloudShadow.sourceCamera && !originalCloudShadow.sourceBloom &&
             !originalCloudShadow.sourceLandClimate)
precondition(originalCloudShadow.summary(displayPolicy).contains("cloud-shadow=original-daylight"))
precondition(!originalGround.sourceCloudShadow && !originalGround.summary(displayPolicy).contains("cloud-shadow="))
let lunar=["--director-cloud-shadow","original-browser"]
let originalLunar=try ShowcaseRendering(options:(held+lunar+raster+phase)[...],director:true)
precondition(originalLunar.sourceCloudShadow && originalLunar.sourceLunarCloudShadow)
let cutSet:Set<Int>=[0,30,96]
precondition(originalLunar.cloudShadow?.admitsMappedCuts(cutSet,packed:cutSet)==true)
precondition(originalLunar.cloudShadow?.admitsMappedCuts([],packed:cutSet)==true)
precondition(originalLunar.cloudShadow?.admitsMappedCuts([0,30],packed:cutSet)==false)
precondition(originalLunar.cloudShadow?.admitsMappedCuts([0,30,102],packed:cutSet)==false)
precondition(originalCloudShadow.cloudShadow?.admitsMappedCuts(cutSet,packed:cutSet)==true)
precondition(originalLunar.summary(displayPolicy).contains("cloud-shadow=original-browser"))
let nightMode=["--director-night-lights","original-browser"]
let originalNightMode=try ShowcaseRendering(options:(held+nightMode+raster+phase)[...],director:true)
precondition(originalNightMode.sourceNightLights && !originalNightMode.sourceTerrainSun && !originalNightMode.sourceCloudShadow)
precondition(originalNightMode.summary(displayPolicy).contains("night-lights=original-cut-schedule"))
precondition(!originalBump.sourceNightLights)
for (options,director) in [(held+nightMode+raster,true),(held+nightMode+phase,true),
                           (held+nightMode+raster+phase,false),(held+nightMode+nightMode+raster+phase,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected night light option accept")}catch{}
}
let thermal=["--director-thermal-basin","original-browser"]
let thermalOptions=held+thermal+terrainSun+ground+lunar+raster+phase
let originalThermal=try ShowcaseRendering(options:thermalOptions[...],director:true)
precondition(originalThermal.sourceThermalBasin && originalThermal.sourceLunarCloudShadow && originalThermal.sourceTerrainSun)
precondition(originalThermal.summary(displayPolicy).contains("thermal-basin=original-resolved-surface"))
precondition(!originalLunar.sourceThermalBasin)
for (options,director) in [(held+thermal+lunar+raster+phase,true),
                           (held+thermal+terrainSun+ground+cloudShadow+raster+phase,true),
                           (thermalOptions+thermal,true),(thermalOptions,false)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected basin option accept")}catch{}
}
let precip=["--director-exterior-precipitation","original-browser"]
let precipOptions=held+precip+eye+raster+phase
let originalPrecip=try ShowcaseRendering(options:precipOptions[...],director:true)
precondition(originalPrecip.sourceExteriorPrecipitation && originalPrecip.sourceCamera && !originalPrecip.sourceDisplay)
precondition(originalPrecip.summary(displayPolicy).contains("precipitation=original-exterior-motion"))
precondition(!originalThermal.sourceExteriorPrecipitation)
for (options,director) in [(held+precip+raster+phase,true),(held+precip+eye+phase,true), (precipOptions,false),
                           (precipOptions+precip,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected covered exterior precipitation accept")}catch{}
}
let spectral=["--director-spectral-water","original-browser"]
let spectralOptions=held+spectral+raster+phase
let originalSpectral=try ShowcaseRendering(options:spectralOptions[...],director:true)
precondition(originalSpectral.sourceSpectralWater && !originalSpectral.sourceCloudShadow && !originalSpectral.sourceExteriorPrecipitation)
precondition(originalSpectral.summary(displayPolicy).contains("spectral-water=original-supported-packed"))
precondition(!originalNightMode.sourceSpectralWater)
for (options,director) in [(held+spectral+raster,true),(held+spectral+phase,true),(spectralOptions,false),
                           (spectralOptions+spectral,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected covered spectral water accept")}catch{}
}
let cityAerial=["--director-city-aerial","original-browser"]
let cityOptions=held+cityAerial+aerial+raster+phase
let originalCityAerial=try ShowcaseRendering(options:cityOptions[...],director:true)
precondition(originalCityAerial.sourceCityAerial && originalCityAerial.sourceAerial && !originalCityAerial.sourceSky)
precondition(originalCityAerial.summary(displayPolicy).contains("city-aerial=original-covered"))
precondition(!originalSpectral.sourceCityAerial)
for (options,director) in [(held+cityAerial+raster+phase,true),(held+cityAerial+aerial+phase,true),
                           (cityOptions,false),(cityOptions+cityAerial,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected covered city aerial accept")}catch{}
}
let curve=["--director-city-curvature","original-browser"]
let curveOptions=held+curve+raster+phase
let originalCurve=try ShowcaseRendering(options:curveOptions[...],director:true)
precondition(originalCurve.sourceCityCurvature && !originalCurve.sourceCityAerial && !originalCurve.sourceAerial)
precondition(originalCurve.summary(displayPolicy).contains("city-curvature=original-eye"))
precondition(!originalCityAerial.sourceCityCurvature)
for (options,director) in [(held+curve+raster,true),(held+curve+phase,true),
                           (curveOptions,false),(curveOptions+curve,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected covered city curvature accept")}catch{}
}
let cloudRefusals:[([String],Bool)]=[(held+cloudShadow+raster,true),(held+cloudShadow+phase,true),(held+cloudShadow+raster+phase,false),
                                     (held+cloudShadow+cloudShadow+raster+phase,true),
                                     (held+lunar+cloudShadow+raster+phase,true),
                                     (held+["--director-cloud-shadow","assume-moon"]+raster+phase,true)]
for (options,director) in cloudRefusals {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected cloud shadow option accept")}catch{}
}
let groundRefusals:[([String],Bool)]=[(held+ground+raster,true),(held+ground+phase,true),(held+ground+raster+phase,false),
                                      (held+ground+ground+raster+phase,true),(held+["--director-ground-light","true"]+raster+phase,true)]
for (options,director) in groundRefusals {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected ground light option accept")}catch{}
}
let landRefusals:[([String],Bool)]=[(held+land+raster,true),(held+land+phase,true),(held+land+raster+phase,false),
                                    (held+land+land+raster+phase,true),(held+["--director-land-climate","true"]+raster+phase,true)]
for (options,director) in landRefusals {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected covered land option accept")}catch{}
}
let terrainSunRefusals:[([String],Bool)]=[(held+terrainSun+raster,true),(held+terrainSun+phase,true),(held+terrainSun+raster+phase,false),
                                           (held+terrainSun+terrainSun+raster+phase,true),
                                           (held+["--director-terrain-sun","true"]+raster+phase,true)]
for (options,director) in terrainSunRefusals {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected packed terrain sun option accept")}catch{}
}
let aerialRefusals:[([String],Bool)]=[(held+aerial+raster,true),(held+aerial+phase,true),(held+aerial+raster+phase,false),
                                      (held+aerial+aerial+raster+phase,true),
                                      (held+["--director-terrain-aerial","true"]+raster+phase,true)]
for (options,director) in aerialRefusals {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected aerial option accept")}catch{}
}
let skyRefusals:[([String],Bool)]=[(held+sky+raster,true),(held+sky+phase,true),(held+sky+raster+phase,false),
                                   (held+sky+sky+raster+phase,true),
                                   (held+["--director-sky","true"]+raster+phase,true)]
for (options,director) in skyRefusals {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected sky option accept")}catch{}
}
let expectedBloom=[SIMD2(1000,650),SIMD2(500,325),SIMD2(250,162),SIMD2(125,81),SIMD2(62,40)]
precondition(FlightBloomPlan(width:2000,height:1300)?.levels.map(\\.size)==expectedBloom)
let liveWitness=MovieBloomWitness(expectedBloom:expectedBloom)
precondition(liveWitness.admitsBloom(expectedBloom) && !liveWitness.admitsBloom(nil))
precondition(!liveWitness.admitsBloom(Array(expectedBloom.dropLast())))
precondition(!liveWitness.admitsBloom(Array(expectedBloom.reversed())))
precondition(!liveWitness.admitsBloom(Array(expectedBloom.dropLast())+[SIMD2(63,40)]))
let offWitness=MovieBloomWitness(expectedBloom:nil)
precondition(offWitness.admitsBloom(nil) && !offWitness.admitsBloom(expectedBloom))
precondition(FlightBloomPlan(width:32,height:32)?.levels.last?.size==SIMD2(1,1))
precondition(FlightBloomPlan(width:30,height:32)==nil && FlightBloomPlan(width:8192,height:1024)==nil)
for (options,director) in [(held+bloom+raster+phase+eye,true), (held+bloom+display+raster+phase+eye,false),
                          (held+bloom+bloom+display+raster+phase+eye,true),
                          (held+["--director-bloom","true"]+display+raster+phase+eye,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected bloom option accept")}catch{}
}
for (options, director) in [(held+display+phase+eye,true), (held+display+phase+raster,true),
                             (display+raster+phase+eye,true),(held+display+raster+phase+eye,false),
                             (held+display+display+raster+phase+eye,true),
                             (held+["--director-display","native-linear"]+raster+phase+eye,true)] {
    do {_=try ShowcaseRendering(options:options[...],director:director);fatalError("unexpected display option accept")}catch{}
}
for options in [["/local/held-archive","--director-camera-cloud","original-browser"],
                ["--director-cloud-phase","original-browser","--director-camera-cloud","original-browser"],
                ["/local/held-archive","--director-cloud-phase","original-browser","--director-camera-cloud","native-default"],
                ["/local/held-archive","--director-cloud-phase","original-browser","--director-camera-cloud","original-browser","--director-camera-cloud","original-browser"]] {
    do {_=try ShowcaseRendering(options:options[...],director:true);fatalError("unexpected camera option accept")}catch{}
}
do {_=try ShowcaseRendering(options:["/local/held-archive","--director-camera-cloud","original-browser"][...],director:false)
    fatalError("unexpected non-director camera option accept")}catch{}
for options in [["--video-raster","original-ultra"],
                ["/local/held-archive","--video-raster","native-default"],
                ["/local/held-archive","--video-raster","original-ultra","--video-raster","original-ultra"]] {
    do {_=try ShowcaseRendering(options:options[...],director:false);fatalError("unexpected accept")}catch{}
}
var fourK=try ShowcaseExportPolicy(fps:60,frames:3,width:3840,height:2160,raster:.originalUltra)
let full=SIMD2(3840,2160),short=SIMD2(3839,2160)
precondition(fourK.stride==15360 && fourK.byteCount==33177600)
precondition(fourK.admitsHDR(scene:full,depth:full,drawable:full))
precondition(!fourK.admitsHDR(scene:short,depth:full,drawable:full))
precondition(!fourK.admitsHDR(scene:full,depth:short,drawable:full))
precondition(!fourK.admitsHDR(scene:full,depth:full,drawable:short))
for i in 0..<3 {try fourK.reserve(frame:i,width:3840,height:2160);try fourK.append(frame:i,bytes:33177600)}
try fourK.finish(verifiedFrames:3)
while let line=readLine(){
    let a=line.split(separator:" ").compactMap {Int($0)},r:ShowcaseExportPolicy.Raster=a[2]==1 ? .originalUltra:.nativeDefault
    do {
        let p=try ShowcaseExportPolicy(fps:60,frames:3,width:a[0],height:a[1],raster:r)
        print("\\(p.quality.rawValue) \\(p.stride) \\(p.byteCount)")
    } catch {print("-")}
}
`);
  const core='native/Sources/TailfinCore/';
  execFileSync('swiftc',[...['FlightQuality','FlightBloomPlan','ShowcaseExportPolicy','ShowcaseRendering'].map(x=>core+x+'.swift'),probe,'-o',exe]);
  const output=execFileSync(exe,{input:rows.map(r=>r.join(' ')).join('\n')}).toString().trimEnd().split('\n');
  assert.equal(output.length,rows.length);
  let ultra=0,legacy=0;
  rows.forEach(([width,height,mode],i)=>{
    const allowed=width>=16&&height>=16&&width%2===0&&height%2===0&&
      (mode?original({width,height})&&width<=8192&&height<=8192:width<=1920&&height<=1080);
    const stride=Math.ceil(width*4/256)*256;
    assert.equal(output[i],allowed?`${mode?'ultra':'balanced'} ${stride} ${stride*height}`:'-');
    if(allowed){if(mode)ultra++;else legacy++}
  });
  console.log(`${rows.length} exact stock/native raster admission and readback sizes (${ultra} Ultra, ${legacy} unchanged legacy); rejects three partial HDR surfaces and invalid raster/phase/camera/display/bloom/sky/aerial/terrain sun/land climate/ground light/daylight and lunar cloud shadow requests. Real GPU/AVFoundation export not run.`);
} finally {rmSync(tmp,{recursive:true,force:true})}
