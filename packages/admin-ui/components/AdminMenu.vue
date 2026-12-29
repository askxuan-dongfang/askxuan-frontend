<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import MenuEntries from './MenuEntries.vue'
import WorkspaceMark from './WorkspaceMark.vue'
import { translate } from '../../localization/language'

type Entry = { path: string; title: string; pending?: boolean; menuSection?: string; aliases?: string[]; pages?: Entry[]; shortcuts?: Entry[] }
type Group = { id?: string; icon: string; title: string; direct?: boolean; children: Entry[] }
const props = defineProps<{
  groups: Group[]
  active: string
  mobile: boolean
  open: boolean
  collapsed: boolean
}>()
const emit = defineEmits<{ select: [path: string] }>()
const root = ref<HTMLElement>()
const search = ref('')
const term = computed(() => search.value.trim().toLowerCase())
const word = computed(() => term.value.replace(/\s/g, ''))
const compact = computed(() => props.collapsed && !props.mobile)
const current = computed(() => props.groups.find(g => g.children.some(item => item.path === props.active)))
const expanded = ref('')
const flyout = ref(false)
const selected = computed(() => props.groups.find(g => g.title === expanded.value))
const split = computed(() => compact.value || (props.mobile && props.groups.some(g => !direct(g))))
// Small permission sets are quicker to scan without an extra disclosure.
const flat = computed(() => !split.value && props.groups.reduce((n, g) => n + g.children.length, 0) <= 12)
const panelGroups = computed(() => selected.value && !direct(selected.value)
  ? [selected.value] : props.groups.filter(group => !direct(group)))
function contains(text: string) {
  return [text, translate(text, 'zh-Hant')].some(label => label.toLowerCase().replace(/\s/g, '').includes(word.value))
}
const matches = computed(() => props.groups.flatMap(group => group.children.flatMap(item => {
  if (item.pending) return []
  if (!item.aliases && !item.pages) {
    // Unchanged literal search for the other role menus.
    const labels = [group.title, item.title, item.menuSection || '']
    return labels.some(label => [label, translate(label, 'zh-Hant')].some(t => t.toLowerCase().includes(term.value)))
      ? [{ path: item.path, title: item.title, group: group.title }] : []
  }
  const hit = (entry: Entry) => [entry.title, ...(entry.aliases ?? [])].some(contains)
  const groupMatch = [group.title, translate(group.title, 'zh-Hant')].some(t => t.toLowerCase() === term.value)
  if (groupMatch || hit(item)) {
    return [{ path: item.path, title: item.title, group: group.title }]
  }
  return (item.pages ?? item.shortcuts ?? []).filter(hit).map(page => ({ path: page.path, title: page.title, group: item.title }))
})))
function direct(group: Group) {
  return group.children.length === 1 && !group.children[0].pending
}
function label(group: Group) {
  return split.value && group.direct ? group.title : group.children[0].title
}
function reset() {
  search.value = ''
  flyout.value = false
  expanded.value = current.value?.title ?? props.groups[0]?.title ?? ''
}
function revealCurrent() {
  root.value?.querySelectorAll<HTMLElement>('.is-current-group > .menu-group, [aria-current=page]').forEach(el =>
    el.scrollIntoView({ block: 'nearest', inline: 'nearest' }))
}
watch([() => props.active, () => props.open, () => props.mobile, compact, () => current.value?.title], () => {
  reset()
  if (!props.mobile || props.open) nextTick(revealCurrent)
}, { immediate: true })
function choose(group: Group, keyboard = false) {
  const same = selected.value === group
  expanded.value = same && !split.value && !keyboard ? '' : group.title
  if (compact.value) flyout.value = !same || !flyout.value || keyboard
  nextTick(() => {
    const panel = root.value?.querySelector<HTMLElement>(split.value ? '.menu-panel' : '[aria-expanded=true] + .menu-children')
    const active = panel?.querySelector<HTMLElement>('a[aria-current=page]')
    if (panel && split.value) {
      panel.scrollTop = 0
      active?.scrollIntoView({ block: 'nearest' })
    }
    if (keyboard) (active ?? panel?.querySelector('a'))?.focus()
    else if (!split.value) panel?.querySelector('a')?.scrollIntoView({ block: 'nearest' })
  })
}
function select(path: string) {
  search.value = ''
  flyout.value = false
  emit('select', path)
}
function backToGroup() {
  const button = root.value?.querySelector<HTMLButtonElement>('.menu-group[aria-expanded=true], .menu-group[aria-current=page]')
  if (compact.value) flyout.value = false
  button?.focus()
}
function onKey(event: KeyboardEvent) {
  if (event.isComposing) return
  if (event.key === 'Escape' && (term.value || flyout.value)) {
    event.stopPropagation()
    event.preventDefault()
    if (term.value) {
      search.value = ''
      root.value?.querySelector('input')?.focus()
    } else backToGroup()
    return
  }
  if (event.metaKey || event.altKey || event.ctrlKey) return
  const target = event.target as HTMLElement
  if (target.closest('.menu-search')) {
    if (term.value && ['Enter', 'ArrowDown'].includes(event.key)) {
      event.preventDefault()
      const first = root.value?.querySelector<HTMLAnchorElement>('.menu-results a')
      if (event.key === 'Enter' && matches.value.length === 1) first?.click()
      else first?.focus()
    }
    return
  }
  if (event.key === ' ' && target.matches('a[role=menuitem]')) {
    event.preventDefault()
    target.click()
    return
  }
  if ((event.key === 'ArrowLeft' || (event.key === 'Escape' && !props.mobile)) &&
      target.closest('.menu-children') && !flat.value) {
    event.preventDefault()
    backToGroup()
    if (!split.value) expanded.value = ''
    return
  }
  if (!['ArrowUp', 'ArrowDown', 'Home', 'End'].includes(event.key)) return
  const list = flat.value && !term.value
    ? target.closest('.menu-groups')
    : target.closest('.menu-children, .menu-results, .menu-groups')
  if (!list) return
  const selector = list.matches('.menu-groups') ? (flat.value ? '.menu-group, a.menu-link' : '.menu-group') : 'a'
  const links = Array.from(list.querySelectorAll<HTMLElement>(selector))
  const index = links.indexOf(target)
  if (index < 0) return
  event.preventDefault()
  if (event.key === 'ArrowUp' && !index && term.value) return root.value?.querySelector('input')?.focus()
  const next = event.key === 'Home' ? 0 : event.key === 'End' ? links.length - 1 : index + (event.key === 'ArrowDown' ? 1 : -1)
  links[(next + links.length) % links.length]?.focus()
}
function dismiss(event: Event) {
  if (flyout.value && !root.value?.contains(event.target as Node)) reset()
}
onMounted(() => {
  document.addEventListener('pointerdown', dismiss)
  document.addEventListener('focusin', dismiss)
})
onBeforeUnmount(() => {
  document.removeEventListener('pointerdown', dismiss)
  document.removeEventListener('focusin', dismiss)
})
</script>

