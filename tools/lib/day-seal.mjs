// The prepared day's seal (docs/day-seal.md).
//
// A prepared day (starts/*.bin, times/*.bin, audits) is a recording of what the
// simulation does. Its catalogues list the sources it was MADE with (`sources`:
// every file under sim/ and data/routes/kerala_coast/, plus the timetable pack).
// The day is valid while:
//   - the railway data (data/routes/kerala_coast/ and the pack) is byte for byte
//     what the day was made with (a change there always needs a real re-make), and
//   - the simulation sources (sim/) and the native core's sources are the ones
//     the day was made with, or ones a reseal proved to behave the same: the day's
//     replay-proof.json holds whole-world hashes after replays from saved states
//     across the day, and tools/reseal-day.mjs records a new seal only when the
//     current code reproduces every one of them.
// Without a replay-proof.json the old strict check applies (sources must equal
// the made-with list exactly).
import {readFile,readdir,writeFile,rename} from 'node:fs/promises';
import {createHash} from 'node:crypto';

export const PROOF='replay-proof.json';
export const FORMAT='train-game-day-seal';
export const SIM_ROOTS=['sim'];
export const DATA_ROOTS=['data/routes/kerala_coast'];
export const NATIVE_ROOT='tools/native/railcore';
const sha=b=>createHash('sha256').update(b).digest('hex');

// The per-file digest persistence/prepared_sources.gd makes: raw bytes for .bin,
// text with CRLF folded to LF for everything else.
export function fileDigest(path,bytes){
  return sha(path.endsWith('.bin')?bytes:bytes.toString('utf8').replaceAll('\r\n','\n'));
}

// One digest for a whole {path: sha} listing: SHA-256 of "path sha\n" lines in
// path order (byte order). PreparedSources.listing_digest() makes the same.
export function listingDigest(sources){
  const keys=Object.keys(sources).sort((a,b)=>a<b?-1:a>b?1:0);
  return sha(keys.map(k=>`${k} ${sources[k]}\n`).join(''));
}

async function walk(dir,out,pattern){
  for(const e of await readdir(dir,{withFileTypes:true})){
    const p=dir+'/'+e.name;
    if(e.isDirectory())await walk(p,out,pattern);
    else if(pattern.test(p))out.push(p);
  }
}

async function digests(paths){
  const result={};
  for(const p of paths.sort())result[p]=fileDigest(p,await readFile(p));
  return result;
}

// Every sealed input as it is now: sim/, the route data and the pack (if any).
export async function currentSources(pack){
  const found=[];
  for(const root of [...SIM_ROOTS,...DATA_ROOTS])await walk(root,found,/\.(gd|json|bin|csv)$/);
  if(pack)found.push(pack);
  return digests(found);
}

// The native core's sources (the C++ and its build file). The old seal did not
// cover them; a change there now needs a reseal like a sim/ change.
export async function currentNative(){
  const found=[];
  await walk(NATIVE_ROOT+'/src',found,/\.(cpp|h|hpp|c)$/);
  found.push(NATIVE_ROOT+'/CMakeLists.txt');
  return digests(found);
}

export const isSim=p=>SIM_ROOTS.some(r=>p.startsWith(r+'/'));
const pick=(sources,keep)=>Object.fromEntries(Object.entries(sources).filter(([p])=>keep(p)));
const differing=(a,b)=>[...new Set([...Object.keys(a),...Object.keys(b)])].filter(p=>a[p]!==b[p]).sort();

export async function readProof(folder){
  try{return JSON.parse(await readFile(folder+'/'+PROOF,'utf8'));}
  catch(error){if(error.code==='ENOENT')return null;throw error;}
}

// Pure check, so it can be tested without files.
//   made:   the day's catalogue `sources` (what it was made with)
//   current, native: as currentSources()/currentNative() return them
//   proof:  the parsed replay-proof.json, or null
//   states: the day's times catalogue rows (the proof must be about these states)
// Returns {ok, mode, reason, data, stale}: `data` lists changed railway data
// (always a real re-make), `stale` the simulation/native paths that differ from
// the seal (a reseal, or a re-make if the reseal fails).
export function assessSeal({made,current,native,proof,states}){
  const data=differing(pick(made,p=>!isSim(p)),pick(current,p=>!isSim(p)));
  if(data.length)return {ok:false,mode:proof?'replay':'strict',data,stale:[],
    reason:`Railway data changed since the day was made (a real re-make is needed): ${data.slice(0,8).join(', ')}${data.length>8?` and ${data.length-8} more`:''}`};
  if(!proof){
    const stale=differing(pick(made,isSim),pick(current,isSim));
    return stale.length?{ok:false,mode:'strict',data,stale,reason:`Stale day: ${stale.join(', ')} (no replay proof; record one with node tools/reseal-day.mjs --bootstrap right after a re-make)`}
      :{ok:true,mode:'strict',data,stale,reason:''};
  }
  if(proof.format!==FORMAT||proof.version!==1||!Array.isArray(proof.replays)||!proof.seal)
    return {ok:false,mode:'replay',data,stale:[],reason:'replay-proof.json is not a day seal'};
  const byId=new Map(states.map(r=>[r.id,r.sha256]));
  const foreign=proof.replays.filter(r=>byId.get(r.state)!==r.state_sha256).map(r=>r.state);
  if(foreign.length||!proof.replays.length)return {ok:false,mode:'replay',data,stale:[],
    reason:`replay-proof.json belongs to another day (time states ${foreign.slice(0,4).join(', ')||'none'} differ): record it again with node tools/reseal-day.mjs --bootstrap`};
  const seal=proof.seal;
  const stale=[...differing(seal.sim_sources??{},pick(current,isSim)),...differing(seal.native_sources??{},native??{})];
  if(listingDigest(current)!==seal.sources_digest||(seal.native_digest&&listingDigest(native)!==seal.native_digest)||stale.length)
    return {ok:false,mode:'replay',data,stale,reason:`Stale day: ${stale.join(', ')||'sealed sources'} changed since the last seal (${seal.date}, ${String(seal.head).slice(0,8)}); run node tools/reseal-day.mjs`};
  return {ok:true,mode:'replay',data,stale,reason:''};
}

// The whole check for one day folder; throws with a readable reason.
export async function assertSealed(folder,pack){
  const starts=JSON.parse(await readFile(folder+'/starts/catalogue.json','utf8'));
  const times=JSON.parse(await readFile(folder+'/times/catalogue.json','utf8'));
  const result=assessSeal({made:starts.sources,current:await currentSources(pack),native:await currentNative(),
    proof:await readProof(folder),states:times.states});
  if(!result.ok)throw new Error(result.reason);
  return result;
}

// A file just written is sometimes refused for a moment on this workspace's drive
// (see tools/refresh-prepared-fingerprints.mjs), so writes are retried.
export async function put(path,data){
  for(let attempt=1;;attempt++){
    try{await writeFile(path+'.tmp',data);await rename(path+'.tmp',path);return;}
    catch(error){
      if(attempt>=40||!['UNKNOWN','EPERM','EBUSY','EACCES'].includes(error.code))throw error;
      await new Promise(resolve=>setTimeout(resolve,250));
    }
  }
}
