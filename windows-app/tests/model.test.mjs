import test from 'node:test';import assert from 'node:assert/strict';
import {parseTime,parsePace,clock,pace,distance,progress,projected,positionAt,escapeHTML} from '../ui/model.js';
test('duration and pace preserve input rules and units',()=>{
 assert.equal(parseTime('02:00'),120);assert.equal(parseTime('1:02:03'),3723);assert.equal(parseTime('120'),120);
 for(const x of ['0','00:99','-10','NaN','24:00:01','12:2:99'])assert.equal(parseTime(x),null);
 assert.equal(parsePace('05:00'),300);assert.equal(parsePace('5:60'),null);assert.equal(pace(120,400),'05:00');assert.equal(clock(3723),'1:02:03');
});
test('geodesic progress and projection handle antimeridian',()=>{
 const points=[{latitude:0,longitude:179.9},{latitude:0,longitude:-179.9}];
 assert.ok(distance(...points)>22000&&distance(...points)<23000);
 const p=positionAt(points,.5).point;assert.ok(Math.abs(Math.abs(p.longitude)-180)<.001);
 const xy=projected(points);assert.ok(xy.every(p=>p.x>=100&&p.x<=970&&Number.isFinite(p.y)));
});
test('plan progress clamps and route names are escaped',()=>{
 const s={kind:'route',started:new Date(100000).toISOString(),seconds:120};
 assert.equal(progress(s,90000).fraction,0);assert.equal(progress(s,160000).fraction,.5);assert.equal(progress(s,999999).fraction,1);
 assert.equal(escapeHTML('<img src="x">'), '&lt;img src=&quot;x&quot;&gt;');
});
