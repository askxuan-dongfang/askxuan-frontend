import { offeringForm } from './rites.js'
import { gardens, layouts, hallCount } from './guide.js'

const groups = [
  ['offering', '鲜果、花与清茶', '七日陈列'],
  ['lamp', '长明灯', '三十天或一年'],
  ['lantern', '金灯笼', '许愿树上九十天'],
  ['incense', '高香', '一昼夜'],
  ['bell', '祈福钟', '鸣钟一次'],
  ['memory', '追思牌位', '亲人或爱宠'],
  ['outfit', '七地织锦', '七款常驻装束'],
  ['beads', '随身佛珠', '紫檀与金刚菩提'],
  ['wood', '铜木鱼', '常驻音色'],
  ['support', '随喜供养', '平台运营'],
]
const money = (value) => '模拟 ¥' + (value / 100).toFixed(2)
const wearable = (item) => ['outfit', 'beads', 'wood'].includes(item.category)
const date = (seconds) => new Date(seconds * 1000).toLocaleString('zh-CN', { hour12: false })
const states = {
  pending: '待确认',
  paid: '模拟成功',
  refunded: '已模拟退款',
  failed: '模拟失败',
  cancelled: '已取消',
  expired: '已到期',
}
const art = {
  fruit: '果',
  flowers: '花',
  tea: '茶',
  offering: '供',
  lamp: '灯',
  lantern: '愿',
  bell: '钟',
  incense: '香',
  memory: '念',
  outfit: '衣',
  beads: '珠',
  wood: '音',
  support: '心',
}

