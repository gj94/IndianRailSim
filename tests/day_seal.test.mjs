// The day seal's check (tools/lib/day-seal.mjs), without files.
// Run: node --test tests/day_seal.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import {assessSeal,listingDigest,FORMAT} from '../tools/lib/day-seal.mjs';

const made={'sim/a.gd':'1','sim/b.gd':'2','data/routes/kerala_coast/x.json':'3','art/timetables/pack.json':'4'};
const native={'tools/native/railcore/src/r.cpp':'5'};
const states=[{id:'T000000',sha256:'s0'},{id:'T001800',sha256:'s1'}];
const sealOf=(current,nat=native)=>({format:FORMAT,version:1,replays:[{state:'T000000',state_sha256:'s0'},{state:'T001800',state_sha256:'s1'}],
  seal:{date:'2026-12-04',head:'abcdef12',sources_digest:listingDigest(current),native_digest:listingDigest(nat),
    sim_sources:Object.fromEntries(Object.entries(current).filter(([p])=>p.startsWith('sim/'))),native_sources:nat}});

test('without a proof the made-with sources must match exactly',()=>{
  assert.equal(assessSeal({made,current:{...made},native,proof:null,states}).ok,true);
  const r=assessSeal({made,current:{...made,'sim/a.gd':'9'},native,proof:null,states});
  assert.equal(r.ok,false);assert.deepEqual(r.stale,['sim/a.gd']);assert.match(r.reason,/Stale day: sim\/a\.gd/);
});

test('a resealed simulation change is accepted, and a later one names its files',()=>{
  const resealed={...made,'sim/a.gd':'9','sim/new.gd':'7'};
  const proof=sealOf(resealed);
  assert.equal(assessSeal({made,current:resealed,native,proof,states}).ok,true);
  const later=assessSeal({made,current:{...resealed,'sim/b.gd':'8'},native,proof,states});
  assert.equal(later.ok,false);assert.deepEqual(later.stale,['sim/b.gd']);assert.match(later.reason,/reseal-day/);
  const removed={...resealed};delete removed['sim/new.gd'];
  assert.deepEqual(assessSeal({made,current:removed,native,proof,states}).stale,['sim/new.gd']);
});

test('a native core change needs a reseal',()=>{
  const proof=sealOf(made);
  const r=assessSeal({made,current:{...made},native:{'tools/native/railcore/src/r.cpp':'6'},proof,states});
  assert.equal(r.ok,false);assert.deepEqual(r.stale,['tools/native/railcore/src/r.cpp']);
});

test('railway data and the pack stay strict, proof or not',()=>{
  for(const changed of [{'data/routes/kerala_coast/x.json':'9'},{'art/timetables/pack.json':'9'},{'data/routes/kerala_coast/new.json':'1'}]){
    const current={...made,...changed};
    for(const proof of [null,sealOf(current)]){
      const r=assessSeal({made,current,native,proof,states});
      assert.equal(r.ok,false);assert.ok(r.data.length);assert.match(r.reason,/real re-make/);
    }
  }
});

test('a proof about other time states is refused',()=>{
  const proof=sealOf(made);
  const r=assessSeal({made,current:{...made},native,proof,states:[{id:'T000000',sha256:'other'},{id:'T001800',sha256:'s1'}]});
  assert.equal(r.ok,false);assert.match(r.reason,/another day/);
});

test('the listing digest ignores key order and sees every byte',()=>{
  assert.equal(listingDigest({b:'2',a:'1'}),listingDigest({a:'1',b:'2'}));
  assert.notEqual(listingDigest({a:'1',b:'2'}),listingDigest({a:'1',b:'3'}));
  assert.notEqual(listingDigest({a:'1'}),listingDigest({a:'1',b:'2'}));
});