<template>
  <nav v-if="groups.length" ref="root" class="menu-navigation" :aria-label="$t('主导航')"
    :class="{ 'is-split': split, 'is-rail': compact, 'is-flat': flat }" @keydown="onKey">
    <div v-if="!compact" class="menu-search">
      <el-input v-model="search" clearable :aria-label="$t('关键词')" :placeholder="$t('搜索') + $t('主导航')">
        <template #prefix>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" aria-hidden="true">
            <circle cx="10" cy="10" r="7" /><path d="m15 15 6 6" />
          </svg>
        </template>
      </el-input>
    </div>
    <div v-if="term" class="menu-results" role="menu" :aria-label="$t('主导航')">
      <RouterLink v-for="item in matches" :key="item.path" :to="item.path" role="menuitem" :aria-label="$t(item.title)" class="menu-link"
        :aria-current="active === item.path ? 'page' : undefined" @click="select(item.path)">
        <span>{{ $t(item.title) }}</span><small v-if="item.group !== item.title">{{ $t(item.group) }}</small>
      </RouterLink>
      <p v-if="!matches.length" role="status">{{ $t('当前筛选无结果') }}</p>
    </div>
    <div v-else class="menu-body">
      <div class="menu-groups">
        <div v-for="(group, index) in groups" :key="group.id || group.title" class="menu-block"
          :class="{ 'is-current-group': current === group }">
          <RouterLink v-if="direct(group)" :to="group.children[0].path" class="menu-group"
            :aria-current="current === group ? 'page' : undefined" @click="select(group.children[0].path)">
            <WorkspaceMark :section="group.id || group.icon" /><span>{{ $t(label(group)) }}</span>
          </RouterLink>
          <div v-else-if="flat" class="menu-caption">
            <WorkspaceMark :section="group.id || group.icon" />{{ $t(group.title) }}
          </div>
          <button v-else class="menu-group" type="button"
            :aria-expanded="selected === group && (!compact || flyout)"
            :aria-controls="split ? (!compact || flyout ? 'workspace-links' : undefined) : 'workspace-' + index"
            @click="choose(group)" @keydown.right.prevent="choose(group, true)">
            <WorkspaceMark :section="group.id || group.icon" /><span>{{ $t(group.title) }}</span>
            <svg v-if="!split" width="16" height="16" viewBox="0 0 16 16" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.5">
              <path d="m4 6 4 4 4-4" />
            </svg>
          </button>
          <div v-if="!split && !direct(group)" v-show="flat || selected === group" :id="'workspace-' + index" class="menu-children" role="menu" :aria-label="$t(group.title)">
            <MenuEntries :items="group.children" :active="active" @select="select" />
          </div>
        </div>
      </div>
      <div v-if="split && (!compact || flyout)" id="workspace-links" class="menu-panel">
        <div v-for="group in panelGroups"
          :key="group.title" class="menu-children" role="menu" :aria-label="$t(group.title)">
          <div class="menu-heading" aria-hidden="true">{{ $t(group.title) }}</div>
          <MenuEntries :items="group.children" :active="active" @select="select" />
        </div>
      </div>
    </div>
  </nav>
</template>
