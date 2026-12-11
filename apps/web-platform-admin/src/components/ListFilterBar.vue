<script setup lang="ts">
import { ref, useId } from 'vue'

defineProps<{ filtered: boolean }>()
const emit = defineEmits<{ search: []; reset: [] }>()
const filtersId = useId()
const expanded = ref(false)
</script>

<template>
  <form class="dfx-card filter-bar list-filters" :class="{ 'is-expanded': expanded }"
    @submit.prevent="expanded = false; emit('search')">
    <slot name="search" />
    <el-button class="list-filters__toggle" :type="filtered ? 'primary' : undefined" :plain="filtered"
      :aria-expanded="expanded" :aria-controls="filtersId" @click="expanded = !expanded">
      {{ $t(expanded ? '收起筛选' : '展开筛选') }}
    </el-button>
    <div :id="filtersId" class="list-filters__fields"><slot /></div>
    <el-button class="list-filters__submit" native-type="submit">{{ $t("查询") }}</el-button>
    <el-button class="list-filters__reset" text @click="expanded = false; emit('reset')">{{ $t("重置筛选") }}</el-button>
  </form>
</template>

<style scoped>
.list-filters { box-shadow: none; }
.list-filters__toggle { display: none; }
.list-filters__fields { display: contents; }

@media (min-width: 768px) {
  .list-filters { background: color-mix(in srgb, var(--admin-surface-muted) 28%, var(--admin-surface)); }
}

@media (max-width: 767px) {
  html .ax-admin-main .list-filters {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto auto;
    padding: 0;
    background: transparent;
    border: 0;
  }
  .list-filters__toggle { display: inline-flex; grid-column: 3; grid-row: 1; }
  .list-filters__submit { grid-column: 2; grid-row: 1; }
  .list-filters .el-button { margin-inline-start: 0; padding-inline: 10px; }
  .list-filters__fields, .list-filters__reset { display: none; }
  .list-filters.is-expanded > :deep(.el-input:first-child) { grid-column: 1 / 3; }
  .is-expanded .list-filters__fields {
    display: grid;
    grid-column: 1 / -1;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 8px;
  }
  .list-filters__fields :deep(:is(.el-input, .el-select)) { width: 100% !important; }
  .list-filters__fields :deep(.platform-filter-wide) { grid-column: 1 / -1; }
  .is-expanded .list-filters__submit { grid-area: auto / 1; justify-self: start; }
  .is-expanded .list-filters__reset { display: inline-flex; grid-column: 2 / 4; justify-self: end; min-height: 44px; }
}
</style>
