// Restore check for a prepared day written with --defer-verify, in parallel.
//   node tools/verify-checkpoints.mjs .local/overtakes/run [--jobs=12]
// Every saved state is restored into a fresh railway and compared with its
// file (tools/verify_checkpoints.gd). Only when every shard passes is
// verify-pending.json removed, which lets install-day.mjs accept the run.
// First the railway is laid out once and kept (tools/prepare_railway.gd), as a build does it: each state is then
// restored on the copy the packaged game reads, in 1 to 3 s instead of 20. --laid-out: on a railway laid out anew each time.
// --resume [--parts=24] [--free=4]: in parts, each noted in <run folder>/verified-parts.json as it passes, so that
// a check stopped half way goes on with those left. One process unless --jobs says more. A process takes about 2.5 GB
// but only little by little, so one starts only with --free GB free beside what those just started are still to take.
import {spawn,spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {readFile, rm, writeFile} from 'node:fs/promises';
import {existsSync} from 'node:fs';
import os from 'node:os';

const folder=process.argv[2];
if(!folder){console.error('Usage: verify-checkpoints.mjs <run folder> [--jobs=N]');process.exit(2);}
const jobsArg=process.argv.find(a=>a.startsWith('--jobs='));
const option=(name,other)=>Number(process.argv.find(a=>a.startsWith(`--${name}=`))?.split('=')[1]??other);
const resume=process.argv.includes('--resume');
const jobs=Math.max(1,jobsArg?Number(jobsArg.slice(7)):resume?1:Math.min(12,Math.floor(os.cpus().length/2)));
const godot=process.env.GODOT||'.local/godot/Godot_v4.7.2-stable_win64_console.exe';
if(!existsSync(godot)){console.error('Godot not found at '+godot+' (set GODOT)');process.exit(2);}
const states=JSON.parse(await readFile(folder+'/times/catalogue.json','utf8')).states.length;
const starts=JSON.parse(await readFile(folder+'/starts/catalogue.json','utf8')).services.length;
const began=Date.now();
if(process.argv.includes('--laid-out'))process.env.TRAIN_GAME_PREPARED='0';
else{
  const made=spawnSync(godot,['--headless','--path','.','--script','res://tools/prepare_railway.gd','--','--railway-only'],{encoding:'utf8'});
  if(made.status!==0){console.error('The railway could not be prepared: '+(made.stdout+made.stderr).slice(-600));process.exit(1);}
}
const dir='res://'+folder.replace(/\\/g,'/').replace(/^\.\//,'');
const run=(i,of)=>new Promise(resolve=>{
  const child=spawn(godot,['--headless','--path','.','--script','res://tools/verify_checkpoints.gd','--','--dir='+dir,`--shard=${i}/${of}`]);
  let out='';
  child.stdout.on('data',d=>out+=d);child.stderr.on('data',d=>out+=d);
  child.on('close',code=>resolve({code,out}));
});
const PARTS=folder+'/verified-parts.json';
let results;
if(!resume)results=await Promise.all(Array.from({length:jobs},(_,i)=>run(i,jobs)));
else{
  // What passed counts for the same states, code of the check and number of parts only.
  const parts=Math.max(1,option('parts',24)),room=option('free',4)*2**30;
  const hash=createHash('sha256');
  for(const f of [folder+'/times/catalogue.json',folder+'/starts/catalogue.json','tools/verify_checkpoints.gd'])hash.update(await readFile(f));
  const key=hash.digest('hex')+'/'+parts;
  let kept={key,passed:{}};
  try{const old=JSON.parse(await readFile(PARTS,'utf8'));if(old.key===key)kept=old;}catch{}
  results=Object.values(kept.passed);
  const left=Array.from({length:parts},(_,i)=>i).filter(i=>!kept.passed[i]);
  console.log(`${results.length} of ${parts} parts passed before, ${left.length} to do`);
  const NEED=2.5*2**30,GROWS=180000,begun=[];
  const growing=()=>begun.filter(at=>Date.now()-at<GROWS).length;
  await Promise.all(Array.from({length:jobs},async()=>{
    while(left.length){
      while(left.length&&os.freemem()<room+NEED*growing())await new Promise(r=>setTimeout(r,15000));
      if(!left.length)break;
      const at=Date.now();begun.push(at);
      const i=left.shift(),r=await run(i,parts);results.push(r);
      begun.splice(begun.indexOf(at),1);
      if(r.code===0&&/VERIFIED shard=/.test(r.out)){kept.passed[i]={code:0,out:r.out.split('\n').find(l=>l.startsWith('VERIFIED '))};await writeFile(PARTS,JSON.stringify(kept));console.log(kept.passed[i].out.trim());}
      else left.length=0;
    }
  }));
}
let checked=0,failed=false;
for(const r of results){
  const done=/VERIFIED shard=\d+\/\d+ states=(\d+)/.exec(r.out);
  if(r.code!==0||!done){failed=true;console.error(r.out.split('\n').filter(l=>/VERIFY|ERROR/.test(l)).join('\n')||r.out.slice(-600));}
  else checked+=Number(done[1]);
}
if(failed||checked!==states+starts){console.error(`Restore check failed: ${checked} of ${states+starts} states proved`);process.exit(1);}
await rm(folder+'/verify-pending.json',{force:true});await rm(PARTS,{force:true});
console.log(`Restore check passed: ${states} time states and ${starts} departure states in ${Math.round((Date.now()-began)/1000)} s with ${jobs} processes`);
