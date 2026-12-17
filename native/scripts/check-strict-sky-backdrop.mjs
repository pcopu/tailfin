import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url)),src=join(native,'Sources','TailfinMetal');
const read=name=>readFileSync(join(src,name),'utf8');
const main=read('main.swift'),math=read('StrictOfflineSkyBackdrop.swift'),pipe=read('CloudScenePipeline.swift');
const encoder=read('FlightDaylightSkyMetal.swift');
const path=join(native,'scripts','scenery-upward-plan.json'),plan=JSON.parse(readFileSync(path,'utf8')),view=plan.shots[0].camera;
const py=1/Math.tan(view.verticalFOVDeg*Math.PI/360),px=py*plan.drawable[1]/plan.drawable[0];
assert.equal(plan.maximumTerrainHeightMetres,10000);
assert.equal(view.eye[1],11500);
const add=(a,b)=>a.map((x,i)=>x+b[i]),mul=(a,s)=>a.map(x=>x*s);
const unit=a=>mul(a,1/Math.hypot(...a));
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const rays=(f,r,u,lx,ly)=>[-1,1].flatMap(x=>[-1,1].map(y=>add(add(f,mul(r,x/lx)),mul(u,y/ly))));
const min=Math.min(...rays(view.forward,view.right,view.up,px,py).map(a=>unit(a)[1]));
const degrees=Math.asin(min)*180/Math.PI;
assert(Math.abs(degrees-9.663457959797782)<1e-9);
// Physical receipt uses Float32 camera uniforms, not the plan's unrounded doubles.
assert(Math.abs(degrees-9.66345633)<3e-6);
assert(math.includes('let halfX=abs(Float(c.right.y))/Float(c.lens.x),halfY=abs(Float(c.up.y))/Float(c.lens.y)'));
assert(math.includes('let error=(abs(forward)+halfX+halfY)*(8*Float.ulpOfOne)'));
assert(math.includes('let minimum=forward-halfX-halfY'));
assert(math.includes('return minimum.isFinite && minimum>error'));
const q=Math.fround,eps=2**-23;
const accepts=(f,r,u,lx,ly)=>{
 let a=q(f[1]),b=q(Math.abs(q(r[1]))/q(lx)),c=q(Math.abs(q(u[1]))/q(ly));
 const error=q(q(q(Math.abs(a)+b)+c)*q(8*eps));
 const margin=q(q(a-b)-c);
 return Number.isFinite(margin)&&margin>error;
};
let examined=0,yes=0,no=0;
for(let pitch=-80;pitch<=80;pitch+=2)for(let bank=-120;bank<=120;bank+=15)
 for(const lx of [.7,1.15,2.32,3.4])for(const ly of [.85,1.32,2.67]){
    const t=pitch*Math.PI/180,b=bank*Math.PI/180,f=[Math.cos(t),Math.sin(t),0];
    const rawR=unit(cross(f,[0,1,0])),rawU=unit(cross(rawR,f));
    const r=add(mul(rawR,Math.cos(b)),mul(rawU,Math.sin(b)));
    const u=add(mul(rawU,Math.cos(b)),mul(rawR,-Math.sin(b)));
    const result=accepts(f,r,u,lx,ly),truth=Math.min(...rays(f,r,u,lx,ly).map(x=>x[1]));
    if(result){assert(truth>0);yes++;}
    else {assert(truth<4e-6);no++;}
    examined++;
 }
assert(accepts(view.forward,view.right,view.up,px,py));
assert(!accepts([1,0.2,0],[0,0,1],[0,1,0],px,py)); // Some rays above, one corner below.
assert(!accepts([1,1/py,0],[0,0,1],[0,1,0],px,py)); // Exact tangent.
assert(/if let gpu=device \{strictSkyBackdrop=try\? FlightDaylightSkyEncoder\(device:gpu,celestial:true\)\}/.test(main));
assert(/var backdropTextures:[^\n]+\{\(weather,detail\)\}/.test(pipe));
assert(main.includes('} else if !encodeStrictBackdrop() {'));
assert(/guard offlineRenderer == \.strictHDR,scenery==nil,let backdrop=strictSkyBackdrop,[\s\S]+?let frame=strictBackground/.test(main));
assert(/effect[s]?:settings.weatherEffects,cockpit:settings.cockpit,coverage:settings.coverage/.test(main));
assert(/let inputs=hdr.backdropTextures[\s\S]+?strictBackground:background/.test(main));
assert(/if let sceneryDaylightSky,palette != nil \|\| scenery != nil \{/.test(main));
assert(/if offlineRenderer.frame\(hdrEncoded:false\) == \.withhold/.test(main));
const encode=encoder.slice(encoder.indexOf('func encode('));
assert(encode.lastIndexOf('throw ')<encode.indexOf('encoder.setRenderPipelineState(state)'));
console.log(JSON.stringify({syntheticFrusta:examined,certified:yes,retainedPrior:no,heldUpwardDegrees:degrees,
 strictOnly:true,backgroundOnly:true,rendered:false}));
if(process.argv.includes('--linked')){
  const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
  const dir=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-backdrop-')));
  try{
    const exe=join(dir,'fixture');
    execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
      '-o',exe,join(src,'StrictOfflineSkyBackdrop.swift'),join(native,'scripts','strict-sky-backdrop-fixture.swift'),
      ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:45000});
    const report=JSON.parse(execFileSync(exe,[path],{encoding:'utf8',timeout:45000}));
    assert.deepEqual(report,{certifiedHeldCamera:true,booleans:32,eligibleBooleanArm:1,refusedGeometryAndInputs:16,
     localCertificateArms:32,localAdmissions:1,localRefusals:15,rendered:false});
    console.log(JSON.stringify(report));
  }finally{rmSync(dir,{recursive:true,force:true});}
}
