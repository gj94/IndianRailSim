// Restore check for a prepared day written with --defer-verify, in parallel.
//   node tools/verify-checkpoints.mjs .local/overtakes/run [--jobs=12]
// Every saved state is restored into a fresh railway and compared with its
// file (tools/verify_checkpoints.gd). Only when every shard passes is
// verify-pending.json removed, which lets install_overtake_day.mjs accept the run.
import {spawn} from 'node:child_process';
import {readFile, rm} from 'node:fs/promises';
import {existsSync} from 'node:fs';
import os from 'node:os';

const folder=process.argv[2];
if(!folder){console.error('Usage: verify-checkpoints.mjs <run folder> [--jobs=N]');process.exit(2);}
const jobsArg=process.argv.find(a=>a.startsWith('--jobs='));
const jobs=Math.max(1,jobsArg?Number(jobsArg.slice(7)):Math.min(12,Math.floor(os.cpus().length/2)));
const godot=process.env.GODOT||'.local/godot/Godot_v4.7.2-stable_win64_console.exe';
if(!existsSync(godot)){console.error('Godot not found at '+godot+' (set GODOT)');process.exit(2);}
const states=JSON.parse(await readFile(folder+'/times/catalogue.json','utf8')).states.length;
const starts=JSON.parse(await readFile(folder+'/starts/catalogue.json','utf8')).services.length;
const began=Date.now();
const dir='res://'+folder.replace(/\\/g,'/').replace(/^\.\//,'');
const results=await Promise.all(Array.from({length:jobs},(_,i)=>new Promise(resolve=>{
  const child=spawn(godot,['--headless','--path','.','--script','res://tools/verify_checkpoints.gd','--','--dir='+dir,`--shard=${i}/${jobs}`]);
  let out='';
  child.stdout.on('data',d=>out+=d);child.stderr.on('data',d=>out+=d);
  child.on('close',code=>resolve({code,out}));
})));
let checked=0,failed=false;
for(const r of results){
  const done=/VERIFIED shard=\d+\/\d+ states=(\d+)/.exec(r.out);
  if(r.code!==0||!done){failed=true;console.error(r.out.split('\n').filter(l=>/VERIFY|ERROR/.test(l)).join('\n')||r.out.slice(-600));}
  else checked+=Number(done[1]);
}
if(failed||checked!==states+starts){console.error(`Restore check failed: ${checked} of ${states+starts} states proved`);process.exit(1);}
await rm(folder+'/verify-pending.json',{force:true});
console.log(`Restore check passed: ${states} time states and ${starts} departure states in ${Math.round((Date.now()-began)/1000)} s with ${jobs} processes`);
