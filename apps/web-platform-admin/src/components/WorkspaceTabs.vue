<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRoute } from 'vue-router'
import { ArrowDown } from '@element-plus/icons-vue'
import type { Destination } from '@/router/platformMenu'

const props = defineProps<{items: Destination[]; label: string}>()
const route = useRoute()
const open = ref(false)
const path = computed(() => route.path.replace(/\/$/, '') === '/ai/agent' ? '/ai' : route.path.replace(/\/$/, ''))
</script>
<template>
  <el-dropdown trigger="click" placement="bottom-start" @visible-change="open=$event">
    <button class="workspace-switcher" type="button" :aria-label="$t(label)" :title="$t(label)" :aria-expanded="open">
      <el-icon><ArrowDown /></el-icon>
    </button>
    <template #dropdown>
      <el-dropdown-menu class="workspace-tabs" :aria-label="$t(label)">
        <el-dropdown-item v-for="item in props.items" :key="item.path" :class="{ 'is-current': path === item.path }">
          <RouterLink :to="item.path" :aria-current="path === item.path ? 'page' : undefined">{{ $t(item.title) }}</RouterLink>
        </el-dropdown-item>
      </el-dropdown-menu>
    </template>
  </el-dropdown>
</template>
<style scoped>
.workspace-switcher {
  appearance:none;
  display:inline-flex;
  align-items:center;
  justify-content:center;
  min-height:44px;
  min-width:36px;
  margin-inline-start:-6px;
  border:0;
  background:none;
  color:var(--wx-jade);
  cursor:pointer;
}
.workspace-switcher[aria-expanded=true] .el-icon { transform:rotate(180deg) }
.workspace-tabs {max-height:min(70dvh,440px);overflow:auto}
.workspace-tabs :deep(.el-dropdown-menu__item) {padding:0}
.workspace-tabs a {display:flex;align-items:center;min-height:44px;padding:8px 16px;width:100%;color:inherit;text-decoration:none}
.workspace-tabs a[aria-current=page] {font-weight:600;background:var(--wx-active-bg);color:var(--wx-jade)}
</style>
