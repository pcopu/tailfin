import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=execFileSync('git',['show',pin+':src/navigation/flyby-link.ts'],{encoding:'utf8'});
const start=original.indexOf('export function flybyLink('),end=original.indexOf('/** An absent link');
const oracle=new Function('flightCode',stripTypeScriptTypes(original.slice(start,end)).replaceAll('export ','')+';return {flybyShare}')(
 code=>code).flybyShare;
const code=execFileSync('git',['show',pin+':docs/sharing.md'],{encoding:'utf8'}).split('\n').find(line=>line.startsWith('tf:'));
assert(code);
const cli='native/.build/debug/TailfinMetal',read=(...args)=>JSON.parse(execFileSync(cli,['--flyby-caption',code,...args],{encoding:'utf8'}));
for(const base of [undefined,'http://localhost:5173/','https://dev.localhost/view','http://[::1]:8080/foo','http://127.99.35.3/',
 'http://0.0.0.0:3000/','https://u:p@EXAMPLE.invalid:443/a%20b?existing=no#a','https://example.invalid',
 'https://example.invalid:8443/view?flight=stale#x','http://example.invalid:80/start','http://127.example.invalid/foo']){
 const expected=oracle(base??'http://localhost/',code,'Tailfin'),result=read(...(base?[base]:[]));
 assert.deepEqual(result.payload,expected,base);
 assert.equal(result.caption,expected.url?expected.url+'\n'+expected.text:expected.text);
 assert(result.caption.endsWith('\n#Tailfin'));
 if(result.payload.url)assert.equal(new URL(result.payload.url).searchParams.get('flight'),code);
}
for(const bad of ['file:///tmp/view','javascript:alert(1)','https://','//example.invalid/','relative']){
 assert.notEqual(spawnSync(cli,['--flyby-caption',code,bad]).status,0,bad);
}
for(const bad of [code+';extra=1',code.replace(';targetZ=5479',''),code.replace('lat=67.98178','lat=067.98178'),
 'https://not-contacted.invalid/?flight='+encodeURIComponent(code),code+'\n#Tailfin']){
 assert.notEqual(spawnSync(cli,['--flyby-caption',bad]).status,0,bad);
}
console.log('11 exact original Flyby share/clipboard captions including local and remote modes, origin privacy, malformed base and noncanonical/incomplete-code refusal.');
