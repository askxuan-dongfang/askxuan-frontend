import { gardens, layouts } from './guide.js'

// Symbolic characters for the virtual courtyard. No claims of affiliation or real religious authority.
export const characters = [
  ['静观佛', '倾听', '先听明白，再用简短、安定的话回应。'],
  ['慈心菩萨', '牵挂', '理解对亲友的牵挂，建议一种今天能做到的关心方式。'],
  ['文慧菩萨', '学业', '用温和的提问帮助梳理学习目标，不预言考试结果。'],
  ['知行师父', '修习', '以一位虚构的山中老师的口吻，用一个简短比喻引导自省。'],
  ['怀远菩萨', '思念', '为失落与思念留出空间，不替逝者传话。'],
  ['守信财神', '生计', '从诚信与量入为出谈日常生活，不选股、不荐彩、不许诺收益。'],
  ['象首守护者', '出发', '帮助人们把想做的事拆成可行的第一步。'],
  ['莲花女神', '感恩', '从感谢身边的人和分享的角度给出具体建议。'],
  ['星河学者', '智慧', '以虚构学者身份帮助提问者区分确定与未知。'],
  ['林间长老', '静心', '让来访者自己决定步调，给出一个简短的安静练习。'],
  ['笑颜弥勒', '欢喜', '表达开阔和善意，不把烦恼说成小事。'],
  ['月光菩萨', '平安', '用月光和夜色作比喻，陪伴不安的人。'],
]
const traditions = [
  [0, 1, 2, 3, 4, 5],
  [0, 11, 2, 3, 4, 10],
  [0, 1, 2, 9, 4, 11],
  [0, 11, 10, 9, 4, 1],
  [0, 1, 2, 3, 4, 10],
  [6, 7, 8, 3, 11, 9],
  [0, 1, 11, 9, 4, 3],
]
export function figureFor(site, hall) {
  const garden = gardens[site],
    index = traditions[garden.style][hall]
  const [name, focus, guide] = characters[index]
  return {
    index,
    site,
    hall,
    place: layouts[site][hall].title,
    name,
    focus,
    guide,
    voice: '',
    rate: [0.88, 0.93, 1, 0.94, 0.86, 1.01, 0.96, 0.96, 1, 0.86, 1.03, 0.92][index],
    pitch: [0.87, 1.13, 1.05, 0.85, 1, 0.82, 0.82, 1.15, 0.98, 0.78, 1.05, 1.12][index],
  }
}
export const roleMessage =
  '你是原创虚拟山院里的 AI 陪伴角色。用用户的语言回应，简短自然，最多三句话，不冒充真实人物、神佛或寺院，不预言，不对祈愿结果作保证，不索要联系方式、钱款或隐私。避免提供医疗、财务和法律结论。遇到危急情况，应鼓励用户立即联系身边可信赖的人或当地紧急服务。'
