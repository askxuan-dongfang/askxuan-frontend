<script setup lang="ts">
import { ArrowRight } from '@element-plus/icons-vue'
import {ref,onMounted,onUnmounted} from 'vue'
import client from '@/api/client'
const states = [{ key: 'confirmed', label: '待执行' }, { key: 'executing', label: '执行中' }, { key: 'revision', label: '待补充' }, { key: 'receipt', label: '待信众确认' }]
const counts=ref<Record<string,number>>(),error=ref('');let active=true
async function load(){try{const data=await client.get<{counts:Record<string,number>}>('/bookings/journeys',{params:{filter:'all',page:1}});if(active){counts.value=data.counts;error.value=''}}catch(e){if(active)error.value=(e as Error).message}}
onMounted(load);onUnmounted(()=>{active=false})
</script>
<template>
  <section class="temple-journey">
    <div class="temple-journey-head">
      <h2>{{ $t('服务履约') }}</h2>
      <router-link to="/fulfillment">{{ $t('履约工作台') }}<el-icon class="wx-direction" aria-hidden="true"><ArrowRight /></el-icon></router-link>
    </div>
    <dl v-if="counts">
      <div v-for="s in states" :key="s.key"><dt>{{ $t(s.label) }}</dt><dd>{{ counts[s.key] ?? '—' }}</dd></div>
    </dl>
    <p v-else-if="!error">{{ $t('正在读取履约概览…') }}</p>
    <p v-else role="status">{{ $t('履约概览读取失败') }} <button @click="load">{{ $t('重试') }}</button></p>
  </section>
</template>
<style scoped>
.temple-journey-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; border-block-end: 1px solid var(--admin-border); }
h2 { margin: 0; color: var(--admin-text); font: 600 var(--type-size-section)/1.45 var(--font-serif); }
a, button { display: inline-flex; align-items: center; min-height: 44px; gap: 4px; color: var(--admin-primary); text-decoration: none; font-size: var(--type-size-caption); }
dl { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 8px; margin: 14px 0; }
dt, p { color: var(--admin-text-secondary); font-size: var(--type-size-caption); }
dd { margin: 4px 0 0; color: var(--admin-text); font-size: var(--type-size-reading); font-variant-numeric: tabular-nums; }
button { border: 0; background: none; cursor: pointer; }
</style>
