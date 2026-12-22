import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, rmSync, readFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { community } from '../community.mjs'
import { createVoices } from '../voices.mjs'
import { regionalHalls } from '../temples.js'
import { gardens } from '../guide.js'
import { installDirectory, initialDirectory } from '../directory.js'
import { figureFor } from '../figures.js'

const owner = { user: { scope: -1, id: 'platform_super:1', name: '测试管理员' } }
const staff = { user: { scope: -2, id: 'operator:2', name: '运营' } }
const visitor = { user: { scope: null, id: 'customer:7', name: '测试访客' } }
function open(t, file = ':memory:') {
  const db = community(
    file,
    Date.now,
    createVoices({}),
    () => {},
    { platform: {} },
    () => ({ branch: 1 }),
    () => [],
  )
  t.after(() => db.close())
  return (action, data = {}, actor = owner) => db.handle({ site: 21, ...data, action }, '', undefined, actor)
}
test('分开待审、公开、举报、还愿与已处理反馈，私密心愿不返回', (t) => {
  const call = open(t)
  const post = (visibility) => call('post', { visibility, body: 'sample-' + visibility, kind: '心愿' }, visitor).id
  const id = post('pending')
  post('private')
  post('link')
  assert.equal(call('opsHome').rooms.length, 8)
  assert.equal(call('opsRecords').posts.length, 1)
  assert.ok(call('opsRecords').posts[0].created)
  call('opsReview', { id, status: 'public' })
  assert.equal(call('opsHome').rooms[0].pending, 0)
  assert.equal(call('opsRecords').posts.length, 0)
  call('report', { id }, visitor)
  assert.equal(call('opsRecords', { mode: 'reported' }).posts.length, 1)
  call('opsReview', { id, status: 'clear', note: '已经核实' })
  assert.equal(call('opsHome').rooms[0].reports, 0)
  call('resolve', { id, gratitude: '感恩' }, visitor)
  assert.equal(call('opsRecords', { mode: 'finished' }).posts.length, 1)
  assert.throws(() => call('opsReview', { id, status: 'hidden' }))
  call('opsReview', { id, status: 'hidden', note: '示例原因' })
  assert.equal(call('opsRecords', { mode: 'public' }).posts.length, 0)
  call('feedback', { body: '意见' }, visitor)
  call('opsFeedback', { id: call('opsRecords').feedback[0].id, note: '已记录' })
  assert.equal(call('opsHome').rooms[0].feedback, 0)
  assert.equal(JSON.stringify(call('opsGovern')).includes('sample-private'), false)
})
test('授权按分区、生效岗位与操作分开校验，撤销即时生效', (t) => {
  const call = open(t)
  assert.throws(() => call('opsHome', {}, visitor))
  assert.equal(call('opsAccess', {}, staff).granted, false)
  call('opsGrant', { account: '2', job: 'events' })
  assert.equal(call('opsHome', {}, staff).rooms.length, 1)
  assert.throws(() => call('opsRecords', { site: 22 }, staff))
  assert.throws(() => call('opsGovern', {}, staff))
  assert.throws(() => call('directory', {}, staff))
  assert.throws(() => call('opsMetrics', {}, staff))
  assert.throws(() => call('opsLedger', {}, staff))
  assert.throws(() => call('opsReview', { id: 'none', status: 'public' }, staff))
  assert.deepEqual(call('opsRecords', {}, staff).feedback, [])
  const event = { title: '新年', start: '2030-02-02T10:00', open: true, capacity: 2, hall: 'h21-0' }
  const { id } = call('opsEvent', event, staff)
  assert.equal(call('open', {}, visitor).events[0].hall, 'h21-0')
  call('enroll', { id, alias: '演示' }, visitor)
  call('enroll', { id, alias: '访客' }, visitor)
  assert.throws(() => call('opsEvent', { ...event, id, capacity: 1 }, staff))
  call('opsEvent', { ...event, id, title: '共修' }, staff)
  assert.equal(call('opsHome', {}, staff).rooms[0].applications, 2)
  call('opsRoster', { id: call('opsRecords', {}, staff).roster[0].id, status: '确认' }, staff)
  assert.equal(call('opsHome', {}, staff).rooms[0].applications, 1)
  call('opsToggle', { id, open: false }, staff)
  assert.equal(call('open', {}, visitor).events.length, 0)
  call('opsGrant', { account: '2', job: 'remove' })
  assert.throws(() => call('opsHome', {}, staff))
  assert.equal(call('opsRecords', { site: 0 }).archive.length, 21)
  assert.throws(() => call('opsEvent', { ...event, site: 0 }))
})
test('上传网格必须是合法的有高度的二进制 STL', (t) => {
  const call = open(t)
  assert.throws(() => call('uploadModel', { title: '伪造', file: 'AA==' }))
  const file = Buffer.alloc(134)
  file.writeUInt32LE(1, 80)
  file.writeFloatLE(1, 108)
  file.writeFloatLE(1, 124)
  const { id } = call('uploadModel', { title: '样例', file: file.toString('base64') })
  assert.equal(call('model', { id }).file, file.toString('base64'))
  assert.ok(call('directory').models.some((m) => m.id === id))
})
test('场地、殿堂、造像、文案、支付和版本按同一批次发布，回退保护历史编号', (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'wx-publish-'))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const call = open(t, join(dir, 'test.sqlite'))
  const policy = () => JSON.parse(readFileSync(join(dir, 'published/checkout.json'), 'utf8'))
  const { config, stamp } = call('directory')
  assert.deepEqual(
    [config.regions.length, config.venues.length, config.halls.length, config.products.length],
    [7, 12, 22, 23],
  )
  const initial = structuredClone(config)
  const tea = config.products.find((p) => p.sku === 'tea')
  tea.amountCents = 200
  tea.venues = ['v-new']
  config.regions.push({ ...config.regions[0], id: 'region-new', title: '新地区', zone: 'Asia/Tokyo' })
  config.venues.push({ ...config.venues[0], id: 'v-new', title: '新场地', region: 'region-new' })
  config.rooms.push({ ...config.rooms[0], site: 29, title: '新分区', region: 'region-new' })
  config.halls.push({ ...config.halls[0], id: 'h-new', title: '新殿堂', site: 29, venue: 'v-new' })
  config.figures.push({ ...config.figures[0], id: 'f-new', hall: 'h-new', title: '新主尊' })
  config.translations.push({ target: 'h-new', lang: 'en', title: 'Hall' })
  config.banners.push({
    id: 'notice',
    title: '公告',
    sort: 0,
    enabled: true,
    venue: 'v-new',
    text: '新消息',
    start: 1,
    end: 2000000000000,
  })
  const draft = call('saveDraft', { stamp, config })
  assert.equal(policy().version, 1)
  assert.equal(policy().slots.length, 22)
  assert.throws(() => call('saveDraft', { stamp, config }))
  call('publishVersion', { stamp: draft.stamp, note: '部署测试' })
  assert.equal(policy().version, 2)
  assert.equal(policy().products.find((p) => p.sku === 'tea').amountCents, 200)
  assert.equal(figureFor(29, 0).name, '新主尊')
  assert.equal(regionalHalls.flat().length, 23)
  installDirectory(config, 'en')
  assert.equal(figureFor(29, 0).place, 'Hall')
  assert.equal(gardens[29].zone, 'Asia/Tokyo')
  const next = call('restoreVersion', { stamp: '2', id: 1 })
  call('publishVersion', { stamp: next.stamp, note: '回退测试' })
  assert.equal(policy().version, 3)
  assert.equal(policy().slots.find((s) => s.site === 29).enabled, false)
  assert.equal(regionalHalls.flat().length, 22)
  assert.throws(() => call('saveDraft', { stamp: '3', config: initial }))
  const bad = structuredClone(call('directory').config)
  bad.halls[0].title = '<invalid>'
  assert.throws(() => call('saveDraft', { stamp: '3', config: bad }))
})
