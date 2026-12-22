import { firstRegion, prayerRooms, regionalHalls } from './temples.js'
export const menuLanguages = [
  ['简体中文', '地图', '今日签', '静心', '祈愿', '祈愿簿'],
  ['繁體中文', '地圖', '今日籤', '靜心', '祈願', '遊記'],
  ['English', 'Map', 'Daily', 'Calm', 'Wish', 'Diary'],
  ['日本語', '地図', 'おみくじ', '瞑想', '祈願', '記録'],
  ['한국어', '지도', '오늘', '명상', '소원', '기록'],
  ['Tiếng Việt', 'Bản đồ', 'Hôm nay', 'Thiền', 'Ước', 'Nhật ký'],
  ['ไทย', 'แผนที่', 'วันนี้', 'สมาธิ', 'ขอพร', 'บันทึก'],
  ['हिन्दी', 'नक्शा', 'आज', 'ध्यान', 'इच्छा', 'डायरी'],
  ['Bahasa Indonesia', 'Peta', 'Hari ini', 'Hening', 'Doa', 'Jurnal'],
  ['Bahasa Melayu', 'Peta', 'Hari ini', 'Tenang', 'Doa', 'Diari'],
  ['Tagalog', 'Mapa', 'Ngayon', 'Tahan', 'Hiling', 'Tala'],
]
export const regions = [
  [
    '中式',
    '杭州',
    'Asia/Shanghai',
    '慈愿寺 福慧寺 净心寺',
    '#284f50',
    '#ac412b',
    '#ffb84c',
    '#37928c',
    '交领长袍',
    '松庭 春雨 桂月',
  ],
  [
    '日式',
    '京都',
    'Asia/Tokyo',
    '莲照寺 慈光寺 千鹤寺',
    '#394458',
    '#563531',
    '#e6ad6c',
    '#789ad4',
    '宽袖腰带',
    '红枫 雪野 樱庭',
  ],
  [
    '韩式',
    '庆州',
    'Asia/Seoul',
    '宝莲寺 慧灯寺 吉祥寺',
    '#36475a',
    '#993b38',
    '#59b5a4',
    '#bc6a90',
    '高腰系带',
    '竹影 石泉 霜林',
  ],
  [
    '泰式',
    '清迈',
    'Asia/Bangkok',
    '金莲寺 瑞光寺 法喜寺',
    '#b34523',
    '#f7d5a1',
    '#ffc656',
    '#faf4cf',
    '金边披肩',
    '落日 芭蕉 水庭',
  ],
  [
    '越南式',
    '河内',
    'Asia/Ho_Chi_Minh',
    '普济寺 报恩寺 莲心寺',
    '#773e38',
    '#b94832',
    '#efb955',
    '#128c85',
    '斜襟与斗笠',
    '竹海 山岚 夏荷',
  ],
  [
    '印度传统',
    '鹿野苑',
    'Asia/Kolkata',
    '吉祥莲华寺 智慧光明寺 圆满寺',
    '#c77847',
    '#cd8056',
    '#f3be65',
    '#944b90',
    '斜披长裙',
    '霞光 星沙 花雨',
  ],
  [
    '爪哇风格',
    '婆罗浮屠',
    'Asia/Jakarta',
    '法轮寺 千灯寺 宝光寺',
    '#586273',
    '#857466',
    '#cfaa72',
    '#609bb5',
    '纹样围裙',
    '云谷 雨林 石庭',
  ],
]
export const gardens = regions.flatMap(
  ([label, city, zone, titles, roof, pillar, gold, coat, cut, scenery], style) =>
    titles.split(' ').map((title, index) => ({
      title,
      index,
      style,
      label,
      country: ['中国', '日本', '韩国', '泰国', '越南', '印度', '印度尼西亚'][style],
      city,
      zone,
      roof,
      pillar,
      gold,
      coat,
      cut,
      theme: scenery.split(' ')[index],
    })),
)
// Keep original site and activity IDs stable so earlier prayers and visits still resolve.
for (const temple of prayerRooms) {
  const g = gardens[temple.style * 3 + temple.index]
  gardens[temple.site] = { ...g, ...temple, city: '虚拟祈福', theme: '虚拟祈福' }
}
// Resolve old visitor links by region without changing the IDs on saved records.
export function visitorSite(id) {
  const garden = gardens[id]
  if (!garden) return regionalHalls[0]?.[0]?.site ?? firstRegion
  if(garden.chapels&&!garden.closed)return id
  return regionalHalls.find(group=>group.some(h=>gardens[h.site].style===garden.style))?.[0]?.site ?? regionalHalls[0]?.[0]?.site ?? firstRegion
}

