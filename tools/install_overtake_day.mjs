// Install the Coastal Overtakes day (predictive V2 only) from one completed
// normal run (with --snapshots) and one completed K1 +10 min run.
// Usage: node tools/install_overtake_day.mjs [--pack=<pack json>] <normal run> <delayed run> <destination>
//        node tools/install_overtake_day.mjs [--pack=<pack json>] --no-delayed <normal run> <destination>
// The delayed run (K1 held ten minutes) is evidence that the day survives a disturbance; nothing in the
// game reads it. --no-delayed installs without one (the user, 5 Dec 2026: the other PC's delayed trial
// of the same pack stands for it) and removes a disturbed-audit.json left by an earlier day.
// (--pack defaults to the Coastal Overtakes pack; Kerala Round the Clock: art/timetables/kerala-round-the-clock.json)
// Acceptance (26 Nov 2026, lively policy): every service completes with zero
// safety events in both runs, every Vande Bharat runs boundary to boundary,
// and the normal day shows plenty of real overtakes. Long waits are allowed
// and recorded, not gated.
import {readFile,writeFile,mkdir,copyFile,readdir,rm} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createInterface} from 'node:readline';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import assert from 'node:assert/strict';
import {TrafficEncounters,locationAt,inService} from './lib/traffic-encounters.mjs';
export const PACK='art/timetables/kerala-coast-overtakes-v2.json';
// The shipped day since 3 Dec 2026 (data/timetables/round_the_clock).
export const ROUND_THE_CLOCK_PACK='art/timetables/kerala-round-the-clock.json';
export const MIN_OVERTAKES=80, MIN_LOCATIONS=12;
export const OBSERVERS=['tools/prepare_timetable_variant.gd','tools/wait_quality.gd','tools/lib/wait-quality.mjs','tools/record_service_traffic.gd','tools/lib/traffic-encounters.mjs','tools/install_overtake_day.mjs'];
const sha=b=>createHash('sha256').update(b).digest('hex');

export function assertCompleteDay(report,pack,packSha,delay){
  const a=report.audit;
  assert.equal(a.operating_day,'network');assert.equal(a.dispatcher,'predictive');
  assert.equal(a.wait_policy,'lively');assert.equal(a.ok,true,'Run did not complete safely');
  assert.equal(a.pack_sha256,packSha,'Run used a different pack');
  assert.equal(a.delay,delay);assert.deepEqual(a.events,[]);
  // K1 held at its booked departure (06:50 = 24600 s until R118, 07:07 = 25620 since the halts
  // pass), read from the pack: its rake stands at the platform whatever else has moved. The earlier
  // 07:30 (27000) caught K1 running on later code, and held nothing.
  if(delay){
    const k1=pack.services.find(s=>s.id==='K1');const [h,m]=k1.departure.split(':').map(Number);
    assert.equal(a.delay_service,'K1');assert.equal(a.delay_at,h*3600+m*60,'K1 not held at its booked departure');
  }
  const ids=pack.services.map(s=>s.id).sort();
  assert.equal(a.total,ids.length);assert.equal(a.finished,ids.length);
  assert.deepEqual(Object.keys(report.services).sort(),ids);
  for(const [id,s] of Object.entries(report.services)){
    assert.equal(s.stabled,true,id+' not cleared');
    const n=s.booked_stops.length;
    assert.equal(s.actual_arrivals.length,n);assert.equal(s.actual_departures.length,n);
    for(let i=0;i<n-1;i++){
      assert.ok(Number.isFinite(s.actual_departures[i])&&s.actual_departures[i]>=0,id+' missing departure');
      assert.ok(Number.isFinite(s.actual_arrivals[i+1])&&s.actual_arrivals[i+1]>=s.actual_departures[i],id+' missing arrival');
      if(i>0)assert.ok(s.actual_departures[i]>=s.actual_arrivals[i],id+' reversed dwell');
    }
    assert.equal(s.terminal_kind,s.booked_stops.at(-1).boundary==='exit'?'boundary_exit':'depot',id+' unfinished terminal');
  }
  const vb=pack.services.filter(s=>s.journey.category==='vb');
  assert.ok(vb.length>=8,'Expected eight Vande Bharat workings');
  // Since R73 a Vande Bharat named for Kozhikode, Shoranur or Thrissur starts or ends
  // there, and since the new day (5 Dec 2026) the Ernakulam-Bengaluru pair at Ernakulam
  // Junction; every other end of a Vande Bharat working is beyond the railway.
  const inside=['Kozhikode','Shoranur Junction','Thrissur','Ernakulam Junction'];
  for(const s of vb){
    const enters=s.stops[0].boundary==='entry',leaves=s.stops.at(-1).boundary==='exit';
    assert.ok(enters||inside.includes(s.stops[0].name),s.id+' must enter from beyond the railway or start at a northern terminal');
    assert.ok(leaves||inside.includes(s.stops.at(-1).name),s.id+' must leave beyond the railway or end at a northern terminal');
    assert.ok(enters||leaves,s.id+' must cross at least one edge of the railway');
    // 16 cars, but for the Ernakulam-Bengaluru pair, which runs with 8 as the real one does.
    assert.ok(s.stock==='vb16'||(s.stock==='vb8'&&[s.stops[0].name,s.stops.at(-1).name].includes('Ernakulam Junction')),s.id+' must be a 16-car Vande Bharat (8 cars to and from Ernakulam Junction)');
  }
  return {services:ids.length,maximum_wait:a.maximum_wait};
}

