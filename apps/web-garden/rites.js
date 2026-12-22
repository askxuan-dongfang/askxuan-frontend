// The ten actions stay in the same order in the rendered and light layouts.
const names = { lamp: '长明灯', offering: '供奉供品', lantern: '金灯笼', incense: '上高香', bell: '祈福钟' }
const money = (n) => '¥' + (n / 100).toFixed(2)
export function priceLabel(products, category) {
  const choices = products.filter((p) => p.category === category)
  return choices.length ? money(Math.min(...choices.map((p) => p.amountCents))) : '暂未开放'
}
export const memorialHall = (halls) => halls.find((p) => /地藏|卧佛|追思/.test(p.title)) || halls[0]

// A login return may redisplay a form, never submit a wish or start checkout.
export function resumePrayer(value, halls) {
  if (value === 'lightWish') return value
  const hall =
    /^(?:giftRegistry:|memorial:|giftPick:(?:lamp|offering|support|incense|bell|lantern)\.)([0-5])$/.exec(value)
  return hall && halls[Number(hall[1])] ? value : ''
}

export function wishMenu(halls, products, active = 0, mode = 'mock') {
  const memorial = memorialHall(halls)
  const row = (action, title, note) =>
    '<button type="button" class="rite-cell" data-act="' +
    action +
    '">' +
    title +
    '<small>' +
    note +
    '</small></button>'
  const chooser = (key, title, subtitle) => {
    const buttons = halls
      .map(
        (p) =>
          '<button type="button" class="rite-chip" data-act="' +
          (key === 'free' ? 'lightHall:' : 'giftPick:' + key + '.') +
          p.id +
          '"' +
          (p.id === active ? ' aria-current="true"' : '') +
          '>' +
          p.title +
          '</button>',
      )
      .join('')
    return (
      '<div class="rite-expand"><button type="button" aria-expanded="false" aria-controls="choose-' +
      key +
      '" class="rite-cell" data-act="expandRite:' +
      key +
      '">' +
      title +
      '<small>' +
      subtitle +
      '</small></button><div id="choose-' +
      key +
      '" class="rite-options" hidden>' +
      buttons +
      '</div></div>'
    )
  }
  const group = (title, cards) => '<h2>' + title + '</h2><div class="rite-grid">' + cards.join('') + '</div>'
  return (
    '<div class="rite-menu"><p>点灯、挂许愿灯可在原地完成。上香和敲钟会带你走到香炉或钟亭。</p>' +
    group('免费', [
      chooser('free', '点灯', '选一座殿'),
      row('lightWish', '挂许愿灯', '许愿树'),
      row('go:15', '上香', '香炉'),
      row('go:6', '敲钟', '钟亭'),
      row('memorial:' + memorial.id, '追思堂', memorial.title),
    ]) +
    group(
      !products?.length ? '供奉' : mode === 'mock' ? '供奉 · 模拟体验，不扣款' : mode === 'stripe_test' ? '供奉 · 测试付款' : '供奉',
      Object.entries(names).map(([key, title]) => {
        const note = products ? priceLabel(products, key) : '需登录问玄'
        if (!products?.some((p) => p.category === key)) return row('unavailable', title, note)
        return key === 'lamp' || key === 'offering'
          ? chooser(key, title, note)
          : row('giftPick:' + key + '.' + active, title, note)
      }),
    ) +
    '</div>'
  )
}

