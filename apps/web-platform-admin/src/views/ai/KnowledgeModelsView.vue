<script setup lang="ts">
import KnowledgeModels from './KnowledgeModels.vue'
</script>
<template><div class="knowledge-models"><KnowledgeModels class="dfx-card"/></div></template>
<style scoped>
.knowledge-models > .dfx-card { min-width: 0; padding: 24px; }
@media (max-width: 600px) {
  .knowledge-models > .dfx-card { padding: 16px; }
}
</style>
