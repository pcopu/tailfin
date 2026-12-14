const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const f='522c6550e0181cd64bef41434d4a724f6037a105:src/world/landmarks/landmark-sites.ts';
const code=execFileSync('git',['show',f],{encoding:'utf8'}).replace(/^import .*$/gm,'').split('export type Site')[0];
const source=new Function(stripTypeScriptTypes(code,{mode:'strip'}).replaceAll('export ','')+';return SITES')();
const port=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-authored-landmark-catalog'],{encoding:'utf8'}));
assert.deepEqual(port.map(x=>x[0]).sort(),Object.keys(source).sort());
for(const [id,...args] of port)assert.deepEqual(args.map(Number),source[id].slice(0,args.length));
console.log(port.length+' native landmark IDs and authored locations match the pinned catalog');
