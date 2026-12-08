<script setup lang="ts">
import { computed, ref, watch, type Component } from 'vue'
import { translate } from '../../localization/language'

const props = defineProps<{
  groups: { id?: string; title: string; icon: string | Component; direct?: boolean;
    children: { path: string; title: string; pending?: boolean }[] }[]
  active: string
  mobile: boolean
  open: boolean
  collapsed: boolean
}>()
const emit = defineEmits<{ select: [path: string] }>()
const search = ref('')
const term = computed(() => props.mobile ? search.value.trim().toLowerCase() : '')
const matches = computed(() => props.groups.flatMap(group => group.children.filter(item =>
  !item.pending && [group.title, item.title].some(title => [title, translate(title, 'zh-Hant')]
    .some(text => text.toLowerCase().includes(term.value)))
)))
watch(() => props.open, open => { if (!open) search.value = '' })
</script>

<template>
  <div v-if="mobile" class="ax-admin-menu-search">
    <el-input v-model="search" clearable :placeholder='$t("关键词")' :aria-label='$t("关键词")' />
  </div>
  <el-menu :default-active="active" :collapse="collapsed && !mobile" :collapse-transition="false"
    background-color="transparent" :text-color="mobile ? 'var(--admin-text-secondary)' : '#C5B097'"
    :active-text-color="mobile ? 'var(--admin-text)' : '#F5E0D6'" router unique-opened class="ax-admin-menu"
    @select="(path: string) => emit('select', path)">
    <template v-if="term">
      <el-menu-item v-for="item in matches" :key="item.path" :index="item.path"
        :aria-current="active === item.path ? 'page' : undefined">{{ $t(item.title) }}</el-menu-item>
      <li v-if="!matches.length" role="presentation" class="ax-admin-menu-empty"><span role="status">{{ $t("当前筛选无结果") }}</span></li>
    </template>
    <template v-else>
      <template v-for="group in groups" :key="group.id || group.title">
        <el-menu-item v-if="group.direct" :index="group.children[0].path" :aria-current="active === group.children[0].path ? 'page' : undefined">
          <el-icon><component :is="group.icon" /></el-icon>
          <template #title>{{ $t(group.title) }}</template>
        </el-menu-item>
        <el-sub-menu v-else :index="group.id || group.title">
          <template #title><el-icon><component :is="group.icon" /></el-icon><span>{{ $t(group.title) }}</span></template>
          <el-menu-item v-for="item in group.children" :key="item.path" :index="item.pending ? `pending:${group.title}` : item.path"
            :disabled="item.pending" :aria-current="active === item.path ? 'page' : undefined">{{ $t(item.title) }}</el-menu-item>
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
