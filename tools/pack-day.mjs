// Makes an installed prepared day several times smaller, without running it again
// (docs/small-day.md). Each saved state is packed whole instead of in 4 KB pieces, finished
// trains' seat lists and door events are dropped (persistence/prepared_state.gd), and state
// files no catalogue lists are removed. The day's checksums follow, and its seal is carried
// over by replaying every sealed state from both the original and the packed file.
//
//   node tools/pack-day.mjs --dry-run                 say what it would do, change nothing
//   node tools/pack-day.mjs                           pack data/timetables/round_the_clock in place
//   node tools/pack-day.mjs <folder> --out=<folder>   write a packed copy, leave the day alone
//   node tools/pack-day.mjs --before-proof            a day just installed: pack it now, record its
//                                                     proof after (node tools/reseal-day.mjs --bootstrap)
// Options: --jobs=12 (processes at once), --level=19 (Zstandard level, 1-22),
//   --godot=<console exe> (or GODOT). Needs Node 22.15 or later.
//
// Everything is made and proven in .local/pack-day/<time>/day first; the day itself is
// touched only when all of it has passed. If the last step is interrupted, put the day back
// (git checkout -- <folder>) and run it again. About half an hour with 12 processes.
import {readFile,writeFile,mkdir,rename,rm,readdir,copyFile} from 'node:fs/promises';
import {existsSync} from 'node:fs';
import {spawn,execFileSync} from 'node:child_process';
import {Worker,isMainThread,workerData,parentPort} from 'node:worker_threads';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {ROUND_THE_CLOCK_PACK} from './install_overtake_day.mjs';
import {PROOF,currentSources,currentNative,assessSeal,readProof,put} from './lib/day-seal.mjs';
import {runReplay,pool} from './lib/day-replay.mjs';
import {isPacked,repack,inventory,packedCatalogues,carriedProof,sha} from './lib/day-pack.mjs';

if(!isMainThread){
  const {folder,files,level}=workerData,done=[];
  for(const path of files){const bytes=repack(await readFile(`${folder}/${path}`),level);await writeFile(`${folder}/${path}`,bytes);done.push([path,sha(bytes),bytes.length]);}
  parentPort.postMessage(done);
}else await main();

