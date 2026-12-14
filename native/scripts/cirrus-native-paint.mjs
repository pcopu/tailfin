import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,writeFileSync,rmSync,symlinkSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/'+p+'.ts'],{encoding:'utf8'});
const slice=(s,a,b)=>s.slice(s.indexOf(a),b?s.indexOf(b):undefined);
const src=[
 slice(read('config/liveries.catalog'),'export const LIVERIES','export type LiveryId'),
 slice(read('aircraft/paint-patterns'),'export function racingColors','export function airlinerFin'),
 slice(read('aircraft/models/sr22t/paint'),'const ICE','export function prepareCirrusWings'),
].join('\n');
const original=new Function(stripTypeScriptTypes(src,{mode:'strip'}).replaceAll('export ','')+`
const lettering=(c,s,x,y,w,h,ink)=>c.label(s,[x,y,w,h,0],ink);
const sponsor=(c,service,mark,x,y,w,h,surface,accent)=>{if(mark.visible&&mark.text)c.badge(service,mark.text,[x,y,w,h],accent);};
const emblem=(c,m,x,y,w,h,ink,accent)=>{if(m.visible)c.label(m.text.toUpperCase().split(' ').map(s=>s[0]).join(''),[x,y,w,h*.76,1],ink);};
const title=(c,m,x,y,w,h,ink,accent)=>{if(m.visible)c.label(m.text,[x,y,w,h,1],ink);};
return paintCirrus;`)();
const bin='native/.build/debug/TailfinMetal';
const cli=(...args)=>JSON.parse(execFileSync(bin,args));
let count=0;
for(const livery of ['cobalt','glacier','meridian'])for(const airline of ['-','MOUNTAIN AIR']){
 const srcOps=[];let path,paint;
 const c=(s)=>Number.parseInt(s.slice(1),16);
 const put=(kind,args=[],ink=0,text)=>srcOps.push(text===undefined?{kind,args,ink}:{kind,args,ink,text});
 const pen={
  save(){put('save')},restore(){put('restore')},translate(...v){put('translate',v)},scale(...v){put('scale',v)},
  transform(...v){put('transform',v)},drawImage(_img,...v){put('base',v)},
  set fillStyle(x){paint=x},beginPath(){path=[];},
  rect(...v){path={rect:v}},clip(){put('clipRect',path.rect);},
  roundRect(...v){path={round:v}},moveTo(...v){path.push(['begin',v]);},lineTo(...v){path.push(['to',v]);},
  bezierCurveTo(...v){path.push(['curve',v]);},closePath(){path.push(['close',[]]);},
  createLinearGradient(...v){return {v,stops:[],addColorStop(p,ink){this.stops.push([p,c(ink)])}}},
  fillRect(...v){put('fillRect',v,c(paint));},
  fill(){
   if(path.round){put('fillRoundRect',path.round,c(paint));return;}
   if(paint.stops){for(const [k,v] of path)put(k,v);put('pathGradient',[...paint.v,paint.stops[1][1],paint.stops[3][1]],paint.stops[0][1]);return;}
   if(path.length>=3&&path.every(([op],i)=>op===(i===0?'begin':'to'))){put('polygon',path.flatMap(x=>x[1]),c(paint));return;}
   for(const [k,v] of path)put(k,v);put('fill',[],c(paint));
  },
  label(s,v,ink){put('lettering',v,c(ink),s);},
  badge(k,s,v,ink){put(k,v,c(ink),s);},
 };
 original(pen,{}, {livery,airline:{visible:airline!=='-',text:airline},github:{visible:true,text:'pilot'},x:{visible:true,text:'pilot'}},'SR22T G7');
 const draft=cli('--check-cirrus-native-recipe',livery,airline);
 assert.deepEqual(draft,srcOps);count+=draft.length;
}
const dir=mkdtempSync(join(tmpdir(),'tailfin-base-'));
try{
 const file=join(dir,'cirrus-base.png');
 const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64');
 writeFileSync(file,png);assert.deepEqual(cli('--check-cirrus-base',file),{width:1,height:1});
 const link=join(dir,'link.png');symlinkSync(file,link);
 assert.notEqual(spawnSync(bin,['--check-cirrus-base',link]).status,0);
 png.writeUInt32BE(4097,16);writeFileSync(file,png);
 assert.notEqual(spawnSync(bin,['--check-cirrus-base',file]).status,0);
}finally{rmSync(dir,{recursive:true,force:true})}
console.log(count+' original Cirrus paint operations and source base-file controls');
const wingSource=slice(read('aircraft/models/sr22t/paint'),'export function cirrusRig');
const palette=slice(read('config/liveries.catalog'),'export const LIVERIES','export type LiveryId');
const wingOracle=new Function(stripTypeScriptTypes(palette+'\n'+wingSource,{mode:'strip'}).replaceAll('export ','')
 +'\nconst sponsor=(c,k,m,x,y,w,h,s,ink)=>{if(m.visible&&m.text)c.badge(k,m.text,[x,y,w,h],ink)}; return cirrusRig;')();
let wings=0;
for(const livery of ['cobalt','glacier','meridian'])for(const kind of ['github','x'])for(const text of ['-','flyer_1','pilot']){
 if(kind==='github'&&text.includes('_'))continue; // GitHub retains upstream dash-only handle validation.
 const surface=wingOracle({},'SR22T G7').surfaces.get(kind==='github'?'GitHub_livery':'X_livery'),commands=[];
 surface.draw({clearRect(...args){commands.push({kind:'clear',ink:0,args})},badge(kind,text,args,ink){
   commands.push({kind,ink:Number.parseInt(ink.slice(1),16),args,text});
 }},{livery,[kind]:{visible:text!=='-',text}});
 assert.deepEqual(cli('--check-cirrus-native-wing',livery,kind,text),
                  {width:surface.width,height:surface.height,flipY:surface.flipY,commands});wings++;
}
console.log(wings+' original transparent wing texture cases and flip metadata match');
