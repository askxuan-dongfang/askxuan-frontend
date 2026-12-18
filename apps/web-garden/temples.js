// "image" means the modelling study used the picture, not that its pixels are distributed.
const ling = 'https://www.lingyinsi.org/'
const lama = 'https://www.yonghegong.cn/'
const bai = 'https://baoninhbinh.org.vn/chua-bai-dinh-diem-du-lich-ninh-binh/d20120820081200000.htm'

const references = [
  {
    city: '杭州',
    title: '灵隐寺',
    tradition: '汉传佛教 · 禅宗',
    source: ling + 'detail_747.html',
    chapels: [
      {
        title: '大雄宝殿',
        name: '释迦牟尼佛',
        role: 0,
        study: 'lingyin',
        image: true,
        source: 'https://www.lingyinsi.org/detail_1055_13387.html',
        note: '灵隐寺侧前方实拍。右手拇食相接，头部下倾，膝前有层叠垂衣。另一侧按体量推定。',
      },
      {
        title: '药师殿',
        name: '药师佛',
        role: 6,
        study: 'medicine',
        image: true,
        source: 'https://www.lingyinsi.org/detail_57_12222.html',
        note: '三尊同框。药器、青色发髻与合拢的手臂按图重塑。侍像下身有遮挡。',
      },
      {
        title: '天王殿',
        name: '弥勒菩萨',
        role: 10,
        study: 'budai',
        image: true,
        source: 'https://www.lingyinsi.org/detail_1055_13387.html',
        note: '布袋弥勒露腹笑坐。对照高举的念珠、侧肩与前倾头部。下摆在供案之后。',
      },
    ],
  },
  {
    city: '北京',
    title: '雍和宫',
    tradition: '藏传佛教 · 格鲁派',
    source: lama + '2017-03/07/content_40424333.htm',
    chapels: [
      {
        title: '法轮殿',
        name: '宗喀巴大师',
        role: 8,
        study: 'teacher',
        image: true,
        source: 'https://www.yonghegong.cn/2017-03/07/content_40424333.htm',
        note: '尖顶黄帽、胸前法印与双层莲台。青莲和背光按照片重塑。',
      },
      {
        title: '万福阁',
        name: '弥勒菩萨',
        role: 10,
        study: 'maitreya',
        image: true,
        source: 'https://www.yonghegong.cn/node_7249378.htm',
        note: '寺方上身局部。以冠、蓝色肩饰、垂珠及斜帛定形。照片未覆盖的下身按立像补塑。',
      },
    ],
  },
  {
    city: '北京',
    title: '白云观',
    tradition: '道教 · 全真派',
    source: 'https://www.beijing.gov.cn/renwen/rwzyd/qgzdwwbhdw/byg/202210/t20221027_2846347.html',
    chapels: [
      {
        title: '玉皇殿',
        name: '玉皇大帝',
        role: 8,
        study: 'jade',
        image: true,
        focus: '秩序与责任',
        source: 'https://k.sina.com.cn/article_7067701557_p1a544913500100mwzx.html#p=6',
        note: '从玉皇殿门外拍摄的坐像。按深色外袍、朱色中衣、双手捧笏和垂足坐姿设计，暗部纹样为推定。',
      },
      {
        title: '三清阁',
        name: '三清尊神',
        role: 8,
        study: 'threePure',
        image: true,
        focus: '清静与自省',
        source: 'https://www.sohu.com/a/762149009_772510',
        note: '元始天尊居中，灵宝天尊持太极图，道德天尊执扇。三尊分别取材，合组为虚拟编排。',
      },
    ],
  },
  {
    city: '台南',
    title: '祀典武庙',
    tradition: '关帝信仰',
    source: 'https://taiwangods.moi.gov.tw/html/Landscape/1_0011.aspx?i=81',
    chapels: [
      {
        title: '正殿',
        name: '关圣帝君',
        role: 8,
        study: 'guan',
        image: true,
        focus: '忠义与守信',
        source: 'https://commons.wikimedia.org/wiki/File:祀典武廟正殿關帝聖像_20241008.jpg',
        note: '正殿实拍。肃容、长髯、笏板、朝珠和黄绿披绶。服饰下方被前景遮住。',
      },
    ],
  },
  {
    city: '台北',
    title: '艋舺龙山寺',
    tradition: '观音信仰 · 民间信仰',
    source: 'https://www.lungshan.org.tw/zh-Hant/visit',
    chapels: [
      {
        title: '正殿',
        name: '观世音菩萨',
        role: 1,
        study: 'guanyin',
        image: true,
        source: 'https://www.lungshan.org.tw/zh-Hant/about/deities/guanyin-buddha',
        note: '正殿实拍。按冠、披巾、法印、经卷与火焰背光重塑，供案前另两尊小像不计入主尊。',
      },
      {
        title: '天上圣母殿',
        name: '天上圣母',
        role: 1,
        study: 'mazu',
        image: true,
        focus: '远行与平安',
        source: 'https://www.lungshan.org.tw/zh-Hant/about/deities/mazu',
        note: '实拍中，妈祖双手交叠持青玉笏，珠旒垂至额前。被遮挡的下摆与座椅为补作。',
      },
      {
        title: '文昌帝君殿',
        name: '文昌帝君',
        role: 2,
        study: 'wen',
        image: true,
        focus: '学业与修身',
        source: 'https://www.lungshan.org.tw/zh-Hant/about/deities/wenchang-dijun',
        note: '朱冠配双穗，长髯分束垂下。肩上的金纹和蓝色云肩取自殿内实拍。',
      },
    ],
  },
  {
    city: '宇治',
    title: '平等院',
    tradition: '日本佛教 · 独立寺院',
    source: 'https://www.byodoin.or.jp/ch1/faq/byodoin/',
    chapels: [
      {
        title: '凤凰堂',
        name: '阿弥陀如来',
        role: 7,
        study: 'amida',
        image: true,
        source: 'https://www.byodoin.or.jp/learn/sculpture/',
        note: '凤凰堂局部、开脸、定印及侧面分图。按深褐漆金、双手定印、宽莲座和透空背光重塑。',
      },
    ],
  },
  {
    city: '奈良',
    title: '药师寺',
    tradition: '日本佛教 · 法相宗',
    source: 'https://www.yakushiji.or.jp/',
    chapels: [
      {
        title: '金堂',
        name: '药师如来',
        role: 6,
        study: 'yakushi',
        image: true,
        source: 'https://www.yakushiji.or.jp/guide/garan_kondo.html',
        note: '寺方侧前方三尊与奈良县实拍。深铜色、偏腰胁侍和长形背光，金堂方座另做。',
      },
    ],
  },
  {
    city: '庆州',
    title: '佛国寺',
    tradition: '韩国佛教 · 曹溪宗',
    source: 'https://www.jokb.org/bbs/content.php?co_id=203010&tid=11',
    chapels: [
      {
        title: '大雄殿',
        name: '释迦牟尼佛',
        role: 0,
        study: 'silla',
        image: true,
        source: 'https://bulguksa.or.kr/bbs/content.php?co_id=palace',
        note: '大雄殿中尊右手抬至胸前，左掌置于膝上。保留原收录范围，只作中尊。',
      },
      {
        title: '极乐殿',
        name: '阿弥陀如来',
        role: 7,
        study: 'amitabha',
        image: true,
        source: 'https://bulguksa.or.kr/bbs/content.php?co_id=treasure',
        note: '右掌靠近膝部、左掌上举，偏袒右肩，薄衣褶线。另核对侧面和手部特写。',
      },
      {
        title: '毗卢殿',
        name: '毗卢遮那佛',
        role: 16,
        study: 'biro',
        image: true,
        source: 'https://bulguksa.or.kr/bbs/content.php?co_id=treasure',
        note: '两手在胸前结智拳印，右手向上，左手相握。衣褶从左肩垂落。',
      },
    ],
  },
  {
    city: '曼谷',
    title: '卧佛寺',
    tradition: '泰国佛教 · 上座部',
    source: 'https://www.watpho.com/en/architecture/detail/263',
    chapels: [
      {
        title: '正殿',
        name: '释迦牟尼佛',
        role: 0,
        study: 'thai',
        image: true,
        source: 'https://watpho.com/en/buddha/detail/198',
        note: '正殿远景。按双掌相叠、尖顶宝伞、垂帛和多层金台构图，细部装饰为补作。',
      },
      {
        title: '卧佛殿',
        name: '涅槃佛',
        role: 14,
        study: 'reclining',
        image: true,
        source: 'https://watpho.com/en/buddha/detail/204',
        note: '殿内沿长轴拍摄，辅以头部和右臂实拍。完整姿势以侧卧方向展开，足底纹饰简化。',
      },
    ],
  },
  {
    city: '宁平',
    title: '拜顶寺',
    tradition: '越南佛教 · Bái Đính',
    source: bai,
    chapels: [
      {
        title: '法主殿',
        name: '释迦牟尼佛',
        role: 0,
        study: 'viet',
        image: true,
        source:
          'https://www.chuabaidinhninhbinh.com/tin-tuc/buc-tuong-phat-bang-dong-dat-vang-nang-100-tan-lon-nhat-chau-a-429.html',
        note: '法主殿前景。右掌高举，左手在膝前，尖拱多层金色背光。',
      },
      {
        title: '三世殿',
        name: '三世佛',
        role: 0,
        study: 'threeTimes',
        image: true,
        source: 'https://chaymountainretreat.vn/blogs/xung-quanh-khu-nghi-duong/chua-bai-dinh',
        note: '三世殿合照。依外侧两尊不同手势、中央定印和三座拱形背光布置。供案遮挡了座下部分。',
      },
    ],
  },

  {
    city: '鹿野苑',
    title: '新根本香室精舍',
    tradition: '佛教 · 鹿野苑说法',
    source:
      'https://commons.wikimedia.org/wiki/File%3AInterior_of_Mulagandha_Kuti_Vihar%2C_Sarnath%2C_Varanasi%2C_Uttar_Pradesh%2C_India_%282018%29.jpg',
    chapels: [
      {
        title: '说法殿',
        name: '释迦牟尼佛',
        role: 0,
        study: 'sarnath',
        source:
          'https://commons.wikimedia.org/wiki/File%3AInterior_of_Mulagandha_Kuti_Vihar%2C_Sarnath%2C_Varanasi%2C_Uttar_Pradesh%2C_India_%282018%29.jpg',
        note: '参考鹿野苑新根本香室精舍殿内正照，盘坐、胸前转法轮印与团花背屏。指尖和龛背为推定。',
        image: true,
      },
    ],
  },
  {
    city: '三宝垄',
    title: '瓦图贡菩提伽耶寺',
    tradition: '爪哇佛教 · Vihara Buddhagaya Watugong',
    source:
      'https://commons.wikimedia.org/wiki/File%3APatung_Buddha_di_Vihara_Buddhagaya_Watugong%2C_Semarang.jpg',
    chapels: [
      {
        title: '法堂',
        name: '释迦牟尼佛',
        role: 0,
        study: 'watugong',
        source:
          'https://commons.wikimedia.org/wiki/File%3APatung_Buddha_di_Vihara_Buddhagaya_Watugong%2C_Semarang.jpg',
        note: '以三宝垄法堂金色垂足像和双侧立侍的实拍为参照，胸前说法印、垂衣和深色高座分别建模。侧背与侍者细节推定。',
        image: true,
      },
    ],
  },
]

