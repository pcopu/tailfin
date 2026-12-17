/* Compare the actual local Atlas language selector with the pinned original catalogs. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,readFileSync,renameSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {loadUpstream,locales} from './export-local-atlas.mjs';
const work=mkdtempSync(join(tmpdir(),'tailfin-atlas-languages-'));
const variant=join(work,'locales'),base=join(work,'base.json');
const exe=process.env.TAILFIN_METAL_BIN || resolve('native/.build/debug/TailfinMetal');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/guard let flightAtlas=atlas\(for:locale\),let anchor=/);
assert.match(host,/let atlas=launchAtlasCatalogs\?\.catalog\(for:locale\) \?\? base/);
assert.match(host,/private func visiblePlace[\s\S]+?catalog\(for:locale\)\.label\(for:id\) \?\? label/);
assert.match(host,/updateQuickControls\(\);updateNavigationBadge\(\)/);
assert.match(host,/let catalog=atlas\(for:locale\)\s+while panel\.present\(allowImport:catalog != nil\)/);
const call=(lang,query='',group='',dir=variant)=>spawnSync(exe,
  ['--atlas-language-search',base,dir,lang,query,group],{encoding:'utf8',maxBuffer:3*1024*1024});
const success=(...a)=>{const r=call(...a);assert.equal(r.status,0,r.stderr);return JSON.parse(r.stdout)};
let denied=0;
const refuse=(args,diagnostic)=>{const r=call(...args);assert.equal(r.status,2,r.stderr);assert.match(r.stderr,diagnostic);assert.equal(r.stdout,'');denied++};
try {
  mkdirSync(variant);
  const definitions=new Map(locales.map(v=>[v,loadUpstream(v)]));
  for(const [locale,{catalog}] of definitions)writeFileSync(join(variant,locale+'.json'),JSON.stringify(catalog));
  writeFileSync(base,JSON.stringify(definitions.get('en').catalog));
  let translated=0,matched=0;
  for(const locale of locales){
    const {catalog,search}=definitions.get(locale);
    const sample=success(locale);
    assert.equal(sample.locale,locale);assert.deepEqual(sample.filters,catalog.filters);
    const ordered=catalog.destinations.toSorted((a,b)=>a.featuredRank-b.featuredRank);
    assert.deepEqual(sample.results,ordered);
    matched+=sample.results.length;
    for(const r of sample.results)if(r.name!==r.label)translated++;
    const target=catalog.destinations.find(p=>p.name!==p.label)||catalog.destinations[0];
    const query=target.label;
    const words=success(locale,query);
    assert.deepEqual(words.results.map(p=>p.id),search(query,1000).map(p=>p.id));
  }
  const fr=join(variant,'fr.json'),save=join(work,'fr-safe.json'),original=definitions.get('fr').catalog;
  renameSync(fr,save);
  refuse(['en'],/translations for fr .* missing, invalid or do not match/);
  symlinkSync(save,fr);refuse(['en'],/translations for fr .* missing, invalid or do not match/);rmSync(fr);
  for(const mutate of [
    p=>p.locale='en',p=>p.destinations[0].id='not-the-same',p=>p.destinations[0].lat+=.001,
    p=>p.destinations[0].launch.cloudCoverage=.41,p=>p.destinations[0].direct.target.fov+=.25,
    p=>p.destinations[0].featuredRank=1000,p=>p.filters.reverse(),p=>p.destinations.reverse(),
  ]) {
    const change=structuredClone(original);mutate(change);writeFileSync(fr,JSON.stringify(change));
    refuse(['en'],/translations for fr .* missing, invalid or do not match/);
  }
  rmSync(fr);renameSync(save,fr);
  const dirLink=join(work,'link');symlinkSync(variant,dirLink);
  refuse(['en','','',dirLink],/regular local directory/);
  refuse(['no-such-locale'],/Invalid or unsupported local Tailfin Atlas/);
  assert.equal(success('fr').locale,'fr');
  console.log(`${matched} source catalog rows in 13 language changes (${translated} translated place names), 13 exact search orders, ${denied} closed refusals. No generated world/catalog files retained.`);
} finally { rmSync(work,{recursive:true,force:true}); }
