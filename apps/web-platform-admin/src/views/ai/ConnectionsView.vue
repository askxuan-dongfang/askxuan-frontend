<script setup lang="ts">
import PageHeader from '@/components/PageHeader.vue'
</script>
<template>
  <div class="dfx-page connections-workspace">
    <PageHeader :title="$t('模型与接入')"/>
    <router-view/>
  </div>
</template>
<style scoped>
.connections-workspace{min-width:0}
</style>
