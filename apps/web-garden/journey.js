import { exercises, milestones, progress, practiceDate } from './devotion.js'

// Counter bursts share a bounded write window. Explicit saves also commit any pending counts.
export function deviceJournal(write) {
  let timer
  function save() {
    clearTimeout(timer)
    timer = undefined
    write()
  }
  function saveSoon() {
    timer ??= setTimeout(save, 250)
  }
  function flush() {
    if (timer !== undefined) save()
  }
  return { save, saveSoon, flush }
}

export function practiceJournal({ local, save, saveSoon = save, remote, api, current, changed, button, toast }) {
  let pending, sending, timer
  const diary = (local.journal ??= { rows: [], gear: {} })
  const today = () => practiceDate(diary.zone || current().zone, Date.now())
  const localBook = () => progress(diary.rows, today(), diary.gear)
  let book = remote ? undefined : localBook()
  function accept(next) {
    const previous = book
    book = next
    if (next.zone) diary.zone = next.zone
    if (JSON.stringify(previous?.equipped) !== JSON.stringify(next.equipped)) changed(next.equipped)
    if (previous && next.longest > previous.longest) {
      const item = milestones.find((r) => r.days === next.longest)
      if (item) toast('已解锁 · ' + item.title)
    }
  }
  function flush() {
    if (!remote) return
    if (!pending) return sending
    const batch = pending
    pending = undefined
    if (!diary.unsent) diary.unsent = []
    diary.unsent.push(batch)
    save()
    return transmit()
  }
  function transmit() {
    if (sending || !diary.unsent?.length) return sending
    sending = (async () => {
      while (diary.unsent.length) {
        const batch = diary.unsent[0]
        if (batch.day === today()) accept(await api('practice', batch.site, batch))
        diary.unsent.shift()
        save()
      }
    })().finally(() => {
      sending = undefined
    })
    return sending
  }
  const sendLater = () => {
    clearTimeout(timer)
    timer = setTimeout(() => flush()?.catch(() => toast('未能同步，今天再次进入时会重试')), 800)
  }
  function record(kind) {
    if (!Object.hasOwn(exercises, kind)) return
    const { site, zone } = current()
    diary.zone ||= zone
    const day = today()
    if (!remote) {
      const row = diary.rows.find((r) => r.day === day && r.kind === kind)
      if (row) row.n++
      else diary.rows.push({ kind, day, n: 1 })
      accept(localBook())
      saveSoon()
      return
    }
    if (pending && (pending.site !== site || pending.day !== day || pending.counts[kind] === 120))
      flush()?.catch(() => toast('暂未同步，稍后会重试'))
    pending ??= { site, day, counts: {}, requestId: crypto.randomUUID() }
    pending.counts[kind] = (pending.counts[kind] || 0) + 1
    sendLater()
  }
  async function sync() {
    if (!remote) {
      accept(localBook())
      return
    }
    await flush()
    await transmit()
    accept(await api('progress', current().site))
  }
  async function wear(days) {
    if (remote) accept(await api('wearReward', current().site, { days }))
    else {
      const item = milestones.find((x) => x.days === days)
      if (!item || item.days > book.longest) return
      if (diary.gear[item.part] === item.value) delete diary.gear[item.part]
      else diary.gear[item.part] = item.value
      accept(localBook())
      save()
    }
  }
  function view() {
    if (!book) return '<p>记录未同步，请稍后重试。</p>' + button('review', '重新读取')
    const grid = book.recent
      .map(
        ({ date, count }) =>
          '<span class="' +
          (count ? 'observed' : '') +
          '" title="' +
          date +
          ' · ' +
          count +
          ' 次" aria-label="' +
          date +
          ' ' +
          count +
          ' 次">' +
          Number(date.slice(-2)) +
          '</span>',
      )
      .join('')
    const counts = Object.entries(exercises)
      .filter(([k]) => book.totals[k])
      .map(([k, title]) => '<span>' + title + ' <b>' + book.totals[k] + '</b></span>')
      .join('')
    const next = milestones.find((r) => r.days > book.longest)
    const rewards = milestones
      .map((r) => {
        const available = book.longest >= r.days,
          wearing = book.equipped[r.part] === r.value
        return (
          '<div class="attainment"><span>' +
          r.title +
          '<small>连续 ' +
          r.days +
          ' 天</small></span>' +
          (available
            ? button('wearReward:' + r.days, wearing ? '卸下' : '使用', wearing ? 'selected' : '')
            : '<small>未解锁</small>') +
          '</div>'
        )
      })
      .join('')
    return (
      '<div class="prayer-book practice-book"><div class="practice-counts">' +
      [
        ['修行天数', book.totalDays],
        ['当前连续', book.streak],
        ['最长连续', book.longest],
      ]
        .map(([k, n]) => '<div><strong>' + n + '</strong><small>' + k + '</small></div>')
        .join('') +
      '</div><h2>近五周</h2><div class="calendar-grid">' +
      grid +
      '</div><small>' +
      book.recent[0].date +
      ' 至 ' +
      book.today +
      (remote ? ' · 账号记录' : ' · 本机记录') +
      '</small>' +
      '<div class="ritual-counts">' +
      counts +
      '</div><h2>修行纪念</h2>' +
      (next ? '<p>再连续修行 ' + (next.days - book.streak) + ' 天可领取' + next.title + '。</p>' : '') +
      rewards +
      '<div class="book-actions">' +
      button('ritual', '修行') +
      button('recordList', '本机记录') +
      button('retreat', '共修小组') +
      '</div></div>'
    )
  }
  return { record, view, wear, sync, flush }
}
