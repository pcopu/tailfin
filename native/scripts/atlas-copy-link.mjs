import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/navigation/'+p+'.ts'],{encoding:'utf8'});
const take=(s,start,end)=>s.slice(s.indexOf(start),s.indexOf(end));
const code=read('flight-code'),link=read('flyby-link');
const source=new Function(strip(
 'const FLIGHT_CODE_PREFIX="tf:", version=1,separator=";";const findLandmarkById=(id:string)=>id==="lofoten-islands";const fixed=(n:number,d:number)=>Number(n.toFixed(d));'+
 take(code,'function publicFields','function scalar')+take(link,'export function flybyLink','/** Keep the hashtag')
 ).replaceAll('export ','')+';return {flightCode,flybyLink};')();
const places=[{id:'lofoten-islands',lat:68,lon:14},{id:'',lat:0,lon:0},{id:'',lat:-32.123456,lon:-179.992171},{id:'',lat:84.997,lon:180}];
const deployments=['','https://example.invalid','https://old:sample@example.invalid:443/flight?test=1#sample','http://localhost:8144/'];
const rows=places.flatMap(p=>deployments.map(d=>({p,d})));
const tmp=mkdtempSync(join(tmpdir(),'tailfin-atlas-link-'));
try{
 const build=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
 const objects=readdirSync(join(build,'TailfinCore.build')).filter(n=>n.endsWith('.swift.o')).map(n=>join(build,'TailfinCore.build',n));
 assert(objects.length>0,'Run swift build --package-path native --target TailfinCore first');
 const swift=join(tmp,'probe.swift'),exe=join(tmp,'check');
 writeFileSync(swift,`import TailfinCore
while let line=readLine() {
 let v=line.split(separator:"|",omittingEmptySubsequences:false).map(String.init)
 print(try AtlasDestinationLink.make(landmark:v[0].isEmpty ? nil : v[0],
  coordinate:SIMD2(Double(v[1])!,Double(v[2])!),deployment:v[3].isEmpty ? nil : v[3]))
}`);
 execFileSync('swiftc',[...process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[],'-I',join(build,'Modules'),swift,...objects,'-o',exe]);
 const actual=execFileSync(exe,{input:rows.map(({p,d})=>[p.id,p.lat,p.lon,d].join('|')).join('\n')}).toString().trimEnd().split('\n');
 assert.deepEqual(actual,rows.map(({p,d})=>d ? source.flybyLink(d,{kind:'place',place:p}) : source.flightCode({kind:'place',place:p})));
 console.log(actual.length+' original Atlas link/code cases match without network or share-system actions.');
}finally{rmSync(tmp,{recursive:true,force:true});}
