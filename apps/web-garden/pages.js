import { oracleControls } from './oracle.js'
import { label as translated } from './labels.js'
import { colors } from './devotion.js'
import { offeringPages } from './offerings.js'
import { figureFor } from './figures.js'
import { gardens, visitorSite, places, lines } from './guide.js'
import { catalog, celebration, calendarDate } from './seasons.js'
import { landscape } from './illustrations.js'

const $ = (s) => document.querySelector(s)
const form = () => Object.fromEntries(new FormData($('.editor')))
const safe = (s) =>
  String(s ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
const note = (s) => '<div class="note">' + s + '</div>'
const str = (ts) => ts?new Date(ts).toLocaleDateString('zh-CN'):'时间未记录'
function field(name, label, attr = 'type="text" maxlength="60"') {
  return '<label>' + label + '<input name="' + name + '" ' + attr + '></label>'
}
const box = (key, placeholder, limit = 300, value = '') =>
  '<textarea name="' +
  key +
  '" rows="2" placeholder="' +
  placeholder +
  '" maxlength="' +
  limit +
  '">' +
  safe(value) +
  '</textarea>'
const reveal = {
  room: '本分房可见',
  private: '仅本人',
  pending: '待审核',
  hidden: '已下架',
  public: '已公开',
  link: '持链接可见',
}
const guideTexts = [
  ['入院', '沿地面浅色石板行走，抬头找正殿。门前的铜灯会为新来的人照亮入口。', 'go:0'],
  ['上香', '走到院中香炉，选上香，再看一缕清烟升起。', 'go:15'],
  ['点灯', '在祈愿中选一座殿，灯光会保留一天。', 'wish'],
  ['献花', '为在意的人选一枝花。写在花笺上的话，可以只留给自己。', 'bless'],
  ['写愿', '写一件今天可以做的事，给它留一点时间。自己保存的心愿也可以标记还愿。', 'write'],
  ['追思', '在远方留一个位置。写下称呼和想说的话，生卒年份与纪念日可以不填。', 'memory'],
  ['同游', '同一间寺院可看见同伴，满员会分庭。相隔再远，大家添的瓦都留在同一处雨廊。', 'share'],
  ['陪伴', '给还没遇见的朋友留一杯茶。茶亭也会告诉你是否有同伴留下的茶。', 'go:9'],
  ['呼吸', '坐下后松开手指，按屏幕上的呼吸节奏停一会儿。结束后可查看本次时间。', 'meditate'],
  ['节律', '慢慢敲击，一次只数一下。选择一个适合今天的目标，记得让手腕休息。', 'counter'],
  ['共建', '一人一次带一片瓦，沿着地图把它放上雨廊。完成一段屋顶要 12 片瓦。', 'go:11'],
  ['归途', '去走一段绕塔的小径。每次回到原处，试着从另一个方向看山。', 'go:10'],
]
const goals = ['平安', '健康', '学业', '事业', '姻缘', '家人', '追思']
const targets = ['自己', '父母', '孩子', '伴侣', '家人', '朋友', '重要的人']
const meanings = [
  '留一份安心',
  '希望身体舒展',
  '给专注留出时间',
  '一步步地走',
  '珍惜相遇',
  '陪伴日常',
  '记住相处的时光',
]
const happy = ['山茶', '玉兰', '睡莲', '桂花']
const card = (e, btn) =>
  note(
    '<small>' +
      safe(e.kind) +
      ' · ' +
      safe(e.signature) +
      ' · ' +
      str(e.created) +
      '</small><p>' +
      safe(e.body) +
      '</p>' +
      (e.finished ? '<b>已还愿</b>' + (e.gratitude ? '<p>' + safe(e.gratitude) + '</p>' : '') : '') +
      (e.blessings ? '<small>' + e.blessings + ' 人随喜</small>' : '') +
      btn,
  )
const asForm = (s) => '<form class="editor" autocomplete="off">' + s + '</form>'
const readOnly = '<small>离线版保存在本机。账号、共用内容和工作台请从本机多人版打开。</small>'
let seat
export function enterSeat(key) {
  seat = key
}
export async function api(action, site, data = {}) {
  if (seat && ['post', 'lights', 'report', 'blessLight', 'wearReward', 'refreshOffering'].includes(action))
    data = { ...data, seat }
  const host = window.frameElement?.wenxuan
  if (host) return host.request({ ...data, site, action })
  const res = await fetch('./api', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ ...data, site, action }),
  })
  const result = await res.json()
  if (!res.ok) throw Error(result.error || '请重新打开寺院服务')
  return result
}
export function pages({
  startOracle,
  view,
  button: b,
  primary,
  go,
  state,
  remember,
  save,
  restore,
  net,
  refreshLights,
  setGardenBenefits,
  wishList,
  recordPractice,
  refreshDisplays,
  announce,
  visitOffering,
  locateLight,
  sound,
  local,
}) {
  const host = window.frameElement?.wenxuan
  const shop =
    host?.payments &&
    offeringPages({
      gateway: host.payments,
      view,
      b,
      primary,
      safe,
      state,
      setGardenBenefits,
      refreshDisplays,
      announce,
      visitOffering,
      sound,
      alias: () => local.alias,
    })
  const siteMode = /^https?:$/.test(location.protocol)
  const list = (items) => '<div class="grid two">' + items.map(([key, title]) => b(key, title)).join('') + '</div>'
  const issue = (err) => {
    if (!$('#panel').open) view('寺院提示', '')
    const host = $('#content')
    let msg = $('#formIssue')
    if (!msg) {
      msg = document.createElement('p')
      msg.id = 'formIssue'
      msg.setAttribute('role', 'alert')
      host.append(msg)
    }
    msg.textContent = err.message || '寺院服务暂时不可用'
    msg.scrollIntoView({ block: 'nearest' })
  }
  let draft = { goal: 0, target: 0, flower: 0, text: '' },
    studioSite,
    selectedItem,
    officeReturn = 'account'

  async function dispatch(cmd) {
    const [k, arg] = cmd.split(':'),
      n = Number(arg),
      { site, region, stats, catalogMode } = state()
    const office = [
      'voiceBoard',
      'voiceSetup',
      'voiceSave',
      'voiceReset',
      'voiceGlobal',
      'globalSave',
      'studio',
      'manage',
      'siteInfo',
      'appoint',
      'event',
      'toggleEvent',
      'approve',
      'reject',
      'publish',
      'hide',
      'print',
      'studioSite',
      'exportCSV',
    ].includes(k)
    if (k === 'studioSite') studioSite = n
    const scope = office ? (studioSite ?? site) : site
    const call = (action, data) => api(action, scope, data)
    const open = (title, html) => view(title, html)
    const error = (s) => {
      throw new Error(s)
    }

    if (shop && k.startsWith('gift')) return shop(k, arg)
    if (k === 'library') {
      const info = siteMode ? (await call('open')).sites.find((o) => o.site === site) : null
      const expanded = matchMedia('(min-width: 960px) and (min-height: 700px)').matches
      const section = (title, items) =>
        '<details' + (expanded ? ' open' : '') + '><summary>' + title + '</summary>' + list(items) + '</details>'
      return open(
        '祈福堂',
        landscape(site) +
          '<h2>' +
          region.title +
          ' · ' +
          region.city +
          '</h2><p>' +
          safe(info?.intro || '从一盏灯开始，选一条今天想走的路。') +
          '</p>' +
          (info?.notice ? note(safe(info.notice)) : '') +
          '<div data-library>' +
          list([
            ['wish', '祈愿'],
            ['oracle', '摇签与掷筊'],
            ['bless', '为谁祈愿'],
            ['calendar', '节令日历'],
          ]) +
          section('游园与活动', [
            ['spaces', '殿堂与小景'],
            ['reader', '游园指南'],
            ['events', '寺院活动'],
            ['circles', '同行小组'],
          ]) +
          section('心愿与记录', [
            ['wall', '心愿墙'],
            ['remembrance', '追思册'],
            ...(shop
              ? [['gift', '随喜供养'], ['giftHistory', '供奉记录']]
              : host ? [] : [['trial', '模拟订单']]),
          ]) +
          section('账号与说明', [
            ['account', host ? '问玄账号' : '独立账号'],
            ['policy', '隐私与说明'],
          ]) +
          '</div>' +
          primary('map', '回到地图'),
      )
    }
    if (k === 'policy')
      return open(
        '隐私与说明',
        note(
          host
            ? !shop ? '这里是问玄·十方。仅供文化体验，园区暂未开放收款。'
              : catalogMode === 'mock' ? '日常祈愿免费。供奉为模拟体验，不扣款。'
              : catalogMode === 'stripe_test' ? '日常祈愿免费。供奉使用测试付款。'
              : '日常祈愿免费。供奉金额以付款确认页为准。'
            : '问玄·十方展示虚拟寺院。内容是文化体验，不承诺现实效果。所有数字商品均为本机模拟，不会扣款。',
        ) +
          '<p>本机祈愿簿与偏好保存在当前浏览器。账号记录需登录后查看。只有自己主动提交至心愿墙的内容才进入审核，持链接可见的分享可随时撤回。</p><p>请勿填写真实身份证明、财务信息或私人病历。公开墙可举报，登录后可撤回、删除个人记录及导出本机祈愿簿。</p>' +
          list([
            ['export', '导出本机祈愿簿'],
            ['mine', '管理账号记录'],
            ['feedback', '意见反馈'],
            ...($('#libraryBack')?.hidden === false ? [] : [['library', '返回祈福堂']]),
          ]),
      )
    if (k === 'export' || k === 'exportCSV') {
      const csv = k === 'exportCSV'
      let data = JSON.stringify({ history: local.history, counts: local.counts, visits: local.visits }, null, 2)
      if (csv) {
        const m = await call('manage')
        data =
          '\ufeff' +
          [['活动', '时间', '报名人', '状态'], ...m.roster.map((r) => [r.title, r.start, r.alias, r.status])]
            .map((row) =>
              row
                .map(
                  (x) =>
                    '"' +
                    String(x)
                      .replace(/^[=+@-]/, "'$&")
                      .replaceAll('"', '""') +
                    '"',
                )
                .join(','),
            )
            .join('\r\n')
      }
      const a = document.createElement('a')
      a.download = csv ? '寺院名册.csv' : '问玄·十方-祈愿簿.json'
      a.href = URL.createObjectURL(new Blob([data], { type: csv ? 'text/csv;charset=utf-8' : 'application/json' }))
      a.click()
      setTimeout(() => URL.revokeObjectURL(a.href), 1000)
      return
    }
    if (k === 'feedback')
      return open('意见反馈', asForm(box('note', '写给寺院管理员', 200) + primary('sendFeedback', '提交反馈')))
    if (k === 'sendFeedback') {
      const body = form().note.trim()
      if (!body) return error('请先填写内容')
      if (siteMode) await call('feedback', { body })
      else remember('意见反馈 · ' + body)
      return open(
        '已记录',
        note(siteMode ? '已送到寺院工作台。' : '意见保存在本机祈愿簿中。') + b('library', '回书房'),
      )
    }
    if (k === 'spaces' && region.chapels) return go('map')
    if (k === 'spaces' || k === 'reader') {
      const reading = k === 'reader'
      return open(
        reading ? '游园指南' : '十二处小景',
        landscape(site) +
          '<h2>' +
          region.title +
          '</h2>' +
          list(
            guideTexts.map(([title], i) => [
              'chapter:' + i,
              reading ? title : places[[0, 15, 14, 8, 7, 4, 13, 9, 5, 2, 12, 10][i]].title || title,
            ]),
          ) +
          b('library', '返回书房'),
      )
    }
    if (k === 'chapter') {
      const [title, para, to] = guideTexts[n]
      return open(title, landscape(site) + note(para) + primary(to, '去体验') + b('reader', '其他篇章'))
    }
    if (k === 'bless' || k === 'goalPick' || k === 'targetPick' || k === 'flowers') {
      if (k === 'bless') {
        draft = { goal: 0, target: 0, flower: 0, text: '' }
        return open('想送上哪一种祝福', list(goals.map((x, i) => ['goalPick:' + i, x])))
      }
      if (k === 'goalPick') {
        draft.goal = n
        return open('把祝福送给谁', list(targets.map((x, i) => ['targetPick:' + i, x])) + b('bless', '上一步'))
      }
      if (k === 'targetPick') draft.target = n
      return open(
        '选一枝花',
        landscape(site) +
          note(meanings[draft.goal] + ' · 给' + targets[draft.target]) +
          '<div class="flowers">' +
          happy
            .map((name, i) =>
              b(
                'petal:' + i,
                '<i style="--petal:' + ['#bc534a', '#e2ceae', '#cf8193', '#db9d33'][i] + '"></i>' + name,
              ),
            )
            .join('') +
          '</div>' +
          b('goalPick:' + draft.goal, '上一步'),
      )
    }
    if (k === 'petal') {
      draft.flower = n
      return dispatch('ceremony:0')
    }
    if (k === 'ceremony') {
      const stage = ['敬香', '点灯', '献花', '合掌'][n]
      sound(n === 1 ? 'bell' : 'bead')
      return open(
        stage,
        note('<div class="rite r' + n + '"><i></i></div>') +
          '<p>' +
          happy[draft.flower] +
          ' · ' +
          goals[draft.goal] +
          ' · ' +
          targets[draft.target] +
          '</p>' +
          primary(n === 3 ? 'blessed' : 'ceremony:' + (n + 1), ['敬香', '点灯', '献上花枝', '合掌写愿'][n]) +
          b('flowers', '重选花枝'),
      )
    }
    if (k === 'blessed') return dispatch('compose:ritual')
    if (k === 'oracle' || k === 'again') {
      open(
        '摇签与掷筊',
        '<div class="oracle">' + asForm(
          '<label>主题<select name="topic">' +
            goals.map(t => '<option value="' + t + '"' + (draft.topic === t ? ' selected' : '') + '>' + translated(t, local.lang) + '</option>').join('') +
            '</select></label>' +
            '<label>问题<textarea name="question" rows="1" maxlength="120" placeholder="' +
            safe(translated('选填，不上传', local.lang)) + '"></textarea></label>' +
            oracleControls(),
        ) +
          '<small class="oracle-note">' + translated('原创文字，供自我整理，不预测现实结果。', local.lang) + '</small></div>',
      )
      return startOracle((topic, moving) => {
        draft.topic = topic
        selectedItem = Math.floor(Math.random() * lines.length)
        open(
          '第 ' + (selectedItem + 1) + ' 签',
          '<div class="oracle-result">' + note('<div class="stick' + (moving ? ' arriving' : '') + '">问玄·十方　' + (selectedItem + 1) + '</div>') +
            '<p>' + safe(translated(draft.topic, local.lang)) + ' · ' + translated('先掷筊，再读签。', local.lang) + '</p>' +
            '<div class="oracle-actions">' + b('again', '再摇一次') + primary('blocks:read', '掷筊确认') + '</div>' +
            b('oracle', '返回签筒') + '</div>',
        )
      }, k === 'again')
    }
    if (k === 'blocks') {
      const a = Math.random() > 0.5,
        bv = Math.random() > 0.5
      const good = a !== bv
      sound('wood')
      return open(
        good ? '一平一凸 · 圣筊' : a ? '两凸 · 阴筊' : '两平 · 笑筊',
        '<div class="blocks"><i class="' +
          (a ? 'convex' : '') +
          '"></i><i class="' +
          (bv ? 'convex' : '') +
          '"></i></div>' +
          (arg === 'read' && good
            ? note(lines[selectedItem][0] + '<p>' + lines[selectedItem][1] + '</p>') +
              primary('go:' + lines[selectedItem][2], '循签前往')
            : primary(cmd, '再掷一次')) +
          b('oracle', '返回签筒'),
      )
    }
    if (k === 'calendar') {
      const season = celebration(region.zone)
      const events = [
        ['03-21', '山花节', 7],
        ['06-21', '莲池夜游', 8],
        ['09-23', '秋风茶会', 9],
        ['12-21', '冬日共灯', 14],
      ]
      return open(
        '节令日历',
        landscape(site) +
          '<h2>' +
          region.city +
          ' · ' +
          season.ymd +
          '</h2>' +
          note((season.name || '平常的一天') + '<br>自设节庆日 20 时同坐，岁末 23 时开始合鸣。') +
          events
            .map(([date, name, to]) => b('go:' + to, date + '　' + name + '<small>前往</small>', 'row'))
            .join('') +
          b(
            'go:6',
            '岁末钟声　' + (season.newyear ? 108 : season.counting ? stats.rings || 0 : 0) + ' / 108',
            'row',
          ) +
          list([
            ['events', '活动报名'],
            ['meditate', '静坐'],
            ['today', '今日一愿'],
            ['library', '祈福堂'],
          ]),
      )
    }

    if (k === 'lightWish') {
      const choices = siteMode
        ? (seat ? '<option value="room">本分房可见 · 仅登录访客</option>' : '') +
          '<option value="private">账号私密</option><option value="link">持链接可见</option><option value="pending">申请公开</option>'
        : ''
      const shades = colors
        .map(
          ([title, hex], i) =>
            '<label style="--shade:' +
            hex +
            '"><input type="radio" name="color" aria-label="' +
            title +
            '" value="' +
            i +
            '" ' +
            (i === 0 ? 'checked' : '') +
            '><span>' +
            title +
            '</span></label>',
        )
        .join('')
      open(
        '挂一盏许愿灯',
        asForm(
          '<div class="rite-form"><fieldset class="lamp-shades"><legend>灯色</legend>' +
            shades +
            '</fieldset><label>写下心愿<textarea name="body" maxlength="60" rows="3" placeholder="愿家人平安" required></textarea></label><small data-count>0 / 60 · 保留 14 天</small><label>为谁祈愿（选填）<input name="forWhom" maxlength="24"></label><label>保存范围<select name="visibility"><option value="device">仅保存在本机</option>' +
            choices +
            '</select></label><div class="rite-submit">' +
            primary('post:wishLight', '挂上许愿灯') +
            '</div></div>',
        ) +
          '<div class="wish-tree"><h2>树上的愿灯</h2><div data-tree-list>' +
          wishList() +
          '</div></div>',
      )
      const msg = $('#content textarea')
      msg.oninput = () => {
        $('#content [data-count]').textContent = msg.value.length + ' / 60 · 保留 14 天'
      }
      return
    }
    if (k === 'compose' || k === 'memory' || k === 'write' || k === 'remembrance') {
      const isM = k === 'memory' || k === 'remembrance'
      const isR = arg === 'ritual'
      const item = isM ? '追思' : arg === 'lamp' ? '明灯' : '心愿'
      const max = isM ? 180 : isR ? 260 : 60
      return open(
        isM ? '追思册' : item + ' · ' + region.title,
        (isR ? note('为' + targets[draft.target] + '献' + happy[draft.flower] + ' · ' + goals[draft.goal]) : '') +
          asForm(
            (isM
              ? field('who', '名字或昵称', 'maxlength="26" placeholder="亲友或宠物"') +
                field('years', '生卒年份', 'maxlength="16" placeholder="选填"') +
                field('anniversary', '纪念日', 'type="date"')
              : '') +
              box('body', isM ? '想留给你的话' : '写下一句话', max, draft.text) +
              '<label>保存范围<select name="visibility"><option value="device">本机祈愿簿</option>' +
              (siteMode
                ? '<option value="private">账号私密</option><option value="link">持链接可见</option><option value="pending">申请公开</option>'
                : '') +
              '</select></label>' +
              (siteMode ? '<label>对外显示账号昵称<input type="checkbox" name="signed"></label>' : '') +
              primary('post:' + (isM ? 'mem' : isR ? 'ritual' : arg === 'lamp' ? 'lamp' : 'wish'), '保存' + item),
          ) +
          '<small>本机祈愿簿在同一浏览器可见。账号分享需要先登录。公开内容仅在通过审核后展示。</small>' +
          list([
            ['mine', '我的账号记录'],
            ['wall', '心愿墙'],
          ]),
      )
    }
    if (k === 'post') {
      const f = form()
      let body = f.body.trim()
      if (!body) return error('请先写一句话')
      const kind = arg === 'mem' ? '追思' : arg === 'lamp' ? '明灯' : '心愿'
      if (arg === 'mem') {
        if (!f.who.trim()) return error('请填写称呼')
        body = f.who.trim() + ' ' + f.years + ' · ' + body
      }
      if (arg === 'ritual')
        body = '给' + targets[draft.target] + '的' + happy[draft.flower] + ' · ' + goals[draft.goal] + ' · ' + body
      if (arg === 'wishLight' && f.forWhom.trim()) body = '为' + f.forWhom.trim() + '祈愿 · ' + body
      let result
      if (f.visibility === 'device') {
        remember(kind + ' · ' + body, kind === '追思' ? null : kind)
        if (local.history[0].marker) local.history[0].marker.color = Number(f.color ?? 0)
        local.history[0].anniversary = f.anniversary
        save()
      } else
        result = await call('post', {
          kind,
          body,
          visibility: f.visibility,
          color: Number(f.color ?? 0),
          signed: !!f.signed,
          anniversary: f.anniversary,
        })
      if (kind === '心愿') recordPractice('wish')
      if (kind !== '追思') await refreshLights()
      const recordID = result?.id || local.history[0]?.marker?.id
      draft.text = ''
      sound('bowl')
      return open(
        '已保存',
        note(f.visibility === 'device' ? '保存在本机祈愿簿。' : reveal[f.visibility]) +
          (f.visibility === 'link' ? primary('sharePost:' + result.id, '查看分享链接') : '') +
          (kind !== '追思' ? primary('locate:' + recordID, '去看我的灯') : '') +
          b(result ? 'mine' : 'self', '查看记录') +
          b('close', '回寺院'),
      )
    }
    if (!siteMode)
      return open(
        '本机多人服务',
        readOnly +
          list([
            ['self', '本机祈愿簿'],
            ['map', '回寺院'],
            ['bless', '写一份祝福'],
            ['policy', '隐私说明'],
          ]),
      )
    if (k === 'wall') {
      const rows = await call('public')
      return open(
        region.title + ' · 心愿墙',
        primary('write', '留下心愿') +
          (rows.length
            ? rows.map((e) => card(e, b('report:' + e.id, '举报') + b('sharePost:' + e.id, '分享'))).join('')
            : note('这里还没有通过审核的心愿。')) +
          b('account', '管理我的记录'),
      )
    }
    if (k === 'shared') {
      const item = await call('shared', { id: arg })
      const target = visitorSite(item.site)
      return open(
        '朋友的寄语',
        '<section class="rite-register">' +
          card(
            item,
            (item.kind === '心愿' && !item.mine ? b('sharedBless:' + arg + '.' + item.site, '随喜祝福') : '') +
              primary('site:' + target, '走进' + gardens[target].title),
          ) +
          '</section>',
      )
    }
    if (k === 'sharedBless' || k === 'blessLight') {
      const [id, where] = arg.split('.')
      await api('blessLight', where === undefined ? site : Number(where), { id })
      if (k === 'sharedBless') return open('随喜', note('祝福已送到。') + b('close', '回到殿前'))
      await refreshLights()
      return go('browse:7')
    }
    if (k === 'sharePost') {
      const href = new URL(host ? '/yunxiu/' : './', location.href).href + '?site=' + site + '&shared=' + arg
      return open(
        '分享记录',
        '<p>能打开链接的人可查看这份内容，撤回后链接失效。</p><textarea readonly rows="3" id="publicLink">' +
          safe(href) +
          '</textarea>' +
          primary('copyPost', '复制链接'),
      )
    }
    if (k === 'copyPost') {
      await navigator.clipboard.writeText($('#publicLink').value)
      return open('链接已复制', b('close', '回寺院'))
    }
    if (k === 'signout') {
      await call('signout')
      await refreshLights()
      return dispatch('account')
    }
    if (k === 'togglePass') {
      const input = $('#content .garden-account-form input[name=pass]')
      if (!input) return
      input.type = input.type === 'password' ? 'text' : 'password'
      $('#content [data-act=togglePass]').textContent = input.type === 'password' ? '显示' : '隐藏'
      return
    }
    if (k === 'signin' || k === 'signup' || k === 'setup') {
      const editor = $('#content .garden-account-form')
      if (!editor || editor.getAttribute('aria-busy') === 'true' || !editor.reportValidity()) return
      const f = form()
      const submit = editor.querySelector('button.primary')
      const label = submit.textContent
      editor.setAttribute('aria-busy', 'true')
      submit.disabled = true
      submit.textContent = '正在处理…'
      try {
        const { user } = await call(k, { name: f.name.trim(), pass: f.pass })
        await refreshLights()
        if (officeReturn === 'studio' && user.scope == null)
          return open(
            '访客账号',
            note('该账号未分配管理权限。请先由平台管理员指定所属寺院。') +
              b('account', '查看账号') +
              b('signout', '退出账号'),
          )
        return dispatch(k === 'setup' ? 'studio' : officeReturn)
      } finally {
        editor.removeAttribute('aria-busy')
        submit.disabled = false
        submit.textContent = label
      }
    }
    if (k === 'auth' || k === 'enrollLogin' || k === 'studioInit') {
      const mode = k === 'studioInit' ? 'setup' : k === 'enrollLogin' ? 'signup' : 'signin'
      return open(
        mode === 'setup' ? '设置首位寺院管理员' : mode === 'signup' ? '注册独立账号' : '独立站登录',
        '<form class="editor garden-account-form">' +
          field('name', '账号名', 'required maxlength="24" autocomplete="username" autocapitalize="none"') +
          '<div><label for="garden-password">口令</label><div class="garden-pass">' +
          '<input id="garden-password" name="pass" type="password" required minlength="8" maxlength="96" autocomplete="' +
          (mode === 'signin' ? 'current-password' : 'new-password') + '">' +
          b('togglePass', '显示') + '</div></div>' +
          (mode === 'signin' ? '' : '<small>至少 8 个字符，仅用于本寺院。</small>') +
          primary(mode, mode === 'setup' ? '创建寺院管理员' : mode === 'signin' ? '登录' : '注册') +
          '</form>' +
          (mode === 'setup' || officeReturn === 'studio'
            ? ''
            : b(mode === 'signin' ? 'enrollLogin' : 'auth', mode === 'signin' ? '创建独立账号' : '已有账号')),
      )
    }
    if (k === 'events') {
      const info = await call('open')
      const enrollments = info.user ? await call('enrolled') : []
      return open(
        '寺院活动',
        landscape(site) +
          '<h2>' +
          region.title +
          '</h2>' +
          (info.events.length
            ? info.events
                .map((e) =>
                  note(
                    '<b>' +
                      safe(e.title) +
                      '</b><p>' +
                      safe(e.start.replace('T', ' ')) + (e.description?'<br>'+safe(e.description):'')+
                      ' · ' +
                      e.capacity +
                      ' 人</p>' +
                      b('enrollForm:' + e.id, '填写报名'),
                  ),
                )
                .join('')
            : note('当前寺院没有开放的活动。')) +
          '<h2>我的报名</h2>' +
          (info.user
            ? enrollments
                .map((e) =>
                  note(
                    safe(e.title) +
                      ' · ' +
                      safe(e.alias) +
                      '<p>' +
                      safe(e.start.replace('T', ' ')) +
                      ' · ' +
                      e.status +
                      '</p>' +
                      (['待确认', '确认'].includes(e.status) ? b('cancel:' + e.id, '取消报名') : ''),
                  ),
                )
                .join('') || '<small>暂无报名</small>'
            : b('account', '登录后查询')) +
          b('library', '返回书房'),
      )
    }
    const info = await call('open')
    if (k === 'studio' && !info.ready) return dispatch('studioInit')
    if (!info.user) {
      officeReturn = cmd
      return dispatch('auth')
    }
    const user = info.user
    const admin = user.scope === -1
    if (k === 'account') {
      return open(
        host ? '问玄账号' : '独立账号',
        '<header class="garden-account-title"><strong>' + safe(user.name) +
          '</strong><small>' + (admin ? '平台管理员' : user.scope != null ? safe(gardens[user.scope].title) + ' · 寺务人员' : '寺院访客') +
          '</small></header>' +
          list([
            ['mine', '账号记录'],
            ['family', '常用姓名'],
            ['events', '活动报名'],
            ['circles', '同行小组'],
            ['backupConfirm', '备份本机祈愿簿'],
            ['restoreConfirm', '恢复账号备份'],
            ...(host
              ? shop
                ? [
                    ['gift', '随喜供养'],
                    ['giftHistory', '供奉记录'],
                  ]
                : []
              : [
                  ['trial', '模拟订单'],
                  ['signout', '退出账号'],
                ]),
          ]) +
          (user.scope != null ? primary('studio', '进入工作台') : '') +
          (host
            ? '<small>随问玄登录和退出。本机祈愿簿按账号分别保存。</small>'
            : '<small>退出账号不会清除本机祈愿簿。</small>'),
      )
    }
    if (k === 'backupConfirm' || k === 'restoreConfirm') {
      return open(
        '确认操作',
        note(
          k === 'backupConfirm'
            ? '把本机祈愿簿、计数与装束保存到当前账号，会覆盖该账号之前的备份。'
            : '用当前账号的备份覆盖本机祈愿簿、计数和装束。同浏览器使用者可以看见。',
        ) +
          primary(k === 'backupConfirm' ? 'backup' : 'restore', '确认') +
          b('account', '取消'),
      )
    }
    if (k === 'backup' || k === 'restore') {
      if (k === 'backup')
        await call('backup', {
          profile: {
            look: local.look,
            counts: local.counts,
            history: local.history,
            stamps: local.stamps,
            visits: local.visits,
          },
        })
      else {
        const snapshot = await call('restore')
        if (!snapshot) return error('这个账号还没有备份')
        restore(snapshot)
      }
      return open('操作完成', b('account', '返回账号'))
    }
    if (k === 'mine') {
      const records = await call('mine')
      return open(
        '账号记录',
        primary('write', '新心愿') +
          (records.length
            ? records
                .map((e) => {
                  const live = e.expires > Date.now()
                  let ops =
                    '<small>' +
                    gardens[e.site].title +
                    ' · ' +
                    (live ? reveal[e.status] + ' · 至 ' + str(e.expires) : '已过期') +
                    (e.metadata ? ' · 纪念日 ' + safe(e.metadata.slice(5)) : '') +
                    '</small>'
                  if (live && gardens[e.site].chapels && ['心愿', '明灯'].includes(e.kind))
                    ops += b('locate:' + e.id + ':' + e.site, '看这盏灯')
                  if (live && !e.finished && e.kind === '心愿') ops += b('resolve:' + e.id, '还愿')
                  if (live && ['link', 'public'].includes(e.status)) ops += b('sharePost:' + e.id, '分享链接')
                  if (e.status !== 'private') ops += b('withdraw:' + e.id, '撤回')
                  ops += b('removePost:' + e.id, '删除')
                  return card(e, ops)
                })
                .join('')
            : note('还没有账号记录。')) +
          b('account', '返回账号'),
      )
    }
    if (k === 'resolve' || k === 'done')
      return open(
        '还愿',
        asForm(
          '<div class="rite-form"><p>原灯将开出一朵白莲，保留三十天。可见范围沿用原愿灯。</p><label>还愿的话（选填）<textarea maxlength="60" name="gratitude" rows="3"></textarea></label>' +
            primary((k === 'done' ? 'finishHere:' : 'finishWish:') + arg, '点亮白莲') +
            '</div>',
        ),
      )
    if (['report', 'finishWish', 'withdraw', 'removePost'].includes(k)) {
      const action = k === 'removePost' ? 'remove' : k === 'finishWish' ? 'resolve' : k
      await call(action, { id: arg, ...(k === 'finishWish' ? { gratitude: form().gratitude.trim() } : {}) })
      if (k === 'finishWish') {
        const entries = await call('mine')
        const changed = entries.find((e) => e.id === arg)
        if (changed && gardens[changed.site].chapels) return locateLight(arg, changed.site)
      }
      if (k !== 'report') await refreshLights()
      if (k === 'report') return open('已提交举报', b('wall', '回到心愿墙'))
      return dispatch('mine')
    }
    if (k === 'circles') {
      const rows = await call('circles')
      return open(
        '同行小组',
        list([
          ['createGroup', '创建小组'],
          ['joinGroup', '用邀请码加入'],
        ]) +
          (rows
            .map((c) =>
              note(
                '<b>' +
                  safe(c.title) +
                  '</b><p>' +
                  gardens[visitorSite(c.site)].title +
                  ' · 当地 ' +
                  c.minute +
                  '<br>邀请码 ' +
                  c.code +
                  '</p><p>今天 ' +
                  c.today +
                  ' / ' +
                  c.count +
                  ' 人已修行 · 共 ' +
                  c.days +
                  ' 天达标</p>' +
                  (host
                    ? b('groupVisit:' + visitorSite(c.site), '入殿修行')
                    : b('checkin:' + c.code, '今日签到')) +
                  (host ? '' : b('site:' + visitorSite(c.site), '同游')) +
                  b('leave:' + c.code, '退出'),
              ),
            )
            .join('') || note('邀请同伴，每日至少一半成员修行即可计一天。')) +
          (host ? '<small>在小组所在殿堂合掌、礼拜或静坐后自动计入共修。</small>' : '') +
          b('meditate', '开始静坐'),
      )
    }
    if (k === 'createGroup' || k === 'joinGroup') {
      const make = k === 'createGroup'
      return open(
        make ? '创建同行小组' : '加入同行小组',
        asForm(
          (make
            ? field('title', '名称', 'maxlength="24"') +
              field('minute', '祈福时间', 'type="time" value="20:00"') +
              '<small class="circle-time">' + safe(new Intl.DateTimeFormat('zh-CN', { timeZone: region.zone, timeZoneName: 'long' }).formatToParts(new Date()).find(part => part.type === 'timeZoneName')?.value || region.zone) + '</small>'
            : field('code', '邀请码', 'maxlength="8"')) +
            primary(make ? 'createCircle' : 'join', make ? '创建' : '加入'),
        ),
      )
    }
    if (['checkin', 'leave', 'join', 'createCircle'].includes(k)) {
      await call(k, arg ? { id: arg } : form())
      return dispatch('circles')
    }
    if (k === 'family' || k === 'addFamily' || k === 'dropFamily') {
      if (k === 'addFamily') await call('familyAdd', form())
      if (k === 'dropFamily') await call('familyDrop', { id: arg })
      const names = await call('family')
      return open(
        '常用姓名',
        names.map((o) => b('dropFamily:' + o.id, safe(o.alias) + '<small>移除</small>', 'row')).join('') +
          asForm(field('alias', '称呼', 'maxlength="30"') + primary('addFamily', '保存常用称呼')) +
          b('account', '返回账号'),
      )
    }
    if (k === 'enrollForm') {
      const names = await call('family')
      return open(
        '活动报名',
        asForm(
          field('alias', '报名人', 'list="names" maxlength="30"') +
            '<datalist id="names">' +
            names.map((e) => '<option value="' + safe(e.alias) + '"></option>').join('') +
            '</datalist>' +
            primary('enroll:' + arg, '提交申请'),
        ) + '<small>体验版。提交后等待工作人员确认，不涉及费用。</small>',
      )
    }
    if (k === 'enroll' || k === 'cancel') {
      await call(k, { id: arg, ...(k === 'enroll' ? form() : {}) })
      return dispatch('events')
    }
    if (k === 'trial') {
      const orders = await call('orders')
      return open(
        '订单演练',
        note('<b>平台自收 · 全程模拟</b><br>不扣费、不收集付款资料、不与寺院结算。标价为演练数据。') +
          catalog
            .map((p) =>
              b('buy:' + p.sku, p.name + '<small>模拟 $' + (p.cents / 100).toFixed(2) + '</small>', 'row'),
            )
            .join('') +
          '<h2>模拟流水</h2>' +
          orders
            .map((o) =>
              note(
                safe(catalog.find((p) => p.sku === o.sku)?.name) +
                  ' · ' +
                  o.status +
                  '<small>' +
                  str(o.created) +
                  ' · 模拟 $' +
                  (o.cents / 100).toFixed(2) +
                  '</small>' +
                  (o.status === '待模拟'
                    ? b('simulate:' + o.id, '继续演练')
                    : o.status === '模拟成功'
                      ? (o.expires > o.created ? '<small>模拟期限至 ' + str(o.expires) + '</small>' : '') +
                        b('refund:' + o.id, '模拟退款')
                      : ''),
              ),
            )
            .join('') +
          b('account', '返回账号'),
      )
    }
    if (k === 'buy' || k === 'simulate') {
      const id = k === 'buy' ? (await call('trial', { sku: arg })).id : arg
      return open(
        '模拟收银台',
        note('这是模拟测试，不产生任何实际付款。') +
          primary('pay:' + id, '模拟成功') +
          list([
            ['failed:' + id, '模拟失败'],
            ['abort:' + id, '模拟取消'],
          ]),
      )
    }
    if (['pay', 'refund', 'failed', 'abort'].includes(k)) {
      await call('trialResult', {
        id: arg,
        status: { pay: '模拟成功', refund: '模拟退款', failed: '模拟失败', abort: '模拟取消' }[k],
      })
      return dispatch('trial')
    }
    if (k === 'studioSite') return dispatch('manage')
    if (k === 'voiceBoard') {
      if (!admin) return error('仅平台管理员可查看语音配置')
      const { setup, hasNativeAddress, hasTextAddress } = await call('voiceBoard')
      const modes = {
        closed: '已关闭',
        native: '原生语音',
        text: host ? '问玄语音' : '文字模型配语音',
        none: '未配置',
      }
      const configured = setup.filter((i) => ['native', 'text'].includes(i.mode)).length
      return open(
        '各殿回应 · ' + gardens[scope].title,
        '<div class="deskHead"><strong>' +
          configured +
          ' / ' +
          setup.length +
          (host ? ' 已开放</strong>' : ' 已配置</strong>') +
          b('voiceGlobal:0', '统一设置') +
          '</div>' +
          (host
            ? '<small>沿用问玄模型。选择殿位可调整音色、语气和开关。</small>'
            : '<small>仅检查配置，不发送录音或请求供应商。选择殿位可单独调整。</small>') +
          '<div class="voiceBoard">' +
          setup
            .map((s) =>
              b(
                'voiceSetup:' + s.hall,
                '<span class="deskIcon">' +
                  safe([...s.name][0]) +
                  '</span><span><b>' +
                  safe(s.name) +
                  '</b><small>' +
                  s.place +
                  ' · ' +
                  (s.custom ? '独立设置' : '随统一设置') +
                  '</small></span><span class="deskMode">' +
                  modes[s.mode] +
                  ' ›</span>' +
                  (s.missing.length
                    ? '<small class="needed">' +
                      (s.mode === 'text' ? '原生语音还缺' : '缺少') +
                      ' ' +
                      s.missing.join('、') +
                      '</small>'
                    : ''),
                'deskRole',
              ),
            )
            .join('') +
          '</div>' +
          (host
            ? ''
            : '<details><summary>服务地址与接入</summary><p>原生语音地址 ' +
              (hasNativeAddress ? '已配置' : '未配置') +
              '，文字对话地址 ' +
              (hasTextAddress ? '已配置' : '未配置') +
              '。</p><p>原生语音使用服务端 GARDEN_AUDIO_BASE_URL，另填模型和音色。服务密钥留在服务端。没有指定服务时，访客只能试听示例。</p></details>') +
          b('manage', '返回工作台'),
      )
    }
    if (['voiceSetup', 'voiceSave', 'voiceReset', 'voiceGlobal', 'globalSave'].includes(k)) {
      if (!admin) return error('仅平台管理员可以配置模型')
      const hall = n || 0,
        global = k === 'voiceGlobal' || k === 'globalSave'
      const changing = ['voiceSave', 'globalSave', 'voiceReset'].includes(k)
      const args = { hall, global }
      if (changing) {
        if (k === 'voiceReset') args.reset = true
        else Object.assign(args, form())
      }
      const data = await call(changing ? 'setVoice' : 'voiceInfo', args)
      const figure = figureFor(scope, hall)
      const cfg = global ? data.admin.defaults : data.admin.overrides
      const f = (key, label, hint = '留空沿用统一设置', len = 100) =>
        field(
          key,
          label,
          'maxlength="' + len + '" value="' + safe(cfg[key] || '') + '" placeholder="' + safe(hint) + '"',
        )
      const defaults = data.admin.defaults
      return open(
        global ? (host ? '统一回应风格' : '统一模型设置') : '有求必应 · ' + gardens[scope].title,
        (changing ? note('已保存设置。新对话将使用最新配置。') : '') +
          (global
            ? ''
            : b('voiceBoard', '‹ 各殿回应') + '<h2>' + figure.place + ' · ' + safe(data.name) + '</h2>') +
          (host
            ? '<small>模型跟随「模型与连接」里的默认聊天设置。</small>'
            : '<small>原生语音优先，收发声音。文字模型模式由后台做听写和朗读。</small>') +
          asForm(
            '<label>开放回应<input name="enabled" type="checkbox" ' +
              ((cfg.enabled ?? defaults.enabled) ? 'checked' : '') +
              '></label>' +
              (!global && !gardens[scope].chapels ? f('name', '角色名', figure.name, 24) : '') +
              (host
                ? ''
                : f('audioModel', '原生语音模型', (!global && defaults.audioModel) || '支持声音输入和输出') +
                  f('audioVoice', '语音音色', (!global && defaults.audioVoice) || '供应商音色名') +
                  f('chat', '对话模型', (!global && defaults.chat) || '填写服务端模型标识') +
                  f(
                    'stt',
                    '转写模型',
                    (!global && defaults.stt) || (data.offlineSTT ? '本机中文听写' : '使用浏览器'),
                  ) +
                  f(
                    'tts',
                    '合成模型',
                    (!global && defaults.tts) ||
                      (data.endpoints.tts === '本机 macOS' ? '本机中文朗读' : '使用浏览器'),
                  ) +
                  f('voice', '音色标识', global ? '供应商音色编号' : defaults.voice || '按角色选择') +
                  '<small>系统听写或朗读可填 macos。Mac 音色可选 tingting、meijia、elder、reed、sandy、eddy。</small>') +
              (host
                ? '<label>回应音色<select name="voice">' +
                  [
                    '随角色',
                    '温和女声',
                    '清亮女声',
                    '柔和女声',
                    '沉静女声',
                    '沉稳男声',
                    '清朗男声',
                    '温和男声',
                    '浑厚男声',
                  ]
                    .map((label, i) => {
                      const value = i ? String(44 + i) : ''
                      return (
                        '<option value="' +
                        value +
                        '" ' +
                        ((cfg.voice || '') === value ? 'selected' : '') +
                        '>' +
                        label +
                        '</option>'
                      )
                    })
                    .join('') +
                  '</select></label>'
                : '') +
              box('prompt', '角色语气与回应风格，最多 500 字', 500, cfg.prompt || '') +
              (host
                ? ''
                : '<small>原生语音 ' +
                  safe(data.nativeAudio ? data.endpoints.audioModel : '未配置') +
                  '　文字对话 ' +
                  safe(data.endpoints.chat || '未连接') +
                  '　转写 ' +
                  safe(data.endpoints.stt || '浏览器') +
                  '　合成 ' +
                  safe(data.endpoints.tts || '系统') +
                  '</small>') +
              primary((global ? 'globalSave:' : 'voiceSave:') + hall, '保存配置'),
          ) +
          (global
            ? b('voiceSetup:' + hall, '返回造像设置')
            : list([
                ['voiceGlobal:' + hall, host ? '统一回应风格' : '统一模型设置'],
                ['voiceReset:' + hall, '恢复继承'],
              ])) +
          b('manage', '返回工作台'),
      )
    }
    if (k === 'studio') {
      if (user.scope === null) return error('该账号没有管理权限')
      studioSite = admin ? site : user.scope
      return dispatch('manage')
    }
    if (k === 'manage') {
      const payload = await call('manage')
      const { pending, events, roster, orders, world, feedback } = payload
      const current = info.sites.find((s) => s.site === scope)
      const review = pending
        .map((e) =>
          card(
            e,
            '<small>' +
              (e.status === 'public' ? '已公开' : '待审核') +
              ' · 举报 ' +
              e.reports +
              '</small>' +
              (e.status === 'pending' ? b('publish:' + e.id, '通过') : '') +
              b('hide:' + e.id, '下架'),
          ),
        )
        .join('')
      const rosterTable = roster
        .map((e) =>
          note(
            '<strong>' +
              safe(e.alias) +
              '</strong> · ' +
              e.status +
              '<small>' +
              safe(e.title) +
              ' · ' +
              safe(e.start.replace('T', ' ')) +
              '</small>' +
              (e.status === '待确认' ? b('approve:' + e.id, '确认') + b('reject:' + e.id, '驳回') : ''),
          ),
        )
        .join('')
      return open(
        '工作台 · ' + gardens[scope].title,
        (admin
          ? '<label>管理范围<select id="switchSite">' +
            gardens
              .map(
                (v, i) =>
                  '<option value="' + i + '" ' + (i === scope ? 'selected' : '') + '>' + v.title + '</option>',
              )
              .join('') +
            '</select></label>'
          : '') +
          (admin ? primary('voiceBoard', '有求必应与模型') : '') +
          '<p>寺院灯数 ' +
          world.lights +
          ' · 瓦片 ' +
          world.tiles +
          ' · 留茶 ' +
          world.tea +
          '</p>' +
          '<details open><summary>寺院主页</summary>' +
          asForm(
            box('intro', '介绍 · 300 字以内', 300, current?.intro) +
              box('notice', '公告 · 120 字以内', 120, current?.notice) +
              '<label>开放入园<input type="checkbox" name="enabled" ' +
              (current?.enabled === 0 ? '' : 'checked') +
              '></label>' +
              primary('siteInfo', '保存寺院资料'),
          ) +
          '</details>' +
          '<details><summary>活动与名额 · ' +
          events.length +
          '</summary>' +
          events
            .map((e) =>
              b(
                'toggleEvent:' + e.id,
                safe(e.title) +
                  ' ' +
                  e.registered +
                  '/' +
                  e.capacity +
                  '<small>' +
                  (e.open ? '暂停' : '重新开放') +
                  '</small>',
                'row',
              ),
            )
            .join('') +
          asForm(
            field('title', '活动名') +
              field('start', '当地时间', 'type="datetime-local"') +
              field('capacity', '名额', 'type="number" value="30" min="1" max="5000"') +
              primary('event', '发布活动'),
          ) +
          '</details>' +
          '<details id="roll"><summary>报名名册 · ' +
          roster.filter(row=>row.status==='待确认').length +
          '</summary>' +
          rosterTable +
          list([
            ['print', '打印'],
            ['exportCSV', '导出 CSV'],
          ]) +
          '</details>' +
          '<details><summary>公开审核与举报 · ' +
          pending.filter(row=>row.status==='pending'||row.reports>0).length +
          '</summary>' +
          (review || '<p>暂无待处理内容</p>') +
          '</details>' +
          '<details><summary>反馈 · ' +
          feedback.length +
          '</summary>' +
          feedback.map((e) => note(safe(e.body))).join('') +
          '</details>' +
          (admin && !host
            ? '<details><summary>人员分工</summary><div id="operator">' +
              field('person', '寺院账号') +
              list([
                ['appoint', '指派本寺'],
                ['appoint:revoke', '取消权限'],
              ]) +
              '</div></details><details><summary>平台模拟流水 · ' +
              orders.length +
              '</summary><p>成功未退模拟金额 $' +
              (orders.filter((o) => o.status === '模拟成功').reduce((v, o) => v + o.cents, 0) / 100).toFixed(2) +
              '</p>' +
              orders
                .map((o) =>
                  note(
                    str(o.created) + ' · ' + safe(o.sku) + ' · ' + o.status + ' · $' + (o.cents / 100).toFixed(2),
                  ),
                )
                .join('') +
              '</details>'
            : '') +
          (host
            ? ''
            : list([
                ['site:' + scope, '查看寺院'],
                ['account', '个人账号'],
              ])),
      )
    }
    if (k === 'print') {
      window.print()
      return
    }
    if (['event', 'siteInfo', 'appoint', 'publish', 'hide', 'approve', 'reject', 'toggleEvent'].includes(k)) {
      const values =
        k === 'appoint'
          ? { name: $('#operator input').value, revoke: arg === 'revoke' }
          : k === 'event' || k === 'siteInfo'
            ? Object.fromEntries(new FormData($('#content [data-act="' + k + '"]').form))
            : { id: arg }
      await call(k, values)
      await dispatch('manage')
      const sections = { event: 1, toggleEvent: 1, approve: 2, reject: 2, hide: 3, publish: 3, appoint: 5 }
      if (sections[k] !== undefined) {
        const d = $('#content').querySelectorAll('details')[sections[k]]
        d.open = true
        d.scrollIntoView({ block: 'nearest' })
      }
      return
    }
    error('暂时无法打开该内容')
  }
  $('#content').addEventListener('change', (e) => {
    if (e.target.id === 'switchSite') dispatch('studioSite:' + e.target.value).catch(issue)
  })
  $('#content').addEventListener('submit', (e) => {
    e.preventDefault()
    e.target.querySelector('button.primary')?.click()
  })
  return (command) => dispatch(command).catch(issue)
}