async function main(){
  const arg=name=>process.argv.find(a=>a.startsWith(`--${name}=`))?.slice(name.length+3);
  const folder=(process.argv.slice(2).find(a=>!a.startsWith('--'))??'data/timetables/round_the_clock').replaceAll('\\','/').replace(/^\.\/|\/$/g,'');
  const dryRun=process.argv.includes('--dry-run'),out=arg('out')?.replaceAll('\\','/').replace(/^\.\/|\/$/g,'');
  const jobs=Math.max(1,Number(arg('jobs')??12)),level=Number(arg('level')??19);
  const pack=ROUND_THE_CLOCK_PACK;
  const mb=n=>(n/1e6).toFixed(1)+' MB',total=files=>files.reduce((n,f)=>n+f.bytes,0);
  const text=name=>readFile(`${folder}/${name}`,'utf8');
  const stop=reason=>{console.error('\nNOT PACKED. '+reason+(out||dryRun?'':`\n${folder} is unchanged.`));process.exit(1);};

  const startsText=await text('starts/catalogue.json'),timesText=await text('times/catalogue.json');
  const starts=JSON.parse(startsText),times=JSON.parse(timesText);
  assert.ok(starts.complete&&times.complete,'The day is not complete');
  const files=await inventory(folder,starts,times);
  const old=[];for(const f of files.listed)if(!await isPacked(`${folder}/${f.path}`))old.push(f);
  console.log(`${folder}: ${files.listed.length} listed states, ${mb(total(files.listed))}, largest ${mb(Math.max(...files.listed.map(f=>f.bytes)))}; ${old.length} not packed yet.`);
  console.log(`State files no catalogue lists: ${files.unlisted.length}, ${mb(total(files.unlisted))}.`);
  for(const f of files.unlisted)console.log(`  ${dryRun?'would remove':'to remove'} ${f.path} (${mb(f.bytes)})`);
  if(files.missing.length)stop('Listed but missing: '+files.missing.join(', '));
  if(old.length&&old.length!==files.listed.length)stop('Some states are packed and some are not: put the day back (git checkout) first.');

  // A proof about these very states must hold before it can be carried; one about another
  // day (just after a re-make) is left for --bootstrap.
  const proof=await readProof(folder),known=new Map(times.states.map(r=>[r.id,r.sha256]));
  const ours=!process.argv.includes('--before-proof')&&!!proof?.replays?.length&&proof.replays.every(r=>known.get(r.state)===r.state_sha256);
  const seal=ours?assessSeal({made:starts.sources,current:await currentSources(pack),native:await currentNative(),proof,states:times.states}):null;
  if(old.length)console.log(!ours?'No replay proof is carried over: it will need node tools/reseal-day.mjs --bootstrap afterwards.':seal.ok?`Sealed: its ${proof.replays.length} replays will be run from both forms and the seal carried over.`:'NOT sealed: '+seal.reason);
  if(dryRun){console.log(`Dry run: nothing was changed.${old.length?'':' The states are packed already.'}`);return;}
  if(ours&&old.length&&!seal.ok)stop('Reseal the day first: '+seal.reason);

  const remove=async()=>{for(const f of files.unlisted)await retry(()=>rm(`${folder}/${f.path}`));};
  if(!old.length){
    if(out)stop('The day is packed already: copy the folder.');
    await remove();console.log(files.unlisted.length?`Removed ${files.unlisted.length} files.`:'The day is packed already; nothing to do.');return;
  }
  const godot=arg('godot')??process.env.GODOT??(existsSync('.local/godot/Godot_v4.7.2-stable_win64_console.exe')?'.local/godot/Godot_v4.7.2-stable_win64_console.exe'
    :(process.env.LOCALAPPDATA??'').replaceAll('\\','/')+'/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe');
  if(!existsSync(godot))stop('Godot console exe not found: '+godot+' (pass --godot= or set GODOT)');
  if(out&&existsSync(out)&&(await readdir(out)).length)stop(out+' is not empty');
  const began=Date.now(),minutes=()=>((Date.now()-began)/60000).toFixed(1)+' min';
  const run=`.local/pack-day/${new Date().toISOString().replace(/[-:]/g,'').slice(0,15)}`,day=out??run+'/day',logs=run+'/logs';
  await mkdir(logs,{recursive:true});await mkdir(day,{recursive:true});

  console.log(`\n1. Packing into ${day} (${jobs} processes)`);
  const shards=await Promise.all(Array.from({length:jobs},(_,i)=>child(godot,['--headless','--path','.','--script','res://tools/pack_day.gd','--',`--from=res://${folder}`,`--to=res://${day}`,`--shard=${i}/${jobs}`],`${logs}/pack-${i}.log`)));
  let packed=0;
  for(const r of shards){
    const line=r.out.split(/\r?\n/).find(l=>l.startsWith('PACKED '));
    if(r.code!==0||!line||/^(SCRIPT ERROR|ERROR)/m.test(r.out))stop(r.out.split(/\r?\n/).find(l=>/^(PACK |SCRIPT ERROR|ERROR)/.test(l))??'A packing process failed; see '+logs);
    packed+=JSON.parse(line.slice(7)).states;
  }
  if(packed!==files.listed.length)stop(`${packed} of ${files.listed.length} states were packed`);
  console.log(`   ${minutes()}. Packing harder (level ${level})`);
  const digests=new Map();let bytes=0,largest=0;
  // Dealt out largest first, so that the threads end together.
  const order=[...files.listed].sort((a,b)=>b.bytes-a.bytes).map(f=>f.path);
  await Promise.all(Array.from({length:jobs},(_,i)=>new Promise((resolve,reject)=>{
    const worker=new Worker(fileURLToPath(import.meta.url),{workerData:{folder:day,level,files:order.filter((_,k)=>k%jobs===i)}});
    worker.on('message',rows=>{for(const [path,digest,size]of rows){digests.set(path,digest);bytes+=size;largest=Math.max(largest,size);}});
    worker.on('error',reject);worker.on('exit',code=>code?reject(new Error('A packing thread failed')):resolve());
  })));
  assert.equal(digests.size,files.listed.length);
  console.log(`   ${minutes()}. ${mb(total(files.listed))} -> ${mb(bytes)}, largest ${mb(largest)}`);

  const head=(()=>{try{return execFileSync('git',['rev-parse','HEAD'],{encoding:'utf8'}).trim();}catch{return '';}})();
  const note={date:new Date().toISOString(),head,tool:'tools/pack-day.mjs',level,dropped:'seat lists and door events of trains stored or exited (persistence/prepared_state.gd reduce)'};
  const service=existsSync(`${folder}/service-traffic.json`)?await text('service-traffic.json'):null;
  const json=packedCatalogues({startsText,timesText,trafficText:await text('starts/traffic.json'),serviceTrafficText:service},digests,note);
  for(const name in json)await writeFile(`${day}/${name}`,json[name]);
  for(const name of ['audit.json','disturbed-audit.json'])if(existsSync(`${folder}/${name}`))await copyFile(`${folder}/${name}`,`${day}/${name}`);

  console.log('2. Loading every packed state as the game does');
  const checked=await child(process.execPath,['tools/verify-checkpoints.mjs',day,`--jobs=${jobs}`],`${logs}/verify.log`,{GODOT:godot,TRAIN_GAME_NATIVE_CORE:'1'});
  if(checked.code!==0)stop(checked.out.trim());
  console.log(`   ${minutes()}. ${checked.out.trim()}`);

  if(ours){
    console.log(`3. Replaying the ${proof.replays.length} sealed states from both forms`);
    const before=new Map(),after=new Map();let done=0;
    const plan=proof.replays.flatMap(row=>[[row,'original',folder,before],[row,'packed',day,after]]);
    await pool(plan,jobs,async([row,kind,from,into])=>{
      into.set(row.state,await runReplay(row,{godot,minutes:proof.replay.minutes,pack,times:from+'/times',logs,name:`${row.state}-${kind}`,settled:true}));
      if(++done%16===0)console.log(`   ${done} of ${plan.length} replays (${minutes()})`);
    });
    const carried=carriedProof(proof,before,after,digests,note);
    if(carried.problems.length)stop(carried.problems.join('\n')+`\nLogs: ${logs}`);
    const status=assessSeal({made:starts.sources,current:await currentSources(pack),native:await currentNative(),proof:carried.proof,states:JSON.parse(json['times/catalogue.json']).states});
    if(!status.ok)stop('The carried seal does not hold: '+status.reason);
    await writeFile(`${day}/${PROOF}`,JSON.stringify(carried.proof,null,1)+'\n');
    console.log(`   ${minutes()}. All match: same railway every minute, the dropped records apart.`);
  }
  if(!out){
    console.log(`4. Installing into ${folder}`);
    // States first, the lists of them after, and only then the files nothing lists.
    for(const f of files.listed)await retry(()=>rename(`${day}/${f.path}`,`${folder}/${f.path}`));
    for(const name of [...Object.keys(json),...(ours?[PROOF]:[])])await put(`${folder}/${name}`,await readFile(`${day}/${name}`));
    await remove();
    for(const [path,digest]of digests)assert.equal(sha(await readFile(`${folder}/${path}`)),digest,'Not installed: '+path);
    await rm(day,{recursive:true});
  }
  const end=out??folder;
  console.log(`\n${end}: ${mb(total(files.listed)+total(files.unlisted))} of states before, ${mb(bytes)} now, in ${minutes()}.`);
  console.log(ours?'Sealed. Check it with node tools/verify-timetable-variants.mjs.':'Now record its proof: node tools/reseal-day.mjs --bootstrap');
}

function child(command,args,log,env={}){
  return new Promise(resolve=>{
    const p=spawn(command,args,{env:{...process.env,...env},stdio:['ignore','pipe','pipe']});
    let out='';p.stdout.on('data',d=>out+=d);p.stderr.on('data',d=>out+=d);
    p.on('close',async code=>{await writeFile(log,out);resolve({code,out});});
  });
}

// A file just written is sometimes refused for a moment on the main PC's drive (lib/day-seal.mjs put).
async function retry(work){
  for(let attempt=1;;attempt++){
    try{return await work();}
    catch(error){
      if(attempt>=40||!['UNKNOWN','EPERM','EBUSY','EACCES'].includes(error.code))throw error;
      await new Promise(resolve=>setTimeout(resolve,250));
    }
  }
}
