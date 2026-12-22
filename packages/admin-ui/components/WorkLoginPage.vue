<script setup lang="ts">
import AccountLogin, { type LoginAction } from './AccountLogin.vue'
import AppearanceSelector from './AppearanceSelector.vue'
import BrandLogo from './BrandLogo.vue'

defineProps<{ temple?: boolean; login: LoginAction }>()
defineEmits<{ success: [] }>()
</script>

<template>
  <main class="work-entrance">
    <div class="work-layout">
      <header class="work-brand">
        <svg viewBox="0 0 420 190" aria-hidden="true" focusable="false">
          <circle cx="292" cy="69" r="37" fill="#eab66b" opacity=".88"/>
          <circle cx="292" cy="69" r="43" stroke="var(--wx-gold)" fill="none" opacity=".6"/>
          <path d="M136 62h58q8-12 20-7 23-29 46-4h46m-57 5h35m54 20h46" fill="none" stroke="var(--wx-gold)" opacity=".58"/>
          <g fill="var(--wx-jade)">
            <path d="M0 164 74 129 122 142 156 119 174 110 212 68 225 82 237 79 292 118 326 105 354 90 370 109 420 125V190H0Z" opacity=".24"/>
            <path d="M0 122 80 101 108 110 155 136 205 143 243 123 274 107 300 111 328 119 364 83 380 92 420 62V190H0Z" opacity=".42"/>
            <path d="M0 95Q176 206 420 99V190H0Z" opacity=".74"/>
          </g>
          <g fill="none" stroke="var(--wx-gold)" opacity=".7">
            <path v-for="j in 6" :key="j" d="M0 135Q184 219 420 108" :transform="'translate(0 '+ j*3 +')'"/>
          </g>
          <g fill="none" stroke="var(--wx-gold)" stroke-width="1.7" stroke-linecap="round">
            <path d="M198 41q11-1 18 7 4-10 14-13M169 54q7-2 13 4 4-7 11-9"/>
          </g>
        </svg>
        <div class="work-title">
          <BrandLogo :identity="temple ? 'temple' : 'platform'" :label="$t(temple ? '问玄东方寺院管理台' : '问玄东方统一运营管理台')" />
          <div><slot /></div>
        </div>
      </header>
      <section class="work-console">
        <AccountLogin :login="login" :register-kind="temple ? 'temple' : undefined" @success="$emit('success')" />
        <AppearanceSelector class="ax-appearance-login" />
      </section>
    </div>
  </main>
</template>

<style scoped>
.work-entrance {
  min-height:100dvh; box-sizing:border-box; background:var(--wx-paper); color:var(--wx-ink);
  display:grid; justify-items:center; align-items:safe center;
  padding:max(28px,env(safe-area-inset-top)) var(--wx-gutter) calc(28px + env(safe-area-inset-bottom));
}
.work-layout { display:grid; width:min(100%,960px); grid-template-columns:minmax(0,1fr) minmax(0,440px); align-items:center; gap:clamp(36px,7vw,100px); }
.work-brand { min-width:0; }
.work-brand svg { display:block; width:100%; margin-bottom:20px; mask-image:linear-gradient(90deg,transparent,#000 35%,#000 88%,transparent),linear-gradient(to top,transparent,#000 30%); mask-composite:intersect; }
.work-title { display:flex; align-items:center; gap:14px; }
.work-title :deep(.ax-brand-logo),.work-title :deep(.ax-brand-logo img) { width:48px; height:48px; }
.work-title :slotted(h1) { font:var(--wx-page); margin:0; }
.work-title :slotted(p) { font:var(--wx-note); color:var(--wx-secondary); margin:4px 0 0; }
.work-console { min-width:0; background:var(--wx-surface); border-radius:16px; padding:32px; }
.work-console :deep(.ax-preferences) { margin-top:22px; padding-top:16px; border-top:1px solid var(--wx-rule); display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:14px; }
.work-console :deep(.ax-appearance) {
  width:100%; min-width:0; display:grid; grid-template-columns:minmax(0,1fr); gap:6px;
  padding:0; border:0; background:none; font:var(--wx-note); color:var(--wx-secondary);
}
.work-console :deep(.ax-appearance svg),.work-console :deep(.ax-appearance [aria-hidden=true]) { display:none; }
.work-console :deep(.ax-appearance select) {
  grid-area:2 / 1; box-sizing:border-box; -webkit-appearance:none; appearance:none;
  width:100%; max-width:none; min-width:0; min-height:44px; padding-inline:13px 38px;
  font:var(--wx-body); border:1px solid var(--wx-rule); background:var(--wx-surface); border-radius:var(--wx-corner);
}
.work-console :deep(.ax-appearance)::after {
  content:""; grid-area:2 / 1; place-self:center end; margin-inline-end:11px;
  width:18px; height:18px; pointer-events:none; color:var(--wx-secondary); background:currentColor;
  mask:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'%3E%3Cpath d='M5.5 9 12 15.5 18.5 9' fill='none' stroke='black' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E") center / contain no-repeat;
}
.work-console :deep(.ax-appearance:focus-within select) { border-color:var(--wx-jade); }
.work-console :deep(.ax-appearance:has(select:open))::after { color:var(--wx-jade); transform:rotate(180deg); }
@media (hover:hover) {
  .work-console :deep(.ax-appearance:hover select) { border-color:var(--wx-jade); }
}
@media (prefers-reduced-motion:no-preference) {
  .work-console :deep(.ax-appearance)::after { transition:transform var(--wx-fast) var(--wx-curve); }
}
@media (forced-colors:active) {
  .work-console :deep(.ax-appearance select) { appearance:auto; padding-inline-end:4px; }
  .work-console :deep(.ax-appearance)::after { display:none; }
}
@media(max-width:799px) {
 .work-entrance { align-items:start; }
 .work-layout { width:min(100%,440px); grid-template-columns:minmax(0,1fr); gap:22px; }
 .work-brand { display:grid; align-items:center; min-height:80px; }
 .work-brand > * { grid-area:1/1; }
 .work-brand svg { width:min(57%,240px); justify-self:end; margin:0; mask-image:radial-gradient(ellipse 52% 62% at 65% 50%,#000,transparent 70%); }
 .work-title { gap:10px; position:relative; max-width:70%; }
 .work-console { padding:0; background:none; }
}
@media(prefers-reduced-motion:no-preference) {
 .work-brand { animation:work-brand-in var(--wx-step) var(--wx-curve); }
 @keyframes work-brand-in { from { opacity:0; transform:translateY(6px); } }
}
</style>
