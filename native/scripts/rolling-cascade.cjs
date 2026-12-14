const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),assert=require('node:assert/strict');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=name=>execFileSync('git',['show',pin+':src/world/'+name],{encoding:'utf8'});
const constants=read('world-constants.ts'),s=read('streaming/atlas-streamer.ts');
const binding=constants.split('\n').filter(line=>/^export const (FAR_FORWARD_BIAS_M|FAR_RECENTER_THRESHOLD_M|FAR_SNAP_METERS|MID_FORWARD_BIAS_M|MID_RECENTER_THRESHOLD_M|MID_SNAP_METERS|DETAIL_SNAP_METERS|DETAIL_WINDOW_|DETAIL_FORWARD_BIAS_|DETAIL_RECENTER_|DETAIL_COLOR_ZOOM_|DETAIL_CLOSE_ALTITUDE_M|DETAIL_ALTITUDE_SWITCH_M)/.test(line)).map(x=>x.replace('export ','')).join('\n');
const tile=read('streaming/tile-layout.ts');
const definitions=stripTypeScriptTypes(tile.slice(tile.indexOf('const CLOSE'),tile.indexOf('// Mercator')).replaceAll('export ',''),{mode:'strip'});
const focus=s.slice(s.indexOf('    const farFocusX = acX'),s.indexOf('    if (\n      warpedThisFrame'));
const expected=new Function(binding+definitions+`
  let profile=detailProfile(1000),layout,detailSlot={windowMeters:0},geo,aim;
  const acX=30100,acZ=0,viewDirX=1,viewDirZ=0,altitude=1000;
`+focus+`
const result=[];for(const [v,s,t] of [[farFocusX,FAR_SNAP_METERS,FAR_RECENTER_THRESHOLD_M],[midFocusX,MID_SNAP_METERS,MID_RECENTER_THRESHOLD_M],[detailFocusX,step,profile.recenter]])result.push(v,Math.round(v/s)*s,s,t);
return result;`)();
const root=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-cascade-motion-')),initial=path.join(root,'initial'),next=path.join(root,'next');
function ring(folder,name,spacing,count,plane) {
 const dir=path.join(folder,name);fs.mkdirSync(dir,{recursive:true});
 fs.writeFileSync(path.join(dir,'surface.json'),JSON.stringify({latitude:46,longitude:8,spacing,baseDEM:0,baseColor:0,cascadeGrid:count}));
 for(const [layer,rgb] of [['elevation',[128+Math.floor(plane/256),plane%256,0]],['imagery',[44,78,66]]]){
  const d=path.join(dir,layer,'0');fs.mkdirSync(d,{recursive:true});const data=Buffer.alloc(196608);
  for(let i=0;i<data.length;i+=3)data.set(rgb,i);fs.writeFileSync(path.join(d,'0-0.rgb'),data);
 }
}
try{
 for(const [name,spacing,count,plane] of [['far',859.375,257,100],['mid',500,129,900],['detail',100,129,2000]]){
  ring(initial,name,spacing,count,plane);ring(next,name,spacing,count,plane+200);
 }
 const check=()=>JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-rolling-cascade',initial,next],{encoding:'utf8'}));
 let result=check();
 assert.deepEqual(result.plan,expected);
 assert.deepEqual(result.before,[-110000,2000]);
 assert.deepEqual(result.staged.slice(0,3),[expected[1]-110000,expected[5]-32000,expected[9]-6400]);
 assert.deepEqual(result.after,[-80000,result.staged[3]]);
 assert(result.staged[3]>1000);
 fs.unlinkSync(path.join(next,'far','imagery','0','0-0.rgb'));
 result=check();assert.deepEqual(result.staged,[]);
 assert.deepEqual(result.before,[-110000,2000]);assert.equal(result.after[0],-110000);
 console.log('Pinned focus/bias/snap, three actual paired recentered windows, old scene before admission, stale and incomplete replacements refused');
}finally{fs.rmSync(root,{recursive:true,force:true});}
