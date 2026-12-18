<script setup lang="ts">
import {useRoute} from 'vue-router'
const route=useRoute()
defineProps<{items:string[][];label:string}>()
</script>
<template>
  <nav v-if="items.length" class="studio-tabs" :aria-label="$t(label)">
    <RouterLink v-for="[path,title] in items" :key="path" :to="path" :aria-current="route.path===path || (route.path==='/ai' && path==='/ai/agent')?'page':undefined">{{ $t(title) }}</RouterLink>
  </nav>
</template>
<style scoped>
.studio-tabs{display:flex;gap:4px 20px;align-items:center;flex-wrap:wrap;margin:0 0 18px;border-bottom:1px solid var(--el-border-color-lighter)}
.studio-tabs a{display:flex;align-items:center;min-height:44px;text-decoration:none;font-size:14px;font-weight:500;color:var(--el-text-color-regular);border-bottom:3px solid transparent;padding:0 2px}
.studio-tabs a[aria-current=page]{color:var(--el-color-primary);font-weight:650;border-bottom-color:currentColor}
.studio-tabs a:hover{color:var(--el-color-primary)}
.studio-tabs a:focus-visible{outline:2px solid var(--el-color-primary);outline-offset:3px}
@media(max-width:550px){.studio-tabs{gap:0 12px}.studio-tabs a{font-size:13px}}
</style>
