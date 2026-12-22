import { exhibits } from './exhibits.js'
import { validCatalog, liveOrders } from './courtyard-feed.js'
import { offeringForm } from './rites.js'
import { gardens, layouts, hallCount } from './guide.js'

const groups = [
  ['offering', '供品', '查看可用供品'],
  ['lamp', '长明灯', '选择点灯时长'],
  ['lantern', '金灯笼', '挂在许愿树上'],
  ['incense', '高香', '香炉敬香'],
  ['bell', '祈福钟', '鸣钟一次'],
  ['memory', '追思牌位', '亲人或爱宠'],
  ['outfit', '七地织锦', '七款常驻装束'],
  ['beads', '随身佛珠', '紫檀与金刚菩提'],
  ['wood', '铜木鱼', '常驻音色'],
  ['support', '随喜供养', '平台运营'],
]
const money = (value, mode) =>
  (mode === 'mock' ? '模拟 ' : mode === 'stripe_test' ? '测试 ' : '') + '¥' + (value / 100).toFixed(2)
const wearable = (item) => ['outfit', 'beads', 'wood'].includes(item.category)
const date = (seconds) => new Date(seconds * 1000).toLocaleString('zh-CN', { hour12: false })
const states = {
  pending: '待确认',
  paid: '已支付',
  refunded: '已退款',
  failed: '支付失败',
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
  refreshDisplays = async () => [],
  announce = () => {},
  visitOffering,
  sound,
  alias,
}) {
  const registry = exhibits({ b, primary, view, safe, gateway, visitOffering, sound })
  let mode = 'mock'
  let busy = false,
    draft,
    hall = 0
  const back = () => b('gift', '随喜供养') + b('giftHistory', '我的记录')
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
    const current = (item.mode ?? 'mock') === mode
    const mock = (item.mode ?? 'mock') === 'mock'
    return (
      '<article class="gift-receipt"><div class="gift-heading">' +
      entry(item.category === 'offering' ? item.sku : item.category, item.title, location) +
      '</div><b>' +
      money(item.amountCents, item.mode ?? 'mock') +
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
      (current ? registry.controls(item) : '<small>其他渠道的历史记录</small>') +
      (current && item.status === 'pending'
        ? actions(
            primary('giftPay:' + item.orderNo, mock ? '继续模拟支付' : '继续支付') +
              b('giftCancel:' + item.orderNo, '取消订单') +
              (mock ? b('giftFail:' + item.orderNo, '模拟失败') : ''),
          )
        : '') +
      (current && item.status === 'paid'
        ? actions(
            (wearable(item)
              ? b((item.equipped ? 'giftRemove:' : 'giftEquip:') + item.orderNo, item.equipped ? '卸下' : '使用')
              : item.expires && gardens[item.site].chapels
                ? b('giftScene:' + item.orderNo, '查看陈列')
                : '') + (mock ? b('giftReturn:' + item.orderNo, '模拟退款') : ''),
          )
        : '') +
      '</article>'
    )
  }
  async function reload() {
    const result = await gateway.list()
    if (!validCatalog(result)) throw Error('问玄·十方的收支记录暂不可用')
    mode = result.mode ?? 'mock'
    setGardenBenefits(result.orders, result.products, mode)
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
      let completed = key === 'giftReceipt'
      if (completed) key = 'giftHistory'
      if (key === 'giftVisit' || key === 'giftIncense') return await registry.visit(arg, key === 'giftIncense')
      if (key === 'giftSubmit') {
        const form = document.querySelector('#gift-form')
        if (!form?.reportValidity() || !draft || draft.site !== site) return
        const values = Object.fromEntries(new FormData(form))
        const { sku = arg, anonymous, hall: chosen, ...details } = values
        if (anonymous) details.by = alias()
        if (details.remind) details.remind = true
        const payload = { sku, site, hall: Number(chosen ?? draft.hall), details,version:draft.version }
        if(!draft.allowed.some(p=>p.sku===sku&&p.halls.includes(payload.hall)))throw Error('此殿暂不提供所选项目，请重新选择')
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
        if (paid?.status === 'success') {
          completed = true
          notice = paid.channel === 'mock' ? '模拟支付成功 · 未扣款' : '已确认支付'
        }
        key = 'giftHistory'
      }
      const command = {
        giftCancel: 'cancel',
        giftFail: 'failed',
        giftRefund: 'refund',
        giftEquip: 'equip',
        giftRemove: 'remove',
        giftHide: 'hide',
        giftPublish: 'publish',
        giftByLink: 'link',
        giftRemind: 'remind',
        giftSilence: 'silence',
      }[key]
      if (command) {
        await gateway.update(arg, command)
        notice = {
          cancel: '订单已取消',
          failed: '模拟支付失败，未记收款',
          refund: '模拟退款已完成',
          equip: '已使用',
          remove: '已卸下',
          hide: '已经撤回，仅本人可见',
          publish: '已在本寺展示',
          link: '仅受邀亲友可见',
          remind: '纪念日前三天将显示站内提醒',
          silence: '已关闭提醒',
        }[command]
        key = 'giftHistory'
      }
      const { products:catalog, orders,limits={},version=0 } = await reload()
      const products=catalog.map(p=>({...p,halls:layouts[site].slice(0,hallCount(site))
        .filter(h=>!h.hidden&&(!limits[p.sku]?.length||limits[p.sku].includes(gardens[site].chapels?.[h.id]?.venue)))
        .map(h=>h.id)})).filter(p=>p.halls.length)
      if(version>1 && version!==globalThis.shifangDirectory?.version && ['giftChoose','giftPick'].includes(key))throw Error('目录已更新，请刷新后重新选择')
      if (state().site !== site) return
      const selected = orders.find((o) => o.orderNo === arg)
      const owned = liveOrders(orders, mode)
      if (selected && (completed || command) && ['paid', 'refunded'].includes(selected.status)) {
        announce(selected)
        await refreshDisplays().catch(() => {
          notice = (notice ? notice + ' · ' : '') + '同游陈列稍后同步'
        })
      }
      if (key === 'giftScope' || key === 'giftLink') {
        if (!owned.includes(selected)) throw Error('该记录无法分享')
        return key === 'giftLink' ? registry.invite(selected) : registry.settings(selected)
      }
      if (['giftMemorial', 'giftRegistry', 'giftDisplay'].includes(key)) {
        const visible = await refreshDisplays()
        if (site !== state().site) return
        if (key === 'giftDisplay')
          return registry.locate(
            visible.find((item) => item.id === arg),
            owned,
          )
        const category = key === 'giftMemorial' ? 'memory' : 'lamp'
        const canBuy = products.some((p) => p.category === category)
        const render = key === 'giftMemorial' ? registry.memorial : registry.registry
        return render(site, Number(arg), owned, visible, canBuy)
      }
      if (key === 'giftScene') {
        if (!owned.includes(selected)) throw Error('陈列已结束')
        if (!gardens[selected.site].chapels) throw Error('原院落已关闭，仍可查看订单记录')
        return visitOffering(selected)
      }
      if (key === 'giftHistory') {
        if (completed && !owned.includes(selected)) notice = '付款结果请以订单状态为准'
        const confirmation = completed && owned.includes(selected)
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
        if (confirmation && selected.category === 'bell' && selected.visibility !== 'public') sound('bell')
        const sorted = selected ? [selected, ...orders.filter((x) => x !== selected)] : orders
        return view(
          mode === 'mock' ? '问玄·十方 · 模拟收支' : '问玄·十方 · 供奉记录',
          (notice ? '<p class="note" role="status">' + safe(notice) + '</p>' : '') +
            (visitLabel ? actions(primary('giftScene:' + selected.orderNo, visitLabel)) : '') +
            actions(b('gift', '选择心意') + b('giftShelf', '我的陈列')) +
            (sorted.map(line).join('') || '<p>还没有问玄·十方的订单。</p>'),
        )
      }
      if (key === 'giftReturn' && mode === 'mock' && selected?.status === 'paid') {
        return view(
          '确认模拟退款',
          '<div class="note">' +
            safe(selected.title) +
            ' · ' +
            money(selected.amountCents, mode) +
            '</div><p>整单退回模拟金额，关联陈列和装束会同时撤下。</p>' +
            actions(primary('giftRefund:' + arg, '确认模拟退款') + b('giftHistory', '返回记录')),
        )
      }
      if (key === 'giftShelf') {
        const items = owned.filter((o) => wearable(o) || (o.site === site && o.expires))
        return view('我的陈列', actions(back()) + (items.map(line).join('') || '<p>此处暂无有效陈列。</p>'))
      }
      if (key === 'giftChoose' || key === 'giftPick') {
        const isDirect = key === 'giftPick'
        const [type, number] = arg.split('.')
        const item = isDirect ? products.find(p=>p.category===type&&p.halls.includes(Number(number))) : products.find(p=>p.sku===arg)
        if(!item)throw Error('此殿暂未开放该项')
        const dest=isDirect?Number(number):item.halls.includes(hall)?hall:item.halls[0]
        const halls=layouts[site].slice(0,hallCount(site)).map(h=>({...h,hidden:!item.halls.includes(h.id)}))
        const choices=wearable(item)?[item]:products.filter(p=>p.category===item.category&&p.halls.includes(dest))
        draft={site,hall:dest,version,allowed:choices}
        const prompt = offeringForm({
          category: item.category,
          choices,
          hall: dest,
          halls,
          safe,
          initial: item.sku,
          alias: alias(),
          mode,
          sharing: !!gateway.hall,
          selectHall: !isDirect && ['lamp', 'offering', 'memory'].includes(item.category),
        })
        view(prompt.title, prompt.body)
        const form = document.querySelector('#gift-form')
        form.onsubmit = (event) => event.preventDefault()
        if (item.category === 'support') return
        form.onchange = () => {
          const selected = choices.find((p) => p.sku === form.elements.sku.value)
          if(form.elements.hall){
            const menu=form.elements.hall
            for(const option of menu.options)option.disabled=!selected.halls.includes(Number(option.value))
            if(!selected.halls.includes(Number(menu.value)))menu.value=String(dest)
          }
          form.querySelector('[data-total]').textContent = '¥' + (selected.amountCents / 100).toFixed(2)
          if (form.elements.anonymous) form.elements.by.disabled = form.elements.anonymous.checked
          if (form.elements.remind) {
            form.elements.remind.disabled = !form.elements.died.value
            if (form.elements.remind.disabled) form.elements.remind.checked = false
          }
          if (form.elements.visibility)
            form.querySelector('[data-scope]').textContent = {
              private: '内容仅本人可见。',
              link: '受邀亲友登录后可查看题名和留言、敬香。生卒日期不公开。',
              public:
                item.category === 'memory'
                  ? '本寺访客可查看名字、署名和留言并上香。生卒日期不公开。'
                  : '本寺访客可见署名、供奉内容和回向。',
            }[form.elements.visibility.value]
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
                    : money(p.amountCents, mode) + term,
                ),
                'gift-choice',
              )
            })
        : groups
            .filter(([category]) => products.some((p) => p.category === category))
            .map(([category, title, note]) =>
              b(
                category === 'support' ? 'giftPick:support.'+products.find(p=>p.category==='support').halls[0] : 'gift:' + category,
                entry(category, title, note),
                'gift-choice',
              ),
            )
      view(
        section?.[1] || '随喜供养',
        '<p class="gift-context">' +
          safe(region.title) +
          (mode === 'mock'
            ? ' · 模拟体验，不会扣款。'
            : mode === 'stripe_test'
              ? ' · Stripe 测试模式。'
              : ' · 问玄平台收款。') +
          '日常祈愿免费。</p>' +
          '<div class="gift-list">' +
          choices.join('') +
          '</div>' +
          actions(
            (section ? b('gift', '全部项目') : '') +
              b('giftHistory', mode === 'mock' ? '模拟收支' : '供奉记录') +
              b('giftShelf', '我的陈列'),
          ),
      )
    } finally {
      busy = false
    }
  }
}
