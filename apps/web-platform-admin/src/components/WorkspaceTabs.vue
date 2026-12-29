<script setup lang="ts">
import { computed, ref, watch, nextTick } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import type { DropdownInstance } from 'element-plus'
import { ArrowDown } from '@element-plus/icons-vue'
import type { Destination } from '@/router/platformMenu'

defineProps<{items: Destination[]; label: string; inline?: boolean}>()
const route = useRoute()
const router = useRouter()
const menu = ref<DropdownInstance>()
const open = ref(false)
const trigger = ref<HTMLButtonElement>()
watch(open, (visible, _, cleanup) => {
  if (!visible) return
  // A pointer-opened menu can leave focus on the header rather than the popper.
  function closeOnEscape(event: KeyboardEvent) {
    if (event.key !== 'Escape' || event.isComposing) return
    event.preventDefault()
    menu.value?.handleClose()
    trigger.value?.focus()
  }
  document.addEventListener('keydown', closeOnEscape)
  cleanup(() => document.removeEventListener('keydown', closeOnEscape))
})
const rail = ref<HTMLElement>()
watch(() => route.path, async () => {
  await nextTick()
  const nav = rail.value
  const selected = nav?.querySelector<HTMLElement>('[aria-current=page]')
  if (nav && selected && nav.scrollWidth > nav.clientWidth)
    nav.scrollLeft = selected.offsetLeft + (selected.offsetWidth - nav.clientWidth) / 2
}, { immediate:true, flush:'post' })
const path = computed(() => route.path.replace(/\/$/, '') === '/ai/agent' ? '/ai' : route.path.replace(/\/$/, ''))
</script>
<template>
  <nav v-if="inline" class="editor-sections" ref="rail" :aria-label="$t(label)">
    <RouterLink v-for="item in items" :key="item.path" :to="item.path"
      :aria-current="path === item.path ? 'page' : undefined">{{ $t(item.title) }}</RouterLink>
  </nav>
  <el-dropdown v-else ref="menu" trigger="click" placement="bottom-start"
    @visible-change="open=$event" @command="router.push($event)">
    <button ref="trigger" class="workspace-switcher" type="button" :aria-label="$t(label)" :title="$t(label)" :aria-expanded="open">
      <span>{{ $t(label) }}</span><el-icon><ArrowDown /></el-icon>
    </button>
    <template #dropdown>
      <el-dropdown-menu class="workspace-tabs" :aria-label="$t(label)">
        <el-dropdown-item v-for="item in items" :key="item.path" :command="item.path" :class="{ 'is-current': path === item.path }">
          <RouterLink :to="item.path" :aria-current="path === item.path ? 'page' : undefined"
            tabindex="-1" @click.stop="menu?.handleClose()">{{ $t(item.title) }}</RouterLink>
        </el-dropdown-item>
      </el-dropdown-menu>
    </template>
  </el-dropdown>
</template>
<style scoped>
.editor-sections {
  display:flex; gap:6px; position:relative; align-items:center;
  padding:10px var(--admin-page-padding) 0; max-width:100%; min-width:0;
  overflow:auto; overscroll-behavior-inline:contain; scrollbar-width:thin;
}
.editor-sections a {
  flex:none; display:inline-flex; align-items:center; min-height:44px;
  font:var(--wx-body); color:var(--wx-secondary); border-radius:9px;
  text-decoration:none; padding:6px 12px;
}
.editor-sections a[aria-current=page] {color:var(--wx-jade);background:var(--wx-active-bg);font-weight:600}
.editor-sections a:focus-visible { outline:var(--wx-focus);outline-offset:-3px }
@media (max-width:767px) {
  .editor-sections {padding-block-start:4px;gap:2px}
  .editor-sections a {padding-inline:9px}
}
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
.workspace-switcher span { display:none; }
@media (min-width: 1200px) {
  .workspace-switcher {
    margin-inline-start:4px; padding:4px 10px; gap:6px; border-radius:var(--wx-corner);
    min-width:max-content; color:var(--wx-secondary); font:var(--wx-label);
  }
  .workspace-switcher span { display:inline; }
  .workspace-switcher:is(:hover,:focus-visible,[aria-expanded=true]) {
    background:var(--wx-active-bg);color:var(--wx-jade);
  }
  .editor-sections { flex-wrap:wrap; }
}
.workspace-switcher[aria-expanded=true] .el-icon { transform:rotate(180deg) }
.workspace-tabs {max-height:min(70dvh,440px);overflow:auto}
.workspace-tabs :deep(.el-dropdown-menu__item) {padding:0}
.workspace-tabs a {display:flex;align-items:center;min-height:44px;padding:8px 16px;width:100%;color:inherit;text-decoration:none}
.workspace-tabs a[aria-current=page] {font-weight:600;background:var(--wx-active-bg);color:var(--wx-jade)}
</style>
