<script setup lang="ts">
import PageHeader from '@/components/PageHeader.vue'
import StudioTabs from './StudioTabs.vue'
import { settingTabs } from './studio'
</script>
<template>
  <div class="dfx-page connections-workspace">
    <PageHeader :title="$t('系统设置')"/>
    <StudioTabs :items="settingTabs" label="系统设置"/>
    <router-view/>
  </div>
</template>
<style scoped>
.connections-workspace{min-width:0}
</style>
