// These integer IDs are part of the saved look and the room protocol.
export const people = [
  null,
  {
    name: '玉兰青荷',
    country: '中国',
    base: 1,
    cloth: '#89bea5',
    skirt: '#307875',
    trim: '#4b8b75',
    skin: '#ffdbb8',
  },
  {
    name: '松风行客',
    country: '中国',
    base: 2,
    cloth: '#8596c9',
    skirt: '#4c5588',
    trim: '#39426b',
    skin: '#fac190',
  },
  {
    name: '梅枝听愿',
    country: '日本',
    base: 1,
    cloth: '#d46f67',
    skirt: '#bc5459',
    trim: '#873340',
    skin: '#ffdcc2',
    belt: '#edb057',
    hair: '#43282b',
  },
  {
    name: '晴岚问候',
    country: '韩国',
    base: 2,
    cloth: '#3f6896',
    sleeve: '#e2ebf7',
    skirt: '#325786',
    trim: '#243b63',
    skin: '#ffd1a7',
    belt: '#274573',
    hair: '#38212a',
  },
  {
    name: '金穗捧莲',
    country: '泰国',
    base: 1,
    cloth: '#ffe2a6',
    skirt: '#853e62',
    trim: '#d99331',
    skin: '#f6bf8d',
    belt: '#dc9438',
    hair: '#482723',
  },
  {
    name: '竹影远行',
    country: '越南',
    base: 2,
    cloth: '#225575',
    skirt: '#1b4262',
    trim: '#d3a359',
    skin: '#f9c598',
    belt: '#245571',
    hair: '#281f2b',
  },
  {
    name: '绛红静祷',
    country: '印度',
    base: 1,
    cloth: '#38725d',
    skirt: '#b21e3d',
    trim: '#da992f',
    skin: '#db9568',
    belt: '#be3338',
    hair: '#2f1e29',
  },
  {
    name: '花篮长者',
    country: '印度尼西亚',
    base: 2,
    cloth: '#7a422b',
    skirt: '#a8542e',
    trim: '#edaf57',
    skin: '#dfa373',
    belt: '#482535',
    hair: '#dfd6ca',
  },
]

export function savedAvatar(look) {
  if (look.avatar != null)
    return Number.isInteger(look.avatar) && look.avatar >= 0 && look.avatar < people.length ? look.avatar : 0
  // An empty choice follows the current temple. Keep pre-existing outfits.
  if (look.hair != null || look.bag != null || look.outfit) return 0
}

export function avatarChoice(look, region) {
  const style = region?.style ?? 0
  return savedAvatar(look) ?? (style ? style + 2 : region?.index === 2 ? 2 : 1)
}
