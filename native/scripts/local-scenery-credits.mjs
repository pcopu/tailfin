/* Verify local attribution admission without reading or publishing any real data unless supplied. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {linkSync,mkdirSync,mkdtempSync,readFileSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const temp=mkdtempSync(join(tmpdir(),'tailfin-source-credits-'));
try {
  const swift=join(temp,'main.swift'),exe=join(temp,'probe');
  writeFileSync(swift,`
import Foundation
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
if let note=LocalSceneryCredits.read(from:root) {
    FileHandle.standardOutput.write(Data(note.utf8))
} else {exit(3)}
`);
  execFileSync('swiftc',[swift,'native/Sources/TailfinCore/LocalSceneryCredits.swift','-o',exe]);
  let pass=0,refuse=0;
  function check(make,expected) {
    const root=mkdtempSync(join(temp,'world-')),file=join(root,'CREDITS.txt');
    make(file);
    if(expected===undefined) {
      assert.throws(()=>execFileSync(exe,[root],{timeout:2000}),{status:3});
      refuse++;
    } else {
      assert.equal(execFileSync(exe,[root],{encoding:'utf8'}),expected);
      pass++;
    }
  }
  const lines='Provider A © 2024\nhttps://example.invalid/data\n数据\n';
  check(f=>writeFileSync(f,lines),lines);
  check(f=>writeFileSync(f,lines.replaceAll('\n','\r\n')),lines);
  check(f=>writeFileSync(f,'x'.repeat(8192)),'x'.repeat(8192));
  check(()=>{});
  check(f=>writeFileSync(f,''));
  check(f=>writeFileSync(f,' \t\r\n '));
  check(f=>mkdirSync(f));
  const other=join(temp,'not-credits.txt');
  writeFileSync(other,'not an admitted regular credit');
  check(f=>symlinkSync(other,f));
  check(f=>linkSync(other,f));
  check(f=>execFileSync('mkfifo',[f]));
  check(f=>writeFileSync(f,'Á'.repeat(4097)));
  check(f=>writeFileSync(f,Buffer.from([0x81,0x81])));
  check(f=>writeFileSync(f,'credits\x00hidden'));
  check(f=>writeFileSync(f,'fake\u202esecret'));
  const held=process.argv[2];
  if(held) {
    const source=readFileSync(join(held,'CREDITS.txt'),'utf8');
    assert.equal(execFileSync(exe,[held],{encoding:'utf8'}),source.replaceAll('\r\n','\n'));
    pass++;
  }
  const metal='native/Sources/TailfinMetal/';
  const local=readFileSync(metal+'LocalSurfaceInput.swift','utf8');
  assert.ok(/sceneryCredits:LocalSceneryCredits\.read\(from:root\)/.test(local));
  assert.ok(/func stagingFork\([\s\S]+?sceneryCredits:sceneryCredits/.test(local));
  const menu=readFileSync(metal+'NativeFlightHub.swift','utf8');
  assert.ok(/text\.isEditable=false;text\.isRichText=false;text\.isAutomaticLinkDetectionEnabled=false/.test(menu));
  assert.ok(/if sceneryCredits != nil \{[\s\S]+?action:#selector\(showSceneryCredits\)/.test(menu));
  const app=readFileSync(metal+'main.swift','utf8');
  assert.ok(app.includes('sceneryCredits:surfaceInput?.sceneryCredits'));
  assert.ok(!readFileSync(metal+'SceneryCapture.swift','utf8').includes('sceneryCredits'));
  console.log(`${pass} bounded local attribution inputs preserved, ${refuse} unsafe or unavailable files refused; no claims about provider permissions.`);
} finally {rmSync(temp,{recursive:true,force:true});}
