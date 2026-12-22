import { shallowRef, type App } from 'vue'
import { ElMessage as message, ElMessageBox as messageBox } from 'element-plus'
import { localizedMessage, localizedMessageBox } from '../../../packages/admin-ui/localized-feedback'
import { initLanguage, subscribeLanguage, t, getLanguage } from '../../../packages/localization/language'
import messages from '../../../packages/localization/zh-Hant.json'
import menuLabels from './platform-menu.zh-Hant.json'

// These terms belong to the platform console only. Register before the
// first navigation so the page titles, search aliases and menu use one catalog.
Object.assign(messages, menuLabels)
export const appLanguage = shallowRef(getLanguage())
export const ElMessage = localizedMessage(message)
export const ElMessageBox = localizedMessageBox(messageBox)
export function installLanguage(app: App) {
  initLanguage()
  subscribeLanguage(() => { appLanguage.value = getLanguage() })
  app.config.globalProperties.$t = <T>(value: T): T => { appLanguage.value; return t(value) }
}
declare module 'vue' { interface ComponentCustomProperties { $t: typeof t } }
