import { operations } from './operations.mjs'
import { dirname, join } from 'node:path'
import { liturgyAudio } from './chant.js'
import { practiceBook } from './practice.mjs'
import { colors, paidLook } from './devotion.js'
import { spokenReply } from './speech.mjs'
import { createVoices } from './voices.mjs'
import { figureFor } from './figures.js'
import { DatabaseSync } from 'node:sqlite'
import { randomBytes, scryptSync, timingSafeEqual } from 'node:crypto'
import { gardens, hallCount } from './guide.js'
import { catalog, calendarDate } from './seasons.js'

const newId = () => randomBytes(18).toString('hex')
const day = 86400000
function check(ok, note = '无法处理这个请求') {
  if (!ok) throw new RangeError(note)
}
function text(s, max = 120) {
  check(typeof s === 'string' && s.trim().length > 0 && s.length <= max, '请检查填写的内容或长度')
  return s.trim()
}
export function community(
  file = ':memory:',
  now = Date.now,
  services = createVoices(),
  notify = () => {},
  hosting = null,
  membership = () => undefined,
  activity = () => [],
) {
  const shared = hosting?.platform
  const defaults = {
    enabled: true,
    audioModel: '',
    audioVoice: '',
    chat: '',
    stt: '',
    tts: '',
    voice: '',
    prompt: '',
    name: '',
  }
  const db = new DatabaseSync(file)
  db.exec(`
    CREATE TABLE IF NOT EXISTS platform_profiles(owner TEXT PRIMARY KEY,profile TEXT);
    CREATE TABLE IF NOT EXISTS people(id TEXT PRIMARY KEY,name TEXT UNIQUE,salt TEXT,verifier BLOB,scope INTEGER,profile TEXT);
    CREATE TABLE IF NOT EXISTS sessions(id TEXT PRIMARY KEY, person TEXT,until INTEGER);
    CREATE TABLE IF NOT EXISTS sites(site INTEGER PRIMARY KEY, intro TEXT, notice TEXT, enabled INTEGER DEFAULT 1);
    CREATE TABLE IF NOT EXISTS worlds(site INTEGER PRIMARY KEY, state TEXT);
    CREATE TABLE IF NOT EXISTS posts(id TEXT PRIMARY KEY,owner TEXT,site INTEGER,kind TEXT,body TEXT,signature TEXT,status TEXT,created INTEGER,expires INTEGER,finished INTEGER DEFAULT 0,metadata TEXT);
    CREATE TABLE IF NOT EXISTS wish_details(post TEXT PRIMARY KEY, color INTEGER DEFAULT 0, room INTEGER, gratitude TEXT DEFAULT '');
    CREATE TABLE IF NOT EXISTS wish_blessings(post TEXT, person TEXT, PRIMARY KEY(post, person));
    CREATE TABLE IF NOT EXISTS circles(code TEXT PRIMARY KEY, owner TEXT, site INTEGER, title TEXT, minute TEXT);
    CREATE TABLE IF NOT EXISTS members(code TEXT, person TEXT,PRIMARY KEY(code,person));
    CREATE TABLE IF NOT EXISTS presence(code TEXT,person TEXT,activityDay TEXT,PRIMARY KEY(code,person,activityDay));
    CREATE TABLE IF NOT EXISTS events(id TEXT PRIMARY KEY,site INTEGER,title TEXT,start TEXT,capacity INTEGER,open INTEGER);
    CREATE TABLE IF NOT EXISTS enrollment(id TEXT PRIMARY KEY,event TEXT,person TEXT,alias TEXT,status TEXT,UNIQUE(event,person,alias));
    CREATE TABLE IF NOT EXISTS orders(id TEXT PRIMARY KEY,person TEXT,site INTEGER,sku TEXT,cents INTEGER,created INTEGER,status TEXT,expires INTEGER, UNIQUE(person,id));
    CREATE TABLE IF NOT EXISTS flags(post TEXT,person TEXT,PRIMARY KEY(post,person));
    CREATE TABLE IF NOT EXISTS casting(site INTEGER,hall INTEGER,settings TEXT,PRIMARY KEY(site,hall));
    CREATE TABLE IF NOT EXISTS names(id TEXT PRIMARY KEY,owner TEXT,alias TEXT, UNIQUE(owner,alias));
    CREATE TABLE IF NOT EXISTS feedback(id TEXT PRIMARY KEY,site INTEGER,body TEXT);
  `)
  const ops=operations(db,now,shared,loadWorld,notify,activity,shared&&file!==':memory:'?join(dirname(file),'published'):null)
  const practice = practiceBook(db)
  const chant = liturgyAudio(shared?.speech)
  const run = (sql, ...p) => db.prepare(sql).run(...p)
  const get = (sql, ...p) => db.prepare(sql).get(...p)
  const list = (sql, ...p) => db.prepare(sql).all(...p)
  const saveWorld = (site, world) => run('INSERT OR REPLACE INTO worlds VALUES(?,?)', site, JSON.stringify(world))
  function loadWorld(site) {
    return JSON.parse(
      get('SELECT state FROM worlds WHERE site=?', site)?.state || '{"tiles":0,"tea":0,"lights":0}',
    )
  }
  function active(site) {
    return !ops.paused(site) && get('SELECT enabled FROM sites WHERE site=?', site)?.enabled !== 0
  }
  function handle(input, cookie, signal = new AbortController().signal, identity) {
    const { action, site = 0, id } = input,
      ts = now()
    check(Number.isInteger(site) && gardens[site])
    const token = cookie?.match(/(?:^|; *)yx_sid=([a-f0-9]+)/)?.[1] || ''
    if(shared&&identity?.user?.scope===-2&&!action.startsWith('ops'))check(false,'此岗位仅能处理已获授权的十方工作')
    if (shared && (action.startsWith('ops') || ['directory','saveDraft','discard','restoreVersion','publishVersion','model','uploadModel'].includes(action))) {
      return ops.handle(input,identity,signal)
    }
    if (shared) {
      if (action === 'tour' && !identity?.user) {
        check(gardens[site].chapels && active(site), '请选一座开放的殿堂')
        return shared.issue(site, null)
      }
      check(identity?.user, '请使用问玄账号登录')
      check(
        ![
          'signup',
          'signin',
          'setup',
          'signout',
          'appoint',
          'trial',
          'trialResult',
          'orders',
          'listen',
          'speak',
        ].includes(action),
        '此操作由问玄平台统一管理',
      )
      if (identity.user.scope === -1)
        check(
          [
            'open',
            'manage',
            'setVoice',
            'voiceInfo',
            'voiceBoard',
            'personas',
            'siteInfo',
            'event',
            'toggleEvent',
            'approve',
            'reject',
            'publish',
            'hide',
            'lights',
            'public',
          ].includes(action),
          '请从问玄用户端进入',
        )
      if (action === 'room') {
        check(active(site), '寺院暂时休整')
        const owner = identity.user.id
        const gear = practice.read(owner, site, ts).equipped
        if (input.dressed && identity.garden)
          return identity.garden().then(
            (orders) => shared.issue(site, owner, gear, paidLook(orders, ts)),
            () => shared.issue(site, owner, gear),
          )
        return shared.issue(site, owner, gear)
      }
    }
    const user = shared
      ? identity.user
      : get(
          'SELECT p.id,p.name,p.scope FROM people p JOIN sessions s ON p.id=s.person WHERE s.id=? AND s.until>?',
          token,
          ts,
        )
    const member = () => user && membership(user.id, site, input.seat)
    const admin = user?.scope === -1,
      managed = admin || user?.scope === site
    const guestState = () => ({
      user,
      ready: !!shared || !!get('SELECT id FROM people WHERE scope=-1'),
      sites: list('SELECT * FROM sites'),
      events: ops.listEvents(site,true).reverse(),
    })
    if (['voiceInfo', 'setVoice', 'ask', 'listen', 'speak', 'talk'].includes(action)) {
      const h = input.hall
      check(Number.isInteger(h) && h >= 0 && h < hallCount(site))
      const role = figureFor(site, h)
      const read = (s, k) =>
        JSON.parse(get('SELECT settings FROM casting WHERE site=? AND hall=?', s, k)?.settings || '{}')
      if (shared && ['talk','ask'].includes(action))check(!gardens[site].chapels?.[h]?.closed,'此殿暂时休整')
      if (action === 'setVoice') {
        check(admin, '仅平台管理员可修改模型')
        const global = input.global === true
        const fields = { enabled: !!input.enabled }
        for (const key of shared
          ? ['prompt', 'name', 'voice']
          : ['audioModel', 'audioVoice', 'chat', 'stt', 'tts', 'voice', 'prompt', 'name']) {
          const value = input[key] ?? ''
          if (key === 'name' && gardens[site].chapels) continue
          if (shared && key === 'voice') check(/^(?:4[5-9]|5[0-2])?$/.test(value), '请选择问玄支持的音色')
          check(typeof value === 'string' && value.length <= (key === 'prompt' ? 500 : key === 'name' ? 24 : 100))
          if ((value.trim() || global) && !(key === 'name' && global)) fields[key] = value.trim()
        }
        if (input.reset) run('DELETE FROM casting WHERE site=? AND hall=?', global ? -1 : site, global ? -1 : h)
        else
          run(
            'INSERT OR REPLACE INTO casting VALUES(?,?,?)',
            global ? -1 : site,
            global ? -1 : h,
            JSON.stringify(fields),
          )
      }
      const globalSettings = read(-1, -1),
        overrides = read(site, h)
      if(shared&&action==='setVoice')ops.pub.audit(user.id,'调整语音回应',input.global===true?0:site,input.global===true?'全局':h)
      const config = { ...defaults, name: role.name, ...globalSettings, ...overrides }
      if (shared) {
        if (action === 'talk') {
          check(shared.speech?.ready, '请稍后再使用语音祈愿。')
          check(active(site) && config.enabled, '当前殿堂暂未开放语音。')
          return ops.timed(site,()=>spokenReply(shared.speech, identity, input, role, config, signal))
        }
        if (action === 'ask') {
          check(active(site) && config.enabled, '当前角色暂不开放')
          return ops.timed(site,()=>identity.ask({ ...input, site }, config))
        }
        return {
          enabled: active(site) && !gardens[site].chapels?.[h]?.closed && config.enabled,
          name: config.name,
          chat: true,
          templeVoice: !!shared.speech?.ready,
          nativeAudio: false,
          tts: false,
          stt: false,
          endpoints: { chat: '问玄东方' },
          admin: admin ? { defaults: { ...defaults, ...globalSettings }, overrides, config } : null,
        }
      }
      const mac = services.mac && (!config.tts || config.tts === 'macos')
      const endpoints = { ...services.endpoints }
      if (mac) endpoints.tts = '本机 macOS'
      const offlineSTT = services.localDictation && (!config.stt || config.stt === 'macos')
      if (offlineSTT) endpoints.stt = '本机 macOS'
      if (action === 'voiceInfo' || action === 'setVoice') {
        return {
          enabled: active(site) && config.enabled,
          name: config.name,
          nativeAudio: !!(config.audioModel && config.audioVoice && endpoints.audioModel),
          chat: !!(config.chat && endpoints.chat),
          offlineSTT,
          stt: offlineSTT || !!(config.stt && endpoints.stt),
          tts: mac || !!(config.tts && config.voice && endpoints.tts),
          endpoints,
          admin: admin ? { defaults: { ...defaults, ...globalSettings }, overrides, config } : null,
        }
      }
      check(active(site) && config.enabled, '当前角色暂不开放')
      return services.reply(input, config, signal)
    }
    if (action === 'voiceBoard') {
      check(admin, '仅平台管理员可查看语音配置')
      const setup = Array.from({ length: hallCount(site) }, (_, hall) => {
        const info = handle({ action: 'voiceInfo', site, hall }, cookie, signal, identity)
        const config = info.admin.config
        const requested = !!(config.audioModel || config.audioVoice)
        const missing = []
        if (!shared && (requested || !config.chat)) {
          if (!info.endpoints.audioModel) missing.push('服务地址')
          if (!config.audioModel) missing.push('原生语音模型')
          if (!config.audioVoice) missing.push('语音音色')
        } else if (!info.endpoints.chat) missing.push('文字对话地址')
        const mode = !info.enabled ? 'closed' : info.nativeAudio ? 'native' : info.chat ? 'text' : 'none'
        return {
          hall,
          name: info.name,
          place: figureFor(site, hall).place,
          mode,
          missing: info.enabled ? missing : [],
          custom: Object.keys(info.admin.overrides).length > 0,
        }
      })
      return {
        setup,
        hasNativeAddress: !!services.endpoints.audioModel,
        hasTextAddress: !!services.endpoints.chat,
      }
    }
    if (action === 'personas') {
      return Array.from({ length: hallCount(site) }, (_, hall) => {
        const info = handle({ action: 'voiceInfo', site, hall }, cookie, signal, identity)
        return { name: info.name, enabled: info.enabled }
      })
    }
    if (action === 'open') return guestState()
    if (action === 'signup' || action === 'signin' || action === 'setup') {
      const name = text(input.name, 24),
        pass = text(input.pass, 96)
      check(pass.length >= 8, '账号口令至少八个字符')
      let account = get('SELECT * FROM people WHERE name=?', name)
      if (action === 'signin') {
        check(account && timingSafeEqual(scryptSync(pass, account.salt, 32), account.verifier), '名称或口令不匹配')
      } else {
        check(!account, '该账号名已使用')
        if (action === 'setup') {
          check(!get('SELECT id FROM people WHERE scope=-1'), '管理台已经初始化')
        }
        account = { id: newId(), name, salt: newId(), scope: action === 'setup' ? -1 : null }
        run(
          'INSERT INTO people VALUES(?,?,?,?,?,NULL)',
          account.id,
          name,
          account.salt,
          scryptSync(pass, account.salt, 32),
          account.scope,
        )
      }
      const session = newId()
      run('DELETE FROM sessions WHERE id=? OR until<=?', token, ts)
      run('INSERT INTO sessions VALUES(?,?,?)', session, account.id, ts + 7 * day)
      return { session, user: { name, id: account.id, scope: account.scope } }
    }
    if (action === 'signout') {
      run('DELETE FROM sessions WHERE id=?', token)
      return { session: '' }
    }
    if (action === 'lights') {
      if (!active(site)) return []
      // No visitor receives another user's drafts, private entries or link-only records.
      return list(
        `SELECT p.id,p.site,p.kind,p.body,p.created,p.expires,p.finished,p.signature,p.owner=? AS mine,
         p.status,d.color,d.gratitude,(SELECT COUNT(*) FROM wish_blessings w WHERE w.post=p.id) blessings,
         EXISTS(SELECT 1 FROM wish_blessings w WHERE w.post=p.id AND w.person=?) blessed
         FROM posts p LEFT JOIN wish_details d ON d.post=p.id WHERE p.site=? AND p.expires>?
         AND (p.owner=? OR p.status='public' OR (p.status='room' AND d.room=?))
         AND p.kind IN ('心愿','明灯') ORDER BY p.created DESC`,
        user?.id || '',
        user?.id || '',
        site,
        ts,
        user?.id || '',
        member()?.branch ?? -1,
      )
    }
    if (action === 'public') {
      if (!active(site)) return []
      return list(
        "SELECT id,kind,body,signature,created,finished,expires FROM posts WHERE site=? AND status='public' AND expires>? ORDER BY created DESC LIMIT 80",
        site,
        ts,
      )
    }
    if (action === 'shared') {
      const item = get(
        "SELECT p.id,site,kind,body,signature,created,finished,expires,d.gratitude,d.color,p.owner=? AS mine FROM posts p LEFT JOIN wish_details d ON d.post=p.id WHERE id=? AND status IN ('public','link') AND expires>?",
        user?.id || '',
        id,
        ts,
      )
      check(item && active(item.site), '此分享已撤回或到期')
      return item
    }
    check(user, '请先登录独立站账号')
    const owner = user.id
    if (action === 'chant') {
      check(active(site))
      return chant(site, input.line)
    }
    if (action === 'progress') return practice.read(owner, site, ts)
    if (action === 'practice' || action === 'wearReward') {
      check(active(site))
      const book =
        action === 'practice'
          ? practice.record(owner, site, ts, input)
          : practice.wear(owner, site, ts, input.days)
      if (action === 'wearReward') member()?.dress(undefined, book.equipped)
      return book
    }
    if (action === 'refreshOffering') {
      check(identity?.garden && typeof input.orderNo === 'string' && input.orderNo.length <= 32)
      return identity.garden().then((orders) => {
        const order = orders.find((o) => o.orderNo === input.orderNo)
        check(order && ['paid', 'refunded', 'expired'].includes(order.status), '尚未确认该笔供奉')
        member()?.dress(paidLook(orders, ts), practice.read(owner, site, ts).equipped)
        notify(order.site, { kind: 'refreshOffering' })
        return { ok: true }
      })
    }
    if (action === 'blessLight') {
      check(active(site))
      const current = get(
        `SELECT p.owner FROM posts p LEFT JOIN wish_details d ON p.id=d.post
        WHERE p.id=? AND p.kind='心愿' AND p.site=? AND p.expires>? AND
        (p.status IN ('public','link') OR (p.status='room' AND d.room=?))`,
        id,
        site,
        ts,
        member()?.branch ?? -1,
      )
      check(current && current.owner !== owner, '这盏灯暂时不能随喜')
      const changed = run('INSERT OR IGNORE INTO wish_blessings VALUES(?,?)', id, owner)
      if (changed.changes) notify(site)
      return { ok: true }
    }
    if (action === 'family') return list('SELECT id,alias FROM names WHERE owner=?', owner)
    if (action === 'familyAdd') {
      run('INSERT OR IGNORE INTO names VALUES(?,?,?)', newId(), owner, text(input.alias, 30))
      return { ok: true }
    }
    if (action === 'familyDrop') {
      run('DELETE FROM names WHERE id=? AND owner=?', id, owner)
      return { ok: true }
    }
    if (action === 'feedback') {
      run('INSERT INTO feedback VALUES(?,?,?)', newId(), site, text(input.body, 200))
      return { ok: true }
    }
    if (action === 'mine')
      return list(
        `SELECT p.*,d.color,d.gratitude,(SELECT COUNT(*) FROM wish_blessings w WHERE w.post=p.id) blessings
      FROM posts p LEFT JOIN wish_details d ON d.post=p.id WHERE owner=? ORDER BY created DESC`,
        owner,
      )
    if (action === 'restore' && shared)
      return JSON.parse(get('SELECT profile FROM platform_profiles WHERE owner=?', owner)?.profile || 'null')
    if (action === 'restore')
      return JSON.parse(get('SELECT profile FROM people WHERE id=?', owner).profile || 'null')
    if (action === 'backup') {
      check(
        input.profile &&
          typeof input.profile === 'object' &&
          typeof input.profile.counts === 'object' &&
          Array.isArray(input.profile.history),
      )
      if (shared)
        run('INSERT OR REPLACE INTO platform_profiles VALUES (?,?)', owner, JSON.stringify(input.profile))
      else run('UPDATE people SET profile=? WHERE id=?', JSON.stringify(input.profile), owner)
      return { ok: true }
    }
    if (action === 'post') {
      check(active(site))
      const { kind, visibility } = input
      check(['心愿', '追思', '明灯', '还愿'].includes(kind))
      const room = visibility === 'room' && kind === '心愿' ? member()?.branch : null
      check(room || ['private', 'pending', 'link'].includes(visibility), '请先加入当前分房')
      const color = input.color ?? 0
      check(Number.isInteger(color) && colors[color], '请选择灯色')
      const duration = kind === '心愿' ? 14 : kind === '还愿' ? 30 : kind === '明灯' ? 1 : 365
      const postId = newId()
      const metadata = kind === '追思' ? String(input.anniversary || '').slice(0, 10) : ''
      run(
        'INSERT INTO posts(id,owner,site,kind,body,signature,status,created,expires,metadata) VALUES(?,?,?,?,?,?,?,?,?,?)',
        postId,
        owner,
        site,
        kind,
        text(input.body, 300),
        input.signed ? user.name : '匿名香客',
        visibility,
        ts,
        ts + duration * day,
        metadata,
      )
      if (kind === '心愿') run('INSERT INTO wish_details(post,color,room) VALUES(?,?,?)', postId, color, room)
      if (room) notify(site)
      ops.stat(site,kind)
      return { id: postId }
    }
    if (action === 'resolve' || action === 'withdraw' || action === 'remove') {
      const post = get('SELECT * FROM posts WHERE id=? AND owner=?', id, owner)
      check(post, '没有找到这份记录')
      if (action === 'remove') {
        run('DELETE FROM wish_blessings WHERE post=?', id)
        run('DELETE FROM wish_details WHERE post=?', id)
        run('DELETE FROM flags WHERE post=?', id)
        run('DELETE FROM posts WHERE id=?', id)
      }
      if (action === 'withdraw') run("UPDATE posts SET status='private' WHERE id=?", id)
      if (action === 'resolve') {
        check(post.finished === 0 && post.kind === '心愿' && post.expires > ts, '心愿已完成或到期')
        const gratitude = input.gratitude ? text(input.gratitude, 60) : ''
        run(
          'INSERT INTO wish_details(post,gratitude) VALUES (?,?) ON CONFLICT(post) DO UPDATE SET gratitude=excluded.gratitude',
          id,
          gratitude,
        )
        run(
          "UPDATE posts SET finished=?, expires=?,status=CASE WHEN status='public' THEN 'pending' ELSE status END WHERE id=?",
          ts,
          ts + 30 * day,
          id,
        )
      }
      if(action==='resolve')ops.stat(post.site,'fulfilled')
      if (['public', 'room'].includes(post.status)) notify(post.site)
      return { ok: true }
    }
    if (action === 'report') {
      check(
        get(
          `SELECT id FROM posts p LEFT JOIN wish_details d ON d.post=p.id WHERE p.id=? AND
        (p.status='public' OR (p.status='room' AND p.site=? AND d.room=?))`,
          id,
          site,
          member()?.branch ?? -1,
        ),
      )
      run('INSERT OR IGNORE INTO flags VALUES(?,?)', id, owner)
      return { ok: true }
    }
    if (action === 'createCircle') {
      const code = randomBytes(4).toString('hex').toUpperCase()
      check(/^([01]\d|2[0-3]):[0-5]\d$/.test(input.minute))
      run('INSERT INTO circles VALUES(?,?,?,?,?)', code, owner, site, text(input.title, 24), input.minute)
      run('INSERT INTO members VALUES(?,?)', code, owner)
      return { code }
    }
    if (action === 'join') {
      const code = text(input.code, 8).toUpperCase()
      check(get('SELECT code FROM circles WHERE code=? AND NOT EXISTS(SELECT 1 FROM sf_closed_circles WHERE code=?)', code,code), '未找到这个同行小组')
      run('INSERT OR IGNORE INTO members VALUES(?,?)', code, owner)
      return { code }
    }
    if (action === 'leave' || action === 'checkin') {
      const c = get(
        'SELECT * FROM circles c JOIN members m ON c.code=m.code WHERE c.code=? AND m.person=?',
        id,
        owner,
      )
      check(c, '请先加入')
      if(action!=='leave')check(!get('SELECT code FROM sf_closed_circles WHERE code=?',id),'共修小组已暂停')
      if (action === 'leave') {
        run('DELETE FROM members WHERE person=? AND code=?', owner, id)
        if (!get('SELECT code FROM members WHERE code=?', id)) run('DELETE FROM circles WHERE code=?', id)
      } else if (shared) {
        check(
          get(
            'SELECT 1 FROM presence WHERE person=? AND code=? AND activityDay=?',
            owner,
            id,
            calendarDate(gardens[c.site].zone, new Date(ts)),
          ),
          '请在本组殿堂完成一次修行，系统会自动记录',
        )
      } else
        run(
          'INSERT OR IGNORE INTO presence VALUES(?,?,?)',
          id,
          owner,
          calendarDate(gardens[c.site].zone, new Date(ts)),
        )
      return { ok: true }
    }
    if (action === 'circles') {
      return list(
        'SELECT c.code,c.title,c.minute,c.site FROM circles c JOIN members m ON c.code=m.code WHERE m.person=?',
        owner,
      ).map((c) => {
        const count = get('SELECT count(*) AS n FROM members WHERE code=?', c.code).n
        const dates = list(
          'SELECT activityDay,count(*) n FROM presence JOIN members USING(code,person) WHERE code=? GROUP BY activityDay',
          c.code,
        )
        return {
          ...c,
          count,
          today: dates.find((d) => d.activityDay === calendarDate(gardens[c.site].zone, new Date(ts)))?.n || 0,
          days: dates.filter((d) => d.n * 2 >= count).length,
        }
      })
    }
    if (action === 'enroll') {
      const event = ops.listEvents(site,true).find(row=>row.id===id)
      check(event && active(event.site) && event.site === site, '报名已关闭')
      const alias = text(input.alias, 30)
      const used = get("SELECT count(*) n FROM enrollment WHERE event=? AND status IN ('待确认','确认')", id).n
      check(used < event.capacity, '名额已满')
      const prior = get('SELECT * FROM enrollment WHERE event=? AND person=? AND alias=?', id, owner, alias)
      if (prior) {
        check(['取消', '驳回'].includes(prior.status), '已报名')
        run("UPDATE enrollment SET status='待确认' WHERE id=?", prior.id)
      } else run('INSERT INTO enrollment VALUES(?,?,?,?,?)', newId(), id, owner, alias, '待确认')
      return { ok: true }
    }
    if (action === 'cancel') {
      run("UPDATE enrollment SET status='取消' WHERE id=? AND person=?", id, owner)
      return { ok: true }
    }
    if (action === 'enrolled')
      return list(
        'SELECT e.title,e.start,e.site,r.alias,r.status,r.id FROM enrollment r JOIN events e ON e.id=r.event WHERE person=?',
        owner,
      )
    if (action === 'manage') {
      check(managed, '当前账号没有此寺院的管理权限')
      return {
        feedback: list('SELECT body FROM feedback WHERE site=?', site),
        pending: list(
          "SELECT id,kind,signature,body,status,created,finished,expires,(SELECT gratitude FROM wish_details WHERE post=p.id) gratitude,(SELECT count(*) FROM flags f WHERE f.post=p.id) AS reports FROM posts p WHERE site=? AND (status IN ('pending','public') OR (status='room' AND EXISTS(SELECT 1 FROM flags WHERE post=p.id))) AND expires>? ORDER BY reports DESC,created DESC",
          site,
          ts,
        ),
        events: list(
          "SELECT e.*,(SELECT count(*) FROM enrollment r WHERE r.event=e.id AND r.status IN ('确认','待确认')) AS registered FROM events e WHERE site=? ORDER BY start",
          site,
        ),
        roster: list(
          'SELECT r.id,r.alias,r.status,e.title,e.start FROM enrollment r JOIN events e ON e.id=r.event WHERE e.site=? ORDER BY e.start,r.alias',
          site,
        ),
        orders:
          admin && !shared
            ? list('SELECT id,sku,cents,status,created FROM orders WHERE site=? ORDER BY created DESC', site)
            : [],
        world: loadWorld(site),
      }
    }
    if (action === 'appoint') {
      check(admin, '仅平台管理员可分配权限')
      const result = run(
        'UPDATE people SET scope=? WHERE name=? AND (scope IS NULL OR scope>=0)',
        input.revoke ? null : site,
        text(input.name, 24),
      )
      check(result.changes === 1, '请填写已注册的普通账号名称')
      return { ok: true }
    }
    if (action === 'siteInfo') {
      check(managed)
      run(
        'INSERT OR REPLACE INTO sites VALUES(?,?,?,?)',
        site,
        String(input.intro || '')
          .trim()
          .slice(0, 300),
        String(input.notice || '')
          .trim()
          .slice(0, 120),
        input.enabled ? 1 : 0,
      )
      if(shared){ops.pub.update();ops.pub.audit(user.id,'分区资料',site)}
      return { ok: true }
    }
    if (action === 'event') {
      check(managed)
      const cap = Number(input.capacity)
      check(Number.isInteger(cap) && cap >= 1 && cap <= 5000, '名额须在 1 至 5000 之间')
      const date = text(input.start, 19)
      check(/^\d{4}-\d{2}-\d{2}T\d\d:\d\d$/.test(date) && Number.isFinite(Date.parse(date)), '请填活动时间')
      run('INSERT INTO events VALUES(?,?,?,?,?,1)', newId(), site, text(input.title, 60), date, cap)
      if(shared)ops.pub.audit(user.id,'创建活动',site)
      return { ok: true }
    }
    if (action === 'toggleEvent') {
      check(managed)
      run('UPDATE events SET open=1-open WHERE id=? AND site=?', id, site)
      if(shared)ops.pub.audit(user.id,'调整活动',site,id)
      return { ok: true }
    }
    if (action === 'approve' || action === 'reject') {
      check(managed)
      const status = action === 'approve' ? '确认' : '驳回'
      check(
        run(
          "UPDATE enrollment SET status=? WHERE id=? AND event IN(SELECT id FROM events WHERE site=?) AND status='待确认'",
          status,
          id,
          site,
        ).changes,
        '该申请已处理',
      )
      if(shared)ops.pub.audit(user.id,action,site,id)
      return { ok: true }
    }
    if (action === 'publish' || action === 'hide') {
      check(managed)
      const result = run(
        "UPDATE posts SET status=? WHERE id=? AND site=? AND (status IN ('pending','public') OR (status='room' AND ?='hide' AND EXISTS(SELECT 1 FROM flags WHERE post=posts.id)))",
        action === 'publish' ? 'public' : 'hidden',
        id,
        site,
        action,
      )
      check(result.changes, '无法操作这条记录')
      run('DELETE FROM flags WHERE post=?', id)
      if(shared)ops.pub.audit(user.id,action,site,id)
      notify(site)
      return { ok: true }
    }
    if (action === 'trial') {
      const product = catalog.find((p) => p.sku === input.sku)
      check(product && active(site))
      const order = newId()
      run(
        'INSERT INTO orders VALUES(?,?,?,?,?,?,?,?)',
        order,
        owner,
        site,
        product.sku,
        product.cents,
        ts,
        '待模拟',
        0,
      )
      return { id: order }
    }
    if (action === 'orders') return list('SELECT * FROM orders WHERE person=? ORDER BY created DESC', owner)
    if (action === 'trialResult') {
      const order = get('SELECT * FROM orders WHERE id=? AND person=?', id, owner)
      check(order)
      const product = catalog.find((p) => p.sku === order.sku)
      const status = input.status
      if (order.status === status) return order
      check(
        (order.status === '待模拟' && ['模拟成功', '模拟取消', '模拟失败'].includes(status)) ||
          (order.status === '模拟成功' && status === '模拟退款'),
        '不能重复变更状态',
      )
      run(
        'UPDATE orders SET status=?,expires=? WHERE id=?',
        status,
        status === '模拟成功' ? ts + product.days * day : 0,
        id,
      )
      return { status }
    }
    check(false, '未知操作')
  }
  return {
    handle,ops,
    saveWorld,
    loadWorld,
    active,
    close: () => db.close(),
    async route(req, res) {
      res.setHeader('Content-Type', 'application/json;charset=utf-8')
      const respond = (status, msg) =>
        res
          .writeHead(status)
          .end(
            JSON.stringify(
              shared
                ? status === 200
                  ? { code: 0, data: msg }
                  : { code: msg.code ?? status * 100 + 1, message: msg.error }
                : msg,
            ),
          )
      if (req.method !== 'POST' || req.headers['content-type']?.split(';')[0] !== 'application/json')
        return respond(400, { error: '仅接受本站表单' })
      if (
        hosting
          ? req.headers.origin !== hosting.origin && !(shared && req.headers.origin === shared.adminOrigin)
          : req.headers.origin && req.headers.origin !== 'http://' + req.headers.host
      )
        return respond(403, { error: '请从寺院站点访问' })
      const parts = []
      let size = 0
      const controller = new AbortController()
      res.on('close', () => controller.abort())
      for await (const chunk of req) {
        size += chunk.length
        if (size > (shared ? 2228224 : 6500000)) return respond(413, { error: '内容过长' })
        parts.push(chunk)
      }
      try {
        const body = JSON.parse(Buffer.concat(parts))
        check(body && typeof body.action === 'string')
        const guestVisit =
          shared && body.action === 'tour' && req.headers.origin === hosting.origin && !req.headers.authorization
        const identity = guestVisit ? undefined : await shared?.authorize(req, controller.signal,body.action)
        if (identity?.status)
          return respond(identity.status, {
            code: identity.code,
            error:
              identity.status === 401
                ? '请登录问玄账号'
                : identity.status === 403
                  ? '无园区访问权限'
                  : '问玄服务暂不可用',
          })
        const result = await handle(body, req.headers.cookie, controller.signal, identity)
        if (!shared && result && typeof result === 'object' && 'session' in result) {
          res.setHeader(
            'Set-Cookie',
            'yx_sid=' +
              result.session +
              '; HttpOnly; SameSite=Strict; Path=' +
              (hosting ? hosting.path + '; Secure' : '/') +
              '; Max-Age=' +
              (result.session ? 604800 : 0),
          )
          delete result.session
        }
        respond(200, result)
      } catch (err) {
        if (err instanceof RangeError || err instanceof SyntaxError)
          return respond(400, { error: err instanceof RangeError ? err.message : '表单格式错误' })
        if (controller.signal.aborted) return
        if (['Error', 'TimeoutError', 'TypeError'].includes(err.name))
          return respond(502, { error: '暂未接通服务，请检查后端地址、模型和音色设置。' })
        console.error('寺院存储错误', err.code || err.name)
        respond(500, { error: '寺院服务暂不可用' })
      }
    },
  }
}
