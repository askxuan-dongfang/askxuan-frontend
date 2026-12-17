<script setup lang="ts">
import { watchEffect } from 'vue'

const props = defineProps<{
  identity: 'platform' | 'shop' | 'temple'
  label: string
}>()
const base = import.meta.env.BASE_URL + 'logos/cinnabar-v1/'

// The shop shares the platform shell. Switch the tab icon when its workspace changes.
watchEffect(() => {
  const icon = document.querySelector<HTMLLinkElement>('#brand-favicon')
  const bookmark = document.querySelector<HTMLLinkElement>('link[rel="apple-touch-icon"]')
  if (icon) icon.href = base + props.identity + '-small.svg'
  if (bookmark) bookmark.href = base + props.identity + '-180.png'
})
</script>

<template>
  <span class="ax-brand-logo" role="img" :aria-label="$t(label)">
    <img :src="base + identity + '.svg'" alt="" width="96" height="96" />
  </span>
</template>

<style scoped>
.ax-brand-logo {
  display: inline-flex;
  flex-shrink: 0;
  vertical-align: middle;
  line-height: 0;
}
.ax-brand-logo img {
  width: 100%;
  height: 100%;
  object-fit: contain;
}
</style>
