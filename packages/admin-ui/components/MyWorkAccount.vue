<script setup lang="ts">
import { ref } from 'vue'
import AccountLogin from './AccountLogin.vue'

defineProps<{ workspace: string; nickname?: string; account?: string; avatar?: string; organization?: string }>()
defineEmits<{ recovered: [] }>()
const opened = defineModel<boolean>({ required: true })
const reset = ref(false)
const busy = ref(false)
</script>
<template>
  <el-dialog v-model="opened" :title="$t(reset ? '重置密码' : '我的账号')" width="min(440px, calc(100vw - 32px))"
    destroy-on-close append-to-body :close-on-click-modal="false" :close-on-press-escape="!busy" :show-close="!busy" @closed="reset=false">
    <AccountLogin v-if="reset" recovery-only @pending="busy=$event" @cancel="reset=false" @recovered="$emit('recovered')" />
    <div v-else class="work-account">
      <header>
        <el-avatar :src="avatar" :size="52">{{ (nickname || workspace).slice(0, 1) }}</el-avatar>
        <div><strong>{{ nickname || $t(workspace) }}</strong><p>{{ $t(workspace) }}</p></div>
      </header>
      <dl>
        <div><dt>{{ $t('登录账号') }}</dt><dd>{{ account || '—' }}</dd></div>
        <div v-if="organization"><dt>{{ $t('当前机构') }}</dt><dd>{{ organization }}</dd></div>
      </dl>
      <button type="button" @click="reset=true">{{ $t('通过邮箱重置密码') }}</button>
      <p>{{ $t('仅支持已验证邮箱。未绑定邮箱或需要修改工作资料，请联系管理员。') }}</p>
    </div>
  </el-dialog>
</template>
<style scoped>
.work-account { color:var(--wx-ink); font:var(--wx-body); overflow-wrap:anywhere; }
header { display:flex; align-items:center; gap:14px; padding:8px 0 18px; }
strong { font:var(--wx-heading); }
p { color:var(--wx-secondary); font:var(--wx-note); margin:4px 0; }
dl { margin:0 0 24px; }
dl div { display:flex; gap:16px; padding:14px 0; border-top:1px solid var(--wx-rule); }
dt { color:var(--wx-secondary); flex:none; }
dd { margin:0 0 0 auto; text-align:end; }
button { background:var(--wx-active-bg); color:var(--wx-jade); min-height:48px; border:0; border-radius:var(--wx-corner); width:100%; font:var(--wx-control); cursor:pointer; margin-bottom:8px; }
button:focus-visible { outline:var(--wx-focus); outline-offset:2px; }
</style>
