const assert=require('node:assert/strict'),fs=require('node:fs');
const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),{tmpdir}=require('node:os'),{join}=require('node:path');
const git=(p)=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/aircraft/models/sr22t/'+p+'.ts'],{encoding:'utf8'});
const assemble=git('assemble'),materials=git('materials');
const body=assemble.slice(assemble.indexOf('function applyAircraftWetnessAndCanopyLook'),assemble.indexOf('function preparePreview'));
const smooth=(x,a,b)=>{const t=Math.max(0,Math.min(1,(x-a)/(b-a)));return t*t*(3-2*t)};
const src=new Function('THREE', stripTypeScriptTypes(body)+';return applyAircraftWetnessAndCanopyLook')({MathUtils:{smoothstep:smooth,lerp:(a,b,t)=>a+(b-a)*t}});
const host=fs.readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(assemble,/return \{\s*root,\s*exterior: root/);
assert.match(host,/cirrusRoot=materialOptics && profile == .light && visiblePaintModel != nil/);
assert.match(host,/\(!cockpit \|\| cirrusRoot\)/);
assert.match(host,/normal,v.color,v.uv,v.localY,d,part,n,v.cockpitLocal,v.cockpitNormal/);
assert.match(host,/cabin:SIMD4\(Float\(panelLight.panelBounce\),Float\(panelLight.mapLight\)/);
assert.match(host,/cirrusRoot && !surface.decal && prop == .none/);
const xyz=(m)=>m[1].split(',').map(Number);
const place=axis=>xyz(materials.match(new RegExp(axis+'\\.position\\.set\\(([^)]+)\\)')));
const vec=n=>n.split(',').map(x=>Number(x.trim().replace(/f$/,'')));
for(const [m,a] of [[/panel=float3\(([^)]+)\)-position/,'panelBounce'],[/map=float3\(([^)]+)\)-position/,'mapLight'],[/aim=normalize\(float3\(([^)]+)\)/,'mapLight.target']]){
 assert.deepEqual(vec(host.match(m)[1]),place(a));
}
const map=xyz(materials.match(/new THREE.SpotLight\(([^)]+)\)/));
const panel=xyz(materials.match(/new THREE.PointLight\(([^)]+)\)/));
assert.deepEqual(map,[0xffddba,0,1.48,.92,.76,2]); assert.deepEqual(panel,[0xb8d7ff,.02,.86,2]);
const lin=byte=>{const c=byte/255;return c<=.04045?c/12.92:((c+.055)/1.055)**2.4};
const shader=host.slice(host.indexOf('float3 cirrusCockpitLight('),host.indexOf('fragment half4 aircraftFragment('));
const colors=[...shader.matchAll(/return \(float3\(([^)]+)\)|\+float3\(([^)]+)\)/g)].map(m=>vec(m[1]??m[2]));
for(const [i,rgb] of [panel[0],map[0]].entries())for(const [j,shift] of [16,8,0].entries())assert(Math.abs(colors[i][j]-lin((rgb>>shift)&255))<.000001);
assert.match(shader,/cockpitLightFalloff\(dl,.86f\)/);
assert.match(shader,/smoothstep\(cos\(.92f\),cos\(.92f\*\(1.f-.76f\)\),dot\(-mn,aim\)\)/);
assert.match(shader,/cockpitLightFalloff\(ml,1.48f\)/);
const work=fs.mkdtempSync(join(tmpdir(),'tailfin-cabin-'));
try {
 const path=join(work,'main.swift'),exe=join(work,'light');
 fs.writeFileSync(path,`for a in 0..<64 { for b in 0..<11 {
    let s=Double(a)-22, w=Double(b)/10, l=CirrusAvionics.light(sun:s,wetness:w)
    print(s,w,l.panelBounce,l.mapLight,l.display,l.backlight)
 }}`);
 execFileSync('swiftc',['native/Sources/TailfinCore/CirrusAvionics.swift',path,'-o',exe]);
 const rows=execFileSync(exe,{encoding:'utf8'}).trim().split('\n');
 for(const line of rows){
  const [sun,wet,...want]=line.split(' ').map(Number);
  const p={panelBounce:{},mapLight:{},displays:[{}],backlights:[{}],canopyGlassMaterials:[],fuselagePaintMaterials:[]};
  src(p,'cockpit',wet,sun);
  [p.panelBounce.intensity,p.mapLight.intensity,p.displays[0].emissiveIntensity,p.backlights[0].emissiveIntensity]
   .forEach((v,i)=>assert(Math.abs(v-want[i])<1e-13));
 }
 console.log(rows.length+' exact original authored Cirrus cabin light/weather inputs; root, orientation, spectral inputs and optical slot wiring checked.');
} finally {fs.rmSync(work,{recursive:true,force:true});}
