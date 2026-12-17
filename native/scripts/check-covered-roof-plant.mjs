
/* Pinned original roof candidate reservations, physical fit and shade roles. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=file=>execFileSync('git',['show',pin+':src/world/city/'+file+'.ts'],{encoding:'utf8'});
const geometry=source('city-geometry'),material=source('city-material');
const candidate=geometry.match(/if \(\s*(base === 0[\s\S]+?variation > 0\.17)\s*\)\n\s*roofs.push/);
assert(candidate,'Pinned source queues candidates before testing fit');
const reserve=new Function('base','height','count','holes','roofs','variation','return '+candidate[1]);
const stock=new Function(stripTypeScriptTypes(source('roof-detail').replace(/^import type .*$/m,''),{mode:'strip'}).replaceAll('export ','')+';return addRoofPlant')();
const wide=[0,0,58,0,58,48,0,48],narrow=[0,0,7,0,7,7,0,7];
const seed=(Math.imul(1,0x9e3779b1)>>>0)/0x100000000;
const run=(features)=>{
  const roofs=[],terrain=[];
  for(const [base,height,flat,hasHole,variation] of features){
    if(reserve(base,height,flat.length/2,hasHole?[1]:[],roofs,variation))roofs.push([height,flat,variation]);
  }
  for(const [height,flat,variation] of roofs){
    let x=0,z=0;
    for(let i=0;i<flat.length;i+=2){x+=flat[i];z+=flat[i+1];}
    const n=flat.length/2;
    stock({quad(a,b,c,d){terrain.push(a,b,c,a,c,d);}},flat,x/n,z/n,height,variation);
  }
  return [roofs.length,terrain.length,terrain.length?[Math.min(...terrain.map(p=>p[1])),Math.max(...terrain.map(p=>p[1]))]:[]];
};
const [count,vertices,[low,hi]]=run([[0,60,wide,false,seed]]);
assert.deepEqual([count,vertices],[1,120]);
assert.equal(low,59.76);
assert.ok(Math.abs(hi-(62.4+seed*2.4))<1e-12);
assert.deepEqual(run([[0,45,wide,false,seed],[1,60,wide,false,seed],[0,60,wide,true,seed],[0,60,wide,false,.17]]),[0,0,[]]);
assert.deepEqual(run([...Array.from({length:42},()=>[0,210,narrow,false,seed]),[0,60,wide,false,seed]]),[42,0,[]]);
assert.match(material,/const equipment = tagged.and\(positionGeometry.y.greaterThan\(site.z.add\(0.13\)\)\)/);
const read=(folder,file)=>readFileSync('native/Sources/Tailfin'+folder+'/'+file+'.swift','utf8');
assert.match(read('Core','VectorRoofPlant'),/variation>0.17,reserved<42/);
const host=read('Metal','LocalCaptureAncillary');
assert.match(host,/queue.reserve\(base:bottom,height:tall,[\s\S]*?plant.append[\s\S]*?for candidate in plant[\s\S]*?VectorRoofPlant.build/);
assert.match(host,/Float\(candidate.ground\)\+item.position.y\*candidate.shrink/);
assert.match(host,/item.position.z\+Float\(tile.origin.y\),item.position.y\)/);
assert.match(read('Metal','VectorFacadeMetal'),/m.z==4.f && tagged && local.y>m.w\+\.13f/);
const main=read('Metal','main');
const dryFlags=main.slice(main.indexOf('let flags:Set<String>=["--director-cloud-phase"'),main.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dryFlags,/"--director-city-roof-plant"/);
console.log('Pinned roof geometry produces '+vertices+' triangle vertices between '+low+' and '+hi.toFixed(6)+' m at rest; original 42 failed fits spend all candidate slots.');
