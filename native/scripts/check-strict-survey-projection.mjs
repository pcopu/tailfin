import {beforeExactDryOpening} from './strict-dry-opening-photo-snapshot-source.mjs';
import {beforeVerifiedStormWords} from './strict-cloud-storm-words-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';

const pin='522c6550e0181cd64bef41434d4a724f6037a105',parent='826b0338c3a850ddba6a8c2092850d43c789353b';
const dir='native/Sources/TailfinMetal/',core='native/Sources/TailfinCore/';
const git=(rev,path)=>execFileSync('git',['show',rev+':'+path]);
const original=git(pin,'src/camera/camera-rig.ts');
assert.equal(createHash('sha1').update('blob '+original.length+'\0').update(original).digest('hex'),
 'b8b3c369b16b8a8ea51b4f0025b8d9ad81fb287a');
const source=original.toString();
assert.match(source,/const COCKPIT_CAMERA_NEAR_CLIP = 0\.08;/);
assert.match(source,/const EXTERNAL_CAMERA_NEAR_CLIP = 3\.2;/);
assert.match(source,/const CAMERA_FAR_CLIP = 360000;/);
assert.match(source,/const near = formation \? EXTERNAL_CAMERA_NEAR_CLIP : 55;\s*if \(camera.fov !== fov \|\| camera.near !== near\) \{\s*camera.fov = fov;\s*camera.near = near;\s*camera.far = CAMERA_FAR_CLIP;\s*camera.updateProjectionMatrix/);
const host=readFileSync(dir+'main.swift','utf8'),before=git(parent,dir+'main.swift').toString();
const native=readFileSync(dir+'StrictSurveyProjection.swift','utf8');
const vec=readFileSync(dir+'VectorBuildingsMetal.swift','utf8'),scene=readFileSync(dir+'CloudScenePipeline.swift','utf8');
assert.match(native,/#ifdef TAILFIN_STRICT_SURVEY_NEAR\s*#define TAILFIN_VIEW_NEAR\(eye,baseline\) \(\(eye\).w==55.0f \? 55.0f : \(baseline\)\)\s*#else\s*#define TAILFIN_VIEW_NEAR\(eye,baseline\) baseline/);
const portion=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
const body=portion(host,'    private static let renderBody = """','private final class FlightView: MTKView, MTKViewDelegate');
const historicalBody=portion(beforeExactDryOpening(host,'main'),'    private static let renderBody = """',
 'private final class FlightView: MTKView, MTKViewDelegate');
assert.equal(historicalBody.replace('    \\(StrictSurveyProjection.shader)\n','')
 .replaceAll(/TAILFIN_VIEW_NEAR\(p.eye,([.0-9]+f)\)/g,'$1'),
 portion(before,'    private static let renderBody = """','private final class FlightView: MTKView, MTKViewDelegate'));
assert.equal([...body.matchAll(/TAILFIN_VIEW_NEAR\(p.eye,/g)].length,3);
assert.match(body,/vertex ModelSurface aircraftVertex[\s\S]*?TAILFIN_VIEW_NEAR\(p.eye,0.08f\)/);
assert.match(body,/vertex Surface terrain[\s\S]*?TAILFIN_VIEW_NEAR\(p.eye,.08f\)[\s\S]*?float4 position=float4[\s\S]*?TAILFIN_VIEW_NEAR\(p.eye,0.08f\)/);
assert.match(vec,/vertex Pixel vectorBuilding[\s\S]*?TAILFIN_VIEW_NEAR\(camera.eye,.08f\)/);
assert.equal([...vec.matchAll(/strictSurveyNear:strictSurveyNear/g)].length,3);
assert.equal([...vec.matchAll(/TAILFIN_VIEW_NEAR\(camera.eye,/g)].length,1);
assert.match(vec,/desc.vertexFunction=lib.makeFunction\(name:"vectorBuilding"\)/);
assert.match(vec,/surveyCode=\(strictSurveyNear \? "#define TAILFIN_STRICT_SURVEY_NEAR 1\\n":""\)\+StrictSurveyProjection.shader/);
const draw=portion(host,'        func render(_ buffer:MTLCommandBuffer','        var submitted=command');
assert.deepEqual([...draw.matchAll(/encoder.setDepthStencilState\((\w+)\)/g)].map(x=>x[1]),
 ['skyDepth','depth','depth','depth','decalDepth']);
assert.match(draw,/if visible.terrain,liveCityDraw[\s\S]*?let building=vectorBuildingPipelines[\s\S]*?encoder.setVertexBytes\(&uniform/);
assert.match(host,/skyState.depthCompareFunction = \.always\s*skyState.isDepthWriteEnabled = false/);
assert.match(host,/d.depthCompareFunction = \.greaterEqual\s*d.isDepthWriteEnabled=false/);
assert.match(host,/let surveyNear=surveyProjection \?\? strictSurveyProjectionAvailable/);
assert.match(host,/if surveyNear \{inletPrefix\+="#define TAILFIN_STRICT_SURVEY_NEAR 1\\n"\}/);
assert.match(host,/let buildings=worldInput\?\.hasLocalVectors==true \|\| startingAncillary != nil\s*\? try VectorBuildingsMetal.pipelines\([^\n]*\n\s*strictSurveyNear:surveyNear\):nil\s*return \(scene,buildings\)/);
assert.match(host,/else if retainStrictCameraExposure,scenery==nil,startingAncillary==nil,\s*!localOcean,!clipmap,!exteriorRain,!sourceCoveredPrecipitation,\s*let staged=try\? makeScene\(false,false,surveyProjection:true\),\s*\(try\? readySurveyFamily\(staged.0\)\)==true \{\s*lib=staged.0;vectorBuildingPipelines=staged.1\s*strictSurveyProjectionAvailable=true\s*\} else \{\s*let staged=try makeScene\(false,false\)/);
assert.match(host,/for \(vertex,fragment,blended\) in \[\("terrain","hdrLandscape",false\),\s*\("aircraftVertex","aircraftFragment",false\),\("aircraftVertex","aircraftFragment",true\)\]/);
assert.match(host,/StrictSurveyProjection.select\(strictInteractive:tracksStrictDrawableHistory,\s*survey:camera.mode == \.survey,sharedWriters:strictSurveyProjectionAvailable\)/);
assert.match(host,/if surveyProjection.near != strictLastCameraNear \{\s*strictLastCameraNear=surveyProjection.near;invalidateLayerHistory=true\s*if hdrPolicy.inFlight \{hdr\?\.resetHistory\(\)\}/);
assert.match(host,/uniform=Uniforms\(eye:SIMD4\(eye,surveyProjection.eyeWord\)/);
assert.equal([...host.matchAll(/near:surveyProjection.near/g)].length,2); // strict scene and HDR bridge
assert.match(host,/strictRawSceneDepth:offlineRenderer == \.strictHDR && strictSolarPhase != nil,\s*strictSurveyProjection:surveyProjection,/);
assert.match(scene,/StrictSurveyProjection\.admitsStoredDepth\(near:camera.near,selection:strictSurveyProjection\)/);
assert.equal([...scene.matchAll(/depth.encode\([^\n]+near:Float\(camera.near\)\)/g)].length,2);
assert.match(readFileSync(dir+'CloudGraphInputs.swift','utf8'),/transform\(camera.inverseProjection\)/);
for(const p of [dir+'SceneDistanceMetal.swift',dir+'CloudGraphInputs.swift',dir+'CloudRawMetal.swift',
 dir+'CloudTemporalMetal.swift',dir+'StrictRawSceneDepth.swift',core+'NativeCloudCamera.swift',
 core+'OfflineFlightLibrary.swift',dir+'SceneryCapture.swift',dir+'PrecipitationMetal.swift',dir+'VaporMetal.swift']){
 const live=readFileSync(p);
 const name=p.slice(dir.length,-'.swift'.length);
 const unchanged=['CloudGraphInputs','CloudRawMetal'].includes(name)
   ?Buffer.from(beforeVerifiedStormWords(live.toString(),name)):live;
 assert.deepEqual(unchanged,git(parent,p));
}
assert.equal(portion(host,'        let axes=FlightKeyboard.axes','        let cockpit = camera.mode == .cockpit'),
 portion(before,'        let axes=FlightKeyboard.axes','        let cockpit = camera.mode == .cockpit'));

const F=Math.fround;
const sample=f=>{const src=new Float32Array([f]);return new Uint32Array(src.buffer)[0]};
const unsample=b=>{const src=new Uint32Array([b]);return new Float32Array(src.buffer)[0]};
const writer=new Function('eye','baseline','return '+native.match(/^    #define TAILFIN_VIEW_NEAR\(eye,baseline\) (.*)$/m)[1].replaceAll(/([\d.]+)f/g,'$1'));
assert.equal(writer({w:0},.08),.08);
assert.equal(writer({w:55},.08),55);
for(const w of [-55,54.999,55.001,Infinity,NaN])assert.equal(writer({w},.08),.08);
const far=360000,near=55;
const zValues=[.079,.08,3.2,54.999,unsample(sample(55)-1),55,unsample(sample(55)+1),55.001,
 60,70,90,600,4200,10000,115000,360000,360001];
let projectionRows=0,capped=0,maxMetres=0,ordered=0;
for(const z of zValues)for(let i=-8;i<=8;i++)for(let j=-8;j<=8;j++){
 const x=i/8,y=j/8,ray=Math.hypot(1,x,y);
 const depth=F(F(near)/F(z)),sourceDepth=(far*z-far*near)/((far-near)*z);
 if(z<=far)assert.equal(depth<=1,sourceDepth>=0&&sourceDepth<=1);
 if(z>=near){
  const recovered=depth>0?Math.min(115000,F(F(near)/depth)*ray):115000;
  maxMetres=Math.max(maxMetres,Math.abs(recovered-Math.min(115000,z*ray)));
  if(recovered===115000)capped++;
 }
 for(const other of [65,70,120,800,3400])if(other>z&&z>=55){
  assert(F(writer({w:55},.08)/z)>F(writer({w:55},.08)/other));ordered++;
 }
 projectionRows++;
}
assert((.08/60)<(55/70)); // Mixed writers would silently put the farther terrain in front.
assert((55/60)>(55/70));
assert(55/360001>0); // Deliberately not adding the original finite far clip.
assert(Math.abs(maxMetres)<.02);
console.log(JSON.stringify({pinnedNearMetres:near,pinnedFarNotPortedMetres:far,projectionRows,capped,ordered,
 maxFloat32Metres:maxMetres,mixedWritersWouldInvert:true,defaultShaderBodyExact:true,rendered:false}));

if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??'native/.build/debug'),objects=join(build,'TailfinCore.build');
 const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-survey-depth-')));
 try{
  const app=join(tmp,'fixture');
  execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I','native/Sources/CZlib',
   '-o',app,dir+'StrictSurveyProjection.swift','native/scripts/strict-survey-projection-fixture.swift',
   ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
  const report=JSON.parse(execFileSync(app,{encoding:'utf8',timeout:15000}));
  assert.equal(report.scopeCases,8);assert.equal(report.admitted,1);assert.equal(report.transformRows,2200);
  assert(report.maxMetres<1e-9&&report.farUnchanged&&report.rendered===false);
  console.log(JSON.stringify(report));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
