// Replay key events through the original stage listener and the physical Mac
// keyboard adapter. No real keyboard events or user clipboard access.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes} from 'node:module';
import {source} from './export-local-atlas.mjs';
import {values} from './emit-flight-hub-locales.mjs';

const read=path=>execFileSync('git',['show',source+':'+path],{encoding:'utf8'});
const stage=read('src/app/use-stage-bridge.ts').match(/const onKeyDown = [^]*?^    };/m)[0];
const shortcuts=read('src/ui/menu/FlightOptions.tsx').match(/const shortcuts = (\[[^]*?\]) as const/)[1];
const guide=new Function('return '+shortcuts)();
const listen=new Function('Element','viewportControls','setHudVisible','setControlsOpen','toggleFullscreen',
    stripTypeScriptTypes(stage)+';return onKeyDown;');
const codes=new Map([[53,'Escape'],[49,'Space'],[4,'KeyH'],[8,'KeyC'],[15,'KeyR'],[3,'KeyF']]);
const ref=[];
for(const [physical,code] of codes) for(let flags=0;flags<16;flags++) {
    let action='none';
    const listener=listen(class {},{togglePaused(){action='pause'},triggerSceneReset(){action='reset'}},
        ()=>action='hud',set=>{if(typeof set==='function'?set(false):set)action='menu'},()=>action='fullscreen');
    listener({code,key:code,repeat:!!(flags&8),metaKey:!!(flags&1),ctrlKey:!!(flags&2),altKey:!!(flags&4),preventDefault(){}});
    ref.push([physical,flags,code,action].join('|'));
}
for(let flags=0;flags<4;flags++) for(const [key,name] of guide) {
    if(!(flags&1) && key==='B')continue;
    if(!(flags&2) && key.includes('K'))continue;
    ref.push([flags,key,name].join('|'));
}
const labels=values();
for(const key of [...guide.map(([_,key])=>key),'keys.look','keys.zoom','keys.scroll','keys.drag','keys.title','hud.paused','hud.shortcuts'])
    for(const [lang,strings] of Object.entries(labels))assert(strings[key]?.length,lang+':'+key);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-stage-'));
try {
    const main=join(tmp,'main.swift'),exe=join(tmp,'flight');
    const bin=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
    const dir=join(bin,'TailfinCore.build');
    const objects=readdirSync(dir).filter(name=>name.endsWith('.swift.o')).map(name=>join(dir,name));
    assert(objects.length,'Build TailfinCore first');
    writeFileSync(main,`
import TailfinCore
for key:UInt16 in [${[...codes.keys()]}] {
    for n in 0..<16 {
        let code=FlightKeyboardMetal.browser[key]!
        var label="none"
        if FlightKeyboardMetal.accepts(command:n&1>0,control:n&2>0,option:n&4>0,repeating:n&8>0) {
            switch FlightKeyboard.discrete(code) {
            case .controls?,.showControls?: label="menu"
            case .hud?: label="hud"
            case .fullscreen?: label="fullscreen"
            case .pause?: label="pause"
            case .reset?: label="reset"
            default: fatalError("Unexpected native stage key")
            }
        }
        print([String(key),String(n),code,label].joined(separator:"|"))
    }
}
for n in 0..<4 {
    for row in FlightShortcutSheet.rows(audio:n&1>0,album:n&2>0) {
        print([String(n),row.key,row.action].joined(separator:"|"))
    }
}
`);
    execFileSync('swiftc',[...process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[],
        '-I',join(bin,'Modules'),main,'native/Sources/TailfinMetal/FlightKeyboardMetal.swift',
        'native/Sources/TailfinMetal/FlightShortcutSheet.swift',...objects,'-o',exe]);
    const actual=execFileSync(exe,{encoding:'utf8'}).trimEnd().split('\n');
    assert.deepEqual(actual,ref);
    console.log(codes.size*16+' original stage key/modifier combinations; '+guide.length+' keyboard rows, 4 launch configurations and '+Object.keys(labels).length+' guide languages verified.');
} finally {rmSync(tmp,{recursive:true,force:true});}
