<script setup lang="ts">
import WorkspaceMark from './WorkspaceMark.vue'
import type { Component } from 'vue'

defineProps<{
  title: string
  items: { path: string; label: string; icon: string | Component; group?: string; value?: string | number }[]
  compact?: boolean
}>()
</script>

<template>
  <section v-if="items.length" class="work-links" :aria-label="$t(title)">
    <h2>{{ $t(title) }}</h2>
    <div class="work-links__list" :class="{ 'is-compact': compact }">
      <RouterLink v-for="(item, index) in items" :key="item.path" :to="item.path" class="work-links__row">
        <span v-if="item.group" class="work-links__group">{{ item.group !== items[index-1]?.group ? $t(item.group) : '' }}</span>
        <WorkspaceMark v-else :section="typeof item.icon === 'string' ? item.icon : (item.icon.name || '')" />
        <span>{{ $t(item.label) }}</span>
        <strong v-if="item.value !== undefined" class="work-links__value">{{ item.value }}</strong>
      </RouterLink>
    </div>
  </section>
</template>

<style scoped>
.work-links { margin-block: 0 24px; }
.work-links h2 { margin: 0 0 8px; font: var(--type-nav); letter-spacing: 0; }
.work-links__list { border-bottom: 1px solid var(--admin-border); }
.work-links__row {
  position: relative;
  display: flex;
  align-items: center;
  gap: 12px;
  min-height: 50px;
  padding: 8px 24px 8px 3px;
  border-top: 1px solid var(--admin-border);
  color: var(--admin-text);
  font: var(--type-body);
  font-weight: 500;
  overflow-wrap: anywhere;
}
.work-links__group { flex: 0 0 3.2em; font: var(--type-meta); color: var(--admin-text-secondary); }
.work-links__row .el-icon { flex: none; color: var(--admin-text-secondary); }
.work-links__row::after {
  position: absolute;
  inset-inline-end: 5px;
  inset-block-start: calc(50% - 4px);
  width: 7px;
  height: 7px;
  border-top: 1px solid var(--admin-text-secondary);
  border-right: 1px solid var(--admin-text-secondary);
  transform: rotate(45deg);
  content: '';
}
.work-links__row:active { background: var(--admin-surface-muted); }
.work-links__value { font: var(--type-figure); margin-inline-start: auto; color: var(--admin-text-secondary); font-variant-numeric: tabular-nums; }
.work-links__list.is-compact { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0 16px; border: 0; }
.is-compact .work-links__row { font-size: 14px; padding-inline-end: 3px; }
.is-compact .work-links__row::after { display: none; }
</style>
