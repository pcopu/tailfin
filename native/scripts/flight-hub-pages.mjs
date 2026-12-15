import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=name=>execFileSync('git',['show',pin+':src/ui/'+name],{encoding:'utf8'});
const hub=read('FlightHub.tsx'),menu=read('menu/FlightMenu.tsx');
const sourceOrder=[...menu.match(/const tabs = \[([\s\S]+?)\] as const/)[1].matchAll(/\['([a-z]+)',/g)].map(m=>m[1]);
assert.equal(sourceOrder.length,7);
const initial=hub.match(/useState<Page>\('([a-z]+)'\)/)[1];
assert.equal(initial,sourceOrder[0]);
assert.match(hub,/if \(next\) setPage\(next\)/);
assert.match(menu,/viewportControls\.setPaused\(true\)[\s\S]+?viewportControls\.setPaused\(wasPaused\)/);
// Drive both bracket shortcuts through every available page, including
// optional page combinations, against the pinned menu's own wrap expression.
const expression=menu.match(/tabs\[\s*(\(index \+ tabs.length \+ \(event.code === 'BracketRight'[^\]]+)\]/)[1];
const advance=new Function('tabs','index','event','return '+expression.trim());
const root=mkdtempSync(join(tmpdir(),'tailfin-flight-hub-'));
try {
  const runner=join(root,'main.swift'), exe=join(root,'verify');
  const requests=Array.from({length:16},(_,i)=>sourceOrder.map(previous=>[i,previous])).flat();
  writeFileSync(runner,`
while let line=readLine() {
 let fields=line.split(separator:" "), n=Int(fields[0])!
 let pages=FlightHubPage.available(atlas:n&1>0,hangar:n&2>0,audio:n&4>0,album:n&8>0)
 let current=FlightHubPage.opening(previous:FlightHubPage(rawValue:String(fields[1]))!,available:pages)
 let index=pages.firstIndex(of:current)!
 let left=FlightHubPage.adjacentIndex(current:index,count:pages.count,forward:false)!
 let right=FlightHubPage.adjacentIndex(current:index,count:pages.count,forward:true)!
 print(pages.map(\\.rawValue).joined(separator:",")+" "+current.rawValue+" "+String(left)+" "+String(right))
}`);
  execFileSync('swiftc',['native/Sources/TailfinCore/FlightHubPages.swift',runner,'-o',exe]);
  const rows=execFileSync(exe,{input:requests.map(x=>x.join(' ')).join('\n')}).toString().trim().split('\n');
  assert.equal(rows.length,requests.length);
  requests.forEach(([flags,previous],i)=>{
    const mask={atlas:1,hangar:2,audio:4,album:8};
    const available=sourceOrder.filter(p=>!mask[p]||(flags&mask[p]));
    const current=available.includes(previous)?previous:available[0];
    const steps=['BracketLeft','BracketRight'].map(code=>advance(available,available.indexOf(current),{code}));
    assert.equal(rows[i],[available.join(','),current,...steps].join(' '));
  });
  console.log(rows.length+' upstream-ordered page openings and '+2*rows.length+' bracket-key transitions validated.');
} finally {rmSync(root,{recursive:true,force:true});}
