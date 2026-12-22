<script setup lang="ts">
defineProps<{
  items: { path: string; title: string; pending?: boolean }[]
  active: string
}>()
defineEmits<{ select: [path: string] }>()
</script>

<template>
  <template v-for="item in items" :key="item.path">
    <span v-if="item.pending" role="menuitem" class="menu-link" aria-disabled="true">{{ $t(item.title) }}</span>
    <RouterLink v-else :to="item.path" role="menuitem" class="menu-link" :aria-current="active === item.path ? 'page' : undefined"
      @click="$emit('select', item.path)">{{ $t(item.title) }}</RouterLink>
  </template>
</template>
