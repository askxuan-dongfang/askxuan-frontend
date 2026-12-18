<script setup lang="ts">
import { computed, ref, watch, type Component } from 'vue'
import WorkspaceMark from './WorkspaceMark.vue'
import { translate } from '../../localization/language'

interface MenuItem { path: string; title: string; pending?: boolean; menuSection?: string }

const props = defineProps<{
  groups: { id?: string; title: string; icon: string | Component; direct?: boolean;
    children: MenuItem[] }[]
  active: string
  mobile: boolean
  open: boolean
  collapsed: boolean
}>()
const emit = defineEmits<{ select: [path: string] }>()
const search = ref('')
const term = computed(() => props.mobile ? search.value.trim().toLowerCase() : '')
const matches = computed(() => props.groups.flatMap(group => group.children.filter(item =>
  !item.pending && [group.title, item.title, item.menuSection ?? ''].some(title => [title, translate(title, 'zh-Hant')]
    .some(text => text.toLowerCase().includes(term.value)))
)))
const navigation = computed(() => props.groups.map(group => {
  const entries: (MenuItem | { title: string; children: MenuItem[] })[] = []
  const sections = new Map<string, MenuItem[]>()
  for (const item of group.children) {
    if (!item.menuSection) {
      entries.push(item)
      continue
    }
    let children = sections.get(item.menuSection)
    if (!children) {
      children = []
      sections.set(item.menuSection, children)
      entries.push({ title: item.menuSection, children })
    }
    children.push(item)
  }
  const section = group.id || (typeof group.icon === 'string' ? group.icon : '')
  return { ...group, entries, section }
}))
watch(() => props.open, open => { if (!open) search.value = '' })
</script>

<template>
  <div v-if="mobile" class="ax-admin-menu-search">
    <el-input v-model="search" clearable :placeholder='$t("关键词")' :aria-label='$t("关键词")' />
  </div>
  <el-menu :default-active="active" :collapse="collapsed && !mobile" :collapse-transition="false"
    background-color="transparent" text-color="var(--admin-sidebar-text)"
    active-text-color="var(--admin-sidebar-title)" router unique-opened class="ax-admin-menu"
    @select="(path: string) => emit('select', path)">
    <template v-if="term">
      <el-menu-item v-for="item in matches" :key="item.path" :index="item.path"
        :aria-current="active === item.path ? 'page' : undefined">{{ $t(item.title) }}</el-menu-item>
      <li v-if="!matches.length" role="presentation" class="ax-admin-menu-empty"><span role="status">{{ $t("当前筛选无结果") }}</span></li>
    </template>
    <template v-else>
      <template v-for="group in navigation" :key="group.id || group.title">
        <el-menu-item v-if="group.direct" :index="group.children[0].path" :aria-current="active === group.children[0].path ? 'page' : undefined">
          <WorkspaceMark :section="group.section" />
          <template #title>{{ $t(group.title) }}</template>
        </el-menu-item>
        <el-sub-menu v-else :index="group.id || group.title" :class="{ 'is-current-group': group.children.some(item => item.path === active) }">
          <template #title><WorkspaceMark :section="group.section" /><span>{{ $t(group.title) }}</span></template>
          <template v-for="entry in group.entries" :key="'children' in entry ? entry.title : entry.path">
            <el-sub-menu v-if="'children' in entry" :index="`${group.id || group.title}/${entry.title}`">
              <template #title>{{ $t(entry.title) }}</template>
              <el-menu-item v-for="item in entry.children" :key="item.path" :index="item.path"
                :disabled="item.pending" :aria-current="active === item.path ? 'page' : undefined">{{ $t(item.title) }}</el-menu-item>
            </el-sub-menu>
            <el-menu-item v-else :index="entry.pending ? `pending:${group.title}` : entry.path"
              :disabled="entry.pending" :aria-current="active === entry.path ? 'page' : undefined">{{ $t(entry.title) }}</el-menu-item>
          </template>
        </el-sub-menu>
      </template>
    </template>
  </el-menu>
</template>

<style scoped>
.ax-admin-menu .el-menu-item.is-disabled {
  height: auto;
  min-height: 44px;
  line-height: 1.5;
  white-space: normal;
  padding-block: 12px;
  opacity: .7;
}
</style>
