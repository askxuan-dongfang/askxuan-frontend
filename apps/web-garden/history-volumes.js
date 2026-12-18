// These studies have no site, altar, voice or offering destination.
import { regionalCatalog } from './bronze.js'
const retired = [
  {
    id: 8336018,
    key: 'bodhi',
    sculpted: true,
    region: 5,
    name: '菩提伽耶 · 披衣坐像',
    era: '印度 · 摩诃菩提寺',
    code: '成道像',
    metal: '历史造型习作',
    focus: 0.721,
    license: 'study',
    url: 'https://commons.wikimedia.org/wiki/File:Bodhgaya%2C_Bihar._Buddha_image_in_the_main_temple.jpg',
    desc: '观察覆膝披衣、青色发髻与银色背光。此处保留早期重建，仅供鉴赏。',
    measureNote: '参照殿内实拍的早期网格，遮挡处为推定。',
  },
  {
    id: 8326186,
    key: 'mendut',
    sculpted: true,
    region: 6,
    name: '门杜寺 · 石雕三尊',
    era: '印度尼西亚 · 中爪哇',
    code: '门杜寺',
    metal: '石雕造型习作',
    focus: 0.75,
    license: 'study',
    url: 'https://commons.wikimedia.org/wiki/File:Buddha_Mendut.jpg',
    desc: '中尊垂足而坐，两侧菩萨向内转身。可转动观察三尊之间的朝向和座高。',
    measureNote: '历史图像研究。残损和背面有推定。',
  },
]
export const historyVolumes = regionalCatalog.map((works, i) => [
  ...retired.filter((x) => x.region === i),
  ...works,
])
