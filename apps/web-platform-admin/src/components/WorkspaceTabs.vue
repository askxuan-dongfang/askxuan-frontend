<script setup lang="ts">
import { nextTick, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import type { Destination } from '@/router/platformMenu'

defineProps<{items: Destination[]; label: string}>()
const route = useRoute()
const rail = ref<HTMLElement>()

function isActive(path: string) {
  const current = route.path.replace(/\/$/, '')
  return current === path || (current === '/ai/agent' && path === '/ai')
}

watch(() => route.path, async () => {
  await nextTick()
  const nav = rail.value
  const selected = nav?.querySelector<HTMLElement>('[aria-current=page]')
  if (!nav || !selected || nav.scrollWidth <= nav.clientWidth) return
  nav.scrollLeft = selected.offsetLeft + (selected.offsetWidth - nav.clientWidth) / 2
}, {immediate: true, flush: 'post'})
</script>
<template>
  <nav ref="rail" class="workspace-tabs" :aria-label="$t(label)">
    <RouterLink v-for="{path, title} in items" :key="path" :to="path"
      :aria-current="isActive(path) ? 'page' : undefined">{{ $t(title) }}</RouterLink>
  </nav>
</template>
<style scoped>
.workspace-tabs {
  min-width: 0;
  display: flex;
  position: relative;
  gap: 24px;
  padding: var(--admin-page-padding);
  padding-block: 0;
  overflow-x: auto;
  scrollbar-width: thin;
  overscroll-behavior-inline: contain;
  border-bottom: 1px solid var(--wx-rule);
}
.workspace-tabs a {
  display: flex;
  align-items: center;
  flex: none;
  white-space: nowrap;
  padding-block: 8px;
  transition: color 140ms ease, border-color 140ms ease;
  min-height: var(--wx-hit);
  text-decoration: none;
  font: var(--wx-body);
  color: var(--wx-secondary);
  border-bottom: 2px solid transparent;
}
.workspace-tabs a[aria-current=page] { color: var(--wx-jade); font-weight: 600; border-color: currentColor; }
.workspace-tabs a:hover { color: var(--wx-jade); }
.workspace-tabs a:focus-visible { outline: var(--wx-focus); outline-offset: -3px; }
@media (max-width: 640px) {
  .workspace-tabs { gap: 0 14px; }
  .workspace-tabs a { font: var(--wx-note); }
}
@media (prefers-reduced-motion: reduce) {
  .workspace-tabs a { transition: none; }
}
</style>