// Only the virtual region and hall number are used for rooms, wishes and speech.
// Curatorial references have no venue IDs, accounts, map records or booking links.
const studies = Object.fromEntries(
  references.flatMap((ref) =>
    ref.chapels.map((ch) => [
      ch.study,
      {
        ...ch,
        reference: ref.title,
        city: ref.city,
        tradition: ref.tradition,
        referenceURL: ref.source,
      },
    ]),
  ),
)
export const firstRegion = 21
export const prayerRooms = [
  [21, 0, 0, '华夏佛殿', ['lingyin', 'medicine', 'budai', 'teacher', 'maitreya', 'guanyin']],
  [22, 0, 2, '道观与民俗', ['jade', 'threePure', 'guan', 'mazu', 'wen']],
  [23, 1, 0, '日本佛堂', ['amida', 'yakushi']],
  [24, 2, 0, '韩国佛殿', ['silla', 'amitabha', 'biro']],
  [25, 3, 0, '泰国佛殿', ['thai', 'reclining']],
  [26, 4, 2, '越南佛殿', ['viet', 'threeTimes']],
  [27, 5, 0, '印度佛殿', ['sarnath']],
  [28, 6, 1, '爪哇佛殿', ['watugong']],
].map(([site, style, index, title, keys]) => ({ site, style, index, title, chapels: keys.map((k) => studies[k]) }))

