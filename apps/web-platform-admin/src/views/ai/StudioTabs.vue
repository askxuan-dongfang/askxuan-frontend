<script setup lang="ts">
import { useRoute } from 'vue-router'
const route = useRoute()
defineProps<{items:string[][];label:string}>()
</script>
<template>
  <nav v-if="items.length" class="studio-tabs" :aria-label="$t(label)">
    <RouterLink v-for="[path,title] in items" :key="path" :to="path" :aria-current="route.path===path || (route.path==='/ai' && path==='/ai/agent')?'page':undefined">{{ $t(title) }}</RouterLink>
  </nav>
</template>
<style scoped>
.studio-tabs {
  display: flex;
  gap: 0 20px;
  flex-wrap: wrap;
  margin-block-end: var(--admin-section-gap);
  border-bottom: 1px solid var(--wx-rule);
}
.studio-tabs a {
  display: flex;
  align-items: center;
  flex: none;
  min-height: var(--wx-hit);
  text-decoration: none;
  font: var(--wx-body);
  color: var(--wx-secondary);
  border-bottom: 2px solid transparent;
}
.studio-tabs a[aria-current=page] { color: var(--wx-jade); font-weight: 600; border-color: currentColor; }
.studio-tabs a:hover { color: var(--wx-jade); }
.studio-tabs a:focus-visible { outline: var(--wx-focus); outline-offset: -3px; }
@media (max-width: 640px) {
  .studio-tabs { gap: 0 14px; }
  .studio-tabs a { font: var(--wx-note); }
  .studio-tabs:has(a:nth-child(5)) { display: grid; grid-template-columns: repeat(2, minmax(0,1fr)); }
}
</style>
