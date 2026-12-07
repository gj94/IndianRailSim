// Reseal the prepared day after an exact code change (docs/day-seal.md).
//
// Re-runs every replay in the day's replay-proof.json with the current code
// (tools/reseal_replay.gd: restore a saved time state, run the game's 1/30 s step
// for a few simulated minutes with forecasts in step, hash the whole world each
// minute), several Godot processes at once. Only when every hash matches the proof
// does it record the current sources as sealed: the day then passes the build gate,
// tools/verify-timetable-variants.mjs, as if it had been made with this code. If
// any hash differs it names the replays and fails; then the code changed what the
// simulation does, and the day needs a real re-make (docs/day-seal.md).
//
// Usage (from the project root):
//   node tools/reseal-day.mjs                 reseal: replay, compare, record the seal
//   node tools/reseal-day.mjs --check         only say whether the day is sealed now
//   node tools/reseal-day.mjs --bootstrap     record a new proof for a day that was
//        just made (or re-made and proven the same) with the current code
//        [--every=30] [--minutes=10]          replay spacing and length (bootstrap only)
// Options: --jobs=12 (Godot processes at once), --godot=<console exe> (or GODOT),
//   --only=T043200,T045000 (reseal: run just these, record nothing: a diagnosis).
// Logs: .local/reseal/<time>/<state>.log
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {existsSync} from 'node:fs';
import {spawn,execFileSync} from 'node:child_process';
import {setPriority,constants} from 'node:os';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {ROUND_THE_CLOCK_PACK} from './install_overtake_day.mjs';
import {PROOF,FORMAT,currentSources,currentNative,listingDigest,assessSeal,readProof,isSim,put} from './lib/day-seal.mjs';

const arg=name=>process.argv.find(a=>a.startsWith(`--${name}=`))?.slice(name.length+3);
const flag=name=>process.argv.includes('--'+name);
const DAYS={round_the_clock:{folder:'data/timetables/round_the_clock',pack:ROUND_THE_CLOCK_PACK}};
const dayId=arg('day')??'round_the_clock';
const day=DAYS[dayId];assert.ok(day,'Unknown day '+dayId);
const {folder,pack}=day;
const GODOT=arg('godot')??process.env.GODOT??(process.env.LOCALAPPDATA??'').replaceAll('\\','/')+'/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe';
const jobs=Math.max(1,Number(arg('jobs')??12));
const bootstrap=flag('bootstrap'),checkOnly=flag('check'),only=(arg('only')??'').split(',').filter(Boolean);
const git=args=>{try{return execFileSync('git',args,{encoding:'utf8'}).trim();}catch{return '';}};

const starts=JSON.parse(await readFile(folder+'/starts/catalogue.json','utf8'));
const times=JSON.parse(await readFile(folder+'/times/catalogue.json','utf8'));
const made=starts.sources;
const proof=await readProof(folder);
let current=await currentSources(pack),native=await currentNative();
const status=assessSeal({made,current,native,proof,states:times.states});

if(checkOnly){
  console.log(status.ok?`${dayId}: sealed (${status.mode} check).`:`${dayId}: NOT sealed. ${status.reason}`);
  process.exit(status.ok?0:1);
}
if(status.data.length){console.error(status.reason);process.exit(1);}