export const hallCount = (site) => gardens[site].chapels?.length ?? 6
const blueprint = [
  ['长明殿', 0, -13, 'lamp', '点灯'],
  ['听雨阁', -13, -9, 'incense', '敬香'],
  ['松风堂', 13, -9, 'draw', '抽签'],
  ['藏书殿', -16, 4, 'book', '读一页'],
  ['怀远堂', 16, 4, 'memory', '追思'],
  ['澄心殿', 0, 17, 'sit', '静坐'],
  ['钟楼', -6, -4, 'bell', '敲钟'],
  ['祈愿树', 6, -4, 'wish', '挂愿笺'],
  ['莲池', -8, 6, 'pond', '水边小坐'],
  ['煮茶亭', 8, 6, 'tea', '奉茶'],
  ['舍利塔', -4.7, 1, 'tower', '绕塔'],
  ['陶坊', -11, 13, 'tile', '取瓦'],
  ['共建雨廊', 11, 13, 'repair', '添瓦'],
  ['山门', 0, 11, 'home', '查看心愿'],
  ['灯台', 0, -6, 'lamp', '点灯'],
  ['香炉', 0, -9, 'censer', '上香'],
].map(([title, x, z, kind, call], id) => ({ title, x, z, kind, call, id }))
export const motifs = [
  ['松鹤', '竹溪', '桂月'],
  ['红枫', '枯山水', '枝垂樱'],
  ['梅竹', '泉石', '银杏'],
  ['金莲', '蕉林', '水榭'],
  ['青竹', '朱桥', '夏荷'],
  ['孔雀', '星轮', '莲瓣'],
  ['层云', '稻田', '石塔'],
]
// Stable site and hall indices retain the same saved visits, lights and operator settings.
export const shrines = [
  [
    [0, 1, 2, 3, 4, 5],
    [7, 1, 6, 3, 4, 10],
    [6, 1, 2, 3, 4, 7],
  ],
  [
    [7, 11, 2, 3, 4, 10],
    [0, 1, 6, 9, 4, 7],
    [6, 1, 2, 3, 4, 12],
  ],
  [
    [0, 1, 12, 9, 4, 6],
    [0, 1, 2, 12, 4, 7],
    [7, 6, 12, 3, 4, 1],
  ],
  [
    [0, 13, 14, 9, 8, 7],
    [13, 0, 14, 9, 6, 8],
    [0, 8, 13, 9, 14, 1],
  ],
  [
    [7, 15, 2, 3, 4, 10],
    [0, 1, 6, 9, 4, 15],
    [6, 15, 7, 3, 4, 10],
  ],
  [
    [8, 0, 2, 3, 7, 9],
    [0, 8, 13, 3, 6, 9],
    [13, 7, 8, 3, 0, 9],
  ],
  [
    [16, 0, 7, 13, 8, 9],
    [0, 16, 8, 7, 1, 9],
    [7, 13, 0, 9, 8, 16],
  ],
]
const hallNames = [
  '大雄宝殿',
  '观音殿',
  '文殊殿',
  '讲经堂',
  '地藏殿',
  '民俗财神祠',
  '药师殿',
  '弥陀殿',
  '说法殿',
  '禅堂',
  '弥勒殿',
  '月光殿',
  '思惟殿',
  '行佛殿',
  '卧佛殿',
  '千手观音殿',
  '法轮殿',
]
const plans = [
  [
    [-13, -10],
    [13, -10],
    [-16, 4],
    [16, 4],
    [0, 18],
    [-7, -5],
    [7, -5],
    [-8, 6],
    [8, 6],
  ],
  [
    [-15, -7],
    [11, -12],
    [-14, 6],
    [16, 2],
    [3, 18],
    [7, -4],
    [-6, -5],
    [8, 6],
    [-7, 4.5],
  ],
  [
    [-11, -13],
    [15, -8],
    [-16, 2],
    [14, 7],
    [-2, 18],
    [-8, -5],
    [7, -6],
    [-8, 6],
    [7, 4],
  ],
  [
    [-12, -11],
    [12, -11],
    [-16, 5],
    [16, 5],
    [0, 18],
    [7, -6],
    [-7, -6],
    [8, 5],
    [-8, 5],
  ],
  [
    [-14, -8],
    [13, -10],
    [-14, 6],
    [16, 3],
    [2, 18],
    [-7, -5],
    [8, -5],
    [8, 6],
    [-8, 5],
  ],
  [
    [-14, -9],
    [14, -9],
    [-15, 5],
    [15, 5],
    [0, 18],
    [-7, -5],
    [7, -5],
    [-7, 6],
    [7, 6],
  ],
  [
    [-12, -12],
    [14, -8],
    [-16, 2],
    [14, 7],
    [-3, 18],
    [8, -5],
    [-7, -6],
    [6.25, 5.75],
    [-9, 5],
  ],
]
export function layoutFor(v) {
  const names = shrines[v.style][v.index].map((role) => {
      if (v.style === 1)
        return (
          { 0: '释迦堂', 1: '观音堂', 2: '文殊堂', 4: '地藏堂', 6: '药师堂', 7: '阿弥陀堂', 11: '月光堂' }[role] ||
          hallNames[role]
        )
      if (v.style === 2 && role === 0) return '大雄殿'
      if (v.style === 3 && role === 0) return '降魔佛殿'
      if (v.style === 5 && role === 0) return '菩提殿'
      if (v.style === 6 && role === 0) return '触地印殿'
      return hallNames[role]
    }),
    variant = v.index
  const coords = [
    [0, -15 - variant * 0.7],
    ...plans[v.style],
    [-8.8, 0.8],
    [-10, 13],
    [10, 13],
    [0, 11],
    [4.82, -8.65],
    [-4.82, -8.65],
  ]
  return blueprint.map((p, id) => {
    let [x, z] = coords[id]
    if (variant && id > 0 && id < 14) {
      if (variant === 1) x = -x
      else if ([1, 2, 3, 4, 6, 7, 8, 9].includes(id)) {
        z += id % 2 ? 0.8 : -0.8
        x *= 0.975
      }
      if (id === 13) x = variant === 2 ? 2 : -2
      if (id === 10) x = variant === 1 ? 8.8 : -8.8
    }
    if (v.chapels && id < 6) {
      const chapel = v.chapels[id]
      if (!chapel||chapel.closed) return { id, x, z, hidden: true, title: '', kind: 'unused' }
      return {
        id,
        x,
        z,
        title: chapel.title,
        kind: id === 0 ? 'lamp' : 'incense',
        call: id === 0 ? '点灯' : '敬香',
      }
    }
    return { ...p, x, z, title: names[id] || p.title }
  })
}
export const layouts = gardens.map(layoutFor)
export let places = layouts[0],
  halls = places.slice(0, 6)
