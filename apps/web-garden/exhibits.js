import { layouts } from './guide.js'
import { nextMemorial, reminderCalendar, presentation } from './courtyard-feed.js'

export function exhibits({ b, primary, view, safe, gateway, visitOffering, sound }) {
  const nav = (html) => '<div class="gift-nav">' + html + '</div>'
  const names = { private: '仅本人可见', link: '持链接可见', public: '全寺可见' }
  function controls(item) {
    if (!item.publicId || !item.expires || item.status !== 'paid') return ''
    const key = item.orderNo
    const edit = b('giftScope:' + key, '展示范围')
    const tablet = item.category === 'memory'
    const link =
      tablet && item.visibility !== 'private'
        ? b('giftLink:' + key, '邀请亲友') + b('giftVisit:' + item.publicId, '瞻念')
        : ''
    const next = nextMemorial(item)
    const reminder = next
      ? '<small>下次纪念日 · ' +
        next.date +
        (item.reminders ? ' · 提前三天提醒' : '') +
        '</small>' +
        nav(
          b((item.reminders ? 'giftSilence:' : 'giftRemind:') + key, item.reminders ? '关闭提醒' : '开启提醒') +
            '<a class="calendar-link" download="wenxuan.ics" href="data:text/calendar;charset=utf-8,' +
            encodeURIComponent(reminderCalendar(item)) +
            '">存入日历</a>',
        )
      : ''
    return (
      '<small>' +
      names[item.visibility] +
      (tablet ? ' · ' + item.incense + ' 炷香' : '') +
      '</small>' +
      nav(edit + link) +
      reminder
    )
  }
  function settings(item) {
    const { orderNo, category, visibility, details } = item
    const tablet = category === 'memory'
    const inscription = [details.name, details.by, details.caption].filter(Boolean).map(safe).join(' · ') || '匿名'
    return view(
      '展示范围',
      '<section class="rite-register"><p>' +
        safe(item.title) +
        ' · ' +
        names[visibility] +
        '</p><p>' +
        inscription +
        '</p>' +
        '<small>分享时会显示以上题名和留言。改变范围后，之前的邀请链接随即失效。</small>' +
        (visibility !== 'private' ? b('giftHide:' + orderNo, '撤回，仅本人可见') : '') +
        (tablet && visibility !== 'link' ? b('giftByLink:' + orderNo, '仅邀请持链接的亲友') : '') +
        (visibility !== 'public' ? b('giftPublish:' + orderNo, tablet ? '在本寺牌位墙公开' : '在本寺公开') : '') +
        b('giftHistory:' + orderNo, '返回记录') +
        '</section>',
    )
  }
  function invite(item) {
    if (item.visibility === 'private' || !item.publicId) throw Error('请先开放亲友访问')
    if (location.protocol === 'file:')
      return view(
        '邀请亲友',
        '<div class="rite-register"><p>本地演示不会创建外部链接。</p>' +
          b('giftVisit:' + item.publicId, '预览亲友所见') +
          '</div>',
      )
    const url = new URL('/yunxiu/', location.origin)
    url.searchParams.set('site', item.site)
    url.searchParams.set('tablet', item.publicId)
    return view(
      '邀请亲友',
      '<div class="rite-register"><p>亲友使用问玄账号打开后，可以来这里上一炷香。</p><textarea id="invitation" readonly rows="3">' +
        safe(url.href) +
        '</textarea>' +
        primary('copyInvitation', '复制邀请链接') +
        b('giftScope:' + item.orderNo, '更改范围或撤回') +
        '</div>',
    )
  }
  async function visit(id, incense) {
    const entry = await gateway.visit(id, incense ? 'incense' : 'visit')
    const { name, by, subject, caption } = entry.details
    if (incense) sound('bowl')
    return view(
      '追思堂',
      '<article class="rite-register memorial-visit"><small>' +
        layouts[entry.site][entry.hall].title +
        ' · ' +
        (subject === 'pet' ? '怀念爱宠' : '追念亲人') +
        '</small><h2>' +
        safe(name) +
        '</h2>' +
        (caption ? '<p>' + safe(caption) + '</p>' : '') +
        (by ? '<small>由 ' + safe(by) + ' 敬立</small>' : '') +
        '<div class="incense-offer' +
        (incense ? ' lit' : '') +
        '" aria-hidden="true"><i></i><i></i><i></i></div>' +
        '<p aria-live="polite">' +
        (incense ? '已上香 · ' : '') +
        '亲友共敬 ' +
        entry.incense +
        ' 炷香</p>' +
        (!incense ? primary('giftIncense:' + entry.id, '敬一炷香') : '') +
        '<small>每日可免费敬香一次，按当地日期计算。</small>' +
        b('giftMemorial:' + entry.hall, '回到追思堂') +
        '</article>',
    )
  }
  function tablet(item) {
    return (
      '<article class="tablet"><small>' +
      safe(layouts[item.site][item.hall].title) +
      '</small><h3>' +
      safe(item.details.name) +
      '</h3>' +
      '<small>' +
      item.incense +
      ' 炷香</small>' +
      b('giftVisit:' + item.id, '瞻念与上香') +
      '</article>'
    )
  }
  function memorial(site, hall, owned, displays, canBuy) {
    const wall = displays.filter((d) => d.category === 'memory')
    const mine = owned.filter((d) => d.site === site && d.category === 'memory')
    return view(
      '追思堂',
      '<section class="rite-register"><p>' +
        layouts[site][hall].title +
        ' · 追念亲人或爱宠</p>' +
        (canBuy ? primary('giftPick:memory.' + hall, '立一个牌位') : '') +
        (mine.length
          ? '<h2>我的牌位</h2>' +
            mine
              .map((item) =>
                b(
                  'giftHistory:' + item.orderNo,
                  safe(item.details.name) + ' · ' + names[item.visibility ?? 'private'],
                ),
              )
              .join('')
          : '') +
        '<h2>本寺牌位墙</h2>' +
        (wall.length
          ? '<div class="tablet-wall">' + wall.map(tablet).join('') + '</div>'
          : '<p>这里还没有公开的牌位。</p>') +
        b('memory', '写一份追思') +
        '</section>',
    )
  }
  function registry(site, hall, owned, displays, canBuy) {
    const mine = owned.filter(
      (o) => o.site === site && o.hall === hall && o.category === 'lamp' && o.visibility !== 'public',
    )
    const row = (item) =>
      '<article class="wish-note"><strong>' +
      safe(item.details.by || '匿名善友') +
      '</strong>　' +
      safe(item.title) +
      (item.details.caption ? '<p>' + safe(item.details.caption) + '</p>' : '') +
      '<small>至 ' +
      new Date(item.expires * 1000).toLocaleDateString('zh-CN') +
      '</small>' +
      nav(b(item.id ? 'giftDisplay:' + item.id : 'giftScene:' + item.orderNo, '到殿前查看')) +
      '</article>'
    const lights = displays.filter((o) => o.hall === hall && o.category === 'lamp')
    const offerings = displays.filter((o) => o.hall === hall && o.category === 'offering')
    return view(
      '护持名录',
      '<section class="rite-register"><h2>' +
        layouts[site][hall].title +
        ' · 长明灯</h2>' +
        (lights.map(row).join('') || '<p>暂无公开的长明灯。</p>') +
        (mine.length ? '<h2>我的私密灯</h2>' + mine.map(row).join('') : '') +
        (offerings.length ? '<h2>供桌</h2>' + offerings.map(row).join('') : '') +
        (canBuy ? primary('giftPick:lamp.' + hall, '点一盏长明灯') : '') +
        '</section>',
    )
  }
  function locate(entry, owned) {
    if (!entry) throw Error('陈列已撤回或到期')
    if (!entry.mine) return visitOffering(presentation(entry))
    const item = owned.find((o) => o.publicId === entry.id)
    if (!item) throw Error('陈列已结束')
    return visitOffering(item)
  }
  return { controls, settings, invite, visit, memorial, registry, locate }
}
