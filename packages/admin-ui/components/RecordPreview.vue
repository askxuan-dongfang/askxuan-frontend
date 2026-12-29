<script setup lang="ts">
import { ref, watch } from 'vue'

/** List data only. Full-detail navigation and write permissions stay with the view. */
const props = defineProps<{
  title: string
  label: string | number
  to: string
  fields: Array<[string, string | number | null | undefined]>
}>()
const open = ref(false)
const mounted = ref(false)
const trigger = ref<HTMLButtonElement>()

function show() {
  mounted.value = true
  open.value = true
}
function finish() {
  mounted.value = false
  trigger.value?.focus({ preventScroll: true })
}
watch(() => props.to, () => { open.value = false })
</script>

<template>
  <button ref="trigger" class="ax-preview-trigger" type="button" aria-haspopup="dialog"
    :aria-expanded="open" :title="$t(title)" @click.stop="show">
    {{ label }}
  </button>
  <el-drawer v-if="mounted" v-model="open" append-to-body class="ax-record-drawer"
    :title="$t(title)" size="min(100vw, 480px)" @closed="finish">
    <header class="ax-record-identity"><strong>{{ label }}</strong><slot /></header>
    <dl class="ax-record-fields">
      <div v-for="[name,value] in fields" :key="name">
        <dt>{{ $t(name) }}</dt>
        <dd>{{ value === '' || value == null ? '—' : value }}</dd>
      </div>
    </dl>
    <template #footer>
      <el-button @click="open = false">{{ $t('返回列表') }}</el-button>
      <RouterLink class="ax-record-link" :to="to" @click="open = false">{{ $t('查看详情') }}</RouterLink>
    </template>
  </el-drawer>
</template>
