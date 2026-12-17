import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const source=read('src/app/scene-director.ts');
const guard=source.match(/if \((token !== navRequestSeq \|\| deps.isDisposed\(\))\) return;\s+state.isNavigating = false;/)[1];
assert.match(source,/state.isNavigating = true/);
assert.match(read('src/ui/FlightHub.tsx'),/nav.isNavigating &&/);
const rejects=new Function('token','navRequestSeq','deps','return '+guard);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.ok(/func setInitialLocation[\s\S]+?initialNavigationStatus\.arrive[\s\S]+?navigationStatus=initialNavigationStatus/.test(host));
assert.ok(/func resetFlight\([\s\S]+?atlasSequence\+=1\s+navigationStatus=initialNavigationStatus;atlasWeatherPolicy=AtlasWeatherPolicy\(\)/.test(host));
assert.match(source,/state\.locationLabel = defaultMeta\.locationLabel;[\s\S]+?state\.isNavigating = false;/);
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
var opening=FlightNavigationStatus()
opening.arrive(at:"Admitted opening",destinationID:"launch")
var live=opening
live.arrive(at:"Some other place",destinationID:"new-home")
live.start(token:44,label:"A pending arrival")
live=opening
precondition(!live.finish(token:44,committed:true))
precondition(live.pending==nil && live.location=="Admitted opening" && live.destinationID=="launch")
`);
 execFileSync('swiftc',['native/Sources/TailfinCore/FlightNavigationStatus.swift',swift,'-o',exe]);
 const rows=execFileSync(exe).toString().trim().split('\n');
 assert.deepEqual(rows,[[-1,false],[1,false],[2,true],[2,false],[3,true]].map(([token,success])=>
   rejects(token,2,{isDisposed:()=>false})?'false|Expected second|Old scene':
     'true|-|'+(success?'Expected second':'Old scene')));
 console.log('Original stale navigation token guard matches; local refusal, cancel, restored start identity and atomic location admission verified.');
}finally{rmSync(temp,{recursive:true,force:true});}
