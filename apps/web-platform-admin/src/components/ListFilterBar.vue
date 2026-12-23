<script setup lang="ts">
import { ref, useId } from 'vue'

defineProps<{ filtered: boolean; loading?: boolean }>()
const emit = defineEmits<{ search: []; reset: [] }>()
const filtersId = useId()
const expanded = ref(false)
const toggle = ref<{ $el: HTMLButtonElement }>()
function dismiss(event: KeyboardEvent) {
  if (!expanded.value || event.defaultPrevented || event.isComposing) return
  expanded.value = false
  toggle.value?.$el.focus()
}
</script>

<template>
  <form class="dfx-card filter-bar list-filters" :class="{ 'is-expanded': expanded }"
    @keydown.esc="dismiss" @submit.prevent="expanded = false; emit('search')">
    <slot name="search" />
    <el-button ref="toggle" class="list-filters__toggle" :type="filtered ? 'primary' : undefined" :plain="filtered"
      :aria-expanded="expanded" :aria-controls="filtersId" @click="expanded = !expanded">
      <svg aria-hidden="true" viewBox="0 0 20 20" width="17" height="17" fill="none" stroke="currentColor" stroke-width="1.6">
        <path d="M1 6h4m4 0h10M1 14h10m4 0h4"/><circle cx="7" cy="6" r="2"/><circle cx="13" cy="14" r="2"/>
      </svg>
      <span>{{ $t(expanded ? '收起筛选' : '展开筛选') }}</span>
    </el-button>
    <div :id="filtersId" class="list-filters__fields"><slot /></div>
    <div class="list-filters__actions">
      <el-button class="list-filters__submit" :loading="loading" type="primary" native-type="submit">{{ $t("查询") }}</el-button>
      <el-button class="list-filters__reset" text @click="expanded = false; emit('reset')">{{ $t("重置筛选") }}</el-button>
    </div>
  </form>
</template>

<style scoped>
.list-filters { box-shadow: none; }
.list-filters__toggle { display: none; }
.list-filters__fields { display: contents; }

@media (min-width: 768px) {
  .list-filters__actions { display: flex; align-items: center; gap: 8px; }
  .list-filters__reset { margin-inline-start: 0; }
  .list-filters__fields :deep(.platform-filter-wide) { min-width: 220px; }
}

@media (max-width: 767px) {
  html .ax-admin-main .list-filters {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto auto;
    padding: 0;
    gap: 8px;
    background: transparent;
    border: 0;
  }
  .list-filters__actions { display: contents; }
  .list-filters__toggle { display: inline-flex; grid-column: 3; grid-row: 1; }
  .list-filters__toggle svg { margin-inline-end: 5px; }
  .list-filters__toggle[aria-expanded=true] { color: var(--wx-jade); box-shadow: inset 0 0 0 1px currentColor; }
  .list-filters :deep(.el-input__inner) { min-width: 0; }
  .list-filters__submit { grid-column: 2; grid-row: 1; }
  .list-filters .el-button { margin-inline-start: 0; padding-inline: 10px; }
  .list-filters__fields, .list-filters__reset { display: none; }
  .list-filters.is-expanded > :deep(.el-input:first-child) { grid-column: 1 / 3; }
  .is-expanded .list-filters__fields {
    display: grid;
    grid-column: 1 / -1;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 8px;
    padding-block: 6px;
  }
  .list-filters__fields :deep(:is(.el-input, .el-select)) { width: 100% !important; }
  .list-filters__fields :deep(.platform-filter-wide) { grid-column: 1 / -1; }
  .is-expanded .list-filters__submit { grid-area: auto / 1; justify-self: start; }
  .is-expanded .list-filters__reset { display: inline-flex; grid-column: 2 / 4; justify-self: end; min-height: 44px; }
}
@media (max-width: 380px) {
  .list-filters__toggle { min-width: 44px; }
  .list-filters__toggle svg { margin: 0; }
  .list-filters__toggle span { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
  .is-expanded .list-filters__fields { grid-template-columns: minmax(0, 1fr); }
}
</style>
