import {clock,parseTime,parsePace,pace,projected,axisLabels,positionAt,progress,errorText,escapeHTML,type Snapshot,type Backend,type Reply,type Request,type Point} from './model.js';
import {icon} from './icons.js';
import {PreviewBackend} from './demo.js';
type NativeWindow={minimize():Promise<void>;toggleMaximize():Promise<void>;isMaximized():Promise<boolean>;close():Promise<void>;onResized(handler:()=>void):Promise<unknown>};
declare global{interface Window{__TAURI__?:{window:{getCurrentWindow():NativeWindow};core:{invoke<T>(command:string,args?:object):Promise<T>};event:{listen(name:string,handler:(event:{payload:string})=>void):Promise<unknown>}}}}
const native=Boolean(window.__TAURI__);
const backend:Backend=native?{call:r=>window.__TAURI__!.core.invoke<Reply>('dispatch',{request:r}),importFile:()=>window.__TAURI__!.core.invoke<Reply>('import_gpx')}:new PreviewBackend();
let state:Snapshot|null=null,busy='',page='route',libraryKey='',mapKey='',deviceKey='',lastRoute='',draft=0,timingInvalid=false,polling=false;
let timingSave:Promise<boolean>=Promise.resolve(true),lastToast=0,errorOrigin='';
let invalidField:'duration'|'pace'|null=null,lastEdited:'duration'|'pace'='duration';
type RouteProgressSample={started:string;seconds:number;fraction:number;elapsed:number};
let displayedProgress:RouteProgressSample|null=null;
let clearingProgress:RouteProgressSample|null=null;
const $=<T extends HTMLElement=HTMLElement>(id:string)=>document.getElementById(id) as T;
$('app').innerHTML=`
<header class="topbar custom-titlebar" data-tauri-drag-region aria-label="应用标题栏"><div class="brand"><img src="icon.png" alt=""><span>Bifrost</span></div><span id="preview-tag" class="preview-tag" ${native?'hidden':''}>界面预览 · 不控制设备</span><div class="window-controls"><button id="window-minimize" class="window-button" aria-label="最小化" title="最小化">${icon('minimize')}</button><button id="window-maximize" class="window-button" aria-label="最大化" title="最大化">${icon('maximize')}</button><button id="window-close" class="window-button window-close" aria-label="关闭窗口" title="关闭窗口">${icon('close')}</button></div></header>
<div class="app-body"><nav class="rail" aria-label="主导航"><div>${[['route','route','路线回放'],['point','location','固定定位'],['environment','environment','环境检查'],['logs','logs','运行日志']].map(([id,i,label])=>`<button data-page="${id}" class="nav-button ${id==='route'?'selected':''}" aria-label="${label}" title="${label}">${icon(i)}</button>`).join('')}</div><div class="rail-bottom"><button id="device-trigger" class="nav-button device-trigger" popovertarget="device-panel" aria-label="iPhone 连接" aria-expanded="false" aria-controls="device-panel" title="iPhone 连接">${icon('device')}<span id="connection-dot" class="status-dot"></span></button><button data-page="help" class="nav-button" aria-label="使用说明" title="使用说明">${icon('help')}</button></div></nav>
<main><div id="device-panel" class="device-panel" popover aria-label="iPhone 连接"><div class="device-panel-heading"><h2>iPhone</h2><button class="icon-button" popovertarget="device-panel" popovertargetaction="hide" aria-label="关闭设备面板">${icon('close')}</button></div><div class="device-control"><div class="device-picker"><button id="devices" type="button" role="combobox" aria-label="选择 iPhone" aria-haspopup="listbox" aria-expanded="false" aria-controls="device-options"><span id="device-label">选择 iPhone</span>${icon('chevron')}</button><div id="device-options" role="listbox" aria-label="USB iPhone" hidden></div></div><button id="refresh" class="icon-button" title="刷新 USB 设备" aria-label="刷新 USB 设备">${icon('refresh')}</button></div><p id="device-status" role="status">尚未连接</p><div class="device-panel-actions"><button id="device-connect" class="small-button">建立连接</button><button id="header-clear" class="small-button" hidden>停止并清除</button><button id="device-environment" class="text-button">环境检查</button></div></div><div id="error-banner" class="error-banner" hidden><span id="error-text" role="alert"></span><button id="dismiss-error" class="icon-button" aria-label="关闭提示">${icon('close')}</button></div><div id="recovery-banner" class="recovery-banner" hidden><span>上次定位尚未确认清除，请接回原手机。</span><button id="recover" class="small-button">停止并清除</button></div>
<section id="route-page" class="route-page"><aside class="library"><div class="library-heading"><h2>路线</h2><button id="import" class="icon-button outlined" aria-label="导入 GPX" title="导入 GPX">${icon('add')}</button></div><div id="route-list" class="route-list"></div></aside>
<div class="workspace"><div class="workspace-heading"><h1 id="route-name">路线预览</h1><span id="route-distance" class="distance">— <small>km</small></span></div><div class="trace"><div class="trace-meta"><span id="trace-status">路线轨迹</span><span id="trace-point-count"></span></div><svg id="trace-svg" class="trace-svg" viewBox="0 0 1000 500" role="img" aria-label="所选路线轨迹"><g class="trace-grid"><path d="M100.0 35V445"/><path d="M136.25 35V445"/><path d="M172.5 35V445"/><path d="M208.75 35V445"/><path d="M245.0 35V445"/><path d="M281.25 35V445"/><path d="M317.5 35V445"/><path d="M353.75 35V445"/><path d="M390.0 35V445"/><path d="M426.25 35V445"/><path d="M462.5 35V445"/><path d="M498.75 35V445"/><path d="M535.0 35V445"/><path d="M571.25 35V445"/><path d="M607.5 35V445"/><path d="M643.75 35V445"/><path d="M680.0 35V445"/><path d="M716.25 35V445"/><path d="M752.5 35V445"/><path d="M788.75 35V445"/><path d="M825.0 35V445"/><path d="M861.25 35V445"/><path d="M897.5 35V445"/><path d="M933.75 35V445"/><path d="M970.0 35V445"/><path d="M100 35.0H970"/><path d="M100 60.625H970"/><path d="M100 86.25H970"/><path d="M100 111.875H970"/><path d="M100 137.5H970"/><path d="M100 163.125H970"/><path d="M100 188.75H970"/><path d="M100 214.375H970"/><path d="M100 240.0H970"/><path d="M100 265.625H970"/><path d="M100 291.25H970"/><path d="M100 316.875H970"/><path d="M100 342.5H970"/><path d="M100 368.125H970"/><path d="M100 393.75H970"/><path d="M100 419.375H970"/><path d="M100 445.0H970"/></g><path class="trace-axes" d="M100 35V445H970"/><g id="trace-labels"></g><path id="route-path"/><circle id="route-start" r="12"/><circle id="route-end" r="12"/><text id="route-start-text" class="endpoint-text start-text">起</text><text id="route-end-text" class="endpoint-text end-text">终</text><circle id="route-position-ring" r="10"/><circle id="route-position" r="4"/></svg><div id="map-empty" class="map-empty">${icon('route')}<p>从一条路线开始</p><span>导入 GPX，预览轨迹与回放参数</span><button id="import-empty" class="small-button">导入 GPX</button></div><div class="trace-bottom"><span id="route-start-label">起点 —</span><span id="plan-position" hidden></span><span id="route-end-label">终点 —</span></div></div></div>
<footer class="playback-deck"><div class="parameters"><div class="metrics"><label class="metric duration-metric"><span>时长</span><input id="duration" value="00:00" inputmode="numeric" spellcheck="false" autocomplete="off" aria-label="回放时长，分秒或时分秒"></label><label class="metric pace-metric"><span>配速</span><div class="unit-input"><input id="pace" value="05:00" inputmode="numeric" spellcheck="false" autocomplete="off" aria-label="每公里配速，分秒"><span>/ km</span></div></label><div class="metric speed-metric"><span>速度</span><div><strong id="speed">—</strong><span class="metric-unit">km/h</span></div></div></div><div class="parameter-bottom"><button id="reset-pace" class="text-button">${icon('reset')}重置配速</button><span id="timing-error" role="status"></span></div></div>
<div class="inline-progress" id="inline-progress" aria-hidden="true"><div class="progress-heading"><span id="progress-title">回放进度</span><span id="progress-percent">0%</span></div><div class="progress-track" id="progress-track" role="progressbar" aria-label="路线计划进度" aria-valuemin="0" aria-valuemax="100" aria-valuenow="0"><div id="progress-fill"></div></div><span id="progress-time">00:00 / 00:00</span></div><div class="primary-actions"><button id="play" class="primary-button"><span class="play-content">${icon('play')}<span class="play-label">开始回放</span></span></button><button id="environment-link" class="text-button environment-link">检查环境</button></div></footer></section>
<section id="point-page" class="aux-page" hidden><div class="page-heading"><h1>固定定位</h1><p>输入经纬度，在所选 iPhone 上设置模拟位置。</p></div><div class="coordinate-form"><label>纬度<input id="latitude" inputmode="decimal" value="" placeholder="−90 … 90" aria-label="纬度"></label><label>经度<input id="longitude" inputmode="decimal" value="" placeholder="−180 … 180" aria-label="经度"></label></div><div class="coordinate-actions"><button id="use-start" class="text-button">使用路线起点</button><button id="set-point" class="primary-button">${icon('location')}设置位置</button><button id="clear-point" class="small-button" hidden>停止并清除</button></div><p class="note">固定定位会持续到停止并清除；清除后由手机重新获取真实位置。</p></section>
<section id="environment-page" class="aux-page" hidden><div class="page-heading"><h1>环境检查</h1><p>检查 USB 设备与开发连接。</p></div><dl class="environment-list"><div><dt>USB iPhone</dt><dd id="env-phone">尚未检查</dd></div><div><dt>设备支持通道</dt><dd id="env-bridge">尚未检查</dd></div><div><dt>开发连接</dt><dd id="env-connection">尚未连接</dd></div><div><dt>待清除会话</dt><dd id="env-recovery">无</dd></div></dl><div class="button-row"><button id="scan" class="small-button">重新检查</button><button id="connect" class="primary-button">建立连接</button><button id="prepare" class="text-button">准备开发组件</button></div><p class="note">首次连接需安装 Apple 设备、解锁 iPhone 并信任电脑，开启手机开发者模式。仅在开发组件不可用时准备组件。</p></section>
<section id="logs-page" class="aux-page" hidden><div class="page-heading row-heading"><div><h1>运行日志</h1><p>设备命令结果与清除记录。</p></div><button id="export" class="small-button">${icon('export')}导出报告</button></div><div id="logs" class="logs"></div></section>
<section id="help-page" class="aux-page" hidden><div class="page-heading"><h1>Bifrost <span class="version">Windows 0.1.4</span></h1><p>路线回放与固定定位</p></div><div class="help-copy"><p>导入 GPX 后可以直接修改时长或每公里配速，两者会同步计算。路线名称可通过右侧菜单修改。</p><p>回放进度和轨迹上的位置是按计划推算，不是手机实际定位反馈。路线结束后保留模拟定位，并发送系统通知。请手动点击停止并清除，恢复真实定位。</p><p>退出前会尝试清除。若断线或清除失败，重新打开应用、接回原手机，再停止并清除。不要同时运行旧版验证工具。</p><p>路线与日志保存在本机。删除路线不修改原始 GPX；本机副本会保存在已删除路线目录。导出报告不包含设备标识与路线坐标。</p><p>首次安装、异常拔线、休眠和长时间回放仍在 Windows 实机验证中；真实定位重新获取的速度及精度取决于手机与环境。</p></div></section>
<div id="operation" class="operation" role="status" hidden><span class="spinner"></span><span id="operation-text"></span></div></main></div><div id="toast" class="toast" role="status" hidden></div>
<dialog id="rename-dialog"><form id="rename-form"><h2>重命名路线</h2><label>路线名称<input id="rename-name" maxlength="80" required autocomplete="off"></label><p id="rename-error" class="form-error"></p><div class="dialog-actions"><button type="button" id="rename-cancel" class="small-button">取消</button><button class="primary-button" type="submit">保存</button></div></form></dialog>
<dialog id="confirm-dialog"><form method="dialog"><h2 id="confirm-title"></h2><p id="confirm-copy"></p><div class="dialog-actions"><button class="small-button" value="cancel">取消</button><button class="primary-button" value="ok" id="confirm-yes">继续</button></div></form></dialog>`;

