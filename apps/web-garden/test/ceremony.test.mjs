import test from 'node:test'
import assert from 'node:assert/strict'
import { gardens, lines, layouts, menuLanguages } from '../guide.js'
import { slipAction } from '../slips.js'
import { label } from '../labels.js'
import { cityWeather, conditions } from '../weather.mjs'
import { bellListener, liveOrders, reminderCalendar, validCatalog } from '../courtyard-feed.js'
import { offeringForm, resumePrayer } from '../rites.js'
import { practiceJournal } from '../journey.js'

test('七地区的日签都能找到有效动作，不走到已经移除的殿位', () => {
  for (const places of layouts.slice(21)) {
    for (let i = 0; i < lines.length; i++) {
      const action = slipAction(i, places)
      if (action.startsWith('go:')) assert.ok(!places[Number(action.split(':')[1])].hidden)
      else assert.ok(['book', 'memory', 'meditate', 'gardens'].includes(action))
    }
  }
  assert.equal(slipAction(0, layouts[23]), 'book')
  assert.equal(slipAction(8, layouts[28]), 'memory')
})
test('主要祈愿入口覆盖十一种界面语言，正文不被当成翻译键', () => {
  for (let locale = 1; locale < menuLanguages.length; locale++) {
    for (const key of [
      '返回首页',
      '首页',
      '挂许愿灯',
      '祈福钟',
      '上高香',
      '供奉供品',
      '修行回顾',
      '共修小组',
      '护持名录',
      '分享日签',
    ]) {
      const text = label(key, locale)
      assert.ok(text.length)
      if (locale >= 2) assert.notEqual(text, key)
    }
    assert.equal(label('写给春天的一封信', locale), '写给春天的一封信')
  }
})
test('同城天气合并并发，过期更新，网络不可用不编造气温', async () => {
  let n = 0,
    clock = 0
  const forecast = cityWeather(
    async (url) => {
      n++
      assert.equal(url.hostname, 'api.open-meteo.com')
      assert.deepEqual([...url.searchParams.keys()], ['latitude', 'longitude', 'current'])
      return { ok: true, json: async () => ({ current: { temperature_2m: 13.8, weather_code: 65, is_day: 0 } }) }
    },
    () => clock,
  )
  const [x, y] = await Promise.all([forecast('杭州'), forecast('杭州')])
  assert.deepEqual(x, y)
  assert.deepEqual(x, { city: '杭州', label: '雨', temperature: 14, weather: 1, night: true })
  assert.equal(n, 1)
  clock = 900001
  await forecast('杭州')
  assert.equal(n, 2)
  for (const garden of gardens.slice(21)) assert.ok(await forecast(garden.chapels[0].city))
  assert.deepEqual(conditions(73), ['雪', 2])
  assert.equal(await forecast('其他地点'), undefined)
  assert.equal(await cityWeather(async () => ({ ok: false }))('庆州'), undefined)
})
test('祈福钟首次进场静默，新事件一次，过期和其他渠道的权益不展示', () => {
  const hear = bellListener()
  const old = { category: 'bell', id: 'old', paid: 2 }
  const current = { category: 'bell', id: 'now', paid: 8 }
  assert.deepEqual(hear({ now: 4, displays: [old] }), [])
  assert.deepEqual(hear({ now: 8, displays: [old, current] }), [current])
  assert.deepEqual(hear({ now: 9, displays: [current] }), [])
  assert.deepEqual(hear({ now: 120, displays: [{ ...current, id: 'late' }] }), [])
  const order = { status: 'paid', mode: 'mock', expires: 120 }
  assert.deepEqual(
    liveOrders([order, { ...order, mode: 'stripe_test' }, { ...order, status: 'pending' }], 'mock', 100000),
    [order],
  )
  assert.deepEqual(liveOrders([order], 'mock', 120000), [])
  assert.ok(validCatalog({ channel: 'stripe', mode: 'stripe_test', products: [], orders: [], currency: 'CNY' }))
  assert.ok(!validCatalog({ channel: 'other', products: [], orders: [], currency: 'CNY' }))
})
test('仅明确授权才展示供奉，模拟与 Stripe 测试、正式结账文案分离', () => {
  const config = {
    category: 'lamp',
    choices: [{ sku: 'lamp_year', category: 'lamp', title: '长明灯', amountCents: 2999 }],
    hall: 0,
    halls: layouts[21],
    safe: String,
    alias: '安然',
    sharing: true,
  }
  const mock = offeringForm(config).body
  assert.match(mock, /value="private">仅本人可见/)
  assert.match(mock, /不会扣款/)
  const live = offeringForm({ ...config, mode: 'stripe_live' }).body
  assert.match(live, /Stripe 付款/)
  assert.doesNotMatch(live, /模拟|测试|不会扣款/)
  assert.match(offeringForm({ ...config, mode: 'stripe_test' }).body, /请勿输入真实卡号/)
})
test('纪念日历含三天提前量，不把亲人姓名、日期详情和题词嵌入导出', () => {
  const time = Date.UTC(2026, 11, 31, 12)
  const order = {
    category: 'memory',
    status: 'paid',
    site: 21,
    publicId: 'local-only',
    details: { name: '不应导出', died: '2024-01-03', caption: '仅本人' },
    expires: time / 1000 + 86400 * 365,
  }
  const data = reminderCalendar(order, time)
  assert.match(data, /DTSTART;VALUE=DATE:20270103/)
  assert.match(data, /TRIGGER:-P3D/)
  assert.doesNotMatch(data, /不应导出|仅本人|2024/)
  assert.equal(reminderCalendar({ ...order, status: 'refunded' }, time), null)
})
test('切换殿堂不把两地的修行记到同一处，缓慢请求不会重记', async () => {
  let site = 21,
    release
  const calls = [],
    paused = new Promise((r) => (release = r))
  const book = practiceJournal({
    save() {},
    local: {},
    remote: true,
    current: () => ({ site, zone: gardens[site].zone }),
    api: async (kind, where, batch) => {
      if (kind === 'practice') calls.push([where, batch.counts])
      await paused
      return { zone: 'Asia/Shanghai', longest: 1, equipped: {} }
    },
    changed() {},
    toast() {},
  })
  book.record('bow')
  book.record('bow')
  const done = book.flush()
  book.record('wood')
  site = 25
  book.record('incense')
  release()
  await done
  await book.sync()
  assert.deepEqual(calls, [
    [21, { bow: 2 }],
    [21, { wood: 1 }],
    [25, { incense: 1 }],
  ])
})

test('登录回跳保留当前殿的选项，不能自动建单、支付、还愿或指向空殿', () => {
  const halls = layouts[23].slice(0, 2)
  for (const v of [
    'lightWish',
    'memorial:0',
    'giftRegistry:1',
    'giftPick:offering.0',
    'giftPick:lamp.1',
    'giftPick:support.0',
  ]) {
    assert.equal(resumePrayer(v, halls), v)
  }
  for (const v of [
    null,
    '',
    'giftSubmit',
    'giftPay:test',
    'giftPick:lamp.2',
    'giftPick:lampX0',
    'memorial:3',
    'resolve:0',
    'lightHall:1',
  ]) {
    assert.equal(resumePrayer(v, halls), '')
  }
})