let plan,minutes,every;
if(bootstrap){
  // A proof about other time states belongs to the day this one replaced
  // (tools/install_overtake_day.mjs installs over the folder): replace it.
  const known=new Map(times.states.map(r=>[r.id,r.sha256]));
  const ours=proof&&proof.replays?.some(r=>known.get(r.state)===r.state_sha256);
  if(ours&&!flag('force')){console.error(`${folder}/${PROOF} is about this day already. --bootstrap records a proof for a newly made day; add --force to replace it.`);process.exit(1);}
  // The proof's hashes come from the current code, so that code must be the code
  // the day was made with (or proven to make the same day, call for call).
  const stale=Object.keys({...made,...current}).filter(p=>isSim(p)&&made[p]!==current[p]).sort();
  if(stale.length){console.error('The simulation differs from the sources the day was made with: '+stale.join(', ')+'\nBootstrap only right after a (re-)make with this code.');process.exit(1);}
  every=Number(arg('every')??30);minutes=Number(arg('minutes')??10);
  assert.ok(every>=5&&every%5===0&&minutes>=1);
  plan=times.states.filter(r=>r.clock%(every*60)===0).map(r=>({state:r.id,clock:r.clock,state_sha256:r.sha256}));
}else{
  if(!proof){console.error(`No ${folder}/${PROOF}: record one with --bootstrap right after a re-make.`);process.exit(1);}
  if(status.ok&&!only.length&&!flag('force'))console.log('The day is already sealed with these sources; replaying anyway to confirm.');
  minutes=proof.replay.minutes;every=proof.replay.every_minutes;
  plan=proof.replays.filter(r=>!only.length||only.includes(r.state));
  assert.ok(plan.length,'No replays to run');
  const known=new Map(times.states.map(r=>[r.id,r.sha256]));
  for(const r of plan)assert.equal(known.get(r.state),r.state_sha256,`${PROOF} is about another day (state ${r.state})`);
}
assert.ok(existsSync(GODOT),'Godot console exe not found: '+GODOT+' (pass --godot= or set GODOT)');
const stamp=new Date().toISOString().replace(/[-:]/g,'').slice(0,15);
const logs=`.local/reseal/${stamp}`;await mkdir(logs,{recursive:true});
const currentDigest=listingDigest(current),nativeDigest=listingDigest(native);
console.log(`${bootstrap?'Bootstrap':'Reseal'} ${dayId}: ${plan.length} replays of ${minutes} simulated minutes, ${jobs} at once. Logs in ${logs}`);

function replay(row){
  return new Promise(resolve=>{
    const args=['--headless','--path','.','--script','res://tools/reseal_replay.gd','--',`--state=${row.state}`,`--minutes=${minutes}`,`--pack=res://${pack}`,`--dir=res://${folder}/times`];
    const child=spawn(GODOT,args,{env:{...process.env,TRAIN_GAME_NATIVE_CORE:'1'},stdio:['ignore','pipe','pipe']});
    // Every CPU-heavy process on this PC runs above normal priority (the user's wish).
    try{setPriority(child.pid,constants.priority.PRIORITY_ABOVE_NORMAL);}catch{}
    let out='';child.stdout.on('data',d=>out+=d);child.stderr.on('data',d=>out+=d);
    child.on('close',async code=>{
      await writeFile(`${logs}/${row.state}.log`,out);
      const line=out.split(/\r?\n/).find(l=>l.startsWith('REPLAY '));
      const errors=out.split(/\r?\n/).filter(l=>/^(SCRIPT ERROR|ERROR|REPLAY-ERROR)/.test(l));
      resolve(code===0&&line&&!errors.length?{ok:true,...JSON.parse(line.slice(7))}:{ok:false,state:row.state,error:errors[0]??`exit ${code}`});
    });
  });
}

const began=Date.now(),results=new Map();let next=0,done=0;
async function worker(){
  while(next<plan.length){
    const row=plan[next++],t=Date.now(),r=await replay(row);results.set(row.state,r);done++;
    const expected=bootstrap?null:row;
    const verdict=!r.ok?'FAILED: '+r.error:expected?(r.sha===expected.sha?'same':'DIFFERENT'):'recorded';
    console.log(`[${done}/${plan.length}] ${row.state} (${String(Math.floor(row.clock/3600)).padStart(2,'0')}:${String(row.clock/60%60).padStart(2,'0')}) ${verdict} ${((Date.now()-t)/1000).toFixed(0)} s`);
  }
}
await Promise.all(Array.from({length:Math.min(jobs,plan.length)},worker));
const wall=(Date.now()-began)/1000;

// The sources must not have changed while the replays ran, and Godot must have
// read the same sources Node hashed (two implementations of one digest).
const after={sources:listingDigest(await currentSources(pack)),native:listingDigest(await currentNative())};
const problems=[];
if(after.sources!==currentDigest||after.native!==nativeDigest)problems.push('Sealed sources changed during the reseal: run it again.');
const failed=plan.filter(r=>!results.get(r.state).ok);
for(const r of failed)problems.push(`${r.state}: replay failed (${results.get(r.state).error}); see ${logs}/${r.state}.log`);
for(const r of plan.map(p=>results.get(p.state)).filter(r=>r.ok)){
  if(r.sources_digest!==currentDigest)problems.push(`${r.state}: Godot's sources digest ${r.sources_digest.slice(0,12)} is not Node's ${currentDigest.slice(0,12)}`);
  if(r.native_digest!==nativeDigest)problems.push(`${r.state}: Godot's native digest differs from Node's`);
  if(!r.native)problems.push(`${r.state}: ran without the native core`);
  if(!bootstrap&&r.save_version!==proof.replay.save_version)problems.push(`${r.state}: save format ${r.save_version}, the proof has ${proof.replay.save_version} (a real re-make is needed)`);
}
if(problems.length){console.error('\nNOT SEALED.\n'+problems.join('\n'));process.exit(1);}

