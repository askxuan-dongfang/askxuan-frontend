<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'

// DIY 材料列表
import { ref, reactive, onMounted } from 'vue'
import { useRouter } from 'vue-router'

import DiyDesignManager from '@/commerce/components/DiyDesignManager.vue'
import PageHeader from '@/components/PageHeader.vue'
import StatusTag from '@/components/StatusTag.vue'
import { materialApi, type MaterialListParams, type StudioMaterial } from '@/commerce/api/material'
import { formatMoney, materialCategoryLabel } from '@/commerce/utils/format'

import { useAuthStore } from '@/stores/auth'
const auth = useAuthStore()
const router = useRouter()
const showDesigns = ref(false)
const loading = ref(false)
const list = ref<StudioMaterial[]>([])
const total = ref(0)

const query = reactive<MaterialListParams>({
  category: '',
  keyword: '',
  page: 1,
  size: 20
})

const categoryOptions = [
  { value: 'main_bead', label: '主珠' },
  { value: 'spacer', label: '隔珠' },
  { value: 'buddha_head', label: '佛头' },
  { value: 'pendant', label: '吊坠' },
  { value: 'tassel', label: '流苏' },
  { value: 'three_way', label: '三通' },
  { value: 'cord', label: '线绳' }
]

const elementLabel: Record<string, string> = { metal: '金', wood: '木', water: '水', fire: '火', earth: '土' }
const materialTypeLabel: Record<string, string> = {
  crystal: '水晶', jade: '玉石', gemstone: '宝石', wood: '木质', seed: '菩提籽',
  organic: '有机宝石', metal: '金属', ceramic: '陶瓷', glass: '琉璃', textile: '织物', cord: '绳线'
}

function partLabel(row: StudioMaterial) {
  if (row.category === 'cord') return '绳线'
  try {
    const studio = JSON.parse(row.renderAssets || '{}').studio
    if (studio?.part === 'hanging') return studio.motion === 'flexible' ? '挂件连接 · 柔性' : '挂件连接 · 刚性'
    if (studio?.part === 'bead') return '穿绳串接'
  } catch { return '待配置' }
  return row.category === 'tassel' ? '挂件连接 · 柔性' : row.category === 'pendant' ? '挂件连接 · 刚性' : '穿绳串接'
}

async function loadList() {
  loading.value = true
  try {
    const res = await materialApi.list(query)
    list.value = res.list || []
    total.value = res.total || 0
  } finally {
    loading.value = false
  }
}

function handleSearch() {
  query.page = 1
  loadList()
}

function handleReset() {
  query.category = ''
  query.keyword = ''
  query.page = 1
  loadList()
}

function handlePageChange(p: number) {
  query.page = p
  loadList()
}

function handleSizeChange(s: number) {
  query.size = s
  query.page = 1
  loadList()
}

async function handleStatusChange(row: any, status: string) {
  try {
    await materialApi.updateStatus(row.id, status as 'on_shelf' | 'off_shelf')
    ElMessage.success(uiText('状态已更新'))
    loadList()
  } catch {
    // 忽略
  }
}

async function handleDelete(row: any) {
  try {
    await ElMessageBox.confirm((uiText("确认删除材料「") + String(row.name) + uiText("」吗？")), uiText('提示'), {
      confirmButtonText: uiText('删除'),
      cancelButtonText: uiText('取消'),
      type: 'warning'
    })
    // DIY 材料无独立删除接口，使用下架替代提示
    ElMessage.info(uiText('材料暂不支持物理删除，请使用下架'))
  } catch {
    // 取消
  }
}

onMounted(() => {
  loadList()
})
</script>

