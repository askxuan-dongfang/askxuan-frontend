import { mkdirSync, writeFileSync, renameSync, chmodSync } from 'node:fs'
import { join } from 'node:path'
import { randomUUID } from 'node:crypto'
import { initialDirectory, resolveDirectory, installDirectory, defaultRewards, languageCodes } from './directory.js'
import products from './offer-catalog.json' with { type: 'json' }
import altars from './design/altars.json' with { type: 'json' }

const seed = { ...initialDirectory(), products }
export function check(ok, message = '请核对输入内容') {
  if (!ok) throw new RangeError(message)
}
export function label(value, limit = 60, optional = false) {
  check(
    typeof value === 'string' &&
      (optional || value.trim()) &&
      value.length <= limit &&
      !/[<>&"'`\u0000-\u0008]/.test(value),
    '请核对名称与文字长度，勿使用标记或特殊引号',
  )
  return value.trim()
}
export function number(x, lo, hi) {
  check(Number.isInteger(x) && x >= lo && x <= hi, '数值超出允许范围')
  return x
}
function canonical(input, prior, assets, publish) {
  const keys = new Set(),
    out = { maintenance: input.maintenance === true, message: label(input.message, 240, true) }
  function rows(group, read) {
    const source = input[group]
    check(Array.isArray(source) && source.length <= 1000, '目录数量异常')
    const ids = new Set()
    out[group] = source.map((row) => {
      check(row && typeof row === 'object')
      const id = group === 'rooms' ? String(row.site) : group === 'products' ? row.sku : row.id
      check(
        typeof id === 'string' &&
          /^[a-zA-Z0-9_-]{1,48}$/.test(id) &&
          !ids.has(id) &&
          !Object.hasOwn(Object.prototype, id),
        '目录编号重复或无效',
      )
      ids.add(id)
      if (group !== 'rooms' && group !== 'products') {
        check(!keys.has(id), '编号重复')
        keys.add(id)
      }
      check(typeof row.enabled === 'boolean')
      const item = { title: label(row.title), enabled: row.enabled, ...read(row) }
      if (group !== 'rooms' && group !== 'products') Object.assign(item, { id, sort: number(row.sort, 0, 100000) })
      return item
    })
    for (const row of prior[group]) {
      check(
        ids.has(group === 'rooms' ? String(row.site) : group === 'products' ? row.sku : row.id),
        '历史目录不可删除，请改为停用',
      )
    }
    return ids
  }
  const regions = rows('regions', (r) => {
    const zone = label(r.zone)
    try {
      new Intl.DateTimeFormat('en', { timeZone: zone })
    } catch {
      throw new RangeError('时区不可用')
    }
    check(/^[a-zA-Z_+-]+\/[a-zA-Z_+0-9/-]+$/.test(zone) && !zone.includes('..'), '请选择地区时区')
    return { country: label(r.country), zone, style: number(r.style, 0, 6) }
  })
  const venues = rows('venues', (v) => {
    check(regions.has(v.region), '请选择寺院所属地区')
    return {
      region: v.region,
      city: label(v.city),
      tradition: label(v.tradition),
      intro: label(v.intro, 600, true),
      notice: label(v.notice, 200, true),
    }
  })
  rows('rooms', (r) => {
    check(regions.has(r.region))
    return {
      site: number(r.site, 21, 999),
      region: r.region,
      capacity: number(r.capacity, 1, 20),
      minutes: number(r.minutes, 1, 60),
      festival: number(r.festival, 1, 60),
      chant: r.chant === 'blessing' ? 'blessing' : 'sutra',
    }
  })
  out.rooms.sort((a, b) => a.site - b.site)
  check(
    out.rooms.every((r, i) => r.site === i + 21),
    '分房编号必须连续保留',
  )
  const halls = rows('halls', (h) => {
    const old = prior.halls.find((row) => row.id === h.id)
    check(
      !old || (old.site === h.site && old.slot === h.slot && old.venue === h.venue),
      '已分配的殿位与历史归属不得改变',
    )
    const room = out.rooms.find((r) => r.site === h.site)
    check(
      room && venues.has(h.venue) && room.region === out.venues.find((v) => v.id === h.venue).region,
      '场地与分房地区不一致',
    )
    return { venue: h.venue, site: room.site, slot: number(h.slot, 0, 5) }
  })
  for (const r of out.rooms) {
    const slots = out.halls
      .filter((h) => h.site === r.site)
      .map((h) => h.slot)
      .sort()
    check(slots.length && slots.every((s, i) => i === s), '同一分房最多六殿，请保留原编号')
  }
  rows('figures', (f) => {
    check(halls.has(f.hall), '请选择造像所在殿堂')
    check(typeof f.model === 'string' && (Object.hasOwn(altars, f.model) || assets.has(f.model)), '未找到造像资源')
    const coord = (v, lo, hi) => {
      check(Number.isFinite(v) && v >= lo && v <= hi, '请核对造像的位置和缩放')
      return v
    }
    return {
      hall: f.hall,
      role: number(f.role, 0, 16),
      model: f.model,
      note: label(f.note, 800, true),
      focus: label(f.focus, 160, true),
      x: coord(f.x, -1, 1),
      y: coord(f.y, -0.5, 1),
      z: coord(f.z, -1, 1),
      yaw: coord(f.yaw, -180, 180),
      scale: coord(f.scale, 0.3, 1.6),
    }
  })
  rows('banners', (b) => {
    check(!b.venue || venues.has(b.venue))
    return {
      venue: b.venue || '',
      text: label(b.text, 280),
      start: number(b.start, 0, 8640000000000000),
      end: number(b.end, b.start + 1, 8640000000000000),
    }
  })
  rows('products', (p) => {
    check(p.sku.length <= 40 && p.sku === p.sku.toLowerCase(), '商品编号仅限小写字母、数字、短横线与下划线')
    const item = prior.products.find((row) => row.sku === p.sku)
    check(!item || item.category === p.category, '已发布的商品不可改变权益类型')
    check(
      item || ['offering', 'lamp', 'memory', 'incense', 'lantern', 'support', 'bell'].includes(p.category),
      '请选择供奉类别',
    )
    check(Array.isArray(p.venues) && p.venues.every((v) => venues.has(v)), '适用场地不存在')
    const term = ['offering', 'lamp', 'memory', 'incense', 'lantern'].includes(p.category)
    return {
      sku: p.sku,
      category: p.category,
      amountCents: number(p.amountCents, 1, 9999999),
      days: term ? number(p.days, 1, 36500) : 0,
      venues: [...new Set(p.venues)],
    }
  })
  check(Array.isArray(input.translations) && input.translations.length <= 3000)
  const langs = new Set()
  out.translations = input.translations.map((t) => {
    check(
      keys.has(t.target) && languageCodes.slice(1).includes(t.lang) && !langs.has(t.target + ':' + t.lang),
      '翻译目标或语言无效、重复',
    )
    langs.add(t.target + ':' + t.lang)
    const data = { target: t.target, lang: t.lang, title: label(t.title) }
    for (const key of ['city', 'tradition', 'intro', 'notice', 'focus', 'note', 'text'])
      if (t[key]) data[key] = label(t[key], 800)
    return data
  })
  check(Array.isArray(input.rewards) && input.rewards.length === defaultRewards.length)
  out.rewards = defaultRewards.map((base, i) => ({
    ...base,
    title: label(input.rewards[i].title),
    enabled: input.rewards[i].enabled !== false,
  }))
  if (publish) {
    const { rooms } = resolveDirectory(out)
    check(out.maintenance || rooms.some((r) => !r.closed), '至少开放一个殿堂，或先切换维护模式')
    for (const h of out.halls)
      if (h.enabled)
        check(
          out.figures.some((f) => f.hall === h.id && f.enabled),
          '开放的殿堂必须至少绑定一尊已启用造像',
        )
  }
  return out
}

export function publishing(db, now, dir) {
  db.exec(`
    CREATE TABLE IF NOT EXISTS sf_versions (id INTEGER PRIMARY KEY,actor TEXT,at INTEGER,note TEXT,body TEXT);
    CREATE TABLE IF NOT EXISTS sf_draft (id INTEGER PRIMARY KEY CHECK(id=1),stamp TEXT,actor TEXT,at INTEGER,body TEXT);
    CREATE TABLE IF NOT EXISTS sf_models (id TEXT PRIMARY KEY,title TEXT,at INTEGER,file BLOB);
    CREATE TABLE IF NOT EXISTS sf_audit (id INTEGER PRIMARY KEY,actor TEXT,at INTEGER,action TEXT,site INTEGER,subject TEXT,note TEXT);
    CREATE TABLE IF NOT EXISTS sf_acl (account TEXT PRIMARY KEY,site INTEGER,job TEXT);
  `)
  const save = db.prepare('INSERT INTO sf_versions(actor,at,note,body) VALUES(?,?,?,?)')
  const latest = () => db.prepare('SELECT * FROM sf_versions ORDER BY id DESC LIMIT 1').get()
  if (!latest()) save.run('system', now(), '原始目录', JSON.stringify(seed))
  let version = latest().id,
    live = JSON.parse(latest().body)
  const assets = () => db.prepare('SELECT id,title,at,length(file) bytes FROM sf_models ORDER BY at DESC').all()
  const audit = (actor, action, site, subject = '', note = '') =>
    db
      .prepare('INSERT INTO sf_audit(actor,at,action,site,subject,note) VALUES(?,?,?,?,?,?)')
      .run(actor, now(), action, site, String(subject), note)
  const draft = () => db.prepare('SELECT * FROM sf_draft WHERE id=1').get()
  function exportPolicy(value, id) {
    if (!dir) return
    mkdirSync(dir, { recursive: true, mode: 0o755 })
    const { rooms } = resolveDirectory(value)
    const closed = new Set(
      db
        .prepare('SELECT site FROM sites WHERE enabled=0')
        .all()
        .map((r) => r.site),
    )
    const slots = rooms.flatMap((r) =>
      r.chapels.map((h, slot) => ({
        site: r.site,
        hall: slot,
        venue: h.venue,
        zone: r.zone,
        enabled: !r.closed && !h.closed && !closed.has(r.site),
      })),
    )
    const file = join(dir, 'checkout.json')
    writeFileSync(file + '.next', JSON.stringify({ version: id, slots, products: value.products }), { mode: 0o644 })
    chmodSync(dir, 0o755)
    chmodSync(file + '.next', 0o644)
    renameSync(file + '.next', file)
  }
  exportPolicy(live, version)
  function activate() {
    if (version > 1) installDirectory({ ...live, version })
  }
  activate()
  function manage(input, actor) {
    const current = draft(),
      stamp = current?.stamp || String(version)
    if (input.action === 'directory')
      return {
        version,
        stamp,
        dirty: !!current,
        at: current?.at,
        config: current ? JSON.parse(current.body) : structuredClone(live),
        models: [
          ...Object.entries(altars).map(([id, model]) => ({
            id,
            title: seed.figures.find((f) => f.id === id)?.title || id,
            asset: model.id,
          })),
          ...assets(),
        ],
        versions: db.prepare('SELECT id,at,actor,note FROM sf_versions ORDER BY id DESC LIMIT 60').all(),
      }
    if (input.action === 'uploadModel') {
      const file = Buffer.from(label64(input.file), 'base64')
      check(
        file.length >= 134 && file.length <= 1500000 && file.readUInt32LE(80) * 50 + 84 === file.length,
        '请使用不超过 1.5 MB 的二进制 STL 模型',
      )
      let low = Infinity,
        high = -Infinity
      for (let pos = 84; pos < file.length; pos += 50)
        for (let j = 12; j < 48; j += 4) {
          const n = file.readFloatLE(pos + j)
          check(Number.isFinite(n) && Math.abs(n) < 1e7, '模型坐标异常')
          if (j % 12 === 4) {
            low = Math.min(low, n)
            high = Math.max(high, n)
          }
        }
      check(high - low > 1e-6, '模型没有高度')
      const id = 'stl-' + randomUUID()
      db.prepare('INSERT INTO sf_models VALUES(?,?,?,?)').run(id, label(input.title), now(), file)
      audit(actor, '上传造像', 0, id)
      return { id }
    }
    if (input.action === 'model') {
      const model = assets().find((m) => m.id === input.id)
      check(model, '请选择已上传的模型')
      return {
        file: Buffer.from(db.prepare('SELECT file FROM sf_models WHERE id=?').get(model.id).file).toString(
          'base64',
        ),
      }
    }
    check(input.stamp === stamp, '目录已被更新，请刷新后重新核对')
    if (input.action === 'discard') {
      db.exec('DELETE FROM sf_draft')
      audit(actor, '放弃草稿', 0)
      return { ok: true }
    }
    const creating = input.action === 'saveDraft'
    let value
    if (input.action === 'restoreVersion') {
      const old = db.prepare('SELECT body FROM sf_versions WHERE id=?').get(number(input.id, 1, version))
      check(old, '版本不存在')
      value = JSON.parse(old.body)
      // Retain identifiers added after the selected revision. Never recycle a paid slot.
      for (const k of ['regions', 'venues', 'rooms', 'halls', 'figures', 'products', 'banners']) {
        const key = k === 'rooms' ? 'site' : k === 'products' ? 'sku' : 'id'
        for (const entry of live[k])
          if (!value[k].some((x) => x[key] === entry[key])) value[k].push({ ...entry, enabled: false })
      }
    } else if (creating) value = input.config
    else {
      check(input.action === 'publishVersion' && current, '请先保存草稿')
      value = JSON.parse(current.body)
    }
    check(value && typeof value === 'object', '目录不能为空')
    const next = canonical(value, live, new Set(assets().map((x) => x.id)), input.action === 'publishVersion')
    if (input.action !== 'publishVersion') {
      const newStamp = randomUUID()
      db.prepare('INSERT OR REPLACE INTO sf_draft VALUES(1,?,?,?,?)').run(
        newStamp,
        actor,
        now(),
        JSON.stringify(next),
      )
      audit(actor, creating ? '保存草稿' : '恢复为草稿', 0, input.id || '')
      return { stamp: newStamp }
    }
    check(Buffer.byteLength(JSON.stringify(next)) < 1800000, '目录过大，请缩短展示文案')
    const note = label(input.note, 160)
    db.exec('BEGIN IMMEDIATE')
    try {
      const id = Number(save.run(actor, now(), note, JSON.stringify(next)).lastInsertRowid)
      db.exec('DELETE FROM sf_draft')
      audit(actor, '发布目录', 0, id, note)
      exportPolicy(next, id)
      db.exec('COMMIT')
      version = id
      live = next
    } catch (err) {
      db.exec('ROLLBACK')
      exportPolicy(live, version)
      throw err
    }
    activate()
    return { version }
  }
  return {
    manage,
    audit,
    active: () => live,
    version: () => version,
    catalog: () => {
      const { products, ...data } = live
      return { ...data, version }
    },
    update: () => exportPolicy(live, version),
    mesh: (id) =>
      live.figures.some((f) => f.enabled && f.model === id)
        ? db.prepare('SELECT file FROM sf_models WHERE id=?').get(id)?.file
        : null,
  }
}
function label64(s) {
  check(typeof s === 'string' && s.length < 2050000)
  return s
}
