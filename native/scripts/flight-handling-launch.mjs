import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';

const bin=process.env.TAILFIN_METAL??'native/.build/debug/TailfinMetal';
const source=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert(/if supplied.first=="--capture-scenery-once" \{\s*try openSceneryInput[^]*?return\s*\}/.test(source));
assert(/if supplied.first=="--capture-framed-motion" \{[^]*?try openFramedInput[^]*?return\s*\}/.test(source));
assert(/if supplied.contains\("--capture-framed-once"\) \{\s*try await openFramedCapture[^]*?return\s*\}/.test(source));
assert(/let ordinarySupport=supplied.isEmpty && handlingURL==nil \?/.test(source));
assert(/FlightHandlingLocation.choose\(supplied:supplied,explicit:handlingURL,applicationSupport:ordinarySupport\)/.test(source));
assert(!/handling\.apply\w+\([^\n]*savingAt:handlingURL/.test(source));
if(!process.argv.includes('--source-only')) {
 const output=JSON.parse(execFileSync(bin,['--check-handling-launch'],{encoding:'utf8',timeout:15000}));
 assert.deepEqual(output,{saved:5,isolated:8,sessionFallbacks:3,noStartupWrite:true,explicitWins:true,
   preservesOtherEdits:true,invalidFilesUntouched:true});
 const refused=spawnSync(bin,['--check-handling-launch','not-a-preferences-file'],{encoding:'utf8',timeout:15000});
 assert.equal(refused.status,1);
 assert.equal(refused.stdout,'');
 console.log(JSON.stringify(output));
}