function toast(message:string){const id=++lastToast;$('toast').textContent=message;$('toast').hidden=false;setTimeout(()=>{if(lastToast===id)$('toast').hidden=true},6500)}
function showError(message:string,origin='local'){errorOrigin=origin;$('error-text').textContent=message;$('error-banner').hidden=false}
function apply(reply:Reply){if(reply.state)state=reply.state;if(!reply.ok)showError(errorText(reply.code??''));render()}
const operationText:Record<string,string>={scan:'正在检查设备…',connect:'正在建立开发连接…',start:'正在准备回放…',point:'正在设置位置…',clear:'正在停止并清除…',prepare:'正在准备开发组件，请保持 iPhone 解锁…',import:'正在导入路线…'};
async function perform(action:string,extra:Partial<Request>={}):Promise<boolean>{
 if(busy)return false;
 if(action==='clear'&&!clearingProgress&&state?.session?.kind==='route'){
  const session=state.session;
  // Preserve the already painted plan value. The same track remains mounted
  // for the whole command, including the reply render before finally.
  clearingProgress=displayedProgress?.started===session.started
   ? {...displayedProgress}
   : sampleProgress(session);
 }
 busy=action;render();
 try{const reply=await backend.call({action,...extra});apply(reply);if(reply.ok&&action==='report')toast(reply.value??'报告已导出');if(reply.ok&&action==='prepare')toast('开发组件已就绪，可重新建立连接。');return reply.ok}
 catch(e){showError(typeof e==='string'?e:'后台操作未完成，请重新打开应用并检查恢复状态。');return false}
 finally{busy='';if(action==='clear'&&!state?.recovery)clearingProgress=null;render()}
}
function navigate(value:string){page=value;for(const id of ['route','point','environment','logs','help'])$(id+'-page').hidden=id!==page;for(const button of document.querySelectorAll<HTMLButtonElement>('[data-page]')){button.classList.toggle('selected',button.dataset.page===page);button.setAttribute('aria-current',button.dataset.page===page?'page':'false')}render()}
function confirm(title:string,copy:string,yes='继续'):Promise<boolean>{const d=$<HTMLDialogElement>('confirm-dialog');$('confirm-title').textContent=title;$('confirm-copy').textContent=copy;$('confirm-yes').textContent=yes;d.returnValue='cancel';d.showModal();return new Promise(resolve=>d.addEventListener('close',()=>resolve(d.returnValue==='ok'),{once:true}))}
function disabled(id:string,value:boolean){($<HTMLButtonElement>(id)).disabled=value}
function render(){
 $('operation').hidden=!busy||(page==='route'&&busy==='clear'&&clearingProgress!==null);$('operation-text').textContent=operationText[busy]??'正在保存…';
 if(!state)return;
 const locked=Boolean(busy||state.recovery),hasRoute=Boolean(state.route),active=state.session;
 const currentDevice=state.devices.find(d=>d.id===state!.selected_device);
 const deviceLabel=(d:Snapshot['devices'][number])=>`${d.model}${d.ios==='—'?'':` · iOS ${d.ios}`}`;
 const nextDevices=JSON.stringify([state.devices,state.selected_device]);
 if(deviceKey!==nextDevices){deviceKey=nextDevices;$('device-label').textContent=currentDevice?deviceLabel(currentDevice):'选择 iPhone';$('devices').title=$('device-label').textContent??'';$('device-options').innerHTML=state.devices.map((d,i)=>`<button type="button" role="option" id="device-option-${i}" tabindex="-1" aria-selected="${d.id===state!.selected_device}" data-device="${escapeHTML(d.id)}"><span>${escapeHTML(deviceLabel(d))}</span>${d.id===state!.selected_device?icon('check'):''}</button>`).join('')}
 disabled('devices',locked||!state.devices.length);if(locked||!state.devices.length)closeDeviceOptions();
 $('device-status').textContent=active?.completed?'回放结束，待清除':active?'模拟定位中':state.recovery?'需要恢复':state.connected?'开发连接已建立':state.devices.length?'USB 已发现':'尚未连接';
 $('connection-dot').classList.toggle('connected',state.connected||Boolean(active));$('device-trigger').title=`iPhone · ${$('device-status').textContent}`;$('device-trigger').setAttribute('aria-label',`iPhone 连接：${$('device-status').textContent}`);$('device-trigger').classList.toggle('needs-recovery',state.recovery&&!active);$('header-clear').hidden=!state.recovery;disabled('header-clear',Boolean(busy));disabled('device-connect',Boolean(busy||state.recovery||!state.devices.length));$('device-connect').hidden=state.recovery;
 $('recovery-banner').hidden=!state.recovery||Boolean(active);disabled('recover',Boolean(busy));
 if(state.error){showError(errorText(state.error),'backend')}else if(errorOrigin==='backend'){$('error-banner').hidden=true;errorOrigin=''}
 const signature=JSON.stringify([state.routes.map(r=>[r.id,r.name,r.distance]),state.selected_route,locked]);
 if(signature!==libraryKey){libraryKey=signature;$('route-list').innerHTML=state.routes.length?state.routes.map(r=>`<div class="route-row ${r.id===state!.selected_route?'selected':''}"><button class="route-select" data-select="${escapeHTML(r.id)}" ${locked?'disabled':''}>${icon('route')}<span><strong>${escapeHTML(r.name)}</strong><small>${(r.distance/1000).toFixed(2)} km</small></span></button><details class="route-menu"><summary aria-label="路线操作 ${escapeHTML(r.name)}" ${locked?'inert':''}>${icon('more')}</summary><div><button data-rename="${escapeHTML(r.id)}">重命名</button><button data-delete="${escapeHTML(r.id)}">删除路线</button></div></details></div>`).join(''):'<p class="library-empty">导入一条 GPX 路线</p>'}
 $('route-name').textContent=state.route?.name??'路线预览';$('route-distance').textContent=state.route?`${(state.route.distance/1000).toFixed(2)} km`:'— km';
 if(state.selected_route!==lastRoute){lastRoute=state.selected_route;draft=state.route?.duration??0;timingInvalid=false;invalidField=null;$('timing-error').textContent='';$<HTMLInputElement>('duration').value=clock(draft);$<HTMLInputElement>('pace').value=state.route?pace(draft,state.route.distance):'—'}
 if(hasRoute&&!draft)draft=state.route!.duration;
 for(const kind of ['duration','pace'] as const){$(kind).setAttribute('aria-invalid',String(timingInvalid&&invalidField===kind));if(timingInvalid){if(invalidField!==kind&&document.activeElement!==$(kind))$<HTMLInputElement>(kind).value='—'}else if(document.activeElement!==$(kind)){$<HTMLInputElement>(kind).value=kind==='duration'?(hasRoute?clock(draft):'00:00'):(hasRoute?pace(draft,state.route!.distance):'—')}}
 $('speed').textContent=hasRoute&&draft&&!timingInvalid?((state.route!.distance/draft)*3.6).toFixed(1):'—';
 for(const id of ['import','import-empty'])disabled(id,locked||!state.library_ready);
 for(const id of ['duration','pace','reset-pace'])disabled(id,locked||!hasRoute);
 for(const id of ['refresh','scan'])disabled(id,Boolean(busy));
 disabled('connect',Boolean(busy||state.recovery||!state.devices.length));disabled('prepare',Boolean(busy||state.recovery||!state.devices.length));
 disabled('play',Boolean(busy)||(!state.recovery&&(!hasRoute||!state.devices.length||timingInvalid)));
 const play=$('play');const mode=state.recovery?'stop':'play';if(play.dataset.mode!==mode){play.dataset.mode=mode;play.innerHTML=`<span class="play-content">${icon(mode)}<span class="play-label">${state.recovery?'停止并清除':'开始回放'}</span></span>`}
 disabled('set-point',locked||!state.devices.length);disabled('use-start',locked||!hasRoute);$('clear-point').hidden=!state.recovery;disabled('clear-point',Boolean(busy));
 $('env-phone').textContent=state.devices.length?`${state.devices.length} 台 · ${state.devices.map(d=>d.model).join('、')}`:'未发现';
 $('env-bridge').textContent=!native?'预览模式':state.host?.usbmux_bridge==='reachable'?'可用':state.host?'未连接':'尚未检查';
 $('env-connection').textContent=state.connected?'已建立':'尚未建立';$('env-recovery').textContent=state.recovery?(active?.completed?'回放结束，待清除':active?'模拟会话进行中':'需连接原手机清除'):'无';
 const labels:Record<string,string>={discovery:'检查设备',connect:'开发连接',location:'定位请求',route:'计划回放',clear:'清除模拟',recovery:'恢复记录'};
 const results:Record<string,string>={enumerated:'已读取',ready:'已建立',accepted:'已接受',planned_complete:'计划结束',command_succeeded:'命令成功',error:'未完成'};
 $('logs').innerHTML=state.records.length?[...state.records].reverse().map(r=>`<div class="log-row"><time>${new Date(r.at).toLocaleTimeString('zh-CN',{hour12:false})}</time><span>${escapeHTML(labels[r.action]??r.action)}</span><span>${escapeHTML(results[r.result]??r.result)}</span><small>${escapeHTML(r.code??'')}</small></div>`).join(''):'<p class="note">尚无操作记录。</p>';
 const nextMap=state.route?.id??'';if(mapKey!==nextMap){mapKey=nextMap;drawMap()}
 updateProgress();
}
let xy:{x:number;y:number}[]=[],points:Point[]=[];
function drawMap(){
 points=state?.route?.points??[];xy=projected(points);
 $('map-empty').hidden=Boolean(xy.length);$('trace-svg').classList.toggle('has-route',Boolean(xy.length));
 $('trace-point-count').textContent=points.length?`${points.length.toLocaleString()} 个轨迹点`:'';
 const path=xy.map((p,i)=>`${i?'L':'M'}${p.x.toFixed(2)} ${p.y.toFixed(2)}`).join(' ');
 for(const id of ['route-path'])$(id).setAttribute('d',path);
 const close=xy.length&&Math.hypot(xy[0].x-xy.at(-1)!.x,xy[0].y-xy.at(-1)!.y)<28;
 for(const [i,id,p]of [[0,'route-start',xy[0]],[1,'route-end',xy.at(-1)]] as const){if(p){const x=p.x+(close?(i===0?-14:14):0);$(id).setAttribute('cx',String(x));$(id).setAttribute('cy',String(p.y));$(id+'-text').setAttribute('x',String(x));$(id+'-text').setAttribute('y',String(p.y));}}
 const axis=axisLabels(points);$('trace-labels').innerHTML=axis.longitude.map((p,i)=>`<text x="${p.x}" y="471" text-anchor="${i===0?'start':i===2?'end':'middle'}">${p.value.toFixed(4)}°</text>`).join('')+axis.latitude.map(p=>`<text x="87" y="${p.y}" text-anchor="end" dominant-baseline="middle">${p.value.toFixed(4)}°</text>`).join('');
 $('route-start-label').textContent=points.length?`起点 ${points[0].latitude.toFixed(5)}, ${points[0].longitude.toFixed(5)}`:'起点 —';
 $('route-end-label').textContent=points.length?`终点 ${points.at(-1)!.latitude.toFixed(5)}, ${points.at(-1)!.longitude.toFixed(5)}`:'终点 —';
}
function sampleProgress(session:NonNullable<Snapshot['session']>):RouteProgressSample{
 const value=progress(session);
 return {started:session.started,seconds:session.seconds,fraction:value.fraction,elapsed:Math.min(value.elapsed,session.seconds)};
}
function updateProgressDisplay():RouteProgressSample|null{
 const session=state?.session;
 if(busy!=='clear'&&!state?.recovery)clearingProgress=null;
 const clearing=busy==='clear'&&clearingProgress!==null;
 const uncertain=busy!=='clear'&&clearingProgress!==null;
 const sample=clearingProgress??(session?.kind==='route'?sampleProgress(session):null);
 const panel=$('inline-progress');
 panel.classList.toggle('visible',sample!==null);
 panel.setAttribute('aria-hidden',String(sample===null));
 if(!sample){displayedProgress=null;return null}
 displayedProgress=sample;
 $('progress-title').textContent=clearing?'正在清除…':uncertain?'清除待确认':'回放进度';
 $('progress-percent').style.visibility=clearing||uncertain?'hidden':'visible';
 $('progress-percent').textContent=`${Math.floor(sample.fraction*100)}%`;
 $('progress-fill').style.width=`${sample.fraction*100}%`;
 $('progress-time').textContent=`${clock(sample.elapsed)} / ${clock(sample.seconds)}`;
 const track=$('progress-track');
 track.setAttribute('aria-label',clearing?'正在清除…':uncertain?'清除待确认':'路线计划进度');
 if(clearing||uncertain){track.removeAttribute('aria-valuenow');track.setAttribute('aria-valuetext',clearing?'等待清除命令返回':'请停止并清除后重试')}
 else{track.setAttribute('aria-valuenow',String(Math.floor(sample.fraction*100)));track.removeAttribute('aria-valuetext')}
 return sample;
}
function updateProgress(){
 const displayed=updateProgressDisplay();
 const sample=state?.session?.kind==='route'||busy==='clear'?displayed:null;
 $('trace-status').textContent=sample?'计划位置':'路线轨迹';$('plan-position').hidden=!sample;
 for(const id of ['route-position','route-position-ring'])$(id).classList.toggle('visible',Boolean(sample&&xy.length));
 if(!sample||!points.length)return;
 const loc=positionAt(points,sample.fraction),a=xy[loc.index],b=xy[loc.index+1]??a;
 for(const id of ['route-position','route-position-ring']){$(id).setAttribute('cx',String(a.x+(b.x-a.x)*loc.t));$(id).setAttribute('cy',String(a.y+(b.y-a.y)*loc.t))}
 $('plan-position').textContent=`计划位置 ${loc.point.latitude.toFixed(5)}, ${loc.point.longitude.toFixed(5)}`;
}
function timingInput(kind:'duration'|'pace'){
 if(!state?.route)return;
 lastEdited=kind;
 const value=kind==='duration'?parseTime($<HTMLInputElement>('duration').value):parsePace($<HTMLInputElement>('pace').value);
 const seconds=value===null?null:kind==='pace'?Math.round(value*state.route.distance/1000):value;
 timingInvalid=seconds===null||seconds<5||seconds>86400;
 invalidField=timingInvalid?kind:null;
 $('timing-error').textContent=timingInvalid?(kind==='duration'?'请输入有效时长（00:00）':'请输入有效配速（05:00）'):'';
 $(kind).setAttribute('aria-invalid',String(timingInvalid));
 if(!timingInvalid)draft=seconds!;
 render();
}
function saveTiming(){if(timingInvalid||!state?.route)return;const id=state.route.id,seconds=draft,source=lastEdited;timingSave=(async()=>{try{const reply=await backend.call({action:'duration',id,seconds});if(!reply.ok&&state?.route?.id===id&&draft===seconds){timingInvalid=true;invalidField=source}apply(reply);return reply.ok}catch{showError('参数保存失败，请重试。');return false}})()}
for(const kind of ['duration','pace'] as const){$(kind).addEventListener('input',()=>timingInput(kind));$(kind).addEventListener('change',()=>{timingInput(kind);saveTiming()});$(kind).addEventListener('keydown',e=>{if(e.key==='Enter')$(kind).blur()})}
document.querySelectorAll<HTMLElement>('[data-page]').forEach(b=>b.addEventListener('click',()=>navigate(b.dataset.page!)));
for(const id of ['refresh','scan'])$(id).onclick=()=>void perform('scan');
function closeDeviceOptions(focus=false){$('device-options').hidden=true;$('devices').setAttribute('aria-expanded','false');if(focus)$('devices').focus()}
function openDeviceOptions(index?:number){if($<HTMLButtonElement>('devices').disabled)return;$('device-options').hidden=false;$('devices').setAttribute('aria-expanded','true');const options=[...document.querySelectorAll<HTMLButtonElement>('#device-options [role=option]')];const selected=options.findIndex(b=>b.getAttribute('aria-selected')==='true');options[index??Math.max(0,selected)]?.focus()}
$('devices').onclick=()=>{$('device-options').hidden?openDeviceOptions():closeDeviceOptions(true)};
$('device-options').onclick=e=>{const button=(e.target as HTMLElement).closest<HTMLButtonElement>('[data-device]');if(button){closeDeviceOptions(true);void perform('select_device',{id:button.dataset.device})}};
for(const id of ['devices','device-options'])$(id).addEventListener('keydown',event=>{const e=event as KeyboardEvent;if(e.key==='Escape'&&!$('device-options').hidden){e.preventDefault();e.stopPropagation();closeDeviceOptions(true);return}if(e.key==='Tab'){closeDeviceOptions();return}if(!['ArrowDown','ArrowUp','Home','End'].includes(e.key))return;e.preventDefault();const options=[...document.querySelectorAll<HTMLButtonElement>('#device-options [role=option]')];if(!options.length)return;const i=options.indexOf(document.activeElement as HTMLButtonElement);const next=e.key==='Home'?0:e.key==='End'?options.length-1:e.key==='ArrowDown'?(i+1)%options.length:(i<=0?options.length:i)-1;openDeviceOptions(next);options[next].scrollIntoView({block:'nearest'})});
 document.addEventListener('pointerdown',e=>{if(!(e.target as Element).closest('.device-picker'))closeDeviceOptions()});
