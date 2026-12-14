import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,writeFileSync,rmSync,symlinkSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/aircraft/'+p+'.ts'],{encoding:'utf8'});
const marks=read('markings'),source=marks.slice(marks.indexOf('export function sponsor'));
const paths={github:read('github-mark').match(/'(M12.+Z)'/)[1],x:marks.match(/'(M-\.46.+Z)'/)[1]};
const original=new Function('GITHUB_MARK_PATH','lettering','fillGlyph',
  stripTypeScriptTypes(source,{mode:'strip'}).replace('export ','')+';return sponsor');
const bin='native/.build/debug/TailfinMetal';
const cli=(...args)=>JSON.parse(execFileSync(bin,args));
let n=0;
for(const service of ['github','x'])for(const surface of ['airliner','cirrus','wing'])
 for(const text of ['tailfin','a-longer-alias','abcdefghi','abcdefghij'])for(const advance of [44,205,490,1600]){
  let measured,group,span,x,diameter,state=0,word=false;
  const pen={save(){state++},restore(){state--},scale(){},translate(dx){if(state===1 && dx<0)group=-2*dx;},
   fillRect(){},measureText(label){measured=label;return {width:advance};}};
  original(paths.github,(_c,label,at,_y,w)=>{if(label===measured){x=at;span=w;}else if(label==='GitHub')word=true;},()=>{})(
    pen,service,{visible:true,text},18,-2,6,1,surface,'#AB12CD');
  diameter=group-0.21-span-(word?2.37:0);
  const swift=cli('--check-sponsor-layout',service,surface,text,String(advance));
  assert.equal(swift.label,measured);assert.equal(swift.showWord,word);assert.equal(swift.span,span);
  assert(Math.abs(swift.diameter-diameter)<1e-12);assert.equal(swift.group,group);assert.equal(x,group-span/2);n++;
 }
const folder=mkdtempSync(join(tmpdir(),'tailfin-local-sponsor-'));
try {
 for(const [kind,path] of Object.entries(paths)){
  const name=join(folder,kind+'.path');writeFileSync(name,path+'\n');
  const normalized=cli('--check-sponsor-art',kind,name);
  assert.equal(normalized[0].op,'M');assert.equal(normalized.at(-1).op,'Z');
  assert.equal(normalized.filter(x=>x.op==='A').length,kind==='github'?2:0);
  for(const arc of normalized.filter(x=>x.op==='A')){
   const [cx,cy,r,a,s,x,y]=arc.values;
   assert(Math.abs(cx+Math.cos(a+s)*r-x)<1e-9);assert(Math.abs(cy+Math.sin(a+s)*r-y)<1e-9);
  }
  const linked=join(folder,kind+'.link');symlinkSync(name,linked);
  assert.notEqual(spawnSync(bin,['--check-sponsor-art',kind,linked]).status,0);
  writeFileSync(name,path.replace('Z','L12 13Z'));
  assert.notEqual(spawnSync(bin,['--check-sponsor-art',kind,name]).status,0);
 }
 console.log(n+' exact upstream sponsor layout metric cases, two pin-matched local outlines and arc endpoints; mutations and symlinks refused');
}finally{rmSync(folder,{force:true,recursive:true})}
