// Overtakes and crossings of a day run (normal or delayed), from its traffic
// record, with the same detector as the service browser's counts
// (tools/service-traffic.mjs), for the audit table in docs/new-day.md.
// Usage: node tools/new_day_traffic.mjs <run folder> [<run folder> ...]
// Prints per run: overtakes (places, overnight 22:00-05:00), crossings, and those
// on each new line. Read-only.
import {readFile} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createInterface} from 'node:readline';
import {join} from 'node:path';
import {TrafficEncounters,inService,locationAt} from './lib/traffic-encounters.mjs';

const LINES={'Palakkad line':['MNUR','OTP','LDY','MNY','PLL','PGT','KJKD','WRA','ETMD','MDKI','PTJ','CBE'],
  'Nilambur branch':['VDKS','VPZ','KZC','CQA','AAM','PKQ','MLTR','TUV','TDPM','VNB','NIL'],'Guruvayur branch':['AMLR','GUV']};
for(const run of process.argv.slice(2)){
  const audit=JSON.parse(await readFile(join(run,'audit.json')));
  const detector=new TrafficEncounters();
  for await(const line of createInterface({input:createReadStream(join(run,'traffic.jsonl')),crlfDelay:Infinity}))if(line)detector.sample(JSON.parse(line));
  const events=inService(detector.events,audit.services);
  const stations=audit.stations;
  const at=e=>locationAt(e.chainage_m,stations);
  const ot=events.filter(e=>e.kind==='overtake'),cr=events.filter(e=>e.kind==='crossing');
  const night=ot.filter(e=>{const t=e.time%86400;return t>=79200||t<18000;});
  const places=new Set(ot.map(e=>at(e).station||at(e).location));
  console.log(`${run}: overtakes ${ot.length} (${places.size} places, ${night.length} overnight), crossings ${cr.length}`);
  for(const [name,codes] of Object.entries(LINES)){
    const on=e=>{const l=at(e);return codes.includes(l.station)||codes.some(c=>l.location.includes(stations.find(s=>s.code===c)?.name??'#'));};
    console.log(`  ${name}: overtakes ${ot.filter(on).length}, crossings ${cr.filter(on).length}`);
  }
}
