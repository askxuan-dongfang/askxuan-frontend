import { randomBytes } from 'node:crypto'
import { gardens } from './guide.js'
import { figureFor } from './figures.js'

// Only the platform gateway can identify a visitor. No session is stored here.
export function platform(api, adminOrigin) {
  const gateway = new URL(api)
  if (gateway.protocol !== 'https:' && !(gateway.protocol === 'http:' && gateway.hostname === '127.0.0.1'))
    throw Error('请配置问玄网关 HTTPS 地址或本机回环地址')
  const admin = new URL(adminOrigin)
  if (admin.protocol !== 'https:') throw Error('管理端需要 HTTPS')
  const passes = new Map()
  return {
    adminOrigin: admin.origin,
    async authorize(req, signal, action = '') {
      const managing = req.headers.origin === admin.origin
      const authorization = req.headers.authorization
      if (!authorization?.startsWith('Bearer ')) return { status: 401 }
      const gatewayCall = async (path, payload) => {
        const response = await fetch(new URL('/api/v1/' + path, gateway), {
          headers: { Authorization: authorization, 'Content-Type': 'application/json' },
          method: payload ? 'POST' : 'GET',
          body: payload && JSON.stringify(payload),
          signal: AbortSignal.any([signal, AbortSignal.timeout(payload ? 57000 : 4500)]),
          redirect: 'error',
        })
        if (response.status === 401) return { code: 40101 }
        if (response.status === 403) return { code: 40301 }
        if (!response.ok && !payload) throw Error('问玄暂不可用')
        return response.json()
      }
      const { data, code } = await gatewayCall('auth/access')
      if ([40101, 40102, 40103, 40105].includes(code)) return { status: 401, code }
      if (code !== 0 && code !== 40301) return { status: 503 }
      const delegated =
        managing &&
        action.startsWith('ops') &&
        Array.isArray(data?.roles) &&
        data.roles.length === 1 &&
        !['platform_super', 'shop_admin', 'temple_admin', 'customer', 'master'].includes(data.roles[0]) &&
        (data.roles[0] === 'platform_service' ||
          (Array.isArray(data.permissions) && data.permissions.includes('platform.marketing.read')))
      const role = managing ? 'platform_super' : 'customer'
      if (
        code ||
        data?.clientId !== (managing ? 'platform-admin' : 'customer') ||
        !Number.isSafeInteger(data.userId) ||
        data.userId < 1 ||
        !Array.isArray(data.roles) ||
        (!delegated && !data.roles.includes(role)) ||
        (managing && data.authzScope !== 'platform')
      )
        return { status: 403 }
      return {
        user: {
          id: (delegated ? 'operator' : role) + ':' + data.userId,
          name: managing ? '问玄管理员' : '问玄用户',
          scope: delegated ? -2 : managing ? -1 : null,
        },
        async ledger(query, body) {
          const data = await gatewayCall('payments/reconciliation?view=shifang&' + query, body)
          if (data.code !== 0) throw new RangeError(data.message || '暂时无法核对十方订单')
          return data.data
        },
        async garden() {
          const reply = await gatewayCall('payments/garden')
          if (reply.code !== 0 || !Array.isArray(reply.data?.orders)) throw new RangeError('暂时无法确认供奉记录')
          return reply.data.orders.filter((order) => (order.mode ?? 'mock') === (reply.data.mode ?? 'mock'))
        },
        async trial(input, config) {
          const w = await gatewayCall('ai/admin/agent')
          const data = w.data
          if (w.code !== 0 || !data?.draft?.skills) throw new RangeError('请先在 AI 开发中心配置模型和技能')
          const skill =
            data.draft.skills.find((s) => s.code === 'general' && s.enabled) ??
            data.draft.skills.find((s) => s.enabled)
          if (!skill) throw new RangeError('请先启用一项问答技能')
          const role = figureFor(input.site, input.hall)
          const preview = {
            ...data.draft,
            instruction: [role.place, config.name, role.guide, config.prompt, '温和简明，控制在三十五字以内。']
              .filter(Boolean)
              .join('。'),
          }
          const first = await gatewayCall('ai/admin/agent/debug', {
            revision: data.revision,
            kind: data.runtimeMode === 'harness' ? 'harness' : 'classic',
            skillCode: skill.code,
            question: input.text,
            inputs: {},
            preview,
          })
          let result = first.data
          if (first.code !== 0 || !result?.id) throw new RangeError('平台试答未启动，请检查模型与技能设置')
          for (let i = 0; i < 45 && result?.status === 'running'; i++) {
            await new Promise((resolve) => setTimeout(resolve, 850))
            if (signal.aborted) throw new RangeError('已停止等待试答')
            result = (await gatewayCall('ai/admin/agent/debug/' + encodeURIComponent(result.id))).data
          }
          if (!result?.result && !result?.clarification)
            throw new RangeError('试答暂无结果，请到测试与评测查看记录')
          return { text: result.result || result.clarification }
        },
        async ask(input, config) {
          const role = figureFor(input.site, input.hall)
          const reply = await gatewayCall('ai/garden/reply', {
            character: [
              gardens[input.site].title,
              role.place,
              config.name,
              role.guide,
              config.prompt,
              '请用口语回答，温和简明，控制在三十五字以内，不要使用符号或列表。',
            ].join('。'),
            text: input.text,
            turns: input.turns || [],
          })
          if (reply.code === 0 && reply.data?.text) return { text: reply.data.text }
          if (reply.code === 50321) throw new RangeError('问玄的回应服务现在繁忙，请稍后再试。')
          throw new RangeError(
            reply.code === 42901 ? '问玄可用次数已用完，请稍后再试。' : '问玄回应暂不可用，请稍后再试。',
          )
        },
      }
    },
    issue(site, user, gear = {}, purchased = {}) {
      const pass = randomBytes(24).toString('hex')
      passes.set(pass, { site, user, look: { ...purchased, ...gear }, purchased })
      setTimeout(() => passes.delete(pass), 15000).unref()
      return { pass }
    },
    accept(req) {
      const [protocol, pass] = (req.headers['sec-websocket-protocol'] || '').split(/, */)
      if (protocol !== 'yunxiu' || !passes.has(pass)) return false
      const ticket = passes.get(pass)
      passes.delete(pass)
      if (new URL(req.url, 'http://localhost').searchParams.get('site') !== String(ticket.site)) return false
      req.gardenTicket = ticket
      return true
    },
  }
}
