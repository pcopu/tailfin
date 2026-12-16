// Verify camera-versus-aircraft weighting with actual immutable cloud noise
// and the portable near-ray loop. No image, GPU, or perfect visual claim.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const read=path=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+path],{encoding:'utf8'});
assert.match(read('src/atmosphere/atmosphere-system.ts'),
 /sampleCloudDensityCPU\(_camPos\.x, _camPos\.y, _camPos\.z, input\.elapsed\)/);
for (const file of ['cloud-raymarch-shader.ts','cloud-resolve-shader.ts','flight-precipitation.ts','windshield-rain.ts']) {
 assert.match(read('src/atmosphere/'+file),/uLocalInCloud/);
}
const app=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(app,/CloudCameraResponse\.sample\(camera:liveCameraDensity,body:inCloud,original:liveCloudCamera\)/);
assert.match(app,/if liveCloudCamera,let visualCloud \{rainLocalCloud=visualCloud\}/);
assert.match(app,/if let hdr,let hdrScenePSO,let hdrSkyPSO,let visualCloud,case .experimental/);
assert.match(app,/coverage:rawCoverage,visible:layers.clouds,cockpit:cockpit,weatherEffects:layers.weatherEffects,inCloud:visualCloud/);
assert.match(app,/bank:d.rollDegrees,inCloud:inCloud,weather:weather,rain:visible.rainInput/);
const u=readFileSync('native/Sources/TailfinMetal/CloudGraphInputs.swift','utf8');
assert.match(u,/nearSpecial:SIMD4\(Float\(c.inCloud\)/);
assert.match(u,/atmosphere:SIMD4\(Float\(c.inCloud\)/);
const temp=mkdtempSync(join(tmpdir(),'tailfin-camera-weather-'));
try{
 const main=join(temp,'main.swift'),bin=join(temp,'probe');
 writeFileSync(main,`
import Foundation
let field=CloudField(),moisture=CloudMoisture(),weather=Weather.goldenCumulus,style=weather.style
let phase=CloudLaunchPhase.originalFlyby(latitude:67.98178,longitude:12.90236,aircraft:.zero,
             windMetresPerSecond:SIMD2(style.windX,style.windZ))!
func point(_ p:SIMD3<Double>)->SIMD3<Double> {p+SIMD3(phase.wind.x,0,phase.wind.y)}
func camera(_ p:SIMD3<Double>)->Double {
   let source=field.flightDensity(at:point(p),enabled:true,style:style,coverage:0.7092,hero:phase.hero,
                                  heroStrength:style.heroClearance,moisture:moisture)
   // Six 0.1-second fixed probe updates of a held field (the varying wind
   // positions and live filter are independently replayed elsewhere).
   return source*(1-exp(-5.8*0.6))
}
func previousBody(_ p:SIMD3<Double>)->Double {
   field.sample(point(p),style:style,coverage:0.7092,hero:phase.hero).w
}
func response(_ p:SIMD3<Double>,_ local:Double)->CloudNear.Volume {
    CloudNear.run(.init(camera:p,ray:SIMD3(0,0,-1),top:SIMD3(0.72,0.81,0.96),
         base:SIMD3(0.32,0.45,0.62),directSun:SIMD3(0.8,0.71,0.54),port:.zero,starboard:.zero,
         sceneDistance:420,nearStart:14.8,localCloud:local,imc:0,jitter:0.5,sunVisibility:0.92,strobe:0,wingLights:0),
         toWeather:point,noise:{_ in SIMD4(repeating:0.54)},detail:{_ in SIMD4(repeating:0.63)},lightning:{_ in .zero})
}
var change=0,fringeToggle=0,probes=0,maxProbe=0.0,maxTransmission=0.0
for j in -24...24 {
    for i in -24...24 {
        let x=Double(i*420),z=Double(j*420)
        let body=SIMD3(x,3300+Double(abs(i*117+j*369)%4700),z)
        let eye=body+SIMD3(-48,41,53)
        let a=previousBody(body),b=camera(eye)
        let old=CloudCameraResponse.sample(camera:b,body:a,original:false)!
        let next=CloudCameraResponse.sample(camera:b,body:a,original:true)!
        precondition(old==a && next==b)
        probes+=1
        maxProbe=max(maxProbe,abs(next-old))
        if abs(next-old)>0.01 {
            change+=1
            let aa=response(eye,old),bb=response(eye,next)
            if (aa.taps>0) != (bb.taps>0) {fringeToggle+=1}
            maxTransmission=max(maxTransmission,abs(aa.transmittance-bb.transmittance))
        }
    }
}
precondition(CloudCameraResponse.sample(camera:nil,body:0.5,original:true)==nil)
precondition(CloudCameraResponse.sample(camera:Double.nan,body:0.5,original:true)==nil)
precondition(CloudCameraResponse.sample(camera:Double.infinity,body:0.5,original:true)==nil)
precondition(CloudCameraResponse.sample(camera:0,body:0.5,original:true)==0)
precondition(CloudCameraResponse.sample(camera:nil,body:0.5,original:false)==0.5)
print([Double(probes),Double(change),Double(fringeToggle),maxProbe,maxTransmission].map {String($0)}.joined(separator:" "))
`);
 // This is the actual port's field and near-ray implementation, no replacement texture.
 execFileSync(process.env.SWIFTC??'swiftc',['-O',...['Atmosphere','WeatherStyle','CloudNoise','CloudTextures',
  'CloudField','CloudMoisture','CloudLaunchPhase','CloudNear'].map(f=>'native/Sources/TailfinCore/'+f+'.swift'),main,'-o',bin]);
 const [matched,changing,toggle,max,maxT]=execFileSync(bin,[],{encoding:'utf8'}).trim().split(' ').map(Number);
 assert(matched===2401&&changing>0&&toggle>0&&max>0.05&&maxT>0.000001, JSON.stringify({matched,changing,toggle,max,maxT}));
 console.log(`${matched} actual field positions, ${changing} changed camera probe by >0.01, ${toggle} near-field branch changes, max density delta ${max} and near-ray transmission delta ${maxT}. No rendered evidence.`);
} finally {rmSync(temp,{recursive:true,force:true});}