export function selectLayout(site) {
  places = layouts[site]
  halls = places.slice(0, hallCount(site))
}
export const outfits = ['随寺着装', '长衫', '宽袖', '系裙', '斜帛', '斗笠', '披纱', '围裙']
export const tones = ['#28887d', '#3874af', '#c9534c', '#e2a444', '#b47daf', '#53617d', '#ffeaac']
export const lines = [
  ['林间空处，正好让光落下来。', '去读一页书，留一句自己的注解。', 3],
  ['当一片叶子落地，秋天才有了声音。', '去听一声钟，再等它慢慢消散。', 6],
  ['每一扇窗里的光，都有自己的来处。', '为曾帮助过自己的人留一盏灯。', 14],
  ['路转弯的地方，常常有树。', '走到祈愿树旁，写一件可能的小事。', 7],
  ['手捧热茶，别忘了慢慢喝。', '休息片刻，给同伴添一杯茶。', 9],
  ['云从山上来，又向别处去。', '在静坐中给自己一次完整的呼吸。', 5],
  ['瓦片还带着白日的暖意。', '一起完成今天的一段屋檐。', 11],
  ['一朵莲花，只需要一小片水面。', '到池畔找一个安静的角落。', 8],
  ['好久不见的人，也在记忆里生活。', '写一句想对故人说的话。', 4],
  ['一阵清风穿过花窗。', '从门前向外看看另一片天空。', 13],
  ['远山层层叠叠，脚下只需一步。', '不赶路，沿石塔慢慢走。', 10],
  ['松针落在旧书上。', '读一页异地的寺院手记。', 3],
  ['新芽总是先从最细的枝条冒出来。', '想好一个小愿望，写给自己。', 7],
  ['当风停下，水波还在继续。', '听听院里最轻的一种声音。', 8],
  ['石阶弯弯，也能带人到达。', '找到院里的正殿。', 0],
  ['有人来，有人走，茶总是温的。', '留下今天的第一杯茶。', 9],
  ['晚风穿过山门。', '选一个新地方，去看一场天色。', 13],
  ['不必同时点亮所有的灯。', '只想一个人，为对方点灯。', 14],
  ['风起时，先听树梢。', '在莲池边安静坐一会儿。', 8],
  ['水映月明，路自脚下。', '为今天想起的人点一盏灯。', 0],
  ['一片瓦，也能替人遮雨。', '去陶坊取瓦，帮大家修一段雨廊。', 11],
  ['把余温留给后来的人。', '去茶亭留下一杯热茶。', 9],
  ['山间回声，慢一点才能听清。', '去钟楼旁听一声钟鸣。', 6],
  ['新叶不急着成为树荫。', '给未来的自己留一句话。', 7],
  ['绕过一座塔，看见四面的山。', '去舍利塔走一圈。', 10],
]
export function nearPoint(p) {
  const direction = Math.atan2(-p.x, -p.z)
  const offset = p.id < 6 ? 4.4 : p.kind === 'pond' ? 3.5 : 2
  return { x: p.x + offset * Math.sin(direction), z: p.z + offset * Math.cos(direction) }
}