$('connect').onclick=()=>void perform('connect');
$('prepare').onclick=async()=>{if(await confirm('准备开发组件','将下载并挂载与手机匹配的开发镜像，可能耗时并占用磁盘。请保持手机解锁。','准备组件'))await perform('prepare')};
$('play').onclick=async()=>{if(state?.recovery){await perform('clear');return}if(timingInvalid)return;if(!await timingSave)return;await perform('start')};
for(const id of ['header-clear','recover','clear-point'])$(id).onclick=()=>void perform('clear');
$('environment-link').onclick=()=>navigate('environment');
$('reset-pace').onclick=()=>{if(!state?.route)return;draft=Math.max(5,Math.round(state.route.distance/1000*300));timingInvalid=false;$('timing-error').textContent='';render();saveTiming()};
async function importFile(){if(busy||state?.recovery)return;busy='import';render();try{const reply=await backend.importFile();if(!reply.cancelled)apply(reply)}catch(e){showError(typeof e==='string'?e:'GPX 导入失败，请检查文件。')}finally{busy='';render()}}
$('import').onclick=()=>void importFile();$('import-empty').onclick=()=>void importFile();
let renameID='';
$('route-list').onclick=async e=>{
 const el=(e.target as HTMLElement).closest<HTMLButtonElement>('button');if(!el||busy||state?.recovery)return;
 if(el.dataset.select){await timingSave;await perform('select_route',{id:el.dataset.select})}
 if(el.dataset.rename){renameID=el.dataset.rename;$<HTMLInputElement>('rename-name').value=state?.routes.find(r=>r.id===renameID)?.name??'';$('rename-error').textContent='';$<HTMLDialogElement>('rename-dialog').showModal();$<HTMLInputElement>('rename-name').select()}
 if(el.dataset.delete&&await confirm('删除路线？','将从路线库移除这条路线，原始 GPX 文件不变，本机副本会保留。','删除路线'))await perform('delete',{id:el.dataset.delete});
};
$('rename-cancel').onclick=()=>$<HTMLDialogElement>('rename-dialog').close();
$('rename-form').onsubmit=async e=>{e.preventDefault();const name=$<HTMLInputElement>('rename-name').value.trim();if(!name||[...name].length>80||/[\u0000-\u001f\u007f]/.test(name)){$('rename-error').textContent='名称为 1–80 个字符，不能包含控制字符。';return}if(await perform('rename',{id:renameID,name}))$<HTMLDialogElement>('rename-dialog').close()};
$('use-start').onclick=()=>{const p=state?.route?.points?.[0];if(p){$<HTMLInputElement>('latitude').value=p.latitude.toFixed(6);$<HTMLInputElement>('longitude').value=p.longitude.toFixed(6)}};
$('set-point').onclick=()=>{const lat=$<HTMLInputElement>('latitude').value.trim(),lon=$<HTMLInputElement>('longitude').value.trim();const latitude=Number(lat),longitude=Number(lon);if(!lat||!lon||!Number.isFinite(latitude)||!Number.isFinite(longitude)||Math.abs(latitude)>90||Math.abs(longitude)>180){showError('请输入有效经纬度：纬度 −90 至 90，经度 −180 至 180。');return}void perform('point',{point:{latitude,longitude}})};
$('export').onclick=()=>void perform('report');
$('dismiss-error').onclick=()=>{$('error-banner').hidden=true;void backend.call({action:'dismiss_error'}).then(reply=>{if(reply.state)state=reply.state})};
if(native)void window.__TAURI__!.event.listen('shutdown-error',async e=>{showError(e.payload);if(await confirm('尚未确认清除','恢复记录已保留。你可以接回原手机重试；若现在退出，手机可能仍在模拟，重新打开后需先停止并清除。','保留记录并退出'))await window.__TAURI__!.core.invoke('exit_unconfirmed')});
navigate('route');
void(async()=>{try{apply(await backend.call({action:'state'}));}catch(e){showError(typeof e==='string'?e:'无法启动设备后台，请确认旧验证工具已关闭。')}})();
// A small, deterministic paint step keeps the bar smooth without a width transition
// that could continue moving after we freeze the displayed value.
setInterval(updateProgressDisplay,100);
setInterval(async()=>{updateProgress();if(busy||polling)return;polling=true;try{apply(await backend.call({action:'state'}))}catch(e){showError(typeof e==='string'?e:'设备后台连接中断，请重新打开应用。')}finally{polling=false}},500);

