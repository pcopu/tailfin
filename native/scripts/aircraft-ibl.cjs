const assert=require('node:assert/strict'),{readFileSync}=require('node:fs'),{execFileSync}=require('node:child_process');
const core=readFileSync('native/Sources/TailfinCore/AircraftIBL.swift','utf8');
const words=core.match(/0x[0-9a-f]{4}/g).map(Number);
assert.equal(words.length,512);
const {createHash}=require('node:crypto');
const hash=createHash('sha256').update(Buffer.from(words.flatMap(w=>[w&255,w>>8]))).digest('hex');
assert.equal(hash,'b41ba8e2bd29fa007dfbf034d4d58b853f378062183847846b1f6d228f2c7e79');
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--aircraft-ibl-source']));
const texel=(i,j,k)=>{const v=words[(j*16+i)*2+k],e=(v>>10)&31;return (e===0 ? (v&1023)/1024 : 1+(v&1023)/1024)*2**(e===0?-14:e-15)};
const clamp=(a,l=0,h=1)=>Math.max(l,Math.min(h,a));
const blend=(a,b,u)=>a+(b-a)*u;
const fetchDFG=(r,n)=>{
 const uv=[r,n].map(v=>16*v-.5);
 const taps=uv.map(x=>[clamp(Math.floor(x),0,15),clamp(Math.floor(x)+1,0,15),x-Math.floor(x)]);
 return [0,1].map(k=>blend(blend(texel(taps[0][0],taps[1][0],k),texel(taps[0][1],taps[1][0],k),taps[0][2]),
  blend(texel(taps[0][0],taps[1][1],k),texel(taps[0][1],taps[1][1],k),taps[0][2]),taps[1][2]));
};
const expect=(a,b)=>a.forEach((x,i)=>assert(Math.abs(x-b[i])<5e-12,x+' vs '+b[i]));
for(const row of rows){
 const {n,v,color,ao}=row,[r,metal,f0,intensity]=row.material;
 const d=n.reduce((x,y,j)=>x+y*v[j],0),nv=clamp(d);
 const p=n.map((x,j)=>blend(2*d*x-v[j],x,r**4)),len=Math.hypot(...p),ray=p.map(x=>x/len);
 const [A,B]=fetchDFG(r,nv),E=1-A-B;
 const scatter=F=>{const s=F*A+B,avg=F+.047619*(1-F);return [s,E*s*avg/(1-E*avg)];};
 const [Sd,Md]=scatter(f0),kd=1-Sd-Md;
 const irr=(p,l,j)=>[.19,.33,.57][j]+p[j]**2+[.07,.011,.03][j]*l;
 const diffuse=color.map((x,j)=>x*(1-metal)*kd*irr(n,5,j)*intensity*ao);
 const specular=color.map((x,j)=>{
  const [Sm,Mm]=scatter(x);
  return (irr(ray,5*r*(2-r),j)*blend(Sd,Sm,metal)+irr(n,5,j)*blend(Md,Mm,metal))*intensity*
         clamp((nv+ao)**(2**(-16*r-1))+ao-1);
 });
 expect(row.dfg,[A,B]);expect(row.ray,ray);expect(row.diffuse,diffuse);expect(row.specular,specular);
}
console.log(rows.length+' r187 dielectric/metal IBL records with attributed binary16 DFG, bounded AO, bent rays and distinct diffuse/specular energy.');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const gpu=readFileSync('native/Sources/TailfinMetal/AircraftIBLMetal.swift','utf8');
const cache=readFileSync('native/Sources/TailfinMetal/AircraftEnvironmentMetal.swift','utf8');
assert.match(host,/committedAircraftCube=aircraftEnvironment.ready\(for:stamp\)/);
assert.match(host,/let weatherTexture,let detailTexture,let field=originalCloudField,let moisture=aircraftMoisture/);
assert.match(host,/AircraftEnvironment.intensity\(transmission:transmission,localInCloud:local\)/);
assert.match(host,/let admitted=committedAircraftCube != nil && \(circuit \|\| glass\)/);
assert.match(host,/setFragmentTexture\(committedAircraftCube \?\? aircraftEnvironment.fallback,index:5\)/);
assert.match(cache,/guard !busy,let ticket=cadence.begin\(stamp\)/);
assert.match(cache,/guard self.cadence.finish\(ticket,succeeded:success\) else \{return\}\s*if success \{self.current=work.cube\}/);
assert.match(cache,/committed.weather==stamp.weather,\s*stamp.elapsed>=committed.elapsed,abs\(stamp.elevation-committed.elevation\)<=6/);
assert.match(gpu,/rough\*rough[\s\S]*reflect\(-v,n\),n,r2\*r2/);
assert.match(gpu,/sky.sample\(cubeSampler,n,level\(5.f\)\)/);
console.log('Aircraft IBL admission: bounded single-job source, committed success, no unready or wrong-weather material sampling.');
