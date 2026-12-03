<script setup lang="ts">
import PageHeader from '@/components/PageHeader.vue'
import KnowledgeLibrary from './KnowledgeLibrary.vue'
</script>

<template>
  <div class="dfx-page">
    <PageHeader :title='$t("知识引擎")' />
    <KnowledgeLibrary />
  </div>
</template>
