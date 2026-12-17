// Pure source generation of the original MIT menu labels, no network or assets.
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
import {fileURLToPath} from 'node:url';
export const tags=['en','zh-CN','zh-TW','ja','ko','fr','de','es','pt-BR','it','nl','pl','ru'];
const keys=[
 'space.title','space.total','space.partial','space.na','space.settings','space.saved','space.places',
 'space.recent','space.confirm','space.removed','space.failed','space.manage',
 'album.title','album.local','album.take','album.empty','album.help','album.error','album.originalMissing',
 'album.back','album.previous','album.next','album.download','album.revisit','album.delete','album.permanent','album.cancel',
 'collage.make','collage.title','collage.layout','collage.resolution','collage.swap','collage.error','flyby.view',
 'menu.photograph','hud.shutter','hud.cancelFlash','hud.nextFlash','hud.album','hud.toggle','hud.fullscreen','hud.open','hud.loading',
 'hud.paused','hud.shortcuts','keys.title','keys.drag','keys.look','keys.scroll','keys.zoom','keys.bank','keys.level','keys.rudder',
 'keys.throttle','keys.views','keys.radio','keys.hud','keys.pause','keys.fullscreen','cache.title','cache.clear','cache.cleared','cache.failed','cache.detail','flight.speed','flight.heading','flight.altitude','flight.clearance',
 'compact.atlas','compact.hangar','compact.flight','compact.conditions','compact.audio','compact.graphics','compact.album',
 'flyby.load','flyby.back','flyby.placeholder','flyby.paste','flyby.invalid',
 'atlas.destinations','atlas.frame','atlas.follow','atlas.remove','atlas.bookmark','atlas.fly','atlas.coordinates',
 'atlas.emptySaved','atlas.emptyRecent','atlas.none','atlas.placeholder','atlas.find','atlas.filter','atlas.shuffle',
 'atlas.all','atlas.saved','atlas.recent','atlas.results','atlas.copy','atlas.copied',
 'hangar.piston','hangar.widebody','hangar.current','studio.save',
 'sky.lighting','sky.onArrival','hud.title','hud.terrain','flight.manual','flyby.title','flyby.share','flyby.privacy','flyby.copied','flyby.manual','menu.title','menu.settings','menu.resume','menu.return','tabs.flight','tabs.conditions','tabs.audio','tabs.graphics',
 'tabs.album','tabs.atlas','language.title','language.label','flight.controls','flight.reset','flight.auto','flight.flaps','flight.response',
 'flight.level','flight.selected','flight.camera','flight.hud','response.gentle','response.standard','response.quick',
 'flaps.up','flaps.half','flaps.full','camera.chase','camera.cockpit','camera.wing','camera.window','camera.airToAir',
 'camera.valley','camera.survey','camera.formation','sky.weather','sky.time','sky.elevation','sky.direction','sky.cover',
 'sky.reduce','sky.soften','sky.clear','time.dawn','time.midday','time.sunset','time.dusk','time.night','weather.sky-clear',
 'weather.golden-cumulus','weather.clear-alpine','weather.overcast-rain','weather.thunderstorm','weather.imc-storm',
 'radio.effects','radio.music','radio.mix','radio.stations','radio.stop','radio.next','radio.mute','radio.unmute','radio.off','radio.standby','radio.ready','radio.muted','radio.connecting','radio.playing','radio.error','radio.retry','radio.localFallback','graphics.rendering','tabs.hangar','hangar.span','hangar.speed',
 'hangar.switch','studio.paint','studio.hide','studio.edit','studio.airline','studio.factory','studio.limit','studio.invalid','studio.cancel','flight.rate','graphics.layers','layers.aircraft','layers.clouds','layers.terrain','layers.weatherFx','layers.ocean','graphics.title','graphics.frame','graphics.sampling','quality.auto','quality.performance','quality.balanced','quality.high','quality.ultra',
];
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=tag=>execFileSync('git',['show',pin+':src/i18n/messages/'+tag.toLowerCase()+'.ts'],{encoding:'utf8'});
export function values(){
 return Object.fromEntries(tags.map(tag=>{
  const s=new Function(stripTypeScriptTypes(read(tag),{mode:'strip'}).replace(/^export \{[^}]*\} from .+;$/gm,'').replace(/^import [^;]+;$/gm,'').replace(/^export /gm,'')+';return messages;')();
  return [tag,Object.fromEntries(keys.map(key=>{
   const [pane,name]=key.split('.');
   if(typeof s[pane]?.[name]!=='string')throw Error(tag+' '+key);
   return [key,s[pane][name]];
  }))];
 }));
}
const quote=str=>'"'+str.replaceAll('\\','\\\\').replaceAll('"','\\"').replaceAll('\n','\\n').replaceAll('\r','\\r').replaceAll('\t','\\t')+'"';
if(process.argv[1]===fileURLToPath(import.meta.url)){
 console.log('// Generated from the MIT Tailfin project at '+pin+'. Do not edit by hand.');
 console.log('enum FlightHubStrings { static let local:[String:[String:String]] = [');
 for(const [tag,items] of Object.entries(values())){
  console.log('    '+quote(tag)+': [');
  for(const [key,value] of Object.entries(items))console.log('        '+quote(key)+': '+quote(value)+',');
  console.log('    ],');
 }
 console.log('] }');
}
