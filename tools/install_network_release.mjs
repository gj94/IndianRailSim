// Optional Network V2 installation under the user's explicit 29 October wait exception.
import {assertReleaseReport,RELEASE_POLICY,RELEASE_OBSERVERS} from './lib/network-release.mjs';
// Dedicated selected-Network finalizer preserves the original legacy observer bytes.
import {loadNetworkPopulation,assertSelectedNetworkReport,NETWORK_OBSERVERS} from './lib/network-population.mjs';
import {assertWaitQuality} from './lib/wait-quality.mjs';
// Validate one complete serial rehearsal and derive reciprocal traffic previews.
// Publication into data/ happens only after every quality gate succeeds.
import {readFile, writeFile, mkdir, copyFile, readdir} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createInterface} from 'node:readline';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {join} from 'node:path';
import {TrafficEncounters, locationAt} from './lib/traffic-encounters.mjs';
const folder=process.argv[2]??'.local/intensive-v2';
const standard=process.argv.includes('--standard');
const predictive=process.argv.includes('--predictive');
const network=process.argv.includes('--network');
assert.ok(!(standard&&network),'Choose one operating day');
const mode=predictive?'predictive':'classic';
const legacyStandard=standard&&!predictive;
const destination=process.argv[3]?.startsWith('--')?undefined:process.argv[3];
assert.ok(network&&predictive&&!standard,'Selected Network installation is V2 only');
const population=await loadNetworkPopulation();
const expected=population.count;
const sha=b=>createHash('sha256').update(b).digest('hex');
const audit=JSON.parse(await readFile(folder+'/audit.json','utf8'));
assertSelectedNetworkReport(audit,population);
const normalProof=assertReleaseReport(audit,population,0);
const delayedFolder=process.argv.find(a=>a.startsWith('--delayed='))?.slice(10);
assert.ok(delayedFolder,'The independently completed delayed outcome is required');
const delayedBytes=await readFile(delayedFolder+'/audit.json');
const delayed=JSON.parse(delayedBytes);
const delayedProof=assertReleaseReport(delayed,population,600);
assert.deepEqual(delayed.sources,audit.sources);
assert.equal(audit.audit.operating_day,network?'network':(standard?'standard':'intensive'));
assert.equal(audit.audit.dispatcher??'classic',mode,'Wrong dispatcher rehearsal');
assert.equal(audit.audit.events.length,0);
assert.equal(Object.keys(audit.services).length,expected);
for(const [id,service] of Object.entries(audit.services)){
  assert.equal(service.stabled,true,`${id} has not cleared its working`);
  assert.equal(service.actual_arrivals.length,service.booked_stops.length);
  assert.equal(service.actual_departures.length,service.booked_stops.length);
  assert.ok(service.actual_arrivals.slice(1).every(t=>Number.isFinite(t)&&t>=0),`${id} missed a call`);
  assert.ok(service.actual_departures.slice(0,-1).every(t=>Number.isFinite(t)&&t>=0),`${id} has an uncompleted call`);
}
const detector=new TrafficEncounters();let samples=0,first;
for await(const line of createInterface({input:createReadStream(folder+'/traffic.jsonl'),crlfDelay:Infinity})){
  if(!line)continue;
  const frame=JSON.parse(line);first??=frame[0];detector.sample(frame);samples++;
}
const events=detector.events.sort((a,b)=>a.time-b.time||a.a.localeCompare(b.a)||a.b.localeCompare(b.b))
  .map(e=>({...e,...locationAt(e.chainage_m,audit.stations)}));
const overtakers=[...new Set(events.filter(e=>e.kind==='overtake'&&[e.a,e.b].includes('K1')&&e.overtaker!=='K1').map(e=>e.overtaker))];
const k1_overtake_stations={};
for(const e of events.filter(e=>e.kind==='overtake'&&[e.a,e.b].includes('K1')&&e.overtaker!=='K1')) {
  const place=e.station||e.location;
  (k1_overtake_stations[place]??=[]).push({train:e.overtaker,time:e.time});
}
const reverse=events.filter(e=>e.kind==='overtake'&&[e.a,e.b].includes('B042')&&[e.a,e.b].includes('B002')&&e.overtaker==='B042');
console.log(JSON.stringify({clock:detector.clock,services:audit.audit.finished,overtakers,
  crossings:events.filter(e=>e.kind==='crossing').length,overtakes:events.filter(e=>e.kind==='overtake').length,
  dispatcher:mode,k1_overtake_stations,b042_reverse_overtakes:reverse,max_wait:audit.audit.maximum_wait},null,2));
