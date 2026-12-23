// Compare the actual rendered bar pixels in one mounted browser view. The
// isolated Tauri fixture supplies acknowledgements without any device commands.
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {resolve,extname,sep} from 'node:path';
import {fileURLToPath} from 'node:url';
import {chromium} from 'playwright-core';

const ui=fileURLToPath(new URL('../ui/',import.meta.url));
const output=process.env.BIFROST_PROGRESS_CAPTURE;
const types={'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.ttf':'font/ttf'};
const server=createServer(async(req,res)=>{
 try{
  const pathname=decodeURIComponent(new URL(req.url,'http://localhost').pathname);
  const file=resolve(ui,pathname==='/'?'index.html':'.'+pathname);
  if(!file.startsWith(resolve(ui)+sep)){res.writeHead(403).end();return}
  const data=await readFile(file);res.writeHead(200,{'Content-Type':types[extname(file)]??'application/octet-stream'}).end(data);
 }catch{res.writeHead(404).end()}
});
await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',resolve)});
const url=`http://127.0.0.1:${server.address().port}`;
let browser;
try{
 const executablePath=process.env.BIFROST_BROWSER;
 browser=await chromium.launch(executablePath?{headless:true,executablePath}:{headless:true,channel:'msedge'});
 if(output)await mkdir(output,{recursive:true});
 for(const [width,height,motion] of [[1280,800,'no-preference'],[1080,700,'reduce']]){
  const page=await browser.newPage({viewport:{width,height},reducedMotion:motion});
  const errors=[];page.on('pageerror',e=>errors.push(e.message));
  await page.clock.install({time:new Date('2026-01-01T00:00:00Z')});
  await page.addInitScript(()=>{
   const route={id:'test',name:'合成测试路线',distance:300,duration:120,points:[{latitude:31.23,longitude:121.47},{latitude:31.2327,longitude:121.47}]};
   const state={version:'0.1.4',devices:[{id:'synthetic',model:'演示 iPhone',ios:'—'}],selected_device:'synthetic',connected:true,recovery:false,session:null,routes:[route],selected_route:route.id,route,host:null,records:[],error:'',library_ready:true};
   window.__TAURI__={window:{getCurrentWindow:()=>({isMaximized:async()=>false,onResized:async()=>()=>{}})},event:{listen:async()=>()=>{}},core:{invoke:async(command,args)=>{
    assertFixture(command==='dispatch');
    const action=args.request.action;
    if(action==='start'){state.recovery=true;state.session={kind:'route',started:new Date().toISOString(),seconds:120};state.error=''}
    if(action==='duration')route.duration=args.request.seconds;
    if(action==='clear'){
     const success=await new Promise(resolve=>{window.completeTestClear=resolve});
     state.session=null;
     state.recovery=!success;
     state.error=success?'':'device_timeout';
     return {ok:success,code:state.error,state:structuredClone(state)};
    }
    return {ok:true,state:structuredClone(state)};
   }}};
   function assertFixture(condition){if(!condition)throw new Error('Unexpected command in synthetic fixture')}
  });
  await page.goto(url);await page.evaluate(()=>document.fonts.ready);
  await page.locator('#route-name').filter({hasText:'合成测试路线'}).waitFor();
  assert.ok(await page.locator('#route-page').isVisible());
  assert.equal(await page.locator('[data-page=route]').getAttribute('aria-current'),'page');
  await page.locator('[data-page=environment]').click();assert.ok(await page.locator('#environment-page').isVisible());
  await page.reload();await page.locator('#route-name').filter({hasText:'合成测试路线'}).waitFor();
  assert.ok(await page.locator('#route-page').isVisible());
  assert.ok(await page.locator('#environment-page').isHidden());
  const idleButton=await page.locator('#play').boundingBox();
  await page.locator('#play').click();await page.locator('#inline-progress.visible').waitFor();
  await page.clock.runFor(45100);
  await new Promise(resolve=>setTimeout(resolve,300));
  // Pause the synthetic timer before measuring, just as a click freezes the
  // current rendered sample. No replacement or animation of track pixels.
  await page.clock.pauseAt(new Date(await page.evaluate(()=>Date.now())+100));
  await page.evaluate(()=>{window.originalTrack=document.getElementById('progress-track')});
  const track=page.locator('#progress-track');
  const before=await track.screenshot();const geometry=await track.boundingBox();
  const beforeTime=await page.locator('#progress-time').textContent();
  assert.ok(parseInt(await page.locator('#progress-percent').textContent(),10)>0);
  assert.deepEqual(await page.locator('#play').boundingBox(),idleButton);
  if(output)await page.screenshot({path:resolve(output,`${width}-playback.png`)});
  await page.locator('#play').click({force:true});
  assert.equal(await page.locator('#progress-title').textContent(),'正在清除…');
  assert.ok(await page.locator('#operation').isHidden());
  assert.equal(await page.evaluate(()=>window.originalTrack===document.getElementById('progress-track')),true);
  assert.deepEqual(await track.boundingBox(),geometry);
  assert.deepEqual(await track.screenshot(),before,'track pixels must be identical when clearing starts');
  assert.equal(await page.locator('#progress-time').textContent(),beforeTime);
  await page.clock.runFor(1200);
  assert.deepEqual(await track.boundingBox(),geometry);
  assert.deepEqual(await track.screenshot(),before,'track pixels must remain frozen during clear');
  assert.equal(await page.locator('#progress-time').textContent(),beforeTime);
  if(output){await page.screenshot({path:resolve(output,`${width}-clearing.png`)});await writeFile(resolve(output,`${width}-track.png`),before)}
  await page.evaluate(()=>window.completeTestClear(true));
  await page.clock.runFor(20);
  assert.equal(await page.locator('#inline-progress').getAttribute('aria-hidden'),'true');
  assert.equal(await page.locator('#play').textContent(),'开始回放');
  assert.deepEqual(await page.locator('#play').boundingBox(),idleButton);
  await new Promise(resolve=>setTimeout(resolve,300));
  assert.equal(await page.locator('#inline-progress').evaluate(el=>getComputedStyle(el).opacity),'0');
  if(output)await page.screenshot({path:resolve(output,`${width}-cleared.png`)});
  await page.locator('#play').click({force:true});await page.clock.runFor(500);
  await page.locator('#play').click({force:true});
  await page.evaluate(()=>window.completeTestClear(false));await page.clock.runFor(20);
  assert.ok(await page.locator('#recovery-banner').isVisible());assert.ok(await page.locator('#error-banner').isVisible());
  assert.equal(await page.locator('#play').textContent(),'停止并清除');assert.ok(await page.locator('#play').isEnabled());
  assert.equal(await page.locator('#progress-title').textContent(),'清除待确认');
  assert.equal(await page.locator('#inline-progress').getAttribute('aria-hidden'),'false');
  await page.locator('#play').click({force:true});assert.equal(await page.locator('#progress-title').textContent(),'正在清除…');
  await page.evaluate(()=>window.completeTestClear(true));await page.clock.runFor(20);
  assert.equal(await page.locator('#inline-progress').getAttribute('aria-hidden'),'true');
  assert.deepEqual(errors,[]);
  await page.close();
  console.log(`PASS ${width}×${height} (${motion}): cold route startup, same mounted track/identical pixels before and during clear, held time, fade, retry after failure`);
 }
}finally{await browser?.close();await new Promise(resolve=>server.close(resolve))}
