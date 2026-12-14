const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const {mkdtempSync,mkdirSync,openSync,closeSync,ftruncateSync,truncateSync,renameSync,rmSync}=require('node:fs');
const {join}=require('node:path'),{tmpdir}=require('node:os');
const pin='522c6550e0181cd64bef41434d4a724f6037a105',read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const constants=read('src/world/world-constants.ts').split('export const OCEAN_RADIUS')[0];
const layout=read('src/world/streaming/tile-layout.ts');
const scheduler=read('src/world/streaming/tile-scheduler.ts');
const visit=scheduler.slice(scheduler.indexOf('export function visitTileRect'),scheduler.indexOf('function pushRectZoomJobs'));
const coverage=read('src/world/streaming/capture-coverage.ts');
const code=constants+layout+visit+coverage.slice(coverage.indexOf('export function captureCoverage'),coverage.indexOf('type CaptureLoader'));
const run=new Function(stripTypeScriptTypes(code.replace(/^import[^;]*;/gm,'').replaceAll('export ',''),{mode:'strip'})+`
 const wrapTileX=(x,z)=>((x%(2**z))+(2**z))%(2**z);
 const isValidTileY=(y,z)=>y>=0&&y<2**z;
 const isPolarLatitude=lat=>Math.abs(lat)>85.05;
 const worldToTileFrac=(geo,x,y,z)=>({tx:(geo.normX0+x*geo.normPerMeter)*2**z,ty:(geo.normY0+y*geo.normPerMeter)*2**z});
 return (lat,lon,span)=>{
   const rad=lat*(Math.PI/180),geo={latDeg:lat,normX0:(lon+180)/360,
   normY0:(1-Math.log(Math.tan(rad)+1/Math.cos(rad))/Math.PI)*.5,normPerMeter:1/(40075016.68557849*Math.cos(rad))};
   const profile=takeProfile(span),layout=tileLayout(geo,profile);
   const w=(x,z,d)=>({targetCenterX:x,targetCenterZ:z,windowMeters:d});
   const counts=captureCoverage(geo,layout,w(-200,0,220000),w(900,1100,64000),w(2050,-1600,span),
                        {getDemCached:()=>null,getColorCached:()=>null});
   const flat=ts=>ts.map(t=>[t.z,t.x,t.y]);
   return {width:span,bias:profile.bias,recenter:profile.recenter,zoom:profile.zoom,layout,dem:flat(counts.missingDem),imagery:flat(counts.missingColor)};
 };`)();
const exe='native/.build/debug/TailfinMetal',args=(lat,lon,width)=>['--check-capture-terrain',...([lat,lon,width].map(String))];
const cases=[['lofoten',68.16,13.84],['yellowstone',44.53,-110.84],['manhattan',40.76,-73.98]].map(([name,lat,lon])=>
 [lat,lon,JSON.parse(read('examples/'+name+'.json')).cues.find(c=>c.spanMeters!==undefined).spanMeters]);
cases.push([0,179.99,920],[84.9,-179.99,28000],[-66.4,20.5,15321.25]);
for(const [lat,lon,width] of cases){
 const actual=JSON.parse(execFileSync(exe,args(lat,lon,width),{maxBuffer:8*1024*1024}));
 assert.deepEqual(actual,run(lat,lon,width));
}
const temp=mkdtempSync(join(tmpdir(),'tailfin-exact-capture-'));
try {
 const argv=args(0,179.99,920),mesh=JSON.parse(execFileSync(exe,argv));
 let last;
 for(const [layer,tiles] of [['elevation',mesh.dem],['imagery',mesh.imagery]])for(const [z,x,y] of tiles){
  const dir=join(temp,'tiles',layer,String(z));mkdirSync(dir,{recursive:true});
  last=join(dir,x+'-'+y+'.rgb');const fd=openSync(last,'wx');
  try{ftruncateSync(fd,256*256*3);}finally{closeSync(fd);}
 }
 assert.equal(execFileSync(exe,[...argv,temp],{encoding:'utf8'}).trim(),'complete');
 const plan=JSON.parse(execFileSync(exe,['--plan-capture-archive','0','179.99','920','-200','0','900','1100','2050.49','-1600.5']));
 assert.deepEqual(plan.elevation,mesh.dem);assert.deepEqual(plan.imagery,mesh.imagery);
 const atlas=join(temp,'atlases');mkdirSync(atlas); 
 require('node:fs').writeFileSync(join(temp,'capture.json'),JSON.stringify({far:plan.centers[0],mid:plan.centers[1]}));
 for(const [i,name] of plan.files.entries()){
   const fd=openSync(join(atlas,name),'wx'),n=[2048,1024,4096,1024,4096,1536][i];
   try{ftruncateSync(fd,n*n*4);}finally{closeSync(fd);}
 }
 assert.equal(execFileSync(exe,[...argv,temp,plan.files[0]],{encoding:'utf8'}).trim(),'prepared-and-rejected-stale-source');

 truncateSync(last,17);
 assert.equal(execFileSync(exe,[...argv,temp],{encoding:'utf8'}).trim(),'missing-or-invalid');
 renameSync(last,last+'.removed');
 assert.equal(execFileSync(exe,[...argv,temp],{encoding:'utf8'}).trim(),'missing-or-invalid');
 console.log(cases.length+' exact upstream take layouts and entire ordered tile footprints, including all three examples, dateline and polar edge; complete/missing/malformed/stale local gates');
}finally{rmSync(temp,{recursive:true,force:true});}
