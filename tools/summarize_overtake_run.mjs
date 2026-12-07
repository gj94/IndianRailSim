// Summarise one Coastal Overtakes trial: completion, safety, waits and the
// actual overtakes (from traffic.jsonl) against the booked plan.
// Usage: node tools/summarize_overtake_run.mjs <run folder> [plan json] [--json=<out>]
import {readFile,writeFile} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createInterface} from 'node:readline';
import {TrafficEncounters,locationAt,inService} from './lib/traffic-encounters.mjs';
const [folder,planPath]=process.argv.slice(2).filter(a=>!a.startsWith('--'));
const out=process.argv.find(a=>a.startsWith('--json='))?.slice(7);
const report=JSON.parse(await readFile(folder+'/audit.json','utf8')),audit=report.audit;
const detector=new TrafficEncounters();
for await(const line of createInterface({input:createReadStream(folder+'/traffic.jsonl'),crlfDelay:Infinity})){
  if(line)detector.sample(JSON.parse(line));
}
const events=inService(detector.events,report.services).map(e=>({...e,...locationAt(e.chainage_m,audit.stations??report.stations)}));
const passes=events.filter(e=>e.kind==='overtake').map(e=>({passer:e.overtaker,passed:e.a===e.overtaker?e.b:e.a,place:e.station||e.location,time:e.time}));
const count=(rows,key)=>Object.entries(rows.reduce((m,r)=>(m[r[key]]=(m[r[key]]??0)+1,m),{})).sort((a,b)=>b[1]-a[1]);
const hm=s=>{const m=Math.floor(s/60)%1440;return String(Math.floor(m/60)).padStart(2,'0')+':'+String(m%60).padStart(2,'0');};
const services=Object.entries(report.services);
const vb=services.filter(([id])=>id.startsWith('V')).map(([id,s])=>({id,from:s.booked_stops[0].name,to:s.booked_stops.at(-1).name,done:s.stabled,max_wait_min:Math.round(s.max_wait_seconds/60)}));
let matched=0,plan=null;
if(planPath){
  plan=JSON.parse(await readFile(planPath,'utf8'));
  const key=p=>p.passer+'>'+p.passed;
  const actual=new Set(passes.map(key));
  matched=plan.overtakes.filter(p=>actual.has(key(p))).length;
}
const waits=services.map(([id,s])=>[id,s.max_wait_seconds/60]).sort((a,b)=>b[1]-a[1]);
const summary={ok:audit.ok,finished:audit.finished,total:audit.total,safety_events:audit.events.length,clock:hm(audit.clock),
  max_wait_min:Math.round(audit.maximum_wait/60),longest_waits:waits.slice(0,8).map(([id,m])=>id+':'+Math.round(m)),
  overtakes:passes.length,locations:new Set(passes.map(p=>p.place)).size,
  planned:plan?.overtakes.length??null,planned_seen:plan?matched:null,
  most_passed:count(passes,'passed').slice(0,8),most_passing:count(passes,'passer').slice(0,8),places:count(passes,'place'),vb};
console.log(JSON.stringify(summary,null,1));
if(out)await writeFile(out,JSON.stringify({...summary,passes:passes.map(p=>({...p,time:hm(p.time)}))},null,2)+'\n');
