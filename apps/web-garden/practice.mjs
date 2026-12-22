import { exercises, milestones, progress, practiceDate } from './devotion.js'
import { gardens, visitorSite } from './guide.js'

export function practiceBook(db) {
  db.exec(`
    CREATE TABLE IF NOT EXISTS sf_closed_circles(code TEXT PRIMARY KEY);
    CREATE TABLE IF NOT EXISTS practice_profiles(owner TEXT PRIMARY KEY,zone TEXT NOT NULL,gear TEXT NOT NULL DEFAULT '{}');
    CREATE TABLE IF NOT EXISTS practice_days(owner TEXT,day TEXT,kind TEXT,n INTEGER,PRIMARY KEY(owner,day,kind));
    CREATE TABLE IF NOT EXISTS practice_batches(owner TEXT,id TEXT,received INTEGER,PRIMARY KEY(owner,id));
  `)
  const profile = db.prepare('SELECT zone,gear FROM practice_profiles WHERE owner=?')
  const rows = db.prepare('SELECT day,kind,n FROM practice_days WHERE owner=?')
  const increment = db.prepare(`INSERT INTO practice_days VALUES(?,?,?,?)
    ON CONFLICT(owner,day,kind) DO UPDATE SET n=n+excluded.n`)
  const groups = db.prepare('SELECT c.code,c.site FROM circles c JOIN members m ON c.code=m.code WHERE m.person=? AND NOT EXISTS(SELECT 1 FROM sf_closed_circles x WHERE x.code=c.code)')
  const attendance = db.prepare('INSERT OR IGNORE INTO presence(code,person,activityDay) VALUES(?,?,?)')
  function read(owner, site, now) {
    const info = profile.get(owner)
    const zone = info?.zone ?? gardens[site].zone
    return { zone, ...progress(rows.all(owner), practiceDate(zone, now), JSON.parse(info?.gear || '{}')) }
  }
  function record(owner, site, now, input) {
    const entries = Object.entries(input.counts ?? {})
    if (
      typeof input.requestId !== 'string' ||
      !/^[a-f0-9-]{36}$/.test(input.requestId) ||
      !entries.length ||
      entries.some(([k, v]) => !Object.hasOwn(exercises, k) || !Number.isInteger(v) || v < 1 || v > 120)
    )
      throw new RangeError('请重新记录本次修行')
    db.exec('BEGIN')
    try {
      const fresh = db
        .prepare('INSERT OR IGNORE INTO practice_batches VALUES(?,?,?)')
        .run(owner, input.requestId, now)
      if (fresh.changes) {
        const zone = gardens[site].zone
        db.prepare('INSERT OR IGNORE INTO practice_profiles(owner,zone) VALUES(?,?)').run(owner, zone)
        const date = practiceDate(profile.get(owner).zone, now)
        for (const [kind, n] of entries) increment.run(owner, date, kind, n)
        for (const group of groups.all(owner)) {
          if (visitorSite(group.site) === site) attendance.run(group.code, owner, practiceDate(zone, now))
        }
        db.prepare('DELETE FROM practice_batches WHERE owner=? AND received<?').run(owner, now - 7 * 86400000)
      }
      db.exec('COMMIT')
    } catch (err) {
      db.exec('ROLLBACK')
      throw err
    }
    return read(owner, site, now)
  }
  function wear(owner, site, now, days) {
    const book = read(owner, site, now)
    const reward = milestones.find((r) => r.days === days)
    if (!reward || book.longest < days) throw new RangeError('尚未解锁这件修行纪念品')
    const gear = book.equipped
    if (gear[reward.part] === reward.value) delete gear[reward.part]
    else gear[reward.part] = reward.value
    db.prepare('UPDATE practice_profiles SET gear=? WHERE owner=?').run(JSON.stringify(gear), owner)
    return book
  }
  return { read, record, wear }
}
