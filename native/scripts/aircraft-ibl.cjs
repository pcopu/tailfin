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
assert.match(host,/let admitted=committedAircraftCube != nil && \(circuit \|\| glass \|\| carbon \|\| cabinRole>0 \|\| deckCoating>0\)/);
assert.match(host,/setFragmentTexture\(committedAircraftCube \?\? aircraftEnvironment.fallback,index:5\)/);
assert.match(cache,/guard !busy,let ticket=cadence.begin\(stamp\)/);
assert.match(cache,/guard self.cadence.finish\(ticket,succeeded:success\) else \{return\}\s*if success \{self.current=work.cube\}/);
assert.match(cache,/committed.weather==stamp.weather,\s*stamp.elapsed>=committed.elapsed,abs\(stamp.elevation-committed.elevation\)<=6/);
assert.match(gpu,/rough\*rough[\s\S]*reflect\(-v,specN\),specN,r2\*r2/);
assert.match(gpu,/sky.sample\(cubeSampler,n,level\(5.f\)\)/);
console.log('Aircraft IBL admission: bounded single-job source, committed success, no unready or wrong-weather material sampling.');
const coatRows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--aircraft-clearcoat-source']));
const pinned=(path)=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/aircraft/models/sr22t/'+path+'.ts'],{encoding:'utf8'});
const wetLaw=pinned('assemble').match(/clearcoatRoughness = THREE.MathUtils.lerp\(([^,]+), ([^,]+), rainWetness\)/).slice(1).map(Number);
const amount=+pinned('materials').match(/clearcoat = (0\.8)/)[1];
assert.match(host,/cirrusRoot && circuit && maps\?\.cirrusFuselage==true \? 0.8:0/);
assert.match(host,/aircraftClearcoat\(sum,geometric,v,/);
assert.match(gpu,/outgoing\*\(1.f-amount\*aircraftCoatFresnel\(nv\)\)\+\(direct\+indirect\)\*amount/);
const dot=(a,b)=>a.reduce((acc,v,i)=>acc+v*b[i],0),unit=v=>v.map(x=>x/Math.hypot(...v));
for(const {n,v,l,wet,ao,intensity,base,key,got,roughness,isCoated} of coatRows) {
 const r=blend(wetLaw[0],wetLaw[1],wet),nv=clamp(dot(n,v)),nl=clamp(dot(n,l));
 assert(Math.abs(r-roughness)<1e-13);
 const H=unit(v.map((x,i)=>x+l[i])),nh=clamp(dot(n,H)),vh=clamp(dot(v,H));
 const a2=Math.max(.045,r)**4;
 const g1=x=>Math.sqrt(a2+(1-a2)*x*x);
 const directCoeff=nl*(.5/Math.max(nl*g1(nv)+nv*g1(nl),1e-6))
      * (a2/(Math.PI*(1-nh*nh*(1-a2))**2));
 const f=x=>blend(.04,1,2**(-5.55473*x*x-6.98316*x));
 const env=unit(n.map((x,j)=>blend(x*(2*dot(n,v))-v[j],x,r**4)));
 const [scale,bias]=fetchDFG(r,nv),lod=5*r*(2-r),coat=isCoated?amount:0;
 const optics=base.map((x,j)=>x*(1-coat*f(nv))+coat*(
  key[j]*directCoeff*f(vh)+(env[j]**2+[.33,.14,.01][j]*lod+.09)*(.04*scale+bias)*intensity*ao));
 expect(got,optics);
}
assert(coatRows.length>=300 && coatRows.some(r=>r.isCoated && r.got[0]>r.base[0]));
console.log(coatRows.length+' original wet clearcoat stack probes, separate geometric-normal reflection, RGB GGX light, occluded environment and zero-amount identity.');

assert.match(gpu,/dot\(radianceNormal,radianceNormal\)>\.5f \? radianceNormal:n/);
assert.match(gpu,/cross\(cross\(b,v\),b\)/);
assert.match(gpu,/mix\(ab,1\.f,\.49f\*\.49f\)/);
assert.match(host,/case \.metal\?: cabinRole=4/);
assert.match(host,/dot\(t0,t0\)>1e-10f && abs\(s\.cockpitTangent\.w\)>\.99f/);