export function hallBar({ place, figure, paid, lights = 0, longLights = 0, incense = 0, folk = false }) {
  const item = (act, title, cls = '') =>
    '<button type="button" data-act="' + act + '" class="' + cls + '">' + title + '</button>'
  const form = (note, buttons) =>
    '<div class="rite-location"><b>' + place.title + '</b><small>' + note + '</small></div>' + buttons
  if (place.kind === 'censer')
    return form(
      '本房已上 ' + incense + ' 炷香',
      item('use:15', '上香', 'speakHere') + (paid ? item('giftPick:incense.0', '上高香', 'fee') : ''),
    )
  if (place.kind === 'bell')
    return form(
      '钟声传至同房',
      item('use:6', '敲钟', 'speakHere') + (paid ? item('giftPick:bell.0', '祈福钟', 'fee') : ''),
    )
  const id = place.id
  return form(
    longLights ? '祈福灯 ' + lights + ' · 长明灯 ' + longLights : figure.focus + ' · 已点 ' + lights + ' 盏灯',
    item('lightHall:' + id, '点灯', 'speakHere') +
      (paid
        ? item('giftPick:offering.' + id, '供奉供品', 'fee') + item('giftPick:lamp.' + id, '长明灯', 'fee')
        : '') +
      item('meditate', '打坐') +
      item('recite:' + id, folk ? '共诵' : '诵经') +
      item('bow', '礼拜') +
      (paid ? item('giftRegistry:' + id, '护持名录') : '') +
      (/地藏|卧佛|追思/.test(place.title) ? item('memorial:' + id, '追思堂') : ''),
  )
}
export function offeringForm({
  category,
  choices,
  hall,
  halls,
  safe,
  initial,
  alias,
  selectHall,
  mode = 'mock',
  sharing = false,
}) {
  const payLabel = mode === 'mock' ? '模拟付款' : mode === 'stripe_test' ? 'Stripe 测试' : 'Stripe 付款'
  const notice =
    mode === 'mock'
      ? '仅生成模拟记录，不会扣款。'
      : mode === 'stripe_test'
        ? 'Stripe 测试模式，请勿输入真实卡号。'
        : '由问玄平台收款，结算币种和金额请在 Stripe 确认。'
  if (category === 'support') {
    const buttons = choices
      .map(
        (p) =>
          '<button type="button" class="rite-cell" data-act="giftSubmit:' +
          safe(p.sku) +
          '">支持<small>' +
          money(p.amountCents) +
          '</small></button>',
      )
      .join('')
    return {
      title: '随喜供养',
      body:
        '<form class="editor rite-form" id="gift-form"><p>你可以随喜支持问玄·十方的日常运营。日常祈愿免费。</p><p>' +
        notice +
        '</p><div class="support-options">' +
        buttons +
        '</div></form>',
    }
  }
  const selected = choices.find((item) => item.sku === initial) || choices[0]
  const place = halls[hall].title
  const options = {
    lamp: ['点一盏长明灯', '在' + place + '的灯架供一盏莲花灯。普通灯与长明灯分开保留。'],
    offering: ['供奉供品', '供品陈列在' + place + '的供桌上，保留七天。'],
    incense: ['上一炷高香', '在院中香炉上一炷高香，燃香时间为 24 小时。'],
    bell: ['敲响祈福钟', '付款后鸣钟一次。选择全寺可见，其他访客也能听见钟声、看到回向。'],
    lantern: ['挂一盏金灯笼', '金灯笼挂在本院许愿树上，保留 90 天。'],
    memory: ['追思堂', '为离开的亲友或爱宠留一段思念。'],
  }
  const [title, description] = options[category] || [selected.title, '选择后可在「我的陈列」中使用。']
  const memorial = category === 'memory'
  const note = Object.hasOwn(names, category)
  const formTitle = memorial
    ? '<fieldset class="who"><legend>追思对象</legend><label><input type="radio" name="subject" value="person" checked>亲人</label><label><input type="radio" name="subject" value="pet">爱宠</label></fieldset><label>名字<input name="name" required maxlength="32"></label><div class="date-pair"><label>生于（选填）<input name="born" type="date"></label><label>逝于（选填）<input name="died" type="date"></label></div><label>想说的话（选填）<textarea name="caption" rows="2" maxlength="120"></textarea></label><label>立牌人署名（选填）<input name="by" maxlength="24"></label>'
    : ''
  const optionsHTML = choices
    .map((p) => {
      const label =
        p.category === 'offering'
          ? p.title + ' · 7 天'
          : p.category === 'incense'
            ? '高香 · 24 小时'
            : p.category === 'lantern'
              ? '金灯笼 · 90 天'
              : p.title
      return (
        '<label class="rite-price"><input type="radio" name="sku" aria-label="' +
        safe(label) +
        ' ' +
        money(p.amountCents) +
        '" value="' +
        safe(p.sku) +
        '" ' +
        (p === selected ? 'checked' : '') +
        '><span>' +
        safe(label) +
        '<small>' +
        money(p.amountCents) +
        '</small></span></label>'
      )
    })
    .join('')
  const dedication = note
    ? '<label>回向文（选填）<textarea name="caption" maxlength="120" rows="2" placeholder="写下祝愿"></textarea></label><label>署名（选填）<input name="by" value="' +
      safe(alias) +
      '" maxlength="24" disabled></label><label class="anon"><input type="checkbox" name="anonymous" checked>匿名，使用园区别名</label>'
    : ''
  const scope =
    sharing && (note || memorial)
      ? '<label>展示范围<select name="visibility"><option value="private">仅本人可见</option>' +
        (memorial ? '<option value="link">仅凭链接访问</option>' : '') +
        '<option value="public">' +
        (memorial ? '展示在本寺牌位墙' : category === 'bell' ? '向全寺鸣钟并展示回向' : '展示在本寺') +
        '</option></select></label>' +
        '<small class="scope-note" data-scope>内容仅本人可见。</small>' +
        (memorial
          ? '<label class="anon"><input type="checkbox" name="remind" disabled>忌日前三天在问玄·十方提醒我</label><small>填写逝世日期后可开启提醒。</small>'
          : '')
      : ''
  const confirm =
    '<div class="rite-submit"><button type="button" class="primary" data-act="giftSubmit">前往' +
    payLabel +
    ' · <span data-total>' +
    money(selected.amountCents) +
    '</span></button></div>'
  const where = selectHall
    ? '<label>陈列位置<select name="hall">' +
      halls
        .map(
          (h) => '<option value="' + h.id + '"' + (h.id === hall ? ' selected' : '') + '>' + h.title + '</option>',
        )
        .join('') +
      '</select></label>'
    : ''
  return {
    title,
    body:
      '<form class="editor rite-form" id="gift-form"><p>' +
      (selectHall ? '请选择陈列位置和期限。' : description) +
      '</p>' +
      where +
      formTitle +
      '<fieldset class="prices"><legend>选择项目</legend>' +
      optionsHTML +
      '</fieldset>' +
      dedication +
      scope +
      confirm +
      '<small class="rite-fine">' +
      notice +
      (!sharing && (note || memorial) ? '内容仅本人可见。' : '') +
      '</small></form>',
  }
}