const dll=existsSync('.local/native_bin/railcore.dll')?createHash('sha256').update(await readFile('.local/native_bin/railcore.dll')).digest('hex'):null;
const dirty=git(['status','--porcelain','--','sim','tools/native/railcore/src','tools/native/railcore/CMakeLists.txt',...(pack?[pack]:[])]).split('\n').filter(Boolean);
const seal={date:new Date().toISOString(),head:git(['rev-parse','HEAD']),uncommitted:dirty,
  sources_digest:currentDigest,native_digest:nativeDigest,native_library_sha256:dll,
  sim_sources:Object.fromEntries(Object.entries(current).filter(([p])=>isSim(p))),native_sources:native,
  replays_run:plan.length,wall_seconds:Math.round(wall)};

if(bootstrap){
  const first=results.get(plan[0].state);
  const record={format:FORMAT,version:1,day:dayId,
    about:'Whole-world hashes after replays from this day\'s saved time states (docs/day-seal.md). tools/reseal-day.mjs re-runs them with new code and records a new seal only when every hash matches.',
    replay:{tool:'tools/reseal_replay.gd',every_minutes:every,minutes,hz:first.hz,forecasts:'in step (asynchronous=false, offline_workers=4)',simulation_workers:0,
      native_core:true,save_version:first.save_version,engine:first.engine},
    recorded:{date:seal.date,head:seal.head,sources_digest:currentDigest,native_digest:nativeDigest,made_sources_digest:listingDigest(made)},
    replays:plan.map(p=>{const r=results.get(p.state);return {state:p.state,clock:p.clock,state_sha256:p.state_sha256,sha:r.sha,hashes:r.hashes};}),
    seal,history:[{date:seal.date,head:seal.head,sources_digest:currentDigest,native_digest:nativeDigest,kind:'bootstrap'}]};
  await put(`${folder}/${PROOF}`,JSON.stringify(record,null,1)+'\n');
  console.log(`\nRecorded ${plan.length} replays and the seal in ${folder}/${PROOF} (${wall.toFixed(0)} s).`);
  process.exit(0);
}

const differ=[];
for(const p of plan){
  const r=results.get(p.state);
  if(r.sha===p.sha&&JSON.stringify(r.hashes)===JSON.stringify(p.hashes))continue;
  const minute=r.hashes.findIndex((h,i)=>h!==p.hashes[i]);
  differ.push(`${p.state} (${String(Math.floor(p.clock/3600)).padStart(2,'0')}:${String(p.clock/60%60).padStart(2,'0')}): differs from simulated minute ${minute+1} of ${minutes}`);
}
if(differ.length){
  console.error(`\nNOT SEALED: ${differ.length} of ${plan.length} replays differ, so this code changes what the simulation does.\n${differ.join('\n')}\nThe day needs a real re-make (docs/day-seal.md), or the change must be made exact.`);
  process.exit(1);
}
if(only.length){console.log(`\nAll ${plan.length} chosen replays match (${wall.toFixed(0)} s). Nothing recorded (--only).`);process.exit(0);}
const changed=[...Object.keys({...proof.seal.sim_sources,...seal.sim_sources}).filter(p=>proof.seal.sim_sources?.[p]!==seal.sim_sources[p]),
  ...Object.keys({...proof.seal.native_sources,...native}).filter(p=>proof.seal.native_sources?.[p]!==native[p])].sort();
proof.seal=seal;
(proof.history??=[]).push({date:seal.date,head:seal.head,sources_digest:currentDigest,native_digest:nativeDigest,kind:'reseal',changed});
await put(`${folder}/${PROOF}`,JSON.stringify(proof,null,1)+'\n');
console.log(`\nSEALED: all ${plan.length} replays match (${wall.toFixed(0)} s). Changed since the last seal: ${changed.join(', ')||'nothing'}.`);
