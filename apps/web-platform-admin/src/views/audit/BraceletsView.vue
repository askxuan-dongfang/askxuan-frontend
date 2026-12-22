<script setup lang="ts">
import PageHeader from '@/components/PageHeader.vue'
import DiyDesignManager from '@/commerce/components/DiyDesignManager.vue'
</script>

<template>
  <div class="dfx-page">
    <PageHeader :title="$t('手串设计广场')" />
    <DiyDesignManager />
  </div>
</template>