// Use close(), not destroy(): the Rust CloseRequested handler still clears first.
const nativeWindow=native?window.__TAURI__!.window.getCurrentWindow():null;
async function syncMaximize(){if(!nativeWindow)return;const maximized=await nativeWindow.isMaximized();const b=$('window-maximize');b.innerHTML=icon(maximized?'restore':'maximize');b.setAttribute('aria-label',maximized?'还原':'最大化');b.title=maximized?'还原':'最大化'}
$('window-minimize').onclick=()=>{if(nativeWindow)void nativeWindow.minimize().catch(()=>showError('无法最小化窗口，请重试。'));else toast('界面预览模式，窗口按钮需在 App 中使用。')};
$('window-maximize').onclick=()=>{if(nativeWindow)void nativeWindow.toggleMaximize().then(syncMaximize).catch(()=>showError('无法调整窗口，请重试。'));else toast('界面预览模式，窗口按钮需在 App 中使用。')};
$('window-close').onclick=()=>{if(nativeWindow)void nativeWindow.close().catch(()=>showError('无法关闭窗口，请先停止并清除后重试。'));else toast('界面预览模式，窗口按钮需在 App 中使用。')};
if(nativeWindow){void syncMaximize().catch(()=>{});void nativeWindow.onResized(()=>{void syncMaximize().catch(()=>{})})}

$('device-connect').onclick=()=>void perform('connect');
$('device-environment').onclick=()=>{ $('device-panel').hidePopover();navigate('environment') };
$('device-panel').addEventListener('beforetoggle',event=>{const open=(event as ToggleEvent).newState==='open';if(!open)closeDeviceOptions();$('device-trigger').setAttribute('aria-expanded',String(open));$('device-trigger').classList.toggle('selected',open)});