async function traffic(folder,stations,services){
  const detector=new TrafficEncounters();let samples=0,first;
  for await(const line of createInterface({input:createReadStream(folder+'/traffic.jsonl'),crlfDelay:Infinity})){
    if(!line)continue;const frame=JSON.parse(line);first??=frame[0];detector.sample(frame);samples++;
  }
  const events=inService(detector.events,services).sort((a,b)=>a.time-b.time||a.a.localeCompare(b.a)||a.b.localeCompare(b.b))
    .map(e=>({...e,...locationAt(e.chainage_m,stations)}));
  return {detector,samples,first,events};
}

if(process.argv[1]?.endsWith('install_overtake_day.mjs')){
  const packPath=process.argv.find(a=>a.startsWith('--pack='))?.slice(7)??PACK;
  const noDelayed=process.argv.includes('--no-delayed');
  const given=process.argv.slice(2).filter(a=>!a.startsWith('--'));
  const [folder,delayedFolder,destination]=noDelayed?[given[0],null,given[1]]:given;
  assert.ok(folder&&(noDelayed||delayedFolder)&&destination,'Usage: install_overtake_day.mjs <normal run> <delayed run> <destination> | --no-delayed <normal run> <destination>');
  // A run made with --defer-verify has not yet proved that its saved states restore.
  assert.ok(!await readFile(folder+'/verify-pending.json').then(()=>true,()=>false),'Saved states are unverified: run node tools/verify-checkpoints.mjs '+folder);
  const packBytes=await readFile(packPath),pack=JSON.parse(packBytes),packSha=sha(packBytes);
  assert.equal(pack.dispatcher,'predictive');
  const auditBytes=await readFile(folder+'/audit.json'),audit=JSON.parse(auditBytes);
  const delayedBytes=noDelayed?null:await readFile(delayedFolder+'/audit.json'),delayed=noDelayed?null:JSON.parse(delayedBytes);
  const normal=assertCompleteDay(audit,pack,packSha,0),disturbed=noDelayed?null:assertCompleteDay(delayed,pack,packSha,600);
  if(!noDelayed)assert.deepEqual(delayed.sources,audit.sources);
  const {detector,samples,first,events}=await traffic(folder,audit.stations,audit.services);
  const passes=events.filter(e=>e.kind==='overtake');
  const places=new Set(passes.map(e=>e.station||e.location));
  assert.ok(passes.length>=MIN_OVERTAKES,`Only ${passes.length} overtakes`);
  assert.ok(places.size>=MIN_LOCATIONS,`Overtakes at only ${places.size} places`);
  let startBytes=await readFile(folder+'/starts/catalogue.json'),timeBytes=await readFile(folder+'/times/catalogue.json');
  const starts=JSON.parse(startBytes),times=JSON.parse(timeBytes);
  assert.deepEqual(starts.audit,audit.audit);assert.deepEqual(times.audit.events,[]);
  assert.equal(starts.dispatcher,'predictive');assert.equal(times.dispatcher,'predictive');
  assert.deepEqual(times.sources,starts.sources);assert.deepEqual(audit.sources,starts.sources);
  assert.equal(times.layout_signature,starts.layout_signature);
  assert.equal(times.audit.states,times.states.length);assert.equal(times.audit.round_trips,times.states.length);
  assert.equal(starts.services.length,pack.services.length);
  assert.equal(times.departure_catalogue_sha256,sha(startBytes));
  assert.equal(times.states[0].clock,Math.round(first));assert.equal(times.states.at(-1).clock,Math.round(detector.clock));
  assert.equal(samples,Math.round((detector.clock-first)/2)+1);
  // The prepared states must come from the current railway and this pack.
  const inputs=[];
  async function walk(dir){for(const e of await readdir(dir,{withFileTypes:true})){const p=dir+'/'+e.name;if(e.isDirectory())await walk(p);else if(/\.(gd|json|bin|csv)$/.test(p))inputs.push(p);}}
  await walk('sim');await walk('data/routes/kerala_coast');inputs.push(packPath);
  assert.deepEqual(Object.keys(starts.sources).sort(),inputs.sort(),'Incomplete railway fingerprint inventory');
  for(const [path,digest] of Object.entries(starts.sources)){
    const bytes=await readFile(path);
    assert.equal(sha(path.endsWith('.bin')?bytes:bytes.toString('utf8').replaceAll('\r\n','\n')),digest,'Changed railway input '+path);
  }
  for(const [sub,rows] of [['starts',starts.services],['times',times.states]]){
    const seen=new Set();
    for(const row of rows){
      assert.equal(row.file,row.id+'.bin');assert.ok(!seen.has(row.id));seen.add(row.id);
      assert.equal(sha(await readFile(join(folder,sub,row.file))),row.sha256);
    }
  }
  const observer_sources={};
  for(const path of OBSERVERS)observer_sources[path]=sha((await readFile(path,'utf8')).replaceAll('\r\n','\n'));
  starts.complete=true;times.complete=true;
  startBytes=Buffer.from(JSON.stringify(starts,null,2)+'\n');
  times.departure_catalogue_sha256=sha(startBytes);
  timeBytes=Buffer.from(JSON.stringify(times,null,2)+'\n');
  const k1=passes.filter(e=>[e.a,e.b].includes('K1')&&e.overtaker!=='K1');
  const k1_overtake_stations={};
  for(const e of k1)(k1_overtake_stations[e.station||e.location]??=[]).push({train:e.overtaker,time:e.time});
  const record={version:1,complete:true,dispatcher:'predictive',preparation:'serial-operating-day',engine:starts.engine,
    start_sha256:sha(startBytes),timeline_sha256:sha(timeBytes),observer_sources,services:starts.services.map(s=>s.id),events,
    audit:{ok:true,sample_seconds:2,samples,safety_events:[],distinct_k1_overtakers:[...new Set(k1.map(e=>e.overtaker))],k1_overtake_stations,
      partitions:[{first,last:detector.clock,steps:samples-1,boundary_error_m:0}],
      crossing_count:events.filter(e=>e.kind==='crossing').length,overtake_count:passes.length}};
  await mkdir(destination,{recursive:true});
  for(const sub of ['starts','times']){
    const target=join(destination,sub);await mkdir(target,{recursive:true});
    const rows=sub==='starts'?starts.services:times.states;
    await writeFile(join(target,'catalogue.json'),sub==='starts'?startBytes:timeBytes);
    if(sub==='starts')await writeFile(join(target,'traffic.json'),JSON.stringify(record,null,2)+'\n');
    for(const row of rows)await copyFile(join(folder,sub,row.file),join(target,row.file));
  }
  await copyFile(folder+'/audit.json',join(destination,'audit.json'));
  if(noDelayed)await rm(join(destination,'disturbed-audit.json'),{force:true});
  else await writeFile(join(destination,'disturbed-audit.json'),delayedBytes);
  console.log(JSON.stringify({installed:destination,services:normal.services,overtakes:passes.length,locations:places.size,
    max_wait_min:Math.round(normal.maximum_wait/60),delayed_max_wait_min:disturbed?Math.round(disturbed.maximum_wait/60):null},null,1));
}
