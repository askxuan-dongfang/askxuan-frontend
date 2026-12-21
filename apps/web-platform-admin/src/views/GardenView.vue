<script setup lang="ts">
import PageHeader from '@/components/PageHeader.vue'
import client from '@/api/client'
import { useRouter } from 'vue-router'

const router = useRouter()
const host = {
  owner: 'platform',
  request: (body: unknown, signal?: AbortSignal) =>
    client.post('/api', body, { baseURL: '/yunxiu', timeout: 65000, signal }),
}
function connect(frame: unknown) {
  if (frame instanceof HTMLIFrameElement) Object.assign(frame, { wenxuan: host })
}
</script>

<template>
  <div class="df-page">
    <PageHeader :title="$t('问玄·十方')"
      ><el-button @click="router.push('/ai/connections/models')">{{ $t('模型与连接') }}</el-button></PageHeader
    >
    <iframe :ref="connect" class="garden" :title="$t('问玄·十方')" src="/yunxiu/park/studio" />
  </div>
</template>

<style scoped>
.garden {
  display: block;
  width: 100%;
  height: calc(100dvh - 195px);
  min-height: 480px;
  border: 0;
  border-radius: 12px;
}
</style>