// Existing virtual courtyards keep the same deity, site and voice slot.
const matching = [
  { 0: 'lingyin', 1: 'guanyin', 6: 'medicine', 10: 'budai' },
  { 7: 'amida', 6: 'yakushi' },
  { 0: 'silla', 7: 'amitabha', 16: 'biro' },
  { 0: 'thai', 14: 'reclining' },
  { 0: 'viet' },
  { 0: 'sarnath' },
  { 0: 'watugong' },
]
// The room and voice IDs stay stable. Historical studies are outside both catalogs.
export const legacyFigures = [
  'lingyin',
  'guanyin',
  'manjusri',
  'zhixing',
  'jizo',
  'fortune',
  'medicine',
  'amitabha',
  'preacher',
  'mingjue',
  'budai',
  'moon',
  'thinking',
  'stride',
  'reclining',
  'thousand',
  'biro',
]
export const extraFigures = legacyFigures.filter((id) => !studies[id])
export function altarStudy(garden, hall, role) {
  return garden.chapels?.[hall] ?? studies[matching[garden.style][role]]
}
export const regionalHalls = Array.from({ length: 7 }, (_, region) =>
  prayerRooms
    .filter((r) => r.style === region)
    .flatMap((r) => r.chapels.map((c, hall) => ({ ...c, site: r.site, hall, id: c.study, region }))),
)

// A temple can have halls in two rooms, e.g. Longshan in Taipei.
export const regionalTemples = regionalHalls.map((entries) =>
  references
    .map(({ title, city }) => ({
      title,
      city,
      halls: entries.filter((e) => e.reference === title && e.city === city),
    }))
    .filter((temple) => temple.halls.length),
)
