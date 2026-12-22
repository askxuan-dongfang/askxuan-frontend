<script setup lang="ts">
import { inject } from 'vue'
const inBar = inject('adminPageBar', false)
defineProps<{ title: string; subtitle?: string }>()
</script>

<template>
  <Teleport v-if="inBar" defer to="#admin-page-heading">
    <h1 :title="$t(title)">{{ $t(title) }}</h1>
  </Teleport>
  <header v-if="!inBar || subtitle || $slots.actions || $slots.extra || $slots.default"
    class="aui-page-header" :class="{ 'aui-page-header--tools': inBar }">
    <div v-if="!inBar || subtitle" class="aui-page-header__main">
      <h1 v-if="!inBar" class="aui-page-header__title">{{ $t(title) }}</h1>
      <p v-if="subtitle" class="aui-page-header__subtitle">{{ $t(subtitle) }}</p>
    </div>
    <div
      v-if="$slots.actions || $slots.extra || $slots.default"
      class="aui-page-header__actions"
    >
      <slot name="actions" />
      <slot name="extra" />
      <slot />
    </div>
  </header>
</template>

<style scoped>
.aui-page-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: var(--admin-section-gap);
  padding-bottom: 16px;
  border-bottom: 1px solid var(--color-border-divider, var(--admin-border, var(--border, #e8e0d8)));
}
.aui-page-header__main {
  min-width: 0;
}
.aui-page-header__title {
  overflow-wrap: anywhere;
  margin: 0;
  color: var(--color-text-primary, var(--text-dark, #2a1e1a));
  font: var(--wx-page, var(--type-admin));
  letter-spacing: 0;
}
.aui-page-header__subtitle {
  margin: 6px 0 0;
  color: var(--color-text-secondary, var(--admin-text-secondary, var(--text-medium, #66736c)));
  font-size: var(--type-size-label);
  line-height: 1.6;
}
.aui-page-header__actions {
  display: flex;
  align-items: center;
  justify-content: flex-end;
  gap: var(--admin-action-gap);
  flex-wrap: wrap;
  flex-shrink: 1;
  max-width: 100%;
}
@media (max-width: 767px) {
  .aui-page-header {
    align-items: stretch;
    flex-direction: column;
    padding-bottom: 14px;
  }
  .aui-page-header__actions {
    justify-content: stretch;
  }
  .aui-page-header__actions :deep(.el-button) {
    min-height: 40px;
    flex: 1 1 auto;
    margin-left: 0;
  }
}
</style>