<template>
  <div class="page-wrap">
    <PageHeader :title="$t($route.meta.platformTitle || 'DIY 材料列表')" :subtitle='$t("这里是 H5 与 iOS 的权威材料、样式、价格和库存来源")'>
      <template #extra>
        <el-button type="primary" @click="router.push('/commerce/materials/edit')">
          <el-icon><Plus /></el-icon>{{ $t(" 新建材料 ") }}</el-button>
      </template>
    </PageHeader>
    <el-radio-group v-if="!auth.roles.includes('platform_super')" v-model="showDesigns" style="margin:0 0 20px"><el-radio-button :value="false">{{ $t("材料与素材") }}</el-radio-button><el-radio-button :value="true">{{ $t("设计广场管理") }}</el-radio-button></el-radio-group>
    <DiyDesignManager v-if="showDesigns"/>
    <template v-else>

    <div class="df-card filter-bar">
      <el-form inline @submit.prevent="handleSearch">
        <el-form-item :label='$t("关键词")'>
          <el-input
            v-model="query.keyword"
            :placeholder='$t("材料名称")'
            clearable
            style="width: 200px"
            @keyup.enter="handleSearch"
          />
        </el-form-item>
        <el-form-item :label='$t("材料分类")'>
          <el-select v-model="query.category" :placeholder='$t("全部分类")' clearable style="width: 160px">
            <el-option
              v-for="c in categoryOptions"
              :key="c.value"
              :label="$t(c.label)"
              :value="c.value"
            />
          </el-select>
        </el-form-item>
        <el-form-item>
          <el-button type="primary" @click="handleSearch">{{ $t("查询") }}</el-button>
          <el-button @click="handleReset">{{ $t("重置") }}</el-button>
        </el-form-item>
      </el-form>
    </div>

    <div class="df-card">
      <el-table v-loading="loading" :data="list" style="width: 100%" :empty-text='$t("暂无材料")'>
        <el-table-column :label='$t("材料")' min-width="220">
          <template #default="{ row }">
            <div class="material-cell">
              <el-image :src="row.image" fit="cover" class="material-thumb">
                <template #error>
                  <div class="material-thumb-placeholder">{{ $t("无图") }}</div>
                </template>
              </el-image>
              <div>
                <div class="material-name">{{ $t(row.name) }}</div>
                <div class="material-spec">{{ $t(row.spec) }} · {{ $t((materialTypeLabel[row.materialType] || row.materialType)) }}</div>
              </div>
            </div>
          </template>
        </el-table-column>
        <el-table-column :label='$t("材料分类")' width="100">
          <template #default="{ row }">{{ $t(materialCategoryLabel(row.category)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("连接方式")' width="150"><template #default="{ row }">{{ $t(partLabel(row)) }}</template></el-table-column>
        <el-table-column :label='$t("五行")' width="70">
          <template #default="{ row }">{{ $t(((elementLabel[row.fiveElements] || row.fiveElements) || '—')) }}</template>
        </el-table-column>
        <el-table-column :label='$t("渲染")' width="130">
          <template #default="{ row }">
            <div class="render-cell"><span class="color-swatch" :style="{ background: row.colorHex }" />{{ $t(row.shape) }} · {{ $t(row.diameterMm) }}mm</div>
          </template>
        </el-table-column>
        <el-table-column :label='$t("单价")' width="120">
          <template #default="{ row }">
            <span class="price">{{ $t(formatMoney(row.unitPrice)) }} / {{ $t(row.unit) }}</span>
          </template>
        </el-table-column>
        <el-table-column :label='$t("库存")' prop="stock" width="100" />
        <el-table-column :label='$t("状态")' width="110">
          <template #default="{ row }">
            <StatusTag :status="row.status" domain="enabled" />
          </template>
        </el-table-column>
        <el-table-column :label='$t("操作")' width="220" fixed="right">
          <template #default="{ row }">
            <el-button text type="primary" size="small" @click="router.push(`/commerce/materials/edit/${row.id}`)">{{ $t("编辑") }}</el-button>
            <el-button
              v-if="row.status !== 'on_shelf'"
              text
              type="success"
              size="small"
              @click="handleStatusChange(row, 'on_shelf')"
            >{{ $t("上架") }}</el-button>
            <el-button
              v-else
              text
              type="warning"
              size="small"
              @click="handleStatusChange(row, 'off_shelf')"
            >{{ $t("下架") }}</el-button>
            <el-button text type="danger" size="small" @click="handleDelete(row)">{{ $t("删除") }}</el-button>
          </template>
        </el-table-column>
      </el-table>

      <div v-if="total > 0 || (query.page || 1) > 1" class="pager">
        <el-pagination
          v-model:current-page="query.page"
          v-model:page-size="query.size"
          :total="total"
          :page-sizes="[10, 20, 50, 100]"
          layout="total, sizes, prev, pager, next, jumper"
          background
          @current-change="handlePageChange"
          @size-change="handleSizeChange"
        />
      </div>
    </div>
    </template>
  </div>
</template>

<style scoped>
.filter-bar {
  padding: 16px 24px;
  margin-bottom: 16px;
}
.filter-bar :deep(.el-form-item) {
  margin-bottom: 0;
}
.pager {
  padding: 16px 24px;
  display: flex;
  justify-content: flex-end;
}
.material-cell {
  display: flex;
  align-items: center;
  gap: 12px;
}
.material-thumb {
  width: 48px;
  height: 48px;
  border-radius: 6px;
  flex-shrink: 0;
  border: 1px solid var(--border);
}
.material-thumb-placeholder {
  width: 100%;
  height: 100%;
  display: flex;
  align-items: center;
  justify-content: center;
  background: var(--admin-bg);
  color: var(--text-light);
  font-size: var(--type-size-caption);
}
.material-name {
  font-weight: var(--type-weight-medium);
  color: var(--text-dark);
}
.material-spec {
  font-size: var(--type-size-caption);
  color: var(--text-light);
  margin-top: 2px;
}
.price {
  color: var(--primary);
  font-weight: var(--type-weight-semibold);
}
.render-cell { display: flex; align-items: center; gap: 6px; font-size: var(--type-size-caption); color: var(--text-light); }
.color-swatch { width: 18px; height: 18px; border-radius: 50%; border: 1px solid rgba(0,0,0,.12); flex: none; }
</style>
