<script setup lang="ts">
import { computed } from 'vue'

// Keep the existing role-filtered menu tree and its stable group identifiers.
const props = defineProps<{ section: string }>()
const marks: Record<string, string> = {
  today:'home', profile:'temple', people:'master', services:'date', engagement:'chat',
  finance:'record', settings:'fan', Odometer:'home', OfficeBuilding:'temple', Van:'order',
  Shop:'bag', Checked:'shield', Money:'record', Promotion:'ticket', Connection:'ask',
  Collection:'book', Setting:'fan', Avatar:'master', User:'person', UserFilled:'master',
  Box:'parcel', Present:'coin', Brush:'bead', RefreshLeft:'shield', Goods:'bag',
  ChatDotRound:'chat', Wallet:'record', Warning:'shield', Calendar:'date', List:'order', TrendCharts:'record',
}
const source = computed(() => new URL(`../work-icons/${marks[props.section] || 'decree'}.svg`, import.meta.url).href)
</script>

<template>
  <el-icon class="ax-work-mark" aria-hidden="true">
    <img :src="source" alt="" width="24" height="24" draggable="false" />
  </el-icon>
</template>