export function hallFloor(x, z) {
  for (const p of halls) {
    const r = Math.hypot(p.x, p.z)
    const d = ((p.x - x) * p.x + (p.z - z) * p.z) / r
    const lateral = Math.abs((x * p.z - z * p.x) / r)
    if (lateral < 1.55 && d >= 0.75 && d < 4) {
      const size = p.id === 0 ? 1.14 : 0.87
      const mat = Math.min(lateral, Math.abs(lateral - 1.13 * size))
      const cushion = Math.hypot(d - 1.4 * size, mat)
      return (
        size *
        Math.min(
          0.515 + 0.115 * Math.max(0, Math.min(1, (0.48 * size - cushion) * 10)),
          Math.max(0, (3.74 - d / size) * 0.51),
        )
      )
    }
  }
  return 0
}
export function walkable(x, z, layout = places) {
  if (Math.hypot(x, z) > 21.8) return false
  return !layout.some((p) => {
    if (p.hidden) return false
    if (p.id < 6) {
      const r = Math.hypot(p.x, p.z)
      const d = ((p.x - x) * p.x + (p.z - z) * p.z) / r
      const lateral = Math.abs((x * p.z - z * p.x) / r)
      return Math.abs(d) < 3.2 && lateral < 3.75 && !(lateral < 1.25 && d >= 1.05)
    }
    return Math.hypot(p.x - x, p.z - z) < (p.kind === 'pond' ? 2.85 : p.kind === 'home' ? 0.12 : 1.05)
  })
}
export function pathTo(start, goal) {
  const queue = [{ ...start, cost: 0, rank: 0, via: null }],
    seen = new Set()
  const dirs = [
    [1, 0],
    [-1, 0],
    [0, 1],
    [0, -1],
    [1, 1],
    [-1, 1],
    [1, -1],
    [-1, -1],
  ]
  while (queue.length) {
    queue.sort((a, b) => b.rank - a.rank)
    let p = queue.pop()
    const key = Math.round(p.x) * 100 + Math.round(p.z)
    if (seen.has(key)) continue
    seen.add(key)
    if (Math.hypot(goal.x - p.x, goal.z - p.z) < 0.74) {
      const steps = walkable(goal.x, goal.z) ? [goal] : []
      while (p.via) {
        steps.unshift({ x: p.x, z: p.z })
        p = p.via
      }
      return steps
    }
    for (const [dx, dz] of dirs) {
      const x = p.x + dx,
        z = p.z + dz
      if (
        seen.has(Math.round(x) * 100 + Math.round(z)) ||
        !walkable(x, z) ||
        !walkable(p.x + dx / 2, p.z + dz / 2)
      )
        continue
      const cost = p.cost + Math.hypot(dx, dz)
      queue.push({ x, z, cost, via: p, rank: cost + Math.hypot(goal.x - x, goal.z - z) })
    }
  }
  return []
}
