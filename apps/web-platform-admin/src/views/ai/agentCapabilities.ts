import type { AgentConfig, PlatformCapabilityPolicy, SkillInfo } from '../../api/agentOperations'

export type CapabilityKind = 'mcp' | 'builtin' | 'skill'
export function capabilityKind(info?: SkillInfo): CapabilityKind {
  if (!info?.toolName) return 'skill'
  return info.toolServer === 'builtin' ? 'builtin' : 'mcp'
}
export function addCapability(config: AgentConfig, info: SkillInfo): boolean {
  if (info.sourceStatus === 'disabled' || config.skills.some(s => s.code === info.code)) return false
  config.skills.push({ code: info.code, enabled: true, prompt: info.defaultPrompt ?? `你是${info.name}助手。${info.description}仅解释实际工具结果，资料不足时补问。`, useTool: info.toolAvailable && info.einoSupported })
  return true
}
// Caller confirms affected evaluation cases before mutating the draft.
export function changeCapability(config: AgentConfig, code: string, action: 'remove' | 'disable' | 'enable'): boolean {
  const policy = config.skills.find(s => s.code === code)
  if (!policy || (code === 'general' && action !== 'enable')) return false
  if (action === 'remove') config.skills = config.skills.filter(s => s.code !== code)
  else policy.enabled = action === 'enable'
  if (action !== 'enable') config.evaluation = (config.evaluation || []).filter(c => c.skillCode !== code)
  return true
}

export const platformGuidanceLimit = 240

export function changePlatformCapability(policies: PlatformCapabilityPolicy[] | null | undefined, code: string,
  edit: { action: 'register'; inheritedCodes: string[] } | { action: 'remove' | 'enable' | 'disable' } | { action: 'guidance'; value: string },
): PlatformCapabilityPolicy[] | undefined {
  const current = policies?.find(policy => policy.code === code)
  if (edit.action === 'register') {
    if (current) return
    if (!policies) return edit.inheritedCodes.map(code => ({ code, enabled: true }))
    return [...policies, { code, enabled: true }]
  }
  if (!policies || !current) return
  if (edit.action === 'remove') return policies.filter(policy => policy.code !== code)
  const updated = edit.action === 'guidance'
    ? { ...current, guidance: Array.from(edit.value).slice(0, platformGuidanceLimit).join('') }
    : { ...current, enabled: edit.action === 'enable' }
  return policies.map(policy => policy.code === code ? updated : policy)
}