export function offeringPages({
  gateway,
  view,
  b,
  primary,
  safe,
  state,
  setGardenBenefits,
  visitOffering,
  sound,
  alias,
}) {
  let busy = false,
    draft,
    hall = 0
  const back = () => b('gift', '万象心意') + b('giftHistory', '我的记录')
  const entry = (item, title, note) =>
    '<span class="gift-mark">' +
    art[item] +
    '</span><span>' +
    safe(title) +
    '<small>' +
    safe(note) +
    '</small></span>'
  const actions = (html) => '<div class="gift-nav">' + html + '</div>'
  const line = (item) => {
    const destination =
      { incense: '香炉', bell: '钟亭', lantern: '许愿树' }[item.category] || layouts[item.site][item.hall].title
    const location =
      item.category === 'support'
        ? '问玄平台'
        : wearable(item)
          ? '我的造型'
          : gardens[item.site].title + ' · ' + destination
    const details = item.details
    return (
      '<article class="gift-receipt"><div class="gift-heading">' +
      entry(item.category === 'offering' ? item.sku : item.category, item.title, location) +
      '</div><b>' +
      money(item.amountCents) +
      ' · ' +
      states[item.status] +
      '</b>' +
      (details.name
        ? '<h3>' +
          (details.subject === 'pet' ? '爱宠' : '亲人') +
          ' · ' +
          safe(details.name) +
          '</h3>' +
          '<small>' +
          [details.born, details.died].filter(Boolean).map(safe).join(' — ') +
          '</small>'
        : '') +
      (details.caption ? '<p>' + safe(details.caption) + '</p>' : '') +
      (details.by ? '<small>' + safe(details.by) + '</small>' : '') +
      '<small>' +
      safe(item.orderNo) +
      '<br>' +
      date(item.paid || item.created) +
      (item.status === 'paid' && item.expires ? '<br>有效至 ' + date(item.expires) : '') +
      '</small>' +
      (item.status === 'pending'
        ? actions(
            primary('giftPay:' + item.orderNo, '继续模拟支付') +
              b('giftCancel:' + item.orderNo, '取消订单') +
              b('giftFail:' + item.orderNo, '模拟失败'),
          )
        : '') +
      (item.status === 'paid'
        ? actions(
            (wearable(item)
              ? b((item.equipped ? 'giftRemove:' : 'giftEquip:') + item.orderNo, item.equipped ? '卸下' : '使用')
              : item.expires && gardens[item.site].chapels
                ? b('giftScene:' + item.orderNo, '查看陈列')
                : '') + b('giftReturn:' + item.orderNo, '模拟退款'),
          )
        : '') +
      '</article>'
    )
  }
  async function reload() {
    const result = await gateway.list()
    if (result.channel !== 'mock' || result.currency !== 'CNY') throw Error('万象模拟收支暂未开放')
    setGardenBenefits(result.orders, result.products)
    return result
  }
  return async function show(key, arg) {
    if (busy) return
    busy = true
    const { site, region } = state()
    try {
      if (key === 'giftHall') {
        hall = Number(arg)
        key = 'gift'
        arg = ''
      }
      if (hall >= hallCount(site)) hall = 0
      let notice = ''
      if (key === 'giftSubmit') {
        const form = document.querySelector('#gift-form')
        if (!form?.reportValidity() || !draft || draft.site !== site) return
        const values = Object.fromEntries(new FormData(form))
        const { sku = arg, anonymous, hall: chosen, ...details } = values
        if (anonymous) details.by = alias()
        const payload = { sku, site, hall: Number(chosen ?? draft.hall), details }
        if (draft.body !== JSON.stringify(payload)) {
          draft.body = JSON.stringify(payload)
          draft.id = crypto.randomUUID()
        }
        const order = await gateway.create({ ...payload, requestId: draft.id })
        arg = order.orderNo
        key = 'giftPay'
      }
      if (key === 'giftPay') {
        const paid = await gateway.checkout(arg).catch((e) => {
          notice = e.message || '可在记录中继续支付'
          return null
        })
        if (paid?.status === 'success' && paid.channel === 'mock') notice = '模拟支付成功 · 未扣款'
        key = 'giftHistory'
      }
      const command = {
        giftCancel: 'cancel',
        giftFail: 'failed',
        giftRefund: 'refund',
        giftEquip: 'equip',
        giftRemove: 'remove',
      }[key]
      if (command) {
        await gateway.update(arg, command)
        notice = {
          cancel: '订单已取消',
          failed: '模拟支付失败，未记收款',
          refund: '模拟退款已完成',
          equip: '已使用',
          remove: '已卸下',
        }[command]
        key = 'giftHistory'
      }
      const { products, orders } = await reload()
      if (state().site !== site) return
      const selected = orders.find((o) => o.orderNo === arg)
      if (key === 'giftScene') {
        if (!selected || selected.status !== 'paid' || (selected.expires && selected.expires * 1000 <= Date.now()))
          throw Error('陈列已结束')
        if (!gardens[selected.site].chapels) throw Error('原院落已关闭，仍可查看订单记录')
        return visitOffering(selected)
      }
      if (key === 'giftHistory') {
        const confirmation = notice.startsWith('模拟支付成功') && selected?.status === 'paid'
        const visitLabel =
          confirmation &&
          gardens[selected.site].chapels &&
          {
            lamp: '到殿前看长明灯',
            offering: '去供桌看供品',
            lantern: '去许愿树看灯',
            memory: '去看追思牌位',
            incense: '到香炉前看高香',
            bell: '去钟亭',
          }[selected.category]
        if (confirmation && selected.category === 'bell') sound('bell')
        const sorted = selected ? [selected, ...orders.filter((x) => x !== selected)] : orders
        return view(
          '万象 · 模拟收支',
          (notice ? '<p class="note" role="status">' + safe(notice) + '</p>' : '') +
            (visitLabel ? actions(primary('giftScene:' + selected.orderNo, visitLabel)) : '') +
            actions(b('gift', '选择心意') + b('giftShelf', '我的陈列')) +
            (sorted.map(line).join('') || '<p>还没有万象订单。</p>'),
        )
      }
      if (key === 'giftReturn' && selected?.status === 'paid') {
        return view(
          '确认模拟退款',
          '<div class="note">' +
            safe(selected.title) +
            ' · ' +
            money(selected.amountCents) +
            '</div><p>整单退回模拟金额，关联陈列和装束会同时撤下。</p>' +
            actions(primary('giftRefund:' + arg, '确认模拟退款') + b('giftHistory', '返回记录')),
        )
      }
      if (key === 'giftShelf') {
        const items = orders.filter((o) => o.status === 'paid' && (wearable(o) || (o.site === site && o.expires)))
        return view('我的陈列', actions(back()) + (items.map(line).join('') || '<p>此处暂无有效陈列。</p>'))
      }
      if (key === 'giftRegistry') {
        const lamps = orders.filter(
          (o) =>
            o.status === 'paid' &&
            o.site === site &&
            o.hall === Number(arg) &&
            o.category === 'lamp' &&
            o.expires * 1000 > Date.now(),
        )
        return view(
          '护持名录',
          '<div class="rite-register"><p>' +
            layouts[site][Number(arg)].title +
            ' · 我的长明灯</p>' +
            (lamps.map(line).join('') || '<p>这座殿里暂无你的长明灯。</p>') +
            b('giftPick:lamp.' + arg, '点一盏长明灯') +
            '</div>',
        )
      }
      if (key === 'giftChoose' || key === 'giftPick') {
        const isDirect = key === 'giftPick'
        const [type, number] = arg.split('.')
        const item = isDirect ? products.find((p) => p.category === type) : products.find((p) => p.sku === arg)
        if (!item) throw Error('该项暂不可用')
        const halls = layouts[site].slice(0, hallCount(site))
        const dest = isDirect ? Number(number) : hall
        if (!halls[dest]) throw Error('请重新选择殿堂')
        const choices = wearable(item) ? [item] : products.filter((p) => p.category === item.category)
        draft = { site, hall: dest }
        const prompt = offeringForm({
          category: item.category,
          choices,
          hall: dest,
          halls,
          safe,
          initial: item.sku,
          alias: alias(),
          selectHall: !isDirect && ['lamp', 'offering', 'memory'].includes(item.category),
        })
        view(prompt.title, prompt.body)
        const form = document.querySelector('#gift-form')
        form.onsubmit = (event) => event.preventDefault()
        if (item.category === 'support') return
        form.onchange = () => {
          const selected = choices.find((p) => p.sku === form.elements.sku.value)
          form.querySelector('[data-total]').textContent = '¥' + (selected.amountCents / 100).toFixed(2)
          if (form.elements.anonymous) form.elements.by.disabled = form.elements.anonymous.checked
        }
        return
      }
      const section = groups.find((g) => g[0] === arg)
      const choices = section
        ? products
            .filter((p) => p.category === arg)
            .map((p) => {
              const owned =
                wearable(p) && orders.find((o) => o.sku === p.sku && ['pending', 'paid'].includes(o.status))
              const term = wearable(p)
                ? ' · 永久'
                : p.days && !['lamp', 'memory'].includes(arg)
                  ? ' · ' + p.days + ' 天'
                  : ''
              return b(
                owned ? 'giftHistory:' + owned.orderNo : 'giftChoose:' + p.sku,
                entry(
                  arg,
                  p.title,
                  owned
                    ? owned.status === 'paid'
                      ? '已拥有 · 查看记录'
                      : '继续待付订单'
                    : money(p.amountCents) + term,
                ),
                'gift-choice',
              )
            })
        : groups
            .filter(([category]) => products.some((p) => p.category === category))
            .map(([category, title, note]) =>
              b(
                category === 'support' ? 'giftPick:support.0' : 'gift:' + category,
                entry(category, title, note),
                'gift-choice',
              ),
            )
      view(
        section?.[1] || '万象心意',
        '<p class="gift-context">' +
          safe(region.title) +
          ' · 全程模拟，平台自收。日常祈愿仍免费。</p>' +
          '<div class="gift-list">' +
          choices.join('') +
          '</div>' +
          actions(
            (section ? b('gift', '全部项目') : '') + b('giftHistory', '模拟收支') + b('giftShelf', '我的陈列'),
          ),
      )
    } finally {
      busy = false
    }
  }
}
