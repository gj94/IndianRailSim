// The packed day's files (tools/lib/day-pack.mjs, docs/small-day.md).
// Run: node --test tests/pack_day.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,mkdir,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {zstdCompressSync,zstdDecompressSync} from 'node:zlib';
import {MAGIC,sha,isPacked,repack,inventory,packedCatalogues,carriedProof} from '../tools/lib/day-pack.mjs';

const packed=raw=>{const h=Buffer.alloc(16);h.write(MAGIC,'latin1');h.writeBigInt64LE(BigInt(raw.length),8);return Buffer.concat([h,zstdCompressSync(raw)]);};

test('packing harder keeps the state and never grows the file',()=>{
  const raw=Buffer.from(Array.from({length:40000},(_,i)=>`seat ${i%97} row ${i*i%1013};`).join(''));
  const before=packed(raw),after=repack(before,19);
  assert.ok(after.length<=before.length);
  assert.deepEqual(after.subarray(0,16),before.subarray(0,16));
  assert.ok(zstdDecompressSync(after.subarray(16)).equals(raw));
  assert.throws(()=>repack(Buffer.from('GCPF, not packed'),19));
  const wrong=Buffer.from(before);wrong.writeBigInt64LE(5n,8);assert.throws(()=>repack(wrong,19),/Damaged/);
});

test('only state files no catalogue lists are named for removal',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'day-'));
  try{
    for(const sub of ['starts','times'])await mkdir(join(dir,sub));
    for(const name of ['starts/K1.bin','starts/OLD.bin','starts/catalogue.json','starts/traffic.json','times/T000000.bin','times/T000300.bin','times/catalogue.json'])await writeFile(join(dir,name),name);
    await writeFile(join(dir,'starts/K1.bin'),packed(Buffer.from('x')));
    const found=await inventory(dir,{services:[{file:'K1.bin'},{file:'L1.bin'}]},{states:[{file:'T000000.bin'}]});
    assert.deepEqual(found.unlisted.map(f=>f.path),['starts/OLD.bin','times/T000300.bin']);
    assert.deepEqual(found.listed.map(f=>f.path),['starts/K1.bin','times/T000000.bin']);
    assert.deepEqual(found.missing,['starts/L1.bin']);
    assert.equal(await isPacked(join(dir,'starts/K1.bin')),true);assert.equal(await isPacked(join(dir,'starts/OLD.bin')),false);
  }finally{await rm(dir,{recursive:true});}
});

const day=()=>{
  const startsText=JSON.stringify({services:[{id:'K1',file:'K1.bin',sha256:'a',departure:26100.25}],sources:{'sim/a.gd':'1'}},null,2)+'\n';
  const timesText=JSON.stringify({states:[{id:'T0',file:'T0.bin',sha256:'b'},{id:'T1',file:'T1.bin',sha256:'c'}],departure_catalogue_sha256:sha(startsText)},null,2)+'\n';
  return {startsText,timesText,trafficText:JSON.stringify({start_sha256:sha(startsText),timeline_sha256:sha(timesText),events:[1.5]}),serviceTrafficText:JSON.stringify({start_sha256:sha(startsText)})};
};
const digests=new Map([['starts/K1.bin','A'],['times/T0.bin','B'],['times/T1.bin','C']]);

test('every checksum follows the packed files and nothing else changes',()=>{
  const texts=day(),out=packedCatalogues(texts,digests,{tool:'t'});
  const starts=JSON.parse(out['starts/catalogue.json']),times=JSON.parse(out['times/catalogue.json']),traffic=JSON.parse(out['starts/traffic.json']);
  assert.deepEqual([starts.services[0].sha256,...times.states.map(s=>s.sha256)],['A','B','C']);
  assert.equal(starts.services[0].departure,26100.25);assert.deepEqual(starts.sources,{'sim/a.gd':'1'});
  assert.equal(starts.packed.made_catalogue_sha256,sha(texts.startsText));
  assert.equal(times.departure_catalogue_sha256,sha(out['starts/catalogue.json']));
  assert.deepEqual(traffic,{start_sha256:sha(out['starts/catalogue.json']),timeline_sha256:sha(out['times/catalogue.json']),events:[1.5]});
  assert.equal(JSON.parse(out['service-traffic.json']).start_sha256,sha(out['starts/catalogue.json']));
  assert.throws(()=>packedCatalogues({...texts,serviceTrafficText:'{"start_sha256":"another day"}'},digests,{}),/not about this day/);
  assert.throws(()=>packedCatalogues(texts,new Map(),{}),/No packed file/);
});

test('the seal is carried only when both replays prove it',()=>{
  const proof={replays:[{state:'T0',state_sha256:'b',sha:'h2',hashes:['h1','h2']}],seal:{sources_digest:'s',native_digest:'n'},recorded:{date:'d'},history:[{kind:'bootstrap'}]};
  const original={ok:true,hashes:['h1','h2'],settled:['r1','r2'],sha:'h2'},small={ok:true,hashes:['p1','p2'],settled:['r1','r2'],sha:'p2'};
  const carry=(a,b)=>carriedProof(proof,new Map([['T0',a]]),new Map([['T0',b]]),digests,{date:'now',head:'x'});
  const good=carry(original,small);
  assert.deepEqual(good.problems,[]);
  assert.deepEqual(good.proof.replays,[{state:'T0',state_sha256:'B',sha:'p2',hashes:['p1','p2']}]);
  assert.deepEqual(good.proof.seal,proof.seal);assert.deepEqual(good.proof.history.map(h=>h.kind),['bootstrap','pack']);
  assert.match(carry({...original,hashes:['h1','other']},small).problems[0],/no longer replays as sealed/);
  assert.match(carry(original,{...small,settled:['r1','other']}).problems[0],/runs differently from minute 2/);
  assert.match(carry(original,{ok:false,error:'exit 1'}).problems[0],/a replay failed/);
  assert.equal(carry({...original,settled:[]},{...small,settled:[]}).problems.length,1);
});
