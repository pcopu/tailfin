import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/ui/FlightHub.tsx'],{encoding:'utf8'});
const bar=source.slice(source.indexOf('<nav className="tf-hotspot"'),source.indexOf('</nav>',source.indexOf('<nav className="tf-hotspot"')));
const markers={'album.take':'photo','hud.shutter':'flash','hud.album':'album','hud.toggle':'hud','hud.fullscreen':'fullscreen','hud.open':'menu'};
const original=[...bar.matchAll(/aria-label=\{t\('([^']+)'\)\}/g)].map(m=>markers[m[1]]).filter(Boolean);
assert.equal(original.length,6);
assert.match(source,/if \(!chrome \|\| chrome.cleanCaptureMode\) return null/);
assert.match(source,/\{!open &&/);
assert.match(source,/vp.paused &&\s*\(\s*<Button[^\n]+viewportControls.setPaused\(false\)/);
const root=mkdtempSync(join(tmpdir(),'tailfin-quick-'));
try {
 const swift=join(root,'main.swift'),exe=join(root,'check');
 writeFileSync(swift,`
for n in 0..<32 {
 print(FlightQuickControls.visible(open:n&1 != 0, clean:n&2 != 0, album:n&4 != 0,
                                  flash:n&8 != 0, paused:n&16 != 0).map(\\.rawValue).joined(separator:","))
}`);
 execFileSync('swiftc',[swift,'native/Sources/TailfinCore/FlightQuickControls.swift','-o',exe]);
 const rows=execFileSync(exe).toString().slice(0,-1).split('\n');
 assert.equal(rows.length,32);
 rows.forEach((row,n)=>{
   const expected=n&3 ? [] : original.filter(a=>['photo','flash','album'].includes(a) ?
      (n&4) && (a!=='flash' || n&8) : true).concat(n&16?['resume']:[]);
   assert.equal(row,expected.join(','));
 });
 console.log('32 original quick-action visibility combinations matched, including native album admission.');
}finally{rmSync(root,{recursive:true,force:true});}
