import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,linkSync,openSync,closeSync,ftruncateSync,truncateSync,rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const profile=read('scripts/record-showcase/profiles.mjs');
const source=profile.slice(profile.indexOf('export const SCENE_PRESETS'),profile.indexOf('export function buildPlan'))+
 profile.slice(profile.indexOf('export function compilePlanTracks'));
const {preset,compile}=new Function(source.replaceAll('export ','')+';return {preset:SCENE_PRESETS.tailfin,compile:compilePlanTracks};')();
const browser=read('scripts/record-showcase/browser-recorder.mjs');
const original=browser.slice(browser.indexOf('export async function applyFrameDirector('));
const apply=new Function('serializeArg',original.replace('export ','')+';return applyFrameDirector;')(JSON.stringify);
const exe='native/.build/debug/TailfinMetal',dir=mkdtempSync(join(tmpdir(),'tailfin-stock-director-'));
const plan=join(dir,'tailfin.json');writeFileSync(plan,JSON.stringify(preset));
try {
 const captures=[];
 for (const [fps,frames] of [[24,360],[60,900],[120,1800]]){
  const tracks=compile(preset,fps);
  const result=JSON.parse(execFileSync(exe,['--showcase-director-plan',plan,String(fps)],{maxBuffer:4*1024*1024}));
  assert.equal(result.length,frames);
  let shot=1,weather='golden-cumulus',location='jungfrau-swiss-alps',coverage=.51,heading=[12,318],elapsed=12/fps;
  for(let f=0;f<frames;f++){
   const order=[],browser={
    async eval(code){
     const op=code.match(/call\(['"]([^'"]+)['"]/)[1];order.push(op);
     const args=JSON.parse('['+code.slice(code.indexOf(',')+1,-1)+']');
     if(op==='setShot')shot=args[0];
     if(op==='overfly'){location=args[0];shot=args[1];}
     if(op==='setWeather')weather=args[0];
     if(op==='setCloudCoverage')coverage=Math.max(.05,Math.min(.95,args[0]));
     if(op==='setTimeOfDay')heading=args;
    }, async send(){throw Error('Stock fixture has no pointer tracks');}};
   await apply(browser,{frame:f,...tracks,centerX:0,centerY:0});
   const cues=tracks.instantByFrame.get(f)??[],cut=f===0||cues.some(c=>c.shot!==undefined||c.spanMeters!==undefined||['overfly','teleportToLocation','setRegion','setAircraft','reset'].includes(c.call));
   const span=cut?(cues.find(c=>c.spanMeters!==undefined)?.spanMeters??24000):undefined;
   elapsed+=(cut?8/60:0)+1/fps;
   const row=result[f];assert.deepEqual(row.actions,order);assert.equal(row.shot,shot);assert.equal(row.weather,weather);
   assert.equal(row.location,location);assert.equal(row.coverage,coverage);assert.deepEqual(row.heading,heading);
   assert.equal(row.cut,cut);assert.equal(row.span,span);assert.equal(row.warmup,cut?8:0);assert.equal(row.sample,f);
   assert(Math.abs(row.elapsed-elapsed)<1e-10);
   if(fps===24&&cut)captures.push(row);
  }
 }
 const atlas=join(dir,'catalog.json');
 execFileSync(process.execPath,['native/scripts/export-local-atlas.mjs','en',atlas]);
 const catalog=JSON.parse(readFileSync(atlas)),center=[0,0];
 let last,lastMask;
 const mask=join(dir,'synthetic-mask.rgba'),rgba=Buffer.alloc(1024*1024*4);
 for(let i=3;i<rgba.length;i+=4)rgba[i]=16;
 writeFileSync(mask,rgba);
 function sparse(file,bytes){const fd=openSync(file,'wx');try{ftruncateSync(fd,bytes);}finally{closeSync(fd);}}
 for(const cut of captures){
  const place=catalog.destinations.find(d=>d.id===cut.location);
  const {lat,lon}=cut.location==='lofoten-islands'?place.launch:place;
  const archive=join(dir,'stock','cut-'+cut.index);mkdirSync(archive,{recursive:true});
  const pack=JSON.parse(execFileSync(exe,['--plan-capture-archive',String(lat),String(lon),String(cut.span),'0','0','0','0','0','0']));
  writeFileSync(join(archive,'capture.json'),JSON.stringify({far:center,mid:center,focus:center,cityFocus:center}));
  const assets=JSON.parse(execFileSync(exe,['--plan-capture-ancillary',String(lat),String(lon),'0','0','0','0','12000','.4']));
  const aux=join(archive,'ancillary');mkdirSync(aux);
  writeFileSync(join(aux,'surface-index.json'),JSON.stringify({transportation:Object.fromEntries(assets.surface.map(x=>[x.key,0]))}));
  for(const slot of assets.surface){
   const [z,x,y]=slot.key.split('/'),folder=join(aux,'surface',z,x);
   mkdirSync(folder,{recursive:true});lastMask=join(folder,y+'.rgba');linkSync(mask,lastMask);
  }
  mkdirSync(join(archive,'atlases'));
  for(const [i,name] of pack.files.entries()){
   const n=[2048,1024,4096,1024,4096,1536][i];last=join(archive,'atlases',name);sparse(last,n*n*4);
  }
  for(const [layer,tiles] of [['elevation',pack.elevation],['imagery',pack.imagery]])for(const [z,x,y] of tiles){
   const parent=join(archive,'tiles',layer,String(z));mkdirSync(parent,{recursive:true});sparse(join(parent,x+'-'+y+'.rgb'),256*256*3);
  }
 }
 writeFileSync(join(dir,'stock','ancillary-index.json'),'{"version":1}');
 const cmd=['--showcase-director-preflight',plan,atlas,'24',join(dir,'stock')];
 const prepared=JSON.parse(execFileSync(exe,cmd,{maxBuffer:2*1024*1024}));
 assert.equal(prepared.poses.length,360);assert.equal(prepared.poses.at(-1).time,15);
 assert.equal(Object.keys(prepared.verifiedAncillary).length,6);
 assert(Object.values(prepared.verifiedAncillary).every(r=>r[0]===9&&r[1]===0&&r[2]===0));
 requireNothing();
 function requireNothing(){
  // A missing surface layer genuinely fails the stock writer preflight.
  rmSync(lastMask);assert.throws(()=>execFileSync(exe,cmd,{stdio:'pipe'}));
  linkSync(mask,lastMask);
 }
 assert.deepEqual(captures.map(x=>x.location),['jungfrau-swiss-alps','jungfrau-swiss-alps','jungfrau-swiss-alps','jungfrau-swiss-alps','jungfrau-swiss-alps','lofoten-islands']);
 truncateSync(last,7);
 assert.throws(()=>execFileSync(exe,cmd,{stdio:'pipe'}));
 console.log('3060 stock director frames at 24/60/120 fps matched original action order, conditions, cuts, and output clock; six synthetic complete cut archives preflighted; broken last cut refused');
} finally{rmSync(dir,{recursive:true,force:true});}
