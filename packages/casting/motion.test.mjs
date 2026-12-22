import test from 'node:test'
import assert from 'node:assert/strict'
import {shakeDetector, watchShake} from './motion.ts'

test('requires opposite strokes, releases after real stillness, suppresses residual motion after tap', () => {
  const {sample, suppress} = shakeDetector()
  const push = (x,at,y=0,z=0) => sample({x,y,z},at)
  assert.equal(push(12,0),false)
  assert.equal(push(-14,32),false)
  assert.equal(push(0,128,14),false)
  assert.equal(push(0,700,-14),false)
  assert.equal(push(0,780,12),true)
  for(let t=820;t<2600;t+=50) assert.equal(push(0,t,0,t%100===20?-16:16),false)
  assert.equal(push(0,3100,0,12),false)
  assert.equal(push(0,3200,0,-11),true)
  suppress(5000)
  assert.equal(push(12,5100),false)
  assert.equal(push(-12,5180),false)
  for(let t=6500;t<9000;t+=50) assert.equal(push(Math.sin(t)*3,t,2,2),false)
})

function sensor(t, requestPermission) {
  const source = new EventTarget()
  const frame = new EventTarget()
  const doc = new EventTarget()
  let now = 0, expires
  t.mock.method(performance,'now',()=>now)
  Object.assign(source, {DeviceMotionEvent:{requestPermission},isSecureContext:true})
  Object.assign(frame, {parent:source,frameElement:{},setTimeout(fn){expires=fn;return 1},clearTimeout(){expires=undefined}})
  globalThis.window = frame
  globalThis.document = doc
  t.after(()=>{delete globalThis.window;delete globalThis.document})
  let count = 0, status
  const control = watchShake(()=>count++,s=>status=s)
  function emit(x,at) {
    now = at
    source.dispatchEvent(Object.assign(new Event('devicemotion'), {accelerationIncludingGravity:{x,y:0,z:9.8}}))
  }
  return {control, doc, emit, get status(){return status}, get count(){return count}, expire(){expires?.()}}
}

test('top-level sensor in a hosted frame handles gravity, visibility and cleanup', async t => {
  const s=sensor(t,async ()=>'granted')
  s.emit(15,0)
  await s.control.start()
  assert.equal(s.status,'waiting')
  s.emit(0,100);s.emit(14,170);s.emit(-10,275)
  assert.equal(s.status,'ready')
  assert.equal(s.count,1)
  s.doc.hidden=true
  s.doc.dispatchEvent(new Event('visibilitychange'))
  assert.equal(s.status,'off')
  s.doc.hidden=false
  s.emit(0,2000);s.emit(-12,2080);s.emit(13,2200)
  assert.equal(s.count,1)
})
test('stale iOS grant cannot rearm a closed panel',async t=>{
  let resolve
  const s=sensor(t,()=>new Promise(r=>resolve=r))
  const start=s.control.start()
  assert.equal(s.status,'asking')
  s.control.stop()
  resolve('granted')
  await start
  s.emit(0,50);s.emit(15,150);s.emit(-15,250)
  assert.equal(s.status,'off')
  assert.equal(s.count,0)
})
test('denial, insecure contexts and absent sensor data leave a manual fallback',async t=>{
  const s=sensor(t,async ()=>'denied')
  await s.control.start()
  assert.equal(s.status,'denied')
  window.parent.DeviceMotionEvent={}
  await s.control.start()
  s.expire()
  assert.equal(s.status,'unavailable')
  window.parent.isSecureContext=false
  await s.control.start()
  assert.equal(s.status,'unavailable')
  assert.equal(s.count,0)
})
