import {beforeVerifiedStrictWetNight} from './strict-wet-night-source.mjs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

const parent='9aa519decdfa43c4bf4e5b6e9bfce9ef26352b52';
const path='native/Sources/TailfinMetal/main.swift';
const sha=text=>createHash('sha256').update(text).digest('hex');
let previous;
export function beforeVerifiedStrictLunarShafts(text){
 text=beforeVerifiedStrictWetNight(text,'main');
 if(!text.includes('let shaftAtmosphere=FlightAtmosphere('))return text;
 previous??=execFileSync('git',['show',parent+':'+path],{encoding:'utf8'});
 assert.equal(sha(previous),'23071e3636de878a30289b25d0430301346770beb7d86d7f61b820be65e98641');
 const lines=text.split('\n'),old=previous.split('\n');
 assert.equal(sha(lines.slice(9101,9108).join('\n')),'5224955811d6919132e8fb98c276f23e19767d9a2e7303b499c02386eff93468');
 lines.splice(9101,7,...old.slice(9101,9102));
 const restored=lines.join('\n');
 assert(restored===previous,'Unexpected bytes outside the exact strict lunar shaft gate');
 return restored;
}
