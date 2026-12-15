// Deterministic synthetic terrain for the first authorized Apple smoke.
import {mkdirSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
const [root,...extra]=process.argv.slice(2);
if(!root||extra.length)throw Error('Usage: node native/scripts/make-apple-smoke-fixture.mjs NEW_DIRECTORY');
mkdirSync(root,{mode:0o700}); // Refuse existing paths rather than touching old fixtures.
mkdirSync(join(root,'world','elevation','0'),{recursive:true});
mkdirSync(join(root,'world','imagery','0'),{recursive:true});
mkdirSync(join(root,'album'));
const surface={latitude:0,longitude:0,spacing:450,baseDEM:0,baseColor:0};
writeFileSync(join(root,'world','surface.json'),JSON.stringify(surface)+'\n',{flag:'wx'});
const dem=Buffer.alloc(256*256*3);
const color=Buffer.alloc(dem.length);
for(let i=0;i<dem.length;i+=3) {
 dem.set([132,0,0],i);  // exact 1024 m Terrarium, not surveyed elevation
 color.set([80,150,30],i);
}
writeFileSync(join(root,'world','elevation','0','0-0.rgb'),dem,{flag:'wx'});
writeFileSync(join(root,'world','imagery','0','0-0.rgb'),color,{flag:'wx'});
console.log('Synthetic local base source written. No real imagery, model, provider, or detail layer.');
