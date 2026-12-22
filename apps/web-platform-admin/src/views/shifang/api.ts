import client from '@/api/client'
import { ElMessageBox } from '@/i18n'
import { ref } from 'vue'
export type Row = Record<string, any>
export type Room = {
  site: number
  title: string
  zone: string
  closed: boolean
  capacity: number
  pending?: number
  reports?: number
  applications?: number
  feedback?: number
  lights: number
  tea: number
  tiles: number
  wishes?: number
  finished?: number
  lamps?: number
  memorials?: number
}
export type Home = {
  job: 'owner' | 'review' | 'events' | 'operations'
  rooms: Room[]
  halls: Row[]
  online: Row[]
  maintenance: boolean
  version: number
  modelsReady: boolean
}
export const request = <T = Row>(action: string, data: Row = {}) =>
  client.post<T>('/api', { ...data, action }, { baseURL: '/yunxiu', timeout: 65000, suppressErrorMessage: true })
export function useWork() {
  const busy = ref(false),
    error = ref('')
  async function run(work: () => Promise<void>) {
    if (busy.value) return
    busy.value = true
    error.value = ''
    try {
      await work()
    } catch (e: any) {
      if (!['cancel', 'close'].includes(e))
        error.value = e?.response?.data?.message || e.message || '未能完成操作，请重试'
    } finally {
      busy.value = false
    }
  }
  return { busy, error, run }
}
export const confirmAction = (text: string) =>
  ElMessageBox.confirm(text, '确认操作', { confirmButtonText: '确认', cancelButtonText: '取消', type: 'warning' })
export const reason = async (title: string) =>
  (
    await ElMessageBox.prompt('请填写原因，操作将记录在日志里。', title, {
      inputPattern: /^.{1,150}$/,
      inputErrorMessage: '请输入 1 至 150 字',
      confirmButtonText: '确认',
      cancelButtonText: '取消',
    })
  ).value.trim()
export const date = (n: number) => (n ? new Date(n).toLocaleString('zh-CN', { hour12: false }) : '时间未记录')
export const cash = (n: number) => '¥' + (Number(n) / 100).toFixed(2)
export const jobName: Record<string, string> = {
  owner: '平台超级管理员',
  events: '活动管理',
  review: '内容审核',
  operations: '分区运营',
}
export const categories: Record<string, string> = {
  support: '随喜',
  offering: '供品',
  lamp: '长明灯',
  lantern: '金灯笼',
  incense: '敬香',
  bell: '祈福钟',
  memory: '追思',
  outfit: '装束',
  beads: '佛珠',
  wood: '木鱼',
}
export const scopeLabel = (site: number, rooms: Room[]) =>
  rooms.find((r) => r.site === site)?.title || (site ? '历史场地 ' + site : '全平台')
export function csv(filename: string, rows: unknown[][]) {
  const value = (c: unknown) => {
    const s = String(c ?? '')
    return '"' + (/^\s*[=+@-]/.test(s) ? "'" : '') + s.replace(/"/g, '""') + '"'
  }
  const link = document.createElement('a')
  link.download = filename + '.csv'
  link.href = URL.createObjectURL(
    new Blob(['\uFEFF' + rows.map((row) => row.map(value).join(',')).join('\r\n')], {
      type: 'text/csv;charset=utf-8',
    }),
  )
  link.click()
  setTimeout(() => URL.revokeObjectURL(link.href), 3000)
}
