// "image" means the modelling study used the picture, not that its pixels are distributed.
const ling = 'https://www.lingyinsi.org/'
const lama = 'https://www.yonghegong.cn/'
const long = 'https://www.lungshan.org.tw/zh-Hant/about/deities/'
const bul = 'https://bulguksa.or.kr/bbs/content.php?co_id=palace'
const pho = 'https://watpho.com/en/buddha/detail/'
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
        source: ling + 'detail_1055_13387.html',
        note: '香樟木雕贴金。取微俯的头部、轻抬的右手与宽阔的跏趺坐姿。',
      },
      {
        title: '药师殿',
        name: '药师佛',
        role: 6,
        study: 'medicine',
        image: true,
        source: ling + 'detail_57_12222.html',
        note: '日光、月光菩萨分侍药师佛。对照三尊合照，日月两轮和药器按寺方说明补绘。',
      },
      {
        title: '天王殿',
        name: '弥勒菩萨',
        role: 10,
        study: 'budai',
        image: true,
        source: ling + 'detail_1055_13387.html',
        note: '从寺方照片取布袋弥勒袒腹笑坐、手持念珠的形象。与万福阁冠饰立像不同。',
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
        source: lama + '2017-03/07/content_40424333.htm',
        note: '对照寺方正面像。尖顶黄帽垂至肩侧，双手结印于胸前，两侧青莲向上展开。',
      },
      {
        title: '万福阁',
        name: '弥勒菩萨',
        role: 10,
        study: 'maitreya',
        image: true,
        source: lama + 'node_7249378.htm',
        note: '白檀木雕的迈达拉大佛。取高冠立姿，据上身照片塑冠饰与斜帛，长裙为推定。',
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
        focus: '秩序与责任',
        source: 'https://www.visitbeijing.com.cn/article/47QrM9euqIJ',
        note: '取冕旒、朱袍、双手执笏的帝王坐姿，冠服纹样为创作。',
      },
      {
        title: '三清阁',
        name: '三清尊神',
        role: 8,
        study: 'threePure',
        focus: '清静与自省',
        source: 'https://www.visitbeijing.com.cn/article/4E7mqfsy1Ox',
        note: '元始天尊居中，灵宝、道德二尊分列两侧。以宝珠、如意、团扇区分。',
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
        focus: '忠义与守信',
        source: 'https://taiwangods.moi.gov.tw/html/cultural/3_0011.aspx?i=28',
        note: '以丹面、卧蚕眉、五绺长髯与绿袍表现关帝，冠服和手势为传统题材创作。',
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
        source: long + 'guanyin-buddha',
        note: '按寺方说明，左持经卷、右结法印，眉目低垂。',
      },
      {
        title: '天上圣母殿',
        name: '天上圣母',
        role: 1,
        study: 'mazu',
        image: true,
        focus: '远行与平安',
        source: long + 'mazu',
        note: '后殿中央供妈祖。取珠冠、垂旒和绣袍，千里眼、顺风耳未纳入本件。',
      },
      {
        title: '文昌帝君殿',
        name: '文昌帝君',
        role: 2,
        study: 'wen',
        image: true,
        focus: '学业与修身',
        source: long + 'wenchang-dijun',
        note: '后殿文昌帝君，取朱冠金饰、双穗、长髯及蓝金文官袍，下半身补绘。',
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
        note: '取定朝木造坐像的圆润面庞、水平肩线和膝上定印，重叠莲瓣，背光用卷草透雕。',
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
        note: '深色铜像三尊。药师如来结跏趺坐，日光、月光两胁侍以曲腰立姿呼应。',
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
        source: bul,
        note: '本殿以释迦牟尼佛居中。取端坐、右手下垂的形象，仅塑中尊。',
      },
      {
        title: '极乐殿',
        name: '阿弥陀如来',
        role: 7,
        study: 'amitabha',
        source: bul,
        note: '金铜阿弥陀坐像，取宽肩和一上一下的双手，衣线自肩部层层垂落。',
      },
      {
        title: '毗卢殿',
        name: '毗卢遮那佛',
        role: 16,
        study: 'biro',
        source: bul,
        note: '以两手相握的智拳印和通肩衣，与极乐殿的阿弥陀如来区分。',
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
        source: pho + '198',
        note: '正殿主尊 Phra Buddha Theva Patimakorn。双掌相叠，三层台座，顶饰如焰。',
      },
      {
        title: '卧佛殿',
        name: '涅槃佛',
        role: 14,
        study: 'reclining',
        image: true,
        source: pho + '204',
        note: 'Phra Buddha Saiyas。右侧卧，右手支颐，双足相叠。足底螺钿仅示意。',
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
        source:
          'https://baoninhbinh.org.vn/ninh-binh-co-pho-tuong-phat-to-lon-nhat-viet-nam/d20090211103700000.htm',
        note: '取铜铸释迦坐像为主尊，手印、袈裟褶线为图式推定。',
      },
      {
        title: '三世殿',
        name: '三世佛',
        role: 0,
        study: 'threeTimes',
        source: bai,
        note: '三尊并坐，各有莲座与背光。三尊的手印用创作方案区分。',
      },
    ],
  },
  {
    city: '菩提伽耶',
    title: '摩诃菩提寺',
    tradition: '佛教 · 成道圣地',
    source: 'https://whc.unesco.org/en/list/1056/',
    chapels: [
      {
        title: '主殿',
        name: '释迦牟尼佛',
        role: 0,
        study: 'bodhi',
        source: 'https://whc.unesco.org/en/list/1056/',
        note: '据世界遗产说明取贴金坐佛，右手越膝触地，左掌上仰。披衣配色为创作。',
      },
    ],
  },
  {
    city: '中爪哇',
    title: '门杜寺',
    tradition: '爪哇佛教 · Candi Mendut',
    source: 'https://www.indonesia.travel/id/id/destination/java/central-java/candi-mendut',
    chapels: [
      {
        title: '主室',
        name: '毗卢遮那佛',
        role: 16,
        study: 'mendut',
        source:
          'https://asia.si.edu/explore-art-culture/collections/collections-areas/southeast-asian/sacred-sites-in-southeast-asia/candi-mendut/',
        note: '按史密森尼的定名。中尊双足下垂踏莲，胸前转法轮印。两侧观音、金刚手仅作构图示意。',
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
  [27, 5, 0, '印度佛殿', ['bodhi']],
  [28, 6, 1, '爪哇佛殿', ['mendut']],
].map(([site, style, index, title, keys]) => ({ site, style, index, title, chapels: keys.map((k) => studies[k]) }))

// Existing virtual courtyards keep the same deity, site and voice slot.
const matching = [
  { 0: 'lingyin', 1: 'guanyin', 6: 'medicine', 10: 'budai' },
  { 7: 'amida', 6: 'yakushi' },
  { 0: 'silla', 7: 'amitabha', 16: 'biro' },
  { 0: 'thai', 14: 'reclining' },
  { 0: 'viet' },
  { 0: 'bodhi' },
  { 16: 'mendut' },
]
export function altarStudy(garden, hall, role) {
  return garden.chapels?.[hall] ?? studies[matching[garden.style][role]]
}
export const regionalHalls = Array.from({ length: 7 }, (_, region) =>
  prayerRooms
    .filter((r) => r.style === region)
    .flatMap((r) => r.chapels.map((c, hall) => ({ ...c, site: r.site, hall, id: c.study, region }))),
)
