import test from 'node:test';import assert from 'node:assert/strict';
import {CompletionTracker} from '../ui/completion.js';
const entry=(action,result,n=0,code)=>({at:new Date(1000+n).toISOString(),action,result,code});
test('natural completion persists until dismissed and ignores old history',()=>{
 const t=new CompletionTracker();const done=entry('route','planned_complete'),clear=entry('clear','command_succeeded',1);
 assert.equal(t.update([done,clear]),null);assert.equal(t.update([done,clear]),null);
 const next=entry('route','planned_complete',2),nextClear=entry('clear','command_succeeded',3);
 assert.equal(t.update([done,clear,next]).phase,'clearing');assert.equal(t.update([done,clear,next,nextClear]).phase,'cleared');
 assert.equal(t.update([next,nextClear]).phase,'cleared');t.dismiss();assert.equal(t.update([next,nextClear]),null);
});
test('manual early clear never announces completion and a new run clears notice',()=>{
 const t=new CompletionTracker();t.update([]);const accepted=entry('location','accepted'),clear=entry('clear','command_succeeded',1);
 assert.equal(t.update([accepted,clear]),null);
 const done=entry('route','planned_complete',2);assert.equal(t.update([accepted,clear,done]).phase,'clearing');
 assert.equal(t.update([accepted,clear,done,entry('location','accepted',3)]),null);
});
test('clear failure cannot become false success; retry can recover',()=>{
 const t=new CompletionTracker();t.update([]);const done=entry('route','planned_complete'),failed=entry('device','error',1,'device_disconnected');
 assert.equal(t.update([done,failed]).phase,'uncertain');assert.equal(t.update([done,failed,entry('clear','command_succeeded',2)]).phase,'cleared');
 const other=new CompletionTracker();other.update([]);assert.equal(other.update([done,entry('clear','command_succeeded',2),entry('recovery','error',2,'session_remove_failed')]).phase,'uncertain');
});
