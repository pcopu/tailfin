import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
const original=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/capture/flight-shutter.ts'],{encoding:'utf8'});
const only=original.slice(original.indexOf('export function createFlightShutter('));
const shutter=new Function(stripTypeScriptTypes(only,{mode:'strip'}).replace(/^export /gm,'')+';return createFlightShutter')();
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--lightning-shutter-policy']));
let verified=0,photos=0,draws=0;
for(let config=0;config<16;config++){
  const native=rows[config];
  let pending=null,armed=false,mode=0,occupied=false,drawn=0,captured=0;
  const widget=shutter({toBlob(cb){cb(new Blob(['rendered frame'],{type:'image/png'}));}},()=>drawn++,()=>false);
  const toggle=available=>{
    if(pending){pending();pending=null;armed=false;return;}
    if(!available)return;
    armed=true;
    pending=widget.onLightningFrame(()=>{
      armed=false;pending=null;mode=occupied?2:1;
      if(!occupied){void widget.capturePhoto();captured++;}
    });
  };
  if(config!==1)toggle(config!==2);
  if(config===3)toggle(true);
  for(const [i,value] of [0,.359999,.36,.5,1,0].entries()){
    const visible=!(config===4&&i>=1),paused=config===5&&i>=2&&i<=3,clean=config===6&&i===1;
    const shown=!(config===7&&i<4)&&config!==9;
    occupied=(config===8&&i===2)||config===10;
    if(config===11&&i===4)toggle(true);
    if((!visible||clean||(config===12&&i===1))&&pending){pending();pending=null;armed=false;}
    mode=0;
    if(visible&&!clean&&!paused&&shown)widget.present(value);
    assert.deepEqual(native[i],[mode,Number(armed)],`configuration ${config}, frame ${i}`);
    verified++;
  }
  assert.equal(drawn,0,'Flash capture must reuse the presented frame');
  photos+=captured;draws+=drawn;
}
assert(photos>0);assert.equal(draws,0);
console.log(`Lightning shutter: ${verified} original arm/threshold/cancel/busy conditions, ${photos} one-shot exposures with no extra draw.`);