if(!standard&&!network){
  assert.ok(overtakers.length>=10,'K1 requires at least ten DISTINCT overtaking trains');
  assert.equal(reverse.length,0,'B042 must not be sent back ahead of B002 in this baseline');
}
if(network){
  const passes=events.filter(e=>e.kind==='overtake');
  assert.ok(passes.length>=2,'Network day must demonstrate multiple actual overtakes');
  assert.ok(new Set(passes.map(e=>e.station||e.location)).size>=2,'Network overtakes must occur at more than one location');
  for(const service of Object.values(audit.services))assert.equal(service.terminal_kind,service.booked_stops.at(-1).boundary==='exit'?'boundary_exit':'depot');
}
assert.ok(destination,'Explicit installation directory required');
assert.equal(audit.audit.delay,0,'Never publish a delayed audit as the baseline');
let startBytes=await readFile(folder+'/starts/catalogue.json');
let timeBytes=await readFile(folder+'/times/catalogue.json');
const starts=JSON.parse(startBytes),times=JSON.parse(timeBytes);
assert.deepEqual(times.audit.events,[]);
assert.equal(times.audit.states,times.states.length);
assert.equal(starts.audit.ok,audit.audit.ok);
assert.equal(times.audit.ok,audit.audit.ok);
assert.equal(starts.dispatcher??'classic',mode);assert.equal(times.dispatcher??'classic',mode);
assert.deepEqual(times.sources,starts.sources);assert.equal(times.layout_signature,starts.layout_signature);
assert.equal(times.audit.round_trips,times.states.length);
assert.deepEqual(starts.audit,audit.audit);
assert.equal(starts.services.length,expected);
assert.deepEqual(starts.services.map(s=>s.id).sort(),population.ids);
assert.deepEqual(audit.sources,starts.sources);
assert.equal(times.departure_catalogue_sha256,sha(startBytes));
assert.equal(times.states[0].clock,Math.round(first));
assert.equal(times.states.at(-1).clock,Math.round(detector.clock));
assert.equal(samples,Math.round((detector.clock-first)/2)+1);
const inputs=[];
async function collectInputs(folder){
  for(const entry of await readdir(folder,{withFileTypes:true})){
    const path=folder+'/'+entry.name;
    if(entry.isDirectory())await collectInputs(path);
    else if(/\.(gd|json|bin|csv)$/.test(path))inputs.push(path);
  }
}
await collectInputs('sim');await collectInputs('data/routes/kerala_coast');inputs.push('art/timetables/kerala-coast-network-v2.json');
assert.deepEqual(Object.keys(starts.sources).sort(),inputs.sort(),'Incomplete railway fingerprint inventory');
for(const [path,digest]of Object.entries(starts.sources)){
  const bytes=await readFile(path);
  assert.equal(sha(path.endsWith('.bin')?bytes:bytes.toString('utf8').replaceAll('\r\n','\n')),digest,'Changed railway input '+path);
}
for(const [sub,rows]of [['starts',starts.services],['times',times.states]]){
  const seen=new Set();
  for(const row of rows){
    assert.equal(row.file,row.id+'.bin');assert.ok(!seen.has(row.id));seen.add(row.id);
    assert.equal(sha(await readFile(join(folder,sub,row.file))),row.sha256);
  }
}
const observer_sources={};
for(const path of ['tools/prepare_timetable_variant.gd','tools/wait_quality.gd','tools/lib/wait-quality.mjs','tools/record_service_traffic.gd','tools/lib/traffic-encounters.mjs','tools/finalize_timetable_variant.mjs',...NETWORK_OBSERVERS,...RELEASE_OBSERVERS]){
  observer_sources[path]=sha((await readFile(path,'utf8')).replaceAll('\r\n','\n'));
}
// Keep the original quality flags false; readiness is separately authorized.
const certificate={policy:RELEASE_POLICY,wait_targets_waived:true,
  authorized_on:'2026-10-29',disclosure:'Long waits can occur. This optional timetable exceeds the usual wait targets.',
  pack_sha256:population.pack_sha256,baseline_audit_sha256:sha(await readFile(folder+'/audit.json')),
  delayed_audit_sha256:sha(delayedBytes),normal:normalProof,delayed:delayedProof};
