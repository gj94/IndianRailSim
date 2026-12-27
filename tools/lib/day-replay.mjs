// One replay of a prepared day's saved time state (tools/reseal_replay.gd), for
// tools/reseal-day.mjs and tools/pack-day.mjs. Resolves to the replay's record with
// ok:true, or {ok:false,state,error}; its output goes to <logs>/<name>.log.
import {spawn} from 'node:child_process';
import {writeFile} from 'node:fs/promises';
import {setPriority,constants} from 'node:os';

export function runReplay(row,{godot,minutes,pack,times,logs,name=row.state,settled=false}){
  return new Promise(resolve=>{
    const args=['--headless','--path','.','--script','res://tools/reseal_replay.gd','--',`--state=${row.state}`,`--minutes=${minutes}`,`--pack=res://${pack}`,`--dir=res://${times}`,...(settled?['--settled']:[])];
    const child=spawn(godot,args,{env:{...process.env,TRAIN_GAME_NATIVE_CORE:'1'},stdio:['ignore','pipe','pipe']});
    // Every CPU-heavy process on the main PC runs above normal priority (the user's wish).
    try{setPriority(child.pid,constants.priority.PRIORITY_ABOVE_NORMAL);}catch{}
    let out='';child.stdout.on('data',d=>out+=d);child.stderr.on('data',d=>out+=d);
    child.on('close',async code=>{
      await writeFile(`${logs}/${name}.log`,out);
      const line=out.split(/\r?\n/).find(l=>l.startsWith('REPLAY '));
      const errors=out.split(/\r?\n/).filter(l=>/^(SCRIPT ERROR|ERROR|REPLAY-ERROR)/.test(l));
      resolve(code===0&&line&&!errors.length?{ok:true,...JSON.parse(line.slice(7))}:{ok:false,state:row.state,error:errors[0]??`exit ${code}`});
    });
  });
}

// Runs `work(item)` over the items, `jobs` at a time.
export async function pool(items,jobs,work){
  let next=0;
  await Promise.all(Array.from({length:Math.min(jobs,items.length)},async()=>{while(next<items.length)await work(items[next++]);}));
}
