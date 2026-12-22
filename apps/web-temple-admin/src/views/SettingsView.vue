<script setup lang="ts">
import PageHeader from '@/components/PageHeader.vue'
import { useAuthStore } from '@/stores/auth'
import { useRouter } from 'vue-router'
import { ElMessageBox } from '@/i18n'
import { t } from '../../../../packages/localization/language'
const auth = useAuthStore(), router = useRouter()
async function logout() {
  try {
    await ElMessageBox.confirm(t('确定退出当前寺院账号？'), t('退出登录'), { type: 'warning' })
    auth.logout()
    await router.replace('/login')
  } catch { /* cancelled */ }
}
</script>
<template>
  <div class="df-page">
    <PageHeader :title="$t('机构与账号')" :subtitle="$t('机构归属由平台审核与工作账号授权确定')" />
    <div class="account-settings-grid">
      <section class="df-card settings-card">
        <h2>{{ $t('当前账号') }}</h2>
        <dl>
          <div><dt>{{ $t('姓名') }}</dt><dd>{{ auth.userInfo?.nickname || '—' }}</dd></div>
          <div><dt>{{ $t('登录账号') }}</dt><dd>{{ auth.userInfo?.mobile || '—' }}</dd></div>
        </dl>
        <el-button type="danger" plain @click="logout">{{ $t('退出登录') }}</el-button>
      </section>
      <section class="df-card settings-card">
        <h2>{{ $t('当前机构') }}</h2>
        <dl>
          <div><dt>{{ $t('寺院名称') }}</dt><dd>{{ auth.templeName }}</dd></div>
          <div><dt>{{ $t('寺院编码') }}</dt><dd>{{ auth.templeId }}</dd></div>
        </dl>
        <p>{{ $t('如需变更机构归属，请由平台管理员在工作账号管理中处理。此处显示当前授权结果。') }}</p>
      </section>
    </div>
  </div>
</template>
<style scoped>
.account-settings-grid { display:grid; grid-template-columns:repeat(auto-fit,minmax(min(100%,340px),1fr)); gap:20px; max-width:1024px; }
.settings-card { min-width:0; padding:clamp(16px,3vw,24px); }
.settings-card h2 { font:var(--wx-name); margin:0; }
dl { margin:16px 0; }
dl div { display:flex; gap:12px; align-items:baseline; padding:14px 0; border-bottom:1px solid var(--wx-rule); }
dt { color:var(--wx-secondary); flex:none; }
dd { text-align:right; margin:0 0 0 auto; overflow-wrap:anywhere; }
p { font:var(--wx-note); color:var(--wx-secondary); }
</style>
