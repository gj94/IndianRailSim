import {assertInstalledRelease,RELEASE_POLICY,RELEASE_OBSERVERS} from './lib/network-release.mjs';
import {loadNetworkPopulation,assertSelectedNetworkReport,NETWORK_OBSERVERS} from './lib/network-population.mjs';
import {assertWaitQuality} from './lib/wait-quality.mjs';
import {ceilFiveMinute} from './lib/time-grid.mjs';
import {assertCompleteDay,OBSERVERS as OVERTAKE_OBSERVERS,PACK as OVERTAKE_PACK,ROUND_THE_CLOCK_PACK,MIN_OVERTAKES} from './install_overtake_day.mjs';
import {readFile} from 'node:fs/promises';
import {assertSealed} from './lib/day-seal.mjs';
import {inventory} from './lib/day-pack.mjs';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
const sha=b=>createHash('sha256').update(b).digest('hex');
const variants=[
  // Only the latest day ships (Nov 2026, station crossovers): lively overtake-led
  // day, complete and safe, waits recorded not gated. Older days are retired.
  {id:'round_the_clock',folder:'data/timetables/round_the_clock',count:458,mode:'predictive',pack:ROUND_THE_CLOCK_PACK,lively:true},
  // Candidate days (Job C, 1 Dec 2026): installed locally for checking only, never
  // listed in persistence/operating_days.gd. Checked when asked for by --day=.
  {id:'job_c_stage1',folder:'data/timetables/candidates/job_c_stage1',count:256,mode:'predictive',pack:OVERTAKE_PACK,lively:true,candidate:true},
];
const requested=process.argv.find(a=>a.startsWith('--day='))?.slice(6);
if(requested)assert.ok(variants.some(v=>v.id===requested),'Unknown alternate operating day');
for(const variant of variants.filter(v=>v.id!=='network'&&(requested?v.id===requested:!v.candidate))){
const {folder,mode,pack}=variant;
let count=variant.count;
const network=variant.id==='network_v2',lively=!!variant.lively,boundary=network||lively;
const population=network?await loadNetworkPopulation():null;
if(network)count=population.count;
const bytes=await readFile(folder+'/starts/catalogue.json');
const timeBytes=await readFile(folder+'/times/catalogue.json');
const starts=JSON.parse(bytes),times=JSON.parse(timeBytes);
const traffic=JSON.parse(await readFile(folder+'/starts/traffic.json'));
const released=network&&starts.release_policy===RELEASE_POLICY;
assert.ok(starts.complete&&times.complete&&traffic.complete&&traffic.audit.ok);
if(!released)assert.ok(starts.audit.ok&&times.audit.ok);
else assert.equal(times.release_policy,RELEASE_POLICY);
assert.equal(starts.services.length,count);assert.equal(starts.audit.finished,count);
assert.deepEqual(starts.audit.events,[]);const fullAudit=JSON.parse(await readFile(folder+'/audit.json','utf8'));if(released)await assertInstalledRelease(folder,fullAudit,population);else if(lively){const bytes=await readFile(pack);assertCompleteDay(fullAudit,JSON.parse(bytes),sha(bytes),0);const disturbed=await readFile(folder+'/disturbed-audit.json','utf8').catch(()=>null);if(disturbed!==null)assertCompleteDay(JSON.parse(disturbed),JSON.parse(bytes),sha(bytes),600);}else assertWaitQuality(fullAudit);if(network)assertSelectedNetworkReport(fullAudit,population);assert.deepEqual(starts.audit,fullAudit.audit);
assert.equal(starts.dispatcher??'classic',mode);assert.equal(times.dispatcher??'classic',mode);
assert.equal(starts.audit.dispatcher??'classic',mode);assert.equal(traffic.dispatcher??'classic',mode);
assert.equal(starts.audit.operating_day,boundary?'network':(count===100?'standard':'intensive'));assert.equal(starts.audit.delay,0);
assert.equal(traffic.start_sha256,sha(bytes));assert.equal(traffic.timeline_sha256,sha(timeBytes));
assert.equal(times.departure_catalogue_sha256,sha(bytes));
assert.deepEqual(times.sources,starts.sources);
assert.equal(times.layout_signature,starts.layout_signature);
assert.equal(times.audit.round_trips,times.states.length);
assert.deepEqual(times.audit.events,[]);
// The day's seal (docs/day-seal.md): railway data exactly as made; the simulation
// and native sources as made or as last resealed by replay (tools/reseal-day.mjs).
try{await assertSealed(folder,pack);}catch(error){assert.fail(variant.id+': '+error.message);}
const observers=lively?OVERTAKE_OBSERVERS:['tools/prepare_timetable_variant.gd','tools/wait_quality.gd','tools/lib/wait-quality.mjs','tools/record_service_traffic.gd','tools/lib/traffic-encounters.mjs','tools/finalize_timetable_variant.mjs',...(network?NETWORK_OBSERVERS:[]),...(released?RELEASE_OBSERVERS:[])];
assert.deepEqual(Object.keys(traffic.observer_sources).sort(),observers.sort());
for(const [path,digest]of Object.entries(traffic.observer_sources)){
  assert.equal(sha((await readFile(path,'utf8')).replaceAll('\r\n','\n')),digest,'Stale alternate preview: '+path);
}
let previous=-1;
// The network day starts at midnight, before its first 00:05 departure.
// Its empty initial railway is a real checkpoint, not a missing service.
assert.equal(times.states[0].clock,boundary?0:ceilFiveMinute(Math.min(...starts.services.map(s=>s.start_clock))));
assert.equal(times.states.at(-1).clock,ceilFiveMinute(starts.audit.clock));
assert.equal(traffic.audit.sample_seconds,2);
assert.equal(traffic.audit.samples,(times.states.at(-1).clock-times.states[0].clock)/2+1);
for(const row of times.states){
  assert.equal(row.clock%300,0);if(previous>=0)assert.equal(row.clock-previous,300);previous=row.clock;
}
const ids=starts.services.map(s=>s.id);
assert.equal(new Set(ids).size,count);
if(network)assert.deepEqual([...ids].sort(),population.ids);
for(const row of starts.services){
  assert.equal(row.calls.length,row.stops);
  // JSON decimals can differ by a few ulps after subtracting clock times.
  assert.ok(Math.abs(row.calls.at(-1).arrival-row.departure-row.duration)<1e-6,'Scheduled duration differs for '+row.id);
  assert.ok(Math.abs(row.average_kmh-row.distance_m/row.duration*3.6)<1e-8);
}
assert.deepEqual([...traffic.services].sort(),[...ids].sort());
assert.deepEqual(traffic.audit.safety_events,[]);
const overtakers=new Set();let clock=-1;
for(const e of traffic.events){
  assert.ok(e.time>=clock&&e.time<=previous);clock=e.time;
  assert.ok(ids.includes(e.a)&&ids.includes(e.b)&&e.a!==e.b&&e.location);
  if(e.kind==='overtake'){
    assert.ok([e.a,e.b].includes(e.overtaker)&&e.cleared>=e.time);
    if([e.a,e.b].includes('K1')&&e.overtaker!=='K1')overtakers.add(e.overtaker);
    if(count===140)assert.ok(!([e.a,e.b].includes('B042')&&[e.a,e.b].includes('B002')&&e.overtaker==='B042'));
  }else assert.equal(e.kind,'crossing');
}
if(count===140)assert.ok(overtakers.size>=10);
if(lively)assert.ok(traffic.events.filter(e=>e.kind==='overtake').length>=MIN_OVERTAKES);
if(network){
  const passes=traffic.events.filter(e=>e.kind==='overtake');
  assert.ok(passes.length>=2&&new Set(passes.map(e=>e.station||e.location)).size>=2);
  for(const service of Object.values(fullAudit.services))assert.equal(service.terminal_kind,service.booked_stops.at(-1).boundary==='exit'?'boundary_exit':'depot');
}
assert.deepEqual([...overtakers].sort(),[...traffic.audit.distinct_k1_overtakers].sort());
assert.equal(traffic.audit.crossing_count,traffic.events.filter(e=>e.kind==='crossing').length);
assert.equal(traffic.audit.overtake_count,traffic.events.filter(e=>e.kind==='overtake').length);
for(const [sub,rows]of [['starts',starts.services],['times',times.states]]){
  for(const row of rows){
    assert.equal(row.file,row.id+'.bin');
    assert.equal(sha(await readFile(`${folder}/${sub}/${row.file}`)),row.sha256);
  }
}
// Files an earlier day left behind are never read, but every export packs them.
const {unlisted}=await inventory(folder,starts,times);
if(unlisted.length)console.log(`Note: ${unlisted.length} state files in ${folder} (${(unlisted.reduce((n,f)=>n+f.bytes,0)/1e6).toFixed(0)} MB) are in no catalogue and would be exported; node tools/pack-day.mjs removes them.`);
if(!starts.packed)console.log(`Note: ${folder} is not packed; node tools/pack-day.mjs makes it several times smaller (docs/small-day.md).`);
console.log(`${variant.id} (${mode}) verified: ${ids.length} services, ${times.states.length} time states, ${overtakers.size} distinct K1 overtakers.`);

}
