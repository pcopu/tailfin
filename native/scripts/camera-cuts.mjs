import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const rig=read('src/camera/camera-rig.ts'), dynamics=read('src/simulation/flight-dynamics.ts');
const prefix=rig.slice(rig.indexOf('export function createCameraRig'),rig.indexOf('  function applyPointerDrag'));
const cut=dynamics.match(/  function setCameraMode\(mode: CameraMode\): void \{[^}]+\}/)[0];
const initial=strip(prefix.replace('export function','function')+
  'return {resetForRegion,onCameraModeChanged,state:()=>[orbitYawOffset,orbitPitchOffset,orbitZoomScale,subject?.fov]};\n}');
const original=new Function(`
  const DEG_TO_RAD=Math.PI/180,clamp=(v,a,b)=>Math.min(b,Math.max(a,v));
  class V{}; const THREE={Vector3:V,Quaternion:V,Euler:V};
  const createLandmarkChase=()=>({});
  ${initial}
  return function(a,b) {
    const profile={cockpit:{pitchDeg:0}},aircraft='fixture',FLEET={fixture:{camera:profile}};
    const cameraRig=createCameraRig(profile),supportsCamera=()=>true;
    const onCameraModeChange=undefined;
    let cameraMode=a;
    cameraRig.resetForRegion(0,true,{fov:41});
    ${strip(cut)}
    setCameraMode(b);
    return cameraRig.state();
  };
`)();
const director=read('src/app/scene-director.ts'),metal=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const originalShot=director.slice(director.indexOf('const setShot = '),director.indexOf('const settleWeather = '));
assert.match(originalShot,/flightDynamics\.setCameraMode\(mode\);\s*atmosphere\.resetTemporalHistory\?\.\(\);/);
assert.ok(/func cutCamera\(_ mode:FlightCameraMode\)[\s\S]+?invalidateLayerHistory=true\s+guard camera\.cut/.test(metal),
  'A repeated accepted shot must invalidate temporal history without resetting the orbit');
const names=['chase','cockpit','wing','air-to-air','valley','survey','formation'];
const cases=names.flatMap((_,i)=>names.map((_,j)=>[i+1,j+1]));
const temp=mkdtempSync(join(tmpdir(),'tailfin-camera-cuts-'));
try {
  const binary=join(temp,'probe'),main=join(temp,'main.swift');
  writeFileSync(main,`
public struct FlightPlaceCode {public struct Frame {public struct Orbit {let yaw,pitch,zoom:Double}}}
while let line=readLine() {
 let v=line.split(separator:" ").compactMap { Int($0) }
 let a=FlightCameraMode(rawValue:v[0])!,b=FlightCameraMode(rawValue:v[1])!
 var camera=CameraInput()
 camera.restoreFlyby(.init(yaw:0.315,pitch:0.525,zoom:1),mode:a)
 let changed=camera.cut(to:b)
 print("\\(changed) \\(camera.saved.yaw) \\(camera.saved.pitch) \\(camera.saved.zoom)")
}`);
  execFileSync('swiftc',['native/Sources/TailfinCore/CameraInput.swift',main,'-o',binary]);
  const rows=execFileSync(binary,{input:cases.map(c=>c.join(' ')).join('\n')}).toString().trim().split('\n');
  assert.equal(rows.length,49);
  cases.forEach(([a,b],i)=>{
    const [yaw,pitch,zoom,fov]=original(names[a-1],names[b-1]);
    assert.equal(fov,41);
    assert.deepEqual(rows[i].split(' '),[String(a!==b),...[yaw,pitch,zoom].map(x=>Number.isInteger(x)?x+'.0':String(x))]);
  });
  console.log('49 original camera cuts: repeated selections retain pose; real cuts reset orbit while original target stays locked.');
} finally {rmSync(temp,{recursive:true,force:true});}
