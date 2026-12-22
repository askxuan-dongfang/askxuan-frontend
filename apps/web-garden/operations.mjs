import { randomUUID } from 'node:crypto'
import { check, label, number, publishing } from './publishing.mjs'
import { gardens, hallCount } from './guide.js'
import { figureFor } from './figures.js'
import { calendarDate } from './seasons.js'
import { exercises } from './devotion.js'
import { readFileSync } from 'node:fs'
import altars from './design/altars.json' with { type: 'json' }

const jobs = ['events', 'review', 'operations']
export function operations(db, now, shared, world, notify, activity, folder) {
  const pub = publishing(db, now, folder)
  const one = (s, ...p) => db.prepare(s).get(...p)
  const all = (s, ...p) => db.prepare(s).all(...p)
  const run = (s, ...p) => db.prepare(s).run(...p)
  db.exec(`
    CREATE TABLE IF NOT EXISTS sf_resolutions(target TEXT PRIMARY KEY, at INTEGER, note TEXT, actor TEXT);
    CREATE TABLE IF NOT EXISTS sf_events(id TEXT PRIMARY KEY,venue TEXT,hall TEXT,description TEXT,deadline INTEGER);
    CREATE TABLE IF NOT EXISTS sf_closed_circles(code TEXT PRIMARY KEY);
    CREATE TABLE IF NOT EXISTS sf_counts(site INTEGER,day TEXT,kind TEXT,n INTEGER,PRIMARY KEY(site,day,kind));
    CREATE TABLE IF NOT EXISTS sf_visits(site INTEGER,day TEXT,person TEXT,PRIMARY KEY(site,day,person));
    CREATE INDEX IF NOT EXISTS sf_post_queue ON posts(site,status,expires);
  `)
  const stat = (site, kind, n = 1) => {
    const date = calendarDate(gardens[site].zone, new Date(now()))
    run(
      'INSERT INTO sf_counts VALUES(?,?,?,?) ON CONFLICT(site,day,kind) DO UPDATE SET n=n+excluded.n',
      site,
      date,
      kind,
      n,
    )
  }
  function visit(site, person) {
    stat(site, 'visits')
    if (person)
      run(
        'INSERT OR IGNORE INTO sf_visits VALUES(?,?,?)',
        site,
        calendarDate(gardens[site].zone, new Date(now())),
        person,
      )
  }
  async function timed(site, call) {
    const start = now()
    try {
      const reply = await call()
      stat(site, 'replies')
      stat(site, 'replyMs', now() - start)
      return reply
    } catch (error) {
      stat(site, 'errors')
      throw error
    }
  }
  function access(user) {
    if (user?.scope === -1) return { job: 'owner', site: 0 }
    if (user?.scope === -2) return one('SELECT site,job FROM sf_acl WHERE account=?', user.id)
  }
  function listEvents(site, onlyOpen = false) {
    return all(
      `SELECT e.*,x.venue,x.hall,x.description,x.deadline,
       (SELECT COUNT(*) FROM enrollment r WHERE r.event=e.id AND r.status IN ('待确认','确认')) registered,
       (SELECT COUNT(*) FROM enrollment r WHERE r.event=e.id AND r.status='待确认') pending
       FROM events e LEFT JOIN sf_events x ON x.id=e.id WHERE e.site=? ORDER BY e.start DESC`,
      site,
    ).filter(
      (e) =>
        !onlyOpen ||
        (e.open &&
          (!e.deadline || e.deadline > now()) &&
          (!e.hall ||
            pub
              .active()
              .halls.some((h) => h.id === e.hall && h.site === site && !gardens[site].chapels?.[h.slot]?.closed))),
    )
  }
  function paused(site) {
    return !!gardens[site]?.closed || pub.active().maintenance
  }
  function handle(input, identity, signal) {
    const { action, site = 0, id } = input
    const auth = access(identity?.user)
    if (action === 'opsAccess') return { granted: !!auth }
    check(auth, '未获十方运营授权')
    const actor = identity.user.id,
      owner = auth.job === 'owner'
    const events = owner || auth.job === 'events' || auth.job === 'operations'
    const review = owner || auth.job === 'review' || auth.job === 'operations'
    const permitted = (s) => owner || s === auth.site
    const log = (action, target = '', note = '') => pub.audit(actor, action, site, target, note)
    const cfg = pub.active()
    const rooms = cfg.rooms
      .filter((r) => permitted(r.site))
      .map((r) => ({
        ...r,
        zone: gardens[r.site].zone,
        closed: paused(r.site) || one('SELECT enabled FROM sites WHERE site=?', r.site)?.enabled === 0,
      }))
    if (action === 'opsHome') {
      const summary = rooms.map((r) => {
        const total = one(
          `SELECT COALESCE(SUM(kind='心愿'),0) AS wishes,COALESCE(SUM(finished>0),0) AS finished,
          COALESCE(SUM(kind='追思'),0) AS memorials,COALESCE(SUM(kind='明灯'),0) AS lamps,
          COALESCE(SUM(status='pending' AND expires>?),0) AS pending,
          COALESCE(SUM(status IN ('room','public') AND expires>? AND EXISTS(SELECT 1 FROM flags f WHERE f.post=posts.id)),0) AS reports
          FROM posts WHERE site=?`,
          now(),
          now(),
          r.site,
        )
        const feedback = one(
          'SELECT count(*) n FROM feedback f LEFT JOIN sf_resolutions a ON a.target=f.id WHERE f.site=? AND a.target IS NULL',
          r.site,
        ).n
        const applications = one(
          "SELECT count(*) n FROM events e JOIN enrollment r ON e.id=r.event WHERE e.site=? AND r.status='待确认'",
          r.site,
        ).n
        const w = world(r.site)
        return {
          ...r,
          ...(review ? { ...total, feedback } : {}),
          ...(events ? { applications } : {}),
          lights: w.lights,
          tiles: w.tiles,
          tea: w.tea,
        }
      })
      const halls = cfg.halls
        .filter((h) => permitted(h.site))
        .map((h) => ({ ...h, venueTitle: cfg.venues.find((v) => v.id === h.venue).title }))
      return {
        job: auth.job,
        rooms: summary,
        halls,
        version: pub.version(),
        maintenance: cfg.maintenance,
        online: activity()
          .filter((r) => permitted(r.site))
          .map((r) => (owner ? r : { site: r.site, branch: r.branch, count: r.count })),
        modelsReady: !!shared?.speech?.ready,
      }
    }
    if (
      ['directory', 'uploadModel', 'model', 'saveDraft', 'discard', 'restoreVersion', 'publishVersion'].includes(
        action,
      )
    ) {
      check(owner, '仅超级管理员可维护目录')
      const result = pub.manage(input, actor)
      if (action === 'publishVersion')
        for (const room of pub.active().rooms) notify(room.site, { kind: 'catalog', version: result.version })
      return result
    }
    if (action === 'opsModel') {
      check(owner && typeof id === 'string' && Object.hasOwn(altars, id))
      const file = readFileSync(new URL('./dist/bronzes/' + altars[id].id + '-hall.bin', import.meta.url))
      return { file: file.toString('base64'), asset: altars[id].id }
    }
    if (action === 'opsGovern') {
      check(owner)
      return {
        staff: all('SELECT * FROM sf_acl ORDER BY account'),
        audit: all('SELECT * FROM sf_audit ORDER BY id DESC LIMIT 200'),
      }
    }
    if (action === 'opsGrant') {
      check(owner && /^[1-9]\d{0,14}$/.test(String(input.account)) && rooms.some((r) => r.site === site))
      const account = 'operator:' + input.account
      if (input.job === 'remove') run('DELETE FROM sf_acl WHERE account=?', account)
      else {
        check(jobs.includes(input.job))
        run('INSERT OR REPLACE INTO sf_acl VALUES(?,?,?)', account, site, input.job)
      }
      log('岗位授权', account, input.job)
      return { ok: true }
    }
    if (action === 'opsLedger') {
      check(owner)
      const q = new URLSearchParams({
        site: String(number(input.room ?? 0, 0, 999)),
        page: String(number(input.page ?? 1, 1, 100000)),
        days: String(number(input.days ?? 0, 0, 3660)),
        no: label(input.no || '', 64, true),
        category: label(input.category || '', 24, true),
        state: label(input.state || '', 20, true),
      })
      return identity.ledger(q)
    }
    if (action === 'opsOrder') {
      check(owner && ['hide', 'refund', 'extend'].includes(input.change))
      const reason = label(input.reason, 150)
      const request = {
        no: label(input.no, 32),
        action: input.change,
        cents: number(input.cents, 1, 9999999),
        days: number(input.days ?? 0, 0, 365),
        reason,
      }
      log('提交订单操作 ' + request.action, request.no, reason)
      return identity.ledger('', request).then((result) => {
        log('已受理 ' + request.action, request.no)
        for (const r of cfg.rooms) notify(r.site, { kind: 'refreshOffering' })
        return result
      })
    }
    if (action === 'opsMetrics') {
      check(owner)
      const counts = all('SELECT * FROM sf_counts ORDER BY day DESC')
      const visitors = all('SELECT day,site,COUNT(*) n FROM sf_visits GROUP BY day,site ORDER BY day DESC')
      const practice = all(
        'SELECT day,kind,SUM(n) n,COUNT(*) people FROM practice_days GROUP BY day,kind ORDER BY day DESC LIMIT 365',
      ).map((x) => ({ ...x, title: exercises[x.kind] }))
      const returns = one(
        'SELECT count(*) total,COALESCE(SUM(days>1),0) again FROM (SELECT person,COUNT(DISTINCT day) days FROM sf_visits GROUP BY person)',
      )
      return { counts, visitors, practice, returns }
    }
    check(permitted(site) && gardens[site], '无此分区权限')
    if (action === 'opsRoom') {
      check(owner && site >= 21 && typeof input.enabled === 'boolean')
      const intro = label(input.intro || '', 300, true),
        notice = label(input.notice || '', 120, true)
      run('INSERT OR REPLACE INTO sites VALUES(?,?,?,?)', site, intro, notice, input.enabled ? 1 : 0)
      pub.update()
      log('分区公告与开放状态')
      notify(site, { kind: 'catalog', version: pub.version() })
      return { ok: true }
    }
    if (action === 'opsRecords') {
      const page = number(input.page ?? 1, 1, 100000)
      const mode = input.mode || 'pending'
      const filter = {
        pending: "p.status='pending'",
        reported: "p.status IN ('public','room') AND EXISTS(SELECT 1 FROM flags f WHERE f.post=p.id)",
        public: "p.status='public'",
        finished: "p.status IN ('public','pending') AND p.finished>0",
        memorial: "p.status IN ('public','pending') AND p.kind='追思'",
        lamp: "p.status IN ('public','pending') AND p.kind='明灯'",
      }
      check(Object.hasOwn(filter, mode))
      const posts = review
        ? all(
            `SELECT p.id,p.status,p.kind,p.created,p.signature,p.body,p.expires,p.finished,d.gratitude,
        (SELECT COUNT(*) FROM flags f WHERE f.post=p.id) reports FROM posts p LEFT JOIN wish_details d ON d.post=p.id
        WHERE p.site=? AND p.expires>? AND ${filter[mode]} ORDER BY reports DESC,p.created DESC LIMIT 31 OFFSET ?`,
            site,
            now(),
            (page - 1) * 30,
          )
        : []
      const roster = events
        ? all(
            'SELECT e.id event,e.title,e.start,r.id,r.alias,r.status FROM events e JOIN enrollment r ON r.event=e.id WHERE e.site=? ORDER BY e.start DESC,r.alias',
            site,
          )
        : []
      const feedback = review
        ? all(
            'SELECT f.id,body,r.at,r.note FROM feedback f LEFT JOIN sf_resolutions r ON r.target=f.id WHERE f.site=? ORDER BY r.at IS NOT NULL,f.rowid DESC',
            site,
          )
        : []
      const circles = events
        ? all(
            `SELECT c.code,c.title,c.minute,x.code IS NOT NULL paused,
        (SELECT count(*) FROM members m WHERE m.code=c.code) people,
        (SELECT count(*) FROM presence p WHERE p.code=c.code AND p.activityDay=?) today FROM circles c LEFT JOIN sf_closed_circles x USING(code) WHERE c.site=?`,
            calendarDate(gardens[site].zone, new Date(now())),
            site,
          )
        : []
      return {
        archive: owner && site < 21 ? gardens.slice(0, 21).map((g, site) => ({ site, title: g.title })) : [],
        posts: posts.slice(0, 30),
        more: posts.length > 30,
        roster,
        feedback,
        circles,
        events: events ? listEvents(site) : [],
        site: one('SELECT * FROM sites WHERE site=?', site),
      }
    }
    const reason = () => label(input.note, 180)
    check(site >= 21, '历史场地只读')
    if (action === 'opsEvent') {
      check(events && site >= 21, '请选择当前分区')
      const event = id ? one('SELECT * FROM events WHERE site=? AND id=?', site, id) : null
      check(!id || event, '活动已不存在')
      const key = event?.id || randomUUID(),
        title = label(input.title),
        cap = number(input.capacity, 1, 5000)
      check(
        /^\d{4}-\d\d-\d\dT\d\d:\d\d$/.test(input.start) && Number.isFinite(Date.parse(input.start)),
        '请选择当地时间',
      )
      const used = one("SELECT COUNT(*) n FROM enrollment WHERE event=? AND status IN ('确认','待确认')", key).n
      check(cap >= used, '名额低于已报名人数')
      const hall = input.hall ? cfg.halls.find((h) => h.id === input.hall && h.site === site) : null
      check(!input.hall || hall, '该殿堂不属于此分区')
      const deadline = number(input.deadline || 0, 0, 8640000000000000)
      check(
        Number.isFinite(Date.parse(input.start + 'Z')) &&
          new Date(input.start + 'Z').toISOString().slice(0, 16) === input.start,
        '活动日期无效',
      )
      if (deadline) {
        const dt = new Date(deadline)
        check(
          dt.toLocaleDateString('sv-SE', { timeZone: gardens[site].zone }) +
            'T' +
            dt.toLocaleTimeString('en-GB', { timeZone: gardens[site].zone, hour: '2-digit', minute: '2-digit' }) <=
            input.start,
          '报名截止时间不能晚于活动开始',
        )
      }
      const description = label(input.description || '', 300, true)
      db.exec('BEGIN')
      try {
        run(
          'INSERT OR REPLACE INTO events VALUES(?,?,?,?,?,?)',
          key,
          site,
          title,
          input.start,
          cap,
          input.open ? 1 : 0,
        )
        run(
          'INSERT OR REPLACE INTO sf_events VALUES(?,?,?,?,?)',
          key,
          hall?.venue || '',
          hall?.id || '',
          description,
          deadline,
        )
        log(event ? '编辑活动' : '新增活动', key, title)
        db.exec('COMMIT')
      } catch (e) {
        db.exec('ROLLBACK')
        throw e
      }
      return { id: key }
    }
    if (action === 'opsToggle') {
      check(events && run('UPDATE events SET open=? WHERE site=? AND id=?', input.open ? 1 : 0, site, id).changes)
      log(input.open ? '恢复活动' : '暂停活动', id)
    } else if (action === 'opsRoster') {
      check(events && ['确认', '驳回'].includes(input.status))
      const note = input.status === '驳回' ? reason() : ''
      check(
        run(
          "UPDATE enrollment SET status=? WHERE id=? AND status='待确认' AND event IN (SELECT id FROM events WHERE site=?)",
          input.status,
          id,
          site,
        ).changes,
        '报名状态已变更',
      )
      log('报名' + input.status, id, note)
    } else if (action === 'opsCircle') {
      check(events && one('SELECT code FROM circles WHERE code=? AND site=?', id, site))
      if (input.paused) run('INSERT OR IGNORE INTO sf_closed_circles VALUES(?)', id)
      else run('DELETE FROM sf_closed_circles WHERE code=?', id)
      log(input.paused ? '暂停共修' : '恢复共修', id)
    } else if (action === 'opsFeedback') {
      check(review && one('SELECT id FROM feedback WHERE site=? AND id=?', site, id))
      run('INSERT OR REPLACE INTO sf_resolutions VALUES(?,?,?,?)', id, now(), reason(), actor)
      log('处理反馈', id)
    } else if (action === 'opsReview') {
      const status = input.status
      check(review && ['public', 'hidden', 'clear'].includes(status))
      const note = status === 'public' ? '' : reason()
      const row = one(
        `SELECT status,(SELECT count(*) FROM flags f WHERE f.post=p.id) n FROM posts p WHERE site=? AND id=? AND expires>?`,
        site,
        id,
        now(),
      )
      check(
        row && (['pending', 'public'].includes(row.status) || (row.status === 'room' && row.n)),
        '内容已处理或不可见',
      )
      check(status !== 'public' || row.status === 'pending', '仅待审内容可以公开')
      check(status !== 'clear' || row.n, '无举报记录')
      if (status !== 'clear') run('UPDATE posts SET status=? WHERE id=?', status, id)
      run('DELETE FROM flags WHERE post=?', id)
      log({ hidden: '下架', public: '公开审核通过', clear: '举报不成立' }[status], id, note)
      notify(site)
    } else if (action === 'opsSession') {
      check(owner)
      const note = reason()
      check(activity(site, number(id, 1, Number.MAX_SAFE_INTEGER)), '访客已离开')
      log('移出异常连接', id, note)
    } else if (action === 'opsTrial') {
      check(owner && Number.isInteger(input.hall) && input.hall >= 0 && input.hall < hallCount(site))
      const reply = figureFor(site, input.hall)
      const settings = (key) =>
        JSON.parse(one('SELECT settings FROM casting WHERE site=? AND hall=?', ...key)?.settings || '{}')
      const voice = { name: reply.name, ...settings([-1, -1]), ...settings([site, input.hall]) }
      check(voice.enabled !== false, '该殿已关闭回应')
      log('测试回应', input.hall)
      return timed(site, () =>
        identity.trial({ site, hall: input.hall, text: label(input.question, 180), turns: [] }, voice),
      )
    } else throw new RangeError('未知的管理操作')
    return { ok: true }
  }
  return { handle, stat, visit, timed, paused, listEvents, pub, access }
}
