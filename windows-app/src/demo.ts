import {totalDistance,type Backend,type Snapshot,type Reply,type Request,type Point} from './model.js';
export class PreviewBackend implements Backend{
 state:Snapshot={version:'0.1.1',devices:[{id:'preview',model:'演示 iPhone（虚拟）',ios:'—'}],selected_device:'preview',connected:false,recovery:false,session:null,routes:[],selected_route:'',route:null,host:null,records:[],error:'',library_ready:true};
 constructor(){
  const points:Array<Point>=Array.from({length:120},(_,i)=>{const a=i/119*Math.PI*2;return {latitude:31.2304+.004*Math.sin(a)+.0007*Math.sin(a*3),longitude:121.4737+.007*Math.cos(a)+.001*Math.sin(a*2)}});
  const route={id:'synthetic-preview',name:'湖畔环线 · 合成示例',points,distance:totalDistance(points),duration:1200};
  this.state.routes=[route];this.state.route=route;this.state.selected_route=route.id;
 }
 async call(q:Request):Promise<Reply>{
  const s=this.state;
  if(s.session?.kind==='route'&&Date.now()-Date.parse(s.session.started)>(s.session.seconds+1)*1000){s.records.push({at:new Date().toISOString(),action:'route',result:'planned_complete'},{at:new Date().toISOString(),action:'clear',result:'command_succeeded'});s.session=null;s.recovery=false}
  if(q.action==='connect'){await new Promise(r=>setTimeout(r,450));s.connected=true}
  if(q.action==='start'||q.action==='point'){s.connected=true;s.recovery=true;s.session={kind:q.action==='start'?'route':'point',started:new Date().toISOString(),seconds:s.route?.duration??120};s.records.push({at:new Date().toISOString(),action:'location',result:'accepted'})}
  if(q.action==='clear'){s.session=null;s.recovery=false}
  if(q.action==='duration'&&s.route){s.route.duration=q.seconds!}
  if(q.action==='rename'){const r=s.routes.find(x=>x.id===q.id);if(r)r.name=q.name!}
  if(q.action==='select_route'){s.route=s.routes.find(x=>x.id===q.id)??null;s.selected_route=q.id!}
  if(q.action==='delete'){s.routes=s.routes.filter(x=>x.id!==q.id);s.route=s.routes[0]??null;s.selected_route=s.route?.id??''}
  return {ok:true,state:structuredClone(s),value:q.action==='report'?'预览模式不会导出真实设备报告。':''};
 }
 async importFile():Promise<Reply>{
  const input=document.createElement('input');input.type='file';input.accept='.gpx';
  return new Promise(resolve=>{
   input.addEventListener('cancel',()=>resolve({ok:true,cancelled:true}),{once:true});
   input.onchange=async()=>{
    const file=input.files?.[0];if(!file){resolve({ok:true,cancelled:true});return}
    const text=await file.text();if(file.size>20000000||/<!DOCTYPE/i.test(text)){resolve({ok:false,code:'invalid_gpx'});return}
    const doc=new DOMParser().parseFromString(text,'application/xml');
    if(doc.querySelector('parsererror')){resolve({ok:false,code:'invalid_gpx'});return}
    let nodes=Array.from(doc.getElementsByTagName('trkpt'));if(!nodes.length)nodes=Array.from(doc.getElementsByTagName('rtept'));
    const points=nodes.map(p=>({latitude:Number(p.getAttribute('lat')),longitude:Number(p.getAttribute('lon'))}));
    if(points.length<2||points.length>20000||points.some(p=>!Number.isFinite(p.latitude)||!Number.isFinite(p.longitude)||Math.abs(p.latitude)>90||Math.abs(p.longitude)>180)){resolve({ok:false,code:'invalid_gpx'});return}
    const dist=totalDistance(points);const r={id:crypto.randomUUID(),name:file.name.replace(/\.gpx$/i,''),distance:dist,duration:Math.max(5,Math.round(dist/1000*300)),points};
    this.state.routes.unshift(r);this.state.route=r;this.state.selected_route=r.id;resolve({ok:true,state:structuredClone(this.state)});
   };input.click();
  });
 }
}
