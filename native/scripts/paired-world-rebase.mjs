import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,readdirSync,realpathSync,mkdirSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url));
const built=resolve(process.argv[2] ?? join(native,'.build','debug'));
const objects=join(built,'TailfinCore.build');
const scratch=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-paired-world-')));
try {
 const exe=join(scratch,'journey'),route=join(scratch,'world');
 mkdirSync(route);
 const inputs=['LocalSurfaceInput.swift','PairedRollingFlight.swift'].map(n=>join(native,'Sources','TailfinMetal',n));
 execFileSync(process.env.SWIFTC || 'swiftc',['-parse-as-library','-I',join(built,'Modules'),
  '-I',join(native,'Sources','CZlib'),'-o',exe,...inputs,join(native,'scripts','paired-world-rebase-fixture.swift'),
  ...readdirSync(objects).filter(n=>n.endsWith('.swift.o')).map(n=>join(objects,n))],{stdio:'inherit'});
 execFileSync(exe,[route],{stdio:'inherit'});
} finally {rmSync(scratch,{recursive:true,force:true});}
