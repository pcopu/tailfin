import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const source=read('app/scene-director.ts');
const condition=source.match(/const automatic = ([^;]+);/)[1];
const compute=new Function('loc','params','return '+condition);
assert.match(read('config/constants.ts'),/atlasWeather: true/);
assert.match(source,/syncParams\(\{ weather, atlasWeather: false \}\)/);
assert.match(source,/atlasWeather: false,\s*sunElevation/);
assert.match(source,/atlasWeather: false, cloudCoverage/);
assert.match(read('navigation/flight-frame.ts'),/setTimeOfDay/);
const journeys=['A','MAA','0AA','1AA','MA1AA','SA','0SA','1SA','M1A','1MA','M0S1A','S1A1M'];
const expected=journey=>{
 let atlasWeather=true,results=[];
 for(const event of journey){
   if(event==='A')results.push(compute({frameDestination:true},{atlasWeather}));
   else if(event==='S'){results.push(true);atlasWeather=false;}
   else atlasWeather=event==='1';
 }
 return results.map(Number).join('')+' '+Number(atlasWeather);
};
const temp=mkdtempSync(join(tmpdir(),'tailfin-atlas-weather-'));
try{
 const swift=join(temp,'main.swift'),exe=join(temp,'check');
 writeFileSync(swift,`
while let row=readLine() {
 var p=AtlasWeatherPolicy(),result=""
 for c in row {
  switch c {
  case "A":result += p.arrive(.atlasDestination) ? "1":"0"
  case "S":result += p.arrive(.savedView) ? "1":"0"
  case "M":p.editConditions()
  default:p.chooseAutomatically(c=="1")
  }
 }
 print(result+" "+(p.automatic ? "1":"0"))
}
`);
 execFileSync('swiftc',['native/Sources/TailfinCore/AtlasWeatherPolicy.swift',swift,'-o',exe]);
 const actual=execFileSync(exe,{input:journeys.join('\n')}).toString().trimEnd().split('\n');
 assert.deepEqual(actual,journeys.map(expected));
 console.log(actual.length+' original automatic/manual Atlas weather and explicit saved-view journeys match.');
} finally {rmSync(temp,{recursive:true,force:true});}
