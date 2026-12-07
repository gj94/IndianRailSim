// Re-record railway input fingerprints of the shipped prepared day WITHOUT
// replaying it, for edits that cannot change the prepared services (e.g. a
// new stock type no shipped service uses). Every changed input must be named
// with --allow and justified with --reason; any other change still fails.
// Usage: node tools/refresh-prepared-fingerprints.mjs --allow=sim/a.gd,sim/b.gd [--added=sim/new.gd] --reason="..."
// A new input file must be named with --added as well: it is accepted only by name.
// Since the day seal (4 Dec 2026, docs/day-seal.md): when the day has a
// replay-proof.json, simulation (sim/) changes are not re-recorded here but proven
// by replay with tools/reseal-day.mjs; this tool then handles only railway data and
// observer tools, and a data refresh is followed by a reseal (the replays run again
// on the new data).
// --observers=tools/x.gd re-records the hash of an audit/observer tool that changed
// without changing what it records (the day's traffic.json lists those tools).
import {readFile,writeFile,readdir} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {ROUND_THE_CLOCK_PACK as PACK} from './install_overtake_day.mjs';
import {readProof,isSim} from './lib/day-seal.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
// A file just written is sometimes refused for a moment on this workspace's drive
// (open fails with UNKNOWN or EPERM, then succeeds a second later; seen 1 Dec 2026).
// A refresh that stops half-way leaves the day's catalogues disagreeing, so every
// write is retried.
async function put(path,data){
  for(let attempt=1;;attempt++){
    try{await writeFile(path,data);return;}
    catch(error){
      if(attempt>=40||!['UNKNOWN','EPERM','EBUSY','EACCES'].includes(error.code))throw error;
      await new Promise(resolve=>setTimeout(resolve,250));
    }
  }
}
const folder='data/timetables/round_the_clock';
const arg=name=>process.argv.find(a=>a.startsWith(`--${name}=`))?.slice(name.length+3);
const allow=(arg('allow')??'').split(',').filter(Boolean);
const added=(arg('added')??'').split(',').filter(Boolean);
const observers=(arg('observers')??'').split(',').filter(Boolean);
const reason=arg('reason');
assert.ok((allow.length||added.length||observers.length)&&reason,'Name the changed inputs (--allow, --added, --observers) and why they cannot affect the day (--reason)');
const inputs=[];
async function walk(dir){for(const e of await readdir(dir,{withFileTypes:true})){const p=dir+'/'+e.name;if(e.isDirectory())await walk(p);else if(/\.(gd|json|bin|csv)$/.test(p))inputs.push(p);}}
await walk('sim');await walk('data/routes/kerala_coast');inputs.push(PACK);
const current={};
for(const path of inputs.sort()){const b=await readFile(path);current[path]=sha(path.endsWith('.bin')?b:b.toString('utf8').replaceAll('\r\n','\n'));}
const starts=JSON.parse(await readFile(folder+'/starts/catalogue.json'));
const proof=await readProof(folder);
if(proof){
  const named=[...allow,...added].filter(isSim);
  assert.deepEqual(named,[],'Simulation changes are proven by replay, not refreshed: run node tools/reseal-day.mjs ('+named.join(', ')+')');
  // The seal owns sim/: compare and record only the railway data here.
  for(const p of Object.keys(current))if(isSim(p))delete current[p];
  for(const p of Object.keys(starts.sources))if(isSim(p))current[p]=starts.sources[p];
}
const removed=Object.keys(starts.sources).filter(p=>!(p in current));
assert.deepEqual(removed,[],'Inputs were removed: that needs a replay');
const extra=Object.keys(current).filter(p=>!(p in starts.sources));
assert.deepEqual(extra.sort(),[...added].sort(),'New inputs differ from --added: '+extra.join(', '));
const changed=Object.keys(starts.sources).filter(p=>current[p]!==starts.sources[p]);
assert.deepEqual(changed.sort(),[...allow].sort(),'Changed inputs differ from --allow: '+changed.join(', '));
const sources=Object.fromEntries(Object.keys(current).sort().map(p=>[p,current[p]]));
starts.sources=sources;
if(changed.length||extra.length)(starts.fingerprint_refreshes??=[]).push({date:new Date().toISOString().slice(0,10),paths:changed,added:extra,reason});
const startBytes=Buffer.from(JSON.stringify(starts,null,2)+'\n');
const times=JSON.parse(await readFile(folder+'/times/catalogue.json'));
times.sources=sources;times.departure_catalogue_sha256=sha(startBytes);
const timeBytes=Buffer.from(JSON.stringify(times,null,2)+'\n');
const traffic=JSON.parse(await readFile(folder+'/starts/traffic.json'));
traffic.start_sha256=sha(startBytes);traffic.timeline_sha256=sha(timeBytes);
const staleObservers=[];
for(const [path,digest]of Object.entries(traffic.observer_sources??{})){
  const now=sha((await readFile(path,'utf8')).replaceAll('\r\n','\n'));
  if(now!==digest){staleObservers.push(path);traffic.observer_sources[path]=now;}
}
assert.deepEqual(staleObservers.sort(),[...observers].sort(),'Changed observer tools differ from --observers: '+staleObservers.join(', '));
if(staleObservers.length)(traffic.observer_refreshes??=[]).push({date:new Date().toISOString().slice(0,10),paths:staleObservers,reason});
for(const file of ['audit.json','disturbed-audit.json']){
  // A day installed with --no-delayed has no disturbed audit.
  if(file==='disturbed-audit.json'&&!await readFile(folder+'/'+file).then(()=>true,()=>false))continue;
  const audit=JSON.parse(await readFile(folder+'/'+file));
  audit.sources=sources;
  await put(folder+'/'+file,JSON.stringify(audit,null,2)+'\n');
}
await put(folder+'/starts/catalogue.json',startBytes);
await put(folder+'/times/catalogue.json',timeBytes);
await put(folder+'/starts/traffic.json',JSON.stringify(traffic,null,2)+'\n');
console.log('Refreshed fingerprints for',[...changed,...extra,...staleObservers].join(', '));
if(proof&&(changed.length||extra.length))console.log('The railway data changed: now run node tools/reseal-day.mjs, which replays the day on it before the day is valid again.');
