// What a day says about itself, worked out from its pack, so that no count, name or list
// of a day has to be written into the game or the tests by hand (docs/whole-map/game.md).
//
// The installer (tools/install-day.mjs) writes the card as <day>/starts/day.json, which the
// package takes with the other starts/*.json; persistence/operating_days.gd reads the name,
// the description and the count from it, game/performance_benchmark.gd the arrival it rides
// (tools/choose_benchmark_arrival.gd adds that). The words are written beside the pack, in
// <pack>.about.json, with the figures as {services}, {vb_pairs} and so on.
import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
export const CARD='starts/day.json',FORMAT='train-game-day/1',DASH='\u2013';
const NUMBERS=['no','one','two','three','four','five','six','seven','eight','nine','ten','eleven','twelve'];
const word=n=>NUMBERS[n]??String(n);
const capital=s=>s[0].toUpperCase()+s.slice(1);

// A service's title is "Origin–Destination Kind [via Place]".
export function ends(service){
  const [from,rest='']=service.name.split(DASH);
  return {from:from.trim(),rest:rest.trim()};
}
const enters=s=>s.stops[0].boundary==='entry',leaves=s=>s.stops.at(-1).boundary==='exit';

// The Vande Bharats: each a Vande Bharat rake, from a station it is named for or from beyond
// the railway to one it is named for or beyond, and as many each way between two ends.
export function vandeBharatFaults(services){
  const faults=[],vb=services.filter(s=>s.journey.category==='vb'),runs=new Map();
  for(const s of vb){
    const {from,rest}=ends(s),first=s.stops[0].name,last=s.stops.at(-1).name;
    if(!enters(s)&&from!==first)faults.push(`${s.id} starts at ${first}, which it is not named for (${s.name})`);
    if(!leaves(s)&&!(rest===last||rest.startsWith(last+' ')))faults.push(`${s.id} ends at ${last}, which it is not named for (${s.name})`);
    if(!enters(s)&&s.journey.origin!==first||!leaves(s)&&s.journey.destination!==last)faults.push(`${s.id}'s journey (${s.journey.origin} to ${s.journey.destination}) is not the one it runs (${first} to ${last})`);
    if(!/^vb\d+o?$/.test(s.stock))faults.push(`${s.id} is a ${s.stock}, not a Vande Bharat rake`);
    const key=[s.journey.origin,s.journey.destination].sort().join(' / '),way=s.journey.origin<s.journey.destination?1:-1;
    runs.set(key,(runs.get(key)??0)+way);
  }
  for(const [key,balance] of runs)if(balance)faults.push(`Vande Bharats between ${key} do not run as many each way`);
  return faults;
}

export function facts(pack){
  const services=pack.services,of=c=>services.filter(s=>s.journey.category===c);
  const vb=of('vb'),routes=new Set(vb.map(s=>[s.journey.origin,s.journey.destination].sort().join(' / ')));
  const inside=new Set(vb.flatMap(s=>[...(enters(s)?[]:[s.stops[0].name]),...(leaves(s)?[]:[s.stops.at(-1).name])]));
  return {services:services.length,vande_bharat:vb.length,superfast:of('superfast').length,mail:of('mail').length,local:of('local').length,
    vande_bharat_routes:routes.size,vande_bharat_terminals:[...inside].sort(),
    stations:new Set(services.flatMap(s=>s.stops.filter(c=>!c.boundary).map(c=>c.name))).size,
    longest_minutes:Math.max(...services.map(s=>s.stops.at(-1).minutes_from_origin))};
}

// Seconds of the day at which a service is booked to leave: what --delay-at of the disturbed run has to be for K1.
export function departure(pack,id){
  const s=pack.services.find(x=>x.id===id);if(!s)return null;
  const [h,m,sec=0]=s.departure.split(':').map(Number);
  return ((s.day??1)-(pack.day??1))*86400+h*3600+m*60+sec;
}

export function fill(text,f){
  const values={services:f.services,vande_bharat:f.vande_bharat,vb_pairs:word(f.vande_bharat/2),Vb_pairs:capital(word(f.vande_bharat/2)),vb_routes:word(f.vande_bharat_routes),
    superfast:f.superfast,mail:f.mail,local:f.local,expresses:f.superfast+f.mail+f.vande_bharat,stations:f.stations,longest_hours:Math.round(f.longest_minutes/60)};
  return text.replace(/\{(\w+)\}/g,(all,key)=>{if(!(key in values))throw new Error('Unknown figure '+all+' in the day\'s words');return String(values[key]);});
}

export async function card(packPath,pack){
  const path=packPath.replace(/\.json$/,'.about.json'),about=JSON.parse(await readFile(path,'utf8')),f=facts(pack);
  const text=(await readFile(packPath,'utf8')).replaceAll('\r\n','\n');
  return {format:FORMAT,name:fill(about.name,f),description:fill(about.description,f),count:f.services,facts:f,
    pack_sha256:createHash('sha256').update(text).digest('hex'),k1_departure_s:departure(pack,'K1')};
}
