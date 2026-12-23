export type Point={latitude:number;longitude:number};
export type Route={id:string;name:string;distance:number;duration:number;points:Point[]|null};
export type Device={id:string;model:string;ios:string};
export type Session={kind:'route'|'point';started:string;seconds:number;completed?:boolean};
export type RecordEntry={at:string;action:string;result:string;code?:string};
export type Snapshot={version:string;devices:Device[];selected_device:string;connected:boolean;recovery:boolean;session:Session|null;routes:Route[];selected_route:string;route:Route|null;host:{apple_mobile_device_service:string;usbmux_bridge:string}|null;records:RecordEntry[];error:string;library_ready:boolean};
export type Reply={ok:boolean;code?:string;value?:string;state?:Snapshot;cancelled?:boolean};
export type Request={action:string;id?:string;name?:string;text?:string;seconds?:number;point?:Point};
export interface Backend{call(request:Request):Promise<Reply>;importFile():Promise<Reply>}
export function parseTime(value:string):number|null{
 const s=value.trim();if(!/^\d+(?::\d{1,2}){0,2}$/.test(s))return null;
 const p=s.split(':').map(Number);if(p.length>1&&p.slice(1).some(x=>x>=60))return null;
 const total=p.reduce((a,b)=>a*60+b,0);return Number.isFinite(total)&&total>=5&&total<=86400?total:null;
}
export function clock(seconds:number):string{
 const s=Math.max(0,Math.floor(seconds));const h=Math.floor(s/3600),m=Math.floor(s%3600/60),r=s%60;
 return h?`${h}:${String(m).padStart(2,'0')}:${String(r).padStart(2,'0')}`:`${String(m).padStart(2,'0')}:${String(r).padStart(2,'0')}`;
}
export function parsePace(value:string):number|null{
 const m=/^(\d{1,3}):([0-5]\d)$/.exec(value.trim());if(!m)return null;
 const sec=Number(m[1])*60+Number(m[2]);return sec>0?sec:null;
}
export function pace(seconds:number,distance:number):string{return distance>0?clock(Math.round(seconds/(distance/1000))):'—'}
export function distance(a:Point,b:Point):number{
 const r=Math.PI/180;const n=Math.sin((b.latitude-a.latitude)*r/2)**2+Math.cos(a.latitude*r)*Math.cos(b.latitude*r)*Math.sin((b.longitude-a.longitude)*r/2)**2;
 return 6371008.8*2*Math.asin(Math.sqrt(Math.min(1,Math.max(0,n))));
}
export function totalDistance(points:Point[]):number{return points.slice(1).reduce((sum,p,i)=>sum+distance(points[i],p),0)}
export function progress(session:Session|null,now=Date.now()):{fraction:number;elapsed:number}{
 const elapsed=session?Math.max(0,(now-Date.parse(session.started))/1000):0;
 return {fraction:session?.completed?1:session&&session.kind==='route'?Math.max(0,Math.min(1,elapsed/session.seconds)):0,elapsed};
}
function projection(points:Point[]){
 const latitude=points.reduce((n,p)=>n+p.latitude,0)/points.length;
 let lon=points[0].longitude;const longitudes=[lon];
 for(let i=1;i<points.length;i++){let delta=points[i].longitude-points[i-1].longitude;if(delta>180)delta-=360;if(delta< -180)delta+=360;lon+=delta;longitudes.push(lon)}
 const xy=points.map((p,i)=>({x:longitudes[i]*Math.max(.01,Math.cos(latitude*Math.PI/180)),y:-p.latitude}));
 let minX=Infinity,maxX=-Infinity,minY=Infinity,maxY=-Infinity;
 for(const p of xy){minX=Math.min(minX,p.x);maxX=Math.max(maxX,p.x);minY=Math.min(minY,p.y);maxY=Math.max(maxY,p.y)}
 const scale=Math.min(800/Math.max(1e-9,maxX-minX),340/Math.max(1e-9,maxY-minY));
 return {xy:xy.map(p=>({x:535+(p.x-(minX+maxX)/2)*scale,y:240+(p.y-(minY+maxY)/2)*scale})),scale,lonMid:(Math.min(...longitudes)+Math.max(...longitudes))/2,latMid:latitude,cosLat:Math.max(.01,Math.cos(latitude*Math.PI/180)),midY:(minY+maxY)/2};
}
export function projected(points:Point[]):{x:number;y:number}[]{return points.length<2?[]:projection(points).xy}
export function axisLabels(points:Point[]):{longitude:{x:number;value:number}[];latitude:{y:number;value:number}[]}{
 if(points.length<2)return {longitude:[],latitude:[]};const p=projection(points);
 return {longitude:[100,535,970].map(x=>({x,value:((p.lonMid+(x-535)/p.scale/p.cosLat+540)%360)-180})),latitude:[35,240,445].map(y=>({y,value:-p.midY-(y-240)/p.scale}))};
}
export function positionAt(points:Point[],fraction:number):{point:Point;index:number;t:number}{
 const target=totalDistance(points)*Math.max(0,Math.min(1,fraction));let traversed=0;
 for(let i=1;i<points.length;i++){const length=distance(points[i-1],points[i]);if(traversed+length>=target){const t=length?(target-traversed)/length:0;let dl=points[i].longitude-points[i-1].longitude;if(dl>180)dl-=360;if(dl< -180)dl+=360;return {point:{latitude:points[i-1].latitude+(points[i].latitude-points[i-1].latitude)*t,longitude:((points[i-1].longitude+dl*t+540)%360)-180},index:i-1,t}}traversed+=length}
 return {point:points.at(-1)??{latitude:0,longitude:0},index:Math.max(0,points.length-2),t:1};
}
export const errors:Record<string,string>={
 no_usb_device:'没有发现 USB iPhone，请检查数据线、手机解锁及电脑信任。',device_connection_unavailable:'设备连接不可用，请在 Apple 设备中确认手机已连接。',select_device:'请先检查并选择 iPhone。',original_device_required:'请接回上次模拟使用的原手机，再停止并清除。',unlock_or_trust:'请解锁 iPhone，并在手机上信任这台电脑。',developer_service_unavailable:'开发组件不可用，请在环境检查中准备组件后重新连接。',developer_mode_required:'请在 iPhone 上开启开发者模式，按系统提示重启后重试。',device_timeout:'设备响应超时，未确认的会话已保留，请停止并清除。',worker_exited:'设备后台已结束，请重新连接；未确认会话需要清除。',recovery_required:'有尚未确认清除的会话，请接回原手机并停止清除。',session_save_failed:'恢复记录无法保存，本次没有开始定位。',session_remove_failed:'设备清除成功，但本机恢复记录未能移除，请重试。',invalid_gpx:'GPX 无法解析，请检查坐标、文件格式及大小（不超过 20 MB）。',route_too_large:'路线超过 20,000 个点，请先简化轨迹。',invalid_route:'路线参数无效，时长应在 5 秒至 24 小时之间。',invalid_route_speed:'速度超出支持范围，请调整时长或路线（0.18–360 km/h）。',invalid_coordinate:'经纬度无效，请输入有效数字。',invalid_route_name:'名称应为 1–80 个字符，不能包含换行或控制字符。',route_missing:'请先导入并选择一条 GPX 路线。',library_invalid:'路线库无法读取，原文件已保留。请先检查本机数据，避免覆盖。',library_save_failed:'路线库无法保存，请检查本机数据目录的权限及磁盘空间。',native_location_rejected:'手机拒绝了原生定位请求，请导出报告核对。',native_location_reply_unrecognized:'无法确认手机回复，请停止并清除后重试。',device_disconnected:'设备连接已断开，请接回原手机并停止清除。',operation_busy:'正在回放或固定定位，请先停止并清除。'
};
export function errorText(code:string):string{return errors[code]??'操作未完成，请导出报告并检查手机状态。'}
export function escapeHTML(s:string):string{return s.replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]!))}
