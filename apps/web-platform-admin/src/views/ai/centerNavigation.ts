import type { InjectionKey, Ref } from 'vue'
import { agentCenterSections } from '../../../../../packages/admin-ui/workspaces'

export { agentCenterSections }
export const agentSectionPath = (section: string) => agentCenterSections.find(step => step.section === section)?.path ?? '/ai/agent'

export const agentDraftDirtyKey: InjectionKey<Ref<boolean>> = Symbol('agentDraftDirty')
