// The files of a packed prepared day (docs/small-day.md), for tools/pack-day.mjs.
import {readdir,stat,open} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {zstdCompressSync,zstdDecompressSync,constants} from 'node:zlib';
import assert from 'node:assert/strict';

export const MAGIC='TGSTATE1'; // persistence/prepared_state.gd
const HEADER=MAGIC.length+8;
export const sha=b=>createHash('sha256').update(b).digest('hex');

export async function isPacked(path){
  const file=await open(path,'r');
  try{const {buffer,bytesRead}=await file.read(Buffer.alloc(MAGIC.length),0,MAGIC.length,0);return bytesRead===MAGIC.length&&buffer.toString('latin1')===MAGIC;}
  finally{await file.close();}
}

// The same state packed harder: Godot packs at level 3, and a higher level is slower only
// to pack, not to unpack. Returns the smaller of the two forms.
export function repack(bytes,level){
  assert.equal(bytes.subarray(0,MAGIC.length).toString('latin1'),MAGIC,'Not a packed state');
  const size=Number(bytes.readBigInt64LE(MAGIC.length)),raw=zstdDecompressSync(bytes.subarray(HEADER));
  assert.equal(raw.length,size,'Damaged packed state');
  const frame=zstdCompressSync(raw,{pledgedSrcSize:raw.length,params:{[constants.ZSTD_c_compressionLevel]:level,[constants.ZSTD_c_contentSizeFlag]:1}});
  assert.ok(zstdDecompressSync(frame).equals(raw),'Packing changed the state');
  return frame.length<bytes.length-HEADER?Buffer.concat([bytes.subarray(0,HEADER),frame]):bytes;
}

// What a day folder holds against what its catalogues list. `unlisted`: state files no
// catalogue names (left by an earlier, different day: the installer copies over the folder
// and removes nothing), which the game never reads but every export packs.
export async function inventory(folder,starts,times){
  const listed=[],unlisted=[],missing=[];
  for(const [sub,rows]of [['starts',starts.services],['times',times.states]]){
    const names=new Set(rows.map(r=>r.file)),present=new Set();
    assert.equal(names.size,rows.length,`${sub}/catalogue.json lists a file twice`);
    for(const name of (await readdir(`${folder}/${sub}`)).sort()){
      if(!name.endsWith('.bin'))continue; // catalogue.json, traffic.json
      present.add(name);
      const file={path:`${sub}/${name}`,bytes:(await stat(`${folder}/${sub}/${name}`)).size};
      (names.has(name)?listed:unlisted).push(file);
    }
    missing.push(...[...names].filter(n=>!present.has(n)).map(n=>`${sub}/${n}`));
  }
  return {listed,unlisted,missing};
}

// The day's JSON files for its packed states. `digests`: path -> SHA-256 of the packed file.
// Returns {file: text}; only checksums change, and each catalogue gains a `packed` note.
export function packedCatalogues({startsText,timesText,trafficText,serviceTrafficText},digests,note){
  const starts=JSON.parse(startsText),times=JSON.parse(timesText);
  assert.equal(times.departure_catalogue_sha256,sha(startsText),'The time catalogue is not about these starts');
  const fill=(rows,sub)=>{for(const row of rows){row.sha256=digests.get(`${sub}/${row.file}`);assert.ok(row.sha256,`No packed file for ${sub}/${row.file}`);}};
  fill(starts.services,'starts');fill(times.states,'times');
  starts.packed={...note,made_catalogue_sha256:sha(startsText)};
  const newStarts=JSON.stringify(starts,null,2)+'\n';
  times.departure_catalogue_sha256=sha(newStarts);
  times.packed={...note,made_catalogue_sha256:sha(timesText)};
  const newTimes=JSON.stringify(times,null,2)+'\n';
  const rename=(text,name,pairs)=>{
    for(const [before,after]of pairs){assert.equal(text.split(before).length,2,`${name} is not about this day (or names it twice)`);text=text.replace(before,after);}
    return text;
  };
  const out={'starts/catalogue.json':newStarts,'times/catalogue.json':newTimes,
    'starts/traffic.json':rename(trafficText,'starts/traffic.json',[[sha(startsText),sha(newStarts)],[sha(timesText),sha(newTimes)]])};
  if(serviceTrafficText)out['service-traffic.json']=rename(serviceTrafficText,'service-traffic.json',[[sha(startsText),sha(newStarts)]]);
  return out;
}

// The day's replay proof carried to its packed states. `before`, `after`: state -> the
// replay's record (tools/reseal_replay.gd --settled) from the original and the packed
// files. Every original replay must still match the proof, and every packed one must match
// its original in everything but the dropped passenger records, at every minute.
// Returns {proof, problems}.
export function carriedProof(proof,before,after,digests,note){
  const problems=[],same=(a,b)=>JSON.stringify(a)===JSON.stringify(b);
  const replays=proof.replays.map(row=>{
    const a=before.get(row.state),b=after.get(row.state);
    if(!a?.ok||!b?.ok){problems.push(`${row.state}: a replay failed (${a?.error??b?.error??'not run'})`);return row;}
    if(!same(a.hashes,row.hashes))problems.push(`${row.state}: the original no longer replays as sealed`);
    if(a.settled.length!==row.hashes.length||!same(a.settled,b.settled))problems.push(`${row.state}: the packed state runs differently from minute ${a.settled.findIndex((h,i)=>h!==b.settled[i])+1}`);
    return {...row,state_sha256:digests.get(`times/${row.state}.bin`),sha:b.sha,hashes:b.hashes};
  });
  return {problems,proof:{...proof,recorded:{...proof.recorded,packed:note},replays,
    history:[...(proof.history??[]),{date:note.date,head:note.head,sources_digest:proof.seal.sources_digest,native_digest:proof.seal.native_digest,kind:'pack'}]}};
}
