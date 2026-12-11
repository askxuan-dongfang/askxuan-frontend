<script setup lang="ts">
import { ElMessage } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'

import AccountLogin from '../../../../packages/admin-ui/components/AccountLogin.vue'
import AppearanceSelector from '../../../../packages/admin-ui/components/AppearanceSelector.vue'
import BrandLogo from '../../../../packages/admin-ui/components/BrandLogo.vue'
import {onMounted} from 'vue'

import {useRouter,useRoute} from 'vue-router'
import {useAuthStore} from '@/stores/auth'

const router=useRouter();const route=useRoute();const auth=useAuthStore()
onMounted(()=>{if(route.query.denied==='1')ElMessage.warning(uiText('该账号没有本管理台权限，请使用对应角色账号登录'))})
async function login(account:string,password:string,proof:{captchaId:string;captchaCode:string}){await auth.login(account,password,proof)}
function complete(){if(auth.roles.includes('temple_applicant')){router.replace('/onboarding');return;}const next=typeof route.query.redirect==='string'?route.query.redirect:'';router.replace(next.startsWith('/')&&!next.startsWith('//')&&!next.includes(String.fromCharCode(92))&&!next.startsWith('/login')?next:'/dashboard')}
</script>
<template>
  <div class="login-page">
    <div class="login-bg"></div>
    <div class="login-card df-card">
      <div class="login-brand">
        <BrandLogo class="login-mark" identity="temple" :label='$t("问玄东方寺院管理台")' />
        <div>
          <h1 class="login-title">{{ $t("问玄东方") }}</h1>
          <div class="login-sub">{{ $t("寺院管理台") }}</div>
        </div>
      </div>
      <p class="login-desc">{{ $t("以虔诚之心，护寺院清誉 · 寺院数字化运营管理") }}</p>

      <AccountLogin register-kind="temple" :login="login" @success="complete" />


    </div>
    <div class="login-footer">{{ $t("© 问玄东方 · 寺院管理台 P02") }}</div>
    <footer class="login-preferences"><AppearanceSelector class="ax-appearance-login" /></footer>
  </div>
</template>
<style scoped>
.login-page {
  position: relative;
  min-height: 100dvh;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 24px;
  box-sizing: border-box;
  padding: max(40px, env(safe-area-inset-top, 0px)) max(24px, env(safe-area-inset-right, 0px)) calc(20px + env(safe-area-inset-bottom, 0px)) max(24px, env(safe-area-inset-left, 0px));
  overflow-x: hidden;
  background: var(--admin-bg);
}
.login-bg {
  position: absolute;
  inset: 0;
  background:
    radial-gradient(circle at 20% 20%, rgba(var(--admin-primary-rgb),0.35), transparent 45%),
    radial-gradient(circle at 80% 70%, rgba(var(--admin-accent-rgb),0.25), transparent 45%),
    linear-gradient(135deg, var(--admin-bg) 0%, var(--admin-surface) 100%);
}
.login-bg::after {
  content: '禅';
  position: absolute;
  right: -40px;
  bottom: -80px;
  font-family: var(--font-serif);
  font-size: 360px;
  color: rgba(var(--admin-accent-rgb),0.06);
  font-weight: var(--type-weight-semibold);
  line-height: 1;
}
.login-card {
  position: relative;
  z-index: 1;
  width: min(400px, 100%);
  box-sizing: border-box;
  margin: auto 0;
  padding: 36px 32px 28px;
  border: 1px solid var(--admin-border);
  border-block-start: 2px solid var(--admin-accent);
  border-radius: var(--radius-lg);
  box-shadow: var(--admin-shadow-md);
}
.login-brand {
  display: flex;
  align-items: center;
  gap: 12px;
  margin-bottom: 8px;
}
.login-mark {
  width: 44px;
  height: 44px;
  flex-shrink: 0;
}
.login-title {
  margin: 0;
  font-family: var(--font-serif);
  font-size: var(--type-size-page);
  font-weight: var(--type-weight-semibold);
  color: var(--admin-text);
}
.login-sub {
  font-size: var(--type-size-label);
  color: var(--admin-text-secondary);
  margin-top: 2px;
}
.login-desc {
  font-size: var(--type-size-label);
  color: var(--admin-text-secondary);
  margin: 14px 0 24px;
}
.login-btn {
  width: 100%;
  margin-top: 6px;
  height: 44px;
  font-size: var(--type-size-control);
  letter-spacing: 4px;
}
.login-tip {
  margin-top: 18px;
  padding: 10px 12px;
  background: var(--admin-surface-muted);
  border: 0;
  border-radius: 8px;
  font-size: var(--type-size-caption);
  color: var(--admin-text-secondary);
  display: flex;
  align-items: center;
  gap: 6px;
}
.login-tip b {
  color: var(--admin-primary);
}
.login-footer {
  position: relative;
  color: var(--admin-text-secondary);
  font-size: var(--type-size-caption);
  text-align: center;
  z-index: 1;
}
.login-preferences {
  position: relative;
  z-index: 1;
  width: min(400px, 100%);
}
@media (max-width: 767px) {
  .login-page { justify-content: center; gap: 20px; }
  .login-bg, .login-desc, .login-footer { display: none; }
  .login-card {
    margin: 0;
    padding: 0;
    background: transparent;
    border: 0;
    border-radius: 0;
    box-shadow: none;
    animation: none;
  }
  .login-brand { margin-bottom: 24px; }
  .login-mark { width: 40px; height: 40px; }
  .login-title { font: 650 26px/1.25 var(--font-sans); letter-spacing: 0; }
  .login-card :deep(.identity-primary) { color: var(--color-text-on-brand); }
}
</style>
