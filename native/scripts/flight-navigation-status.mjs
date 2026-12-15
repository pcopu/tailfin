import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const source=read('src/app/scene-director.ts');
const guard=source.match(/if \((token !== navRequestSeq \|\| deps.isDisposed\(\))\) return;\s+state.isNavigating = false;/)[1];
assert.match(source,/state.isNavigating = true/);
assert.match(read('src/ui/FlightHub.tsx'),/nav.isNavigating &&/);
const rejects=new Function('token','navRequestSeq','deps','return '+guard);
const temp=mkdtempSync(join(tmpdir(),'tailfin-nav-'));
try {
 const swift=join(temp,'main.swift'),exe=join(temp,'check');
 writeFileSync(swift,`
let attempts=[(-1,false),(1,false),(2,true),(2,false),(3,true)]
for (callback,success) in attempts {
 var state=FlightNavigationStatus(location:"Old scene")
 state.start(token:1,label:"Canceled first")
 state.start(token:2,label:"Expected second")
 let changed=state.finish(token:callback,committed:success)
 print("\\(changed)|\\(state.pending?.label ?? "-")|\\(state.location ?? "-")")
}
var s=FlightNavigationStatus()
s.start(token:7,label:"Canceled");s.cancel()
precondition(!s.finish(token:7,committed:true) && s.location==nil)
s.arrive(at:"Admitted immediately")
precondition(s.pending==nil && s.location=="Admitted immediately")
`);
 execFileSync('swiftc',['native/Sources/TailfinCore/FlightNavigationStatus.swift',swift,'-o',exe]);
 const rows=execFileSync(exe).toString().trim().split('\n');
 assert.deepEqual(rows,[[-1,false],[1,false],[2,true],[2,false],[3,true]].map(([token,success])=>
   rejects(token,2,{isDisposed:()=>false})?'false|Expected second|Old scene':
     'true|-|'+(success?'Expected second':'Old scene')));
 console.log('Original stale navigation token guard matches; local refusal, cancel and atomic location admission verified.');
}finally{rmSync(temp,{recursive:true,force:true});}
