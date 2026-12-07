// Per-service facts from a made day's normal run, for the service browser (game/launch.gd):
//  - traffic counts: crossings and overtakes each service takes part in, from the
//    run's traffic record (the same encounters as starts/traffic.json);
//  - its depot start: the depot road its empty rake came out on, and when.
// Writes <day folder>/service-traffic.json, keyed to the day's starts/catalogue.json.
// Usage: node tools/service-traffic.mjs <run folder> <day folder>
//   e.g. node tools/service-traffic.mjs .local/overtakes/rtc data/timetables/round_the_clock
// Run it after the day is installed (the catalogue's hash is in the file).
import {readFile,writeFile} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createInterface} from 'node:readline';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import assert from 'node:assert/strict';
import {TrafficEncounters,inService} from './lib/traffic-encounters.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');

export function counts(events,ids){
  const result={};
  for(const id of ids)result[id]={traffic:0,crossings:0,overtakes:0,overtaken:0};
  for(const e of events)for(const id of [e.a,e.b]){
    const row=result[id];if(!row)continue;
    row.traffic++;
    if(e.kind==='crossing')row.crossings++;
    else if(e.overtaker===id)row.overtakes++;
    else row.overtaken++;
  }
  return result;
}

export async function serviceTraffic(run,day){
  const audit=JSON.parse(await readFile(join(run,'audit.json')));
  const catalogueBytes=await readFile(join(day,'starts','catalogue.json'));
  const catalogue=JSON.parse(catalogueBytes);
  const ids=catalogue.services.map(s=>s.id);
  for(const id of ids)assert.ok(audit.services[id],`${id} is not in the run's audit: a different day?`);
  const detector=new TrafficEncounters();
  for await(const line of createInterface({input:createReadStream(join(run,'traffic.jsonl')),crlfDelay:Infinity})){
    if(line)detector.sample(JSON.parse(line));
  }
  const events=inService(detector.events,audit.services);
  const services=counts(events,ids);
  // The installed preview (starts/traffic.json) lists the same encounters: a run of
  // another day would not match it.
  const preview=await readFile(join(day,'starts','traffic.json')).then(b=>JSON.parse(b),()=>null);
  if(preview){
    const expected=counts(preview.events,ids);
    for(const id of ids)assert.deepEqual(services[id],expected[id],`${id}: the run's encounters differ from the installed traffic preview`);
  }
  let depots=0;
  for(const id of ids){
    const d=audit.services[id].depot_start;
    if(!d)continue;
    // spawned: when the rake came out on its depot road (world seconds).
    services[id].depot={road:d.road,platform:d.platform,spawned:Math.round(d.spawned*10)/10};
    depots++;
  }
  const record={version:1,engine:catalogue.engine,start_sha256:sha(catalogueBytes),services};
  await writeFile(join(day,'service-traffic.json'),JSON.stringify(record,null,1)+'\n');
  const total=k=>Object.values(services).reduce((n,s)=>n+s[k],0);
  return {services:ids.length,depot_starts:depots,crossings:total('crossings')/2,overtakes:total('overtakes'),preview_checked:!!preview};
}

if(process.argv[1]?.endsWith('service-traffic.mjs')){
  const [run,day]=process.argv.slice(2);
  assert.ok(run&&day,'Usage: node tools/service-traffic.mjs <run folder> <day folder>');
  console.log(JSON.stringify(await serviceTraffic(run,day),null,1));
}
