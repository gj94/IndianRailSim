// Read-only completion/overtaking proof for one finished Network V2 day run.
// Usage: node tools/analyze_network_day.mjs <run folder> <output json>
// Generalised from the 29 October candidate51 assessment, which
// install_network_release.mjs binds to each audit by its sha256.
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createInterface} from 'node:readline';
import {createHash} from 'node:crypto';
import {dirname} from 'node:path';
import assert from 'node:assert/strict';
import {TrafficEncounters,locationAt} from './lib/traffic-encounters.mjs';
import {waitQuality} from './lib/wait-quality.mjs';
import {loadNetworkPopulation,assertSelectedNetworkReport} from './lib/network-population.mjs';
const [folder,output]=process.argv.slice(2);
assert.ok(folder&&output,'Usage: analyze_network_day.mjs <run folder> <output json>');
const bytes=await readFile(folder+'/audit.json'),report=JSON.parse(bytes),audit=report.audit;
const population=await loadNetworkPopulation();assertSelectedNetworkReport(report,population);
assert.equal(audit.finished,population.count);assert.equal(audit.total,population.count);
assert.deepEqual(audit.events,[]);
let arrivals=0,departures=0,boundary=0,depot=0;
for(const [id,s] of Object.entries(report.services)){
 assert.equal(s.stabled,true,id);const n=s.booked_stops.length;
 assert.equal(s.actual_arrivals.length,n);assert.equal(s.actual_departures.length,n);
 const terminal=s.booked_stops.at(-1).boundary==='exit'?'boundary_exit':'depot';
 assert.equal(s.terminal_kind,terminal);terminal==='boundary_exit'?boundary++:depot++;
 for(let i=1;i<n;i++){assert.ok(Number.isFinite(s.actual_arrivals[i])&&s.actual_arrivals[i]>=0,id);arrivals++;assert.ok(s.actual_arrivals[i]>=s.actual_departures[i-1],id);}
 for(let i=0;i<n-1;i++){assert.ok(Number.isFinite(s.actual_departures[i])&&s.actual_departures[i]>=0,id);departures++;if(i>0)assert.ok(s.actual_departures[i]>=s.actual_arrivals[i],id);}
}
for(const w of [...report.station_waits,...report.signal_waits])assert.equal(Object.values(w.reasons).reduce((a,b)=>a+b,0),w.seconds);
const all=waitQuality([...report.station_waits,...report.signal_waits]),stations=waitQuality(report.station_waits);
for(const [actual,computed]of [[audit.wait_quality,all],[audit.station_wait_quality,stations]]){
 for(const key of ['ok','minimum_seconds','count','brief_count','bins','maximum'])assert.deepEqual(actual[key],computed[key]);
 actual.cumulative.forEach((row,i)=>{for(const key of ['count','met','under_seconds','required'])assert.equal(row[key],computed.cumulative[i][key]);assert.ok(Math.abs(row.fraction-computed.cumulative[i].fraction)<1e-12);});
}
const detector=new TrafficEncounters(),hash=createHash('sha256');let first,samples=0;
const stream=createReadStream(folder+'/traffic.jsonl');stream.on('data',c=>hash.update(c));
for await(const line of createInterface({input:stream,crlfDelay:Infinity})){if(!line)continue;const frame=JSON.parse(line);first??=frame[0];detector.sample(frame);samples++;}
assert.ok(Math.abs(detector.clock-audit.clock)<.001);assert.equal(samples,Math.round((detector.clock-first)/2)+1);
const overtakes=detector.events.filter(e=>e.kind==='overtake').map(e=>({...e,...locationAt(e.chainage_m,report.stations)}));
const locations={};for(const e of overtakes)(locations[e.station||e.location]??=[]).push(e);
const result={description:'Read-only completion and overtaking assessment of one finished Network V2 day run.',
 audit_sha256:createHash('sha256').update(bytes).digest('hex'),traffic_sha256:hash.digest('hex'),
 finished:audit.finished,total:audit.total,clock:audit.clock,delay:audit.delay,
 all_calls_departures_and_terminal_flags_verified:true,arrivals_checked:arrivals,departures_checked:departures,
 boundary_exits:boundary,depot_completions:depot,safety_events:0,all_wait_quality:all,station_wait_quality:stations,
 maximum_continuous_wait:audit.maximum_wait,traffic_samples:samples,first,final_clock:detector.clock,
 all_network_overtakes:overtakes,all_network_overtake_locations:locations,
 multiple_overtake_locations_gate:overtakes.length>=2&&Object.keys(locations).length>=2};
await mkdir(dirname(output),{recursive:true});
await writeFile(output,JSON.stringify(result,null,2)+'\n');
console.log(JSON.stringify({finished:audit.finished,clock:audit.clock,delay:audit.delay,arrivals,departures,boundary,depot,
 overtakes:overtakes.length,locations:Object.keys(locations).length,max_wait_min:Math.round(audit.maximum_wait/60),samples}));
