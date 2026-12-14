const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/world/'+p],{encoding:'utf8'});
const source=read('streaming/tile-layout.ts').replace(/^import[^;]*;/gm,'').replaceAll('export ','');
const constants=read('world-constants.ts').split('export const OCEAN_RADIUS')[0].replace(/^import[^;]*;/gm,'').replaceAll('export ','');
const oracle=new Function(stripTypeScriptTypes(constants+'\n'+source,{mode:'strip'})+
  ';return (lat,alt,width)=>tileLayout({latDeg:lat,normPerMeter:1/(40075016.68557849*Math.cos(lat*(Math.PI/180)))},detailProfile(alt,width));')();
const binary='native/.build/debug/TailfinMetal';
let checks=0;
for(const lat of [0,46.58,78.22,84.9,-60,-60.01,-84.9]) for(const [alt,width] of [[3500,99999],[1000,99999],[18300,99999],[3200,520],[3200,521],[4200,1070],[4200,2120],[4200,3970],[4200,3971]]){
 const out=JSON.parse(execFileSync(binary,['--check-adaptive-terrain-layout',...([lat,alt,width].map(String))]));
 assert.deepEqual(out,oracle(lat,alt,width));checks++;
}
process.stdout.write(execFileSync(binary,['--check-adaptive-terrain-stream']));
console.log(checks+' original tier layout matches, surveying across wide and polar/Antarctic boundaries');
