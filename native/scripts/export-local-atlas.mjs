// Emit a local-only catalog from the exact upstream Tailfin source object.
// Output is user-owned workspace data, not a bundled native asset.
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
import {fileURLToPath} from 'node:url';
import {writeFileSync} from 'node:fs';

export const source='522c6550e0181cd64bef41434d4a724f6037a105';
export const locales=['en','zh-CN','zh-TW','ja','ko','fr','de','es','pt-BR','it','nl','pl','ru'];
const own=fileURLToPath(new URL('../..',import.meta.url));
const stripped=code=>stripTypeScriptTypes(code.replace(/^import [^]*?;\s*$/gm,'').replace(/^export \{[^}]*\} from .+;$/gm,''),{mode:'strip'}).replaceAll('export ','');
export function loadUpstream(locale,root=own) {
  if(!locales.includes(locale))throw Error('Unsupported locale: '+locale);
  const read=p=>execFileSync('git',['show',source+':'+p],{cwd:root,encoding:'utf8',maxBuffer:4*1024*1024});
  const files=['src/config/regions.catalog.ts','src/world/world-constants.ts','src/world/geo-math.ts',
    'src/navigation/world-tours.catalog.ts','src/navigation/global-landmarks.catalog.ts',
    'src/navigation/landmark-search.ts','src/navigation/flight-previews.ts','src/navigation/overflight.ts'];
  const runtime=new Function(files.map(p=>stripped(read(p))).join('\n')+
    ';return {GLOBAL_LANDMARKS,CONTINENTS,OCEANS,continentOf,previewRank,countryName,createLandmarkSearch,overflight,atlasConditions};')();
  const id=locale.toLowerCase();
  const places=locale==='en'?{}:new Function(stripped(read('src/i18n/places/'+id+'.ts'))+';return places;')();
  const messages=new Function(stripped(read('src/i18n/messages/'+id+'.ts'))+';return messages;')();
  const localizedRegions=new Intl.DisplayNames(locale,{type:'region',fallback:'none'});
  const region=r=>/^[A-Z]{2}$/.test(r)?localizedRegions.of(r)??r:r;
  const aliases=p=>[region(p.region),messages.filters[p.category],...(p.ocean?[messages.filters[p.ocean]]:[])];
  const search=runtime.createLandmarkSearch(p=>({name:places[p.id]??p.name,aliases:aliases(p)}));
  const filters=[...Object.keys(runtime.CONTINENTS),...runtime.OCEANS,...[...new Set(runtime.GLOBAL_LANDMARKS.map(p=>p.category))].sort()];
  const destinations=runtime.GLOBAL_LANDMARKS.map(p=>{
    const plan=lens=>{
      const launch=runtime.overflight(p,lens),conditions=runtime.atlasConditions(launch);
      return {lat:launch.lat,lon:launch.lon,altM:launch.recommendedAltM,headingDeg:launch.headingDeg,
        weather:conditions.weather,cloudCoverage:conditions.cloudCoverage,sunElevation:conditions.sunElevation,sunAzimuth:conditions.sunAzimuth,
        target:launch.target};
    };
    return {...p,continent:runtime.continentOf(p),label:places[p.id]??p.name,localizedRegion:region(p.region),
      countryEN:runtime.countryName(p.region),countryZH:runtime.countryName(p.region,true),
      localizedAliases:aliases(p),featuredRank:runtime.previewRank(p.id),
      launch:plan(7),direct:plan(undefined)};
  });
  return {runtime,search,catalog:{schema:1,source,locale,filters:filters.map(id=>({id,label:messages.filters[id]??id})),destinations}};
}
if(process.argv[1]===fileURLToPath(import.meta.url)){
  const [locale,output,checkout]=process.argv.slice(2);
  if(!locale || !output)throw Error('Usage: node native/scripts/export-local-atlas.mjs LOCALE NEW_OUTPUT.json [PINNED_CHECKOUT]');
  const {catalog}=loadUpstream(locale,checkout);
  writeFileSync(output,JSON.stringify(catalog),{flag:'wx'});
  console.log(catalog.destinations.length+' local destinations, '+catalog.locale+'. No terrain or imagery included.');
}
