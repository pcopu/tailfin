// Prepare an original named paint selection for the local Hangar, no networking.
import {linkSync,lstatSync,mkdtempSync,realpathSync,rmSync,writeFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {apply} from './apply-local-livery.mjs';
import {readLocal,sha,upstream} from './bake-local-livery.mjs';

export function prepare({pack,airframe,hangar,project=false}){
  const m=JSON.parse(readLocal(join(pack,'paint.json'),16384));
  if(!['sr22t','a350-1000'].includes(m.aircraft))throw Error('Unknown original aircraft.');
  const directory=join(resolve(hangar),m.aircraft);
  if(realpathSync(directory)!==directory||!lstatSync(directory).isDirectory())throw Error('Create the regular local aircraft folder first.');
  const stage=mkdtempSync(join(directory,'.hangar-prepare-'));
  try {
    const baked=join(stage,'asset.glb');
    const result=apply({directory:pack,input:airframe,output:baked,projectWing:project,embedFinish:true});
    const blob=readLocal(baked,32*1024*1024);
    const id=sha(blob);
    const record={schema:1,source:upstream,aircraft:m.aircraft,finish:m.finish,bytes:blob.length,digest:id,
      bound:result.bound,unbound:result.unbound};
    const ref=join(stage,'paint.json');
    writeFileSync(ref,JSON.stringify(record,null,2)+'\n',{flag:'wx',mode:0o600});
    const path=join(directory,id+'.glb'),metadata=join(directory,id+'.json');
    linkSync(baked,path);
    // Manifest last; the picker ignores a half-installed model. Roll back only our hard link.
    try {linkSync(ref,metadata);}catch(error){
      const staged=lstatSync(baked);
      let published;
      try {published=lstatSync(path);}catch {}
      if(published?.dev===staged.dev&&published.ino===staged.ino)rmSync(path);
      throw error;
    }
    return record;
  } finally {rmSync(stage,{recursive:true,force:true});}
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const [pack,airframe,hangar,mode]=process.argv.slice(2);
  if(!hangar||process.argv.length>6||(mode&&mode!=='--project-cirrus'))
    throw Error('Usage: PAINT_DIR AIRFRAME.glb HANGAR_DIR [--project-cirrus]');
  console.log(JSON.stringify(prepare({pack,airframe,hangar,project:mode==='--project-cirrus'})));
}