// Bind the previously preserved full-day completion/overtaking proof to each audit.
for(const [kind,bytes] of [['baseline',await readFile(folder+'/audit.json')],['delayed',delayedBytes]]){
  // --proof-dir=<dir> holds <kind>/all-network-final-analysis.json from tools/analyze_network_day.mjs.
  const proofDir=process.argv.find(a=>a.startsWith('--proof-dir='))?.slice(12);
  const proofPath=proofDir?`${proofDir}/${kind}/all-network-final-analysis.json`
    :'art/performance/realism-2026-10-26/network-candidate-fifty-one/failed-predictive-'+kind+'/all-network-final-analysis.json';
  const proof=JSON.parse(await readFile(proofPath));
  assert.equal(proof.audit_sha256,sha(bytes));assert.equal(proof.all_calls_departures_and_terminal_flags_verified,true);
  assert.equal(proof.finished,expected);assert.equal(proof.safety_events,0);
  assert.ok(proof.all_network_overtakes.length>=2&&Object.keys(proof.all_network_overtake_locations).length>=2);
  (certificate.overtakes??={})[kind]=proof.all_network_overtakes.length;
  (certificate.overtake_locations??={})[kind]=Object.keys(proof.all_network_overtake_locations).length;
}
starts.complete=true;times.complete=true;
starts.release_policy=RELEASE_POLICY;times.release_policy=RELEASE_POLICY;
startBytes=Buffer.from(JSON.stringify(starts,null,2)+'\n');
times.departure_catalogue_sha256=sha(startBytes);
timeBytes=Buffer.from(JSON.stringify(times,null,2)+'\n');
const traffic={version:1,complete:true,dispatcher:mode,preparation:'serial-operating-day',engine:starts.engine,start_sha256:sha(startBytes),timeline_sha256:sha(timeBytes),
  observer_sources,services:starts.services.map(s=>s.id),events,
  audit:{ok:true,sample_seconds:2,samples,safety_events:[],distinct_k1_overtakers:overtakers,k1_overtake_stations,
    partitions:[{first,last:detector.clock,steps:samples-1,boundary_error_m:0}],
    crossing_count:events.filter(e=>e.kind==='crossing').length,overtake_count:events.filter(e=>e.kind==='overtake').length}};
await mkdir(destination,{recursive:true});
await writeFile(destination+'/release.json',JSON.stringify(certificate,null,2)+'\n');
await writeFile(destination+'/disturbed-audit.json',delayedBytes);
for(const sub of ['starts','times']){
  const target=join(destination,legacyStandard?(sub==='starts'?'service_starts':'railway_times'):sub);
  await mkdir(target,{recursive:true});
  // Copy only the validated inventory, never leftovers from an earlier attempt.
  const rows=sub==='starts'?starts.services:times.states;
  const files=['catalogue.json',...rows.map(r=>r.file),...(sub==='starts'?['traffic.json']:[])];
  for(const file of files){
    if(file==='catalogue.json')await writeFile(join(target,file),sub==='starts'?startBytes:timeBytes);
    else if(file==='traffic.json')await writeFile(join(target,file),JSON.stringify(traffic,null,2)+'\n');
    else await copyFile(join(folder,sub,file),join(target,file));
  }
}
await copyFile(folder+'/audit.json',join(destination,legacyStandard?'service_starts/audit.json':'audit.json'));
console.log('Prepared variant copied to '+destination);
