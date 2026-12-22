import type {RecordEntry} from './model.js';
export type CompletionNotice={id:string;phase:'clearing'|'cleared'|'uncertain';title:string;message:string};
const key=(r:RecordEntry)=>`${r.at}|${r.action}|${r.result}|${r.code??''}`;
// Detect acknowledged worker events, never the frontend's estimated timer.
export class CompletionTracker{
 private seeded=false;
 private seen=new Set<string>();
 private current:CompletionNotice|null=null;
 dismiss(){this.current=null}
 update(records:RecordEntry[]):CompletionNotice|null{
  if(!this.seeded){for(const r of records)this.seen.add(key(r));this.seeded=true;return null}
  for(const r of records){
   const id=key(r);if(this.seen.has(id))continue;this.seen.add(id);
   if(r.action==='location'&&r.result==='accepted')this.current=null;
   if(r.action==='route'&&r.result==='planned_complete')this.current={id,phase:'clearing',title:'回放计划已完成',message:'正在清除模拟定位…'};
  }
  if(!this.current||this.current.phase==='cleared')return this.current;
  const i=records.findIndex(r=>key(r)===this.current!.id);
  if(i<0)return this.current;
  const tail=records.slice(i+1);let clear=-1,failure=-1;
  for(let j=0;j<tail.length;j++){const r=tail[j];if(r.action==='clear'&&r.result==='command_succeeded')clear=j;if(r.result==='error')failure=j}
  if(clear>failure)this.current={...this.current,phase:'cleared',title:'回放已结束',message:'清除命令成功，请在手机确认真实位置已恢复。'};
  else if(failure>=0)this.current={...this.current,phase:'uncertain',title:'回放计划已完成，清除待确认',message:tail[failure].code==='session_remove_failed'?'清除命令成功，但恢复记录未能移除，请再次停止并清除。':'尚未确认模拟定位已清除，请接回原手机并停止清除。'};
  return this.current;
 }
}
