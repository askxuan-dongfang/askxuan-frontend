import client from './client'

export const boardTitles = {
  wish: '寺庙师傅心愿服务',
  diy: '手串（DIY）',
  shop: '商品',
  ai: 'AI',
  points: '积分活动',
}

export type BoardName = keyof typeof boardTitles
type Action = 'visit' | 'request' | 'paid' | 'fulfilled' | 'design' | 'save' | 'product' | 'cart' | 'ask' | 'participate'
export type BoardClient = '' | 'h5' | 'ios'
export interface BoardRate { total: number; matched: number }
export interface BoardDay { date: string; users: number; visitors: number }
interface BoardUsage { users: number; visitors: number; multiDay: number }
export interface BoardSummary {
  board: BoardName
  trend: BoardDay[]
  usage?: BoardUsage
  visits?: number
  dwellSamples?: number
  entry: BoardRate
  placements: (BoardRate & { placement: 'home' | 'banner' | 'navigation' })[]
  dwellMs: number | null
  keyUsers: number
  funnel: { action: Action; users: number }[]
  revisit: BoardRate
  repurchase: BoardRate | null
  askAgain?: BoardRate
  aiLatencyMs?: number
  campaignRepeat?: BoardRate
}
export interface BoardReport {
  coverageStart: string
  revisitFrom: string
  revisitTo: string
  purchaseFrom: string
  purchaseTo: string
  trend: BoardDay[]
  usage?: BoardUsage
  business?: {
    from: string
    to: string
    rows: { board: BoardName; action: Action; users: number; records: number }[]
  }
  boards: BoardSummary[]
}
export interface UserBoardActivity { board: BoardName; days: number; lastUsed: string }

export function getBoardReport(days: number, source: BoardClient) {
  return client.get<BoardReport>('/admin/users/analytics/boards', { params: { days, client: source }, suppressErrorMessage: true })
}

export function getUserBoardActivity(userId: string) {
  return client.get<UserBoardActivity[]>('/admin/users/analytics/user/' + encodeURIComponent(userId), { suppressErrorMessage: true })
}
