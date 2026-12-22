<script setup lang="ts">
import AppearanceSelector from './AppearanceSelector.vue'
import BrandLogo from './BrandLogo.vue'

defineProps<{ identity: 'temple' | 'platform' }>()
</script>

<template>
  <main class="login" :class="{ 'login-page': identity === 'temple' }">
    <div class="login__bg" aria-hidden="true"></div>
    <section class="login__panel" aria-labelledby="admin-login-title">
      <header class="login__brand">
        <BrandLogo class="login__seal" :class="{ 'login-mark': identity === 'temple' }" :identity="identity"
          :label="$t(identity === 'temple' ? '问玄东方寺院管理台' : '问玄东方统一运营管理台')" />
        <div>
          <h1 id="admin-login-title" class="login__title">{{ $t('问玄东方') }}</h1>
          <p>{{ $t(identity === 'temple' ? '寺院管理台' : '统一运营管理台 · 平台与商城') }}</p>
        </div>
      </header>
      <slot />
    </section>
    <footer><AppearanceSelector class="ax-appearance-login" /></footer>
  </main>
</template>

<style scoped>
.login {
  isolation: isolate;
  position: relative;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 24px;
  min-height: 100dvh;
  padding: max(32px, env(safe-area-inset-top)) 20px max(20px, env(safe-area-inset-bottom));
  background: var(--wx-paper);
  color: var(--wx-ink);
}
.login__bg { position: absolute; inset: 0; z-index: -1; background: var(--wx-page-tint); }
.login__panel, footer { width: min(420px,100%); min-width: 0; }
.login__panel {
  margin-block: auto;
  padding: 32px 36px;
  background: var(--wx-surface);
  border: 1px solid var(--wx-rule);
  border-radius: 12px;
  box-shadow: var(--admin-shadow-md);
}
.login__brand { display: flex; align-items: center; gap: 14px; margin-bottom: 24px; }
.login__seal { width: 48px; height: 48px; }
.login__title { margin: 0; font: var(--wx-brand); letter-spacing: .04em; }
.login__brand p { margin: 2px 0 0; color: var(--wx-secondary); font: var(--wx-note); }
@media (max-width: 767px) {
  .login { gap: 18px; }
  .login__bg { display: none; }
  .login__panel { padding: 0; border: 0; background: none; box-shadow: none; }
  .login__seal { width: 42px; height: 42px; }
}
@media (prefers-reduced-motion: no-preference) {
  .login__panel { animation: admin-arrive var(--motion-duration-standard) var(--motion-ease); }
}
</style>
