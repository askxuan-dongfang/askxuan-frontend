<template>
  <div class="dfx-page">
    <PageHeader :title='$t("账号管理")'>
      <template #actions>
        <el-button type="primary" :icon="Plus" @click="openCreate">{{ $t("新建账号") }}</el-button>
        <el-button :icon="Refresh" @click="loadData">{{ $t("刷新") }}</el-button>
      </template>
    </PageHeader>

    <ListFilterBar :filtered="!!(query.status || query.roleId)" @search="onSearch" @reset="onReset">
      <template #search>
        <el-input v-model="query.keyword" :placeholder='$t("账号或姓名")' :aria-label='$t("账号或姓名")' clearable style="width: 220px" />
      </template>
      <el-select v-model="query.status" :placeholder='$t("账号状态")' clearable style="width: 140px">
        <el-option :label='$t("已启用")' value="enabled" />
        <el-option :label='$t("已停用")' value="disabled" />
      </el-select>
      <el-select v-model="query.roleId" :placeholder="$t('角色')" clearable style="width:160px"><el-option v-for="role in roles" :key="role.id" :label="$t(role.name)" :value="role.id" /></el-select>
    </ListFilterBar>
    <p v-if="query.templeId || query.masterId" class="scope-note">{{ $t('当前仅查看此业务主体关联账号') }}：{{ query.templeId || query.masterId }} <el-button link @click="clearSubjectFilter">{{ $t('查看全部账号') }}</el-button></p>

    <div v-if="loadError || dependencyError" class="ax-page-feedback" :class="{ 'is-error': loadError }" role="alert">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t((loadError ? $t('账号列表加载失败') : $t('部分账号关联信息加载失败'))) }}</div>
        <div class="ax-page-feedback__description">{{ $t((loadError ? $t('当前结果不可视为无账号，请重新加载。') : $t('角色、寺院或法师名称可能不完整，账号状态操作仍以列表数据为准。'))) }}</div>
      </div>
      <el-button :loading="loading" @click="loadPage">{{ $t("重新加载") }}</el-button>
    </div>

    <div class="dfx-card table-wrap">
      <DataTable class="desktop-table" :data="list" :loading="loading" :total="total" v-model:page="query.page" v-model:size="query.size" @change="loadData">
        <el-table-column :label='$t("登录账号")' prop="account" min-width="150" />
        <el-table-column :label='$t("名称")' prop="name" min-width="150" />
        <el-table-column :label='$t("角色")' min-width="130">
          <template #default="{ row }">{{ $t((row.roleName || roleName(row.roleId))) }}</template>
        </el-table-column>
        <el-table-column :label='$t("所属主体")' min-width="180">
          <template #default="{ row }">{{ $t(bindingText(row)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("状态")' width="110">
          <template #default="{ row }">
            <el-tag :type="row.status === 'enabled' ? 'success' : 'info'">
              {{ $t((row.status === 'enabled' ? $t('已启用') : $t('已停用'))) }}
            </el-tag><el-tag v-if="row.platformDisabled" type="warning" size="small">{{ $t("平台停用") }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column :label='$t("最近登录")' width="180">
          <template #default="{ row }">{{ $t((row.lastLoginTime ? formatDate(row.lastLoginTime) : $t('尚未登录'))) }}</template>
        </el-table-column>
        <el-table-column :label='$t("操作")' width="210" fixed="right">
          <template #default="{ row }">
            <el-button link type="primary" @click="$router.push('/settings/accounts/' + row.id)">{{ $t('详情') }}</el-button>
            <el-button link type="primary" @click="openEdit(row)">{{ $t("编辑") }}</el-button>
            <el-button link :type="row.platformDisabled ? 'success' : 'warning'" @click="toggleStatus(row)">
              {{ $t((row.platformDisabled ? $t('解除平台停用') : $t('平台停用'))) }}
            </el-button>
          </template>
        </el-table-column>
      </DataTable>
      <MobileTaskList v-model:page="query.page" :items="list" :loading="loading" :total="total" :size="query.size" @change="loadData">
        <template #item="{ item: row }">
          <article class="mobile-task-card">
            <div class="mobile-task-card__head"><strong>{{ $t((row.name || row.account)) }}</strong><StatusTag :status="row.status" /></div>
            <div class="mobile-task-card__meta">{{ $t(row.account) }} · {{ $t((row.roleName || roleName(row.roleId))) }}</div>
            <div class="mobile-task-card__meta">{{ $t(bindingText(row)) }} · {{ $t((row.lastLoginTime ? ($t("最近登录 ") + String(formatDate(row.lastLoginTime)) + $t("")) : $t('尚未登录'))) }}</div>
            <div class="mobile-task-card__foot">
              <span>{{ $t("账号 #") }}{{ $t(row.id) }}</span>
              <span class="mobile-actions">
                <el-button link @click="$router.push('/settings/accounts/' + row.id)">{{ $t('详情') }}</el-button>
                <el-button type="primary" link @click="openEdit(row)">{{ $t("编辑") }}</el-button>
                <el-button :type="row.platformDisabled ? 'success' : 'warning'" link @click="toggleStatus(row)">{{ $t((row.platformDisabled ? $t('解除平台停用') : $t('平台停用'))) }}</el-button>
              </span>
            </div>
          </article>
        </template>
      </MobileTaskList>
    </div>

    <el-dialog v-model="dialog.visible" :title="$t((dialog.isEdit ? $t('编辑账号') : $t('新建账号')))" width="min(520px, calc(100vw - 32px))" append-to-body destroy-on-close
      :close-on-click-modal="false" :close-on-press-escape="!dialog.loading" :show-close="!dialog.loading"
      @closed="dialog.form.password = ''; saveError = ''">
      <el-form label-position="top" :disabled="dialog.loading" @submit.prevent="submit">
        <el-form-item :label='$t("登录账号")'>
          <el-input v-model="dialog.form.account" :disabled="dialog.isEdit" :placeholder='$t("请输入唯一登录账号")' />
        </el-form-item>
        <el-form-item v-if="!dialog.isEdit" :label='$t("初始密码")'>
          <el-input v-model="dialog.form.password" autocomplete="new-password" type="password" show-password :placeholder='$t("请输入初始密码")' />
        </el-form-item>
        <el-form-item :label='$t("显示名称")'>
          <el-input v-model="dialog.form.name" :placeholder='$t("请输入管理员姓名或岗位名称")' />
        </el-form-item>
        <el-form-item :label='$t("角色")'>
          <el-select v-model="dialog.form.roleId" style="width: 100%" @change="clearBindings">
            <el-option v-for="role in roles" :key="role.id" :label="$t(role.name)" :value="role.id" />
          </el-select>
        </el-form-item>
        <el-form-item v-if="selectedRoleCode === 'temple_admin'" :label='$t("所属寺院")'>
          <el-select v-model="dialog.form.templeId" filterable style="width: 100%" :placeholder='$t("请选择寺院")'>
            <el-option v-for="temple in temples" :key="temple.id" :label="$t(($t('') + String(temple.name) + $t('（') + String(temple.id) + $t('）')))" :value="temple.id" />
          </el-select>
        </el-form-item>
        <el-form-item v-if="selectedRoleCode === 'master'" :label='$t("所属法师")'>
		  <el-select v-model="dialog.form.masterId" filterable style="width: 100%" :placeholder='$t("请选择已认证法师")'>
			<el-option
			  v-for="master in masters"
			  :key="master.id"
			  :label="`${master.dharmaName}（${master.id} · ${master.templeName}）`"
			  :value="master.id"
			  :disabled="master.authStatus !== '已认证' || master.platformStatus !== 'normal'"
			/>
		  </el-select>
        </el-form-item>
        <el-form-item v-if="selectedRoleCode === 'shop_admin'" :label='$t("所属商铺")'>
          <el-input-number v-model="dialog.form.shopId" :min="1" style="width: 100%" />
        </el-form-item>
      </el-form>
      <template #footer>
        <p v-if="saveError" role="alert" class="account-save-error">{{ $t(saveError) }}</p>
        <el-button :disabled="dialog.loading" @click="dialog.visible = false" data-quiet-action="cancel">{{ $t("取消") }}</el-button>
        <el-button type="primary" :loading="dialog.loading" @click="submit">{{ $t("保存") }}</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'

import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'

import { Plus, Refresh } from '@element-plus/icons-vue'
import PageHeader from '@/components/PageHeader.vue'
import ListFilterBar from '@/components/ListFilterBar.vue'
import DataTable from '@/components/DataTable.vue'
import MobileTaskList from '@/components/MobileTaskList.vue'
import StatusTag from '@/components/StatusTag.vue'
import { createAdminAccount, getAdminAccounts, getRoles, updateAdminAccount, updateAdminAccountStatus } from '@/api/auth'
import { getTempleList } from '@/api/temple'
import { getMasterList } from '@/api/master'
import { formatDate } from '@/utils/format'
import type { AdminAccount, Master, Role, Temple } from '@/types'

const loading = ref(false)
const loadError = ref(false)
const dependencyError = ref(false)
const list = ref<AdminAccount[]>([])
const total = ref(0)
const roles = ref<Role[]>([])
const temples = ref<Temple[]>([])
const masters = ref<Master[]>([])
const route = useRoute(), router = useRouter()
const query = reactive({ keyword: '', status: '', roleId: undefined as number | undefined, templeId: '', masterId: '', page: 1, size: 20 })
const emptyForm = () => ({ account: '', password: '', name: '', roleId: 2, templeId: '', masterId: '', shopId: 0 })
const dialog = reactive({ visible: false, loading: false, isEdit: false, editId: 0, form: emptyForm() })
const selectedRoleCode = computed(() => roles.value.find((role) => role.id === dialog.form.roleId)?.code || '')

async function loadData() {
  loading.value = true
  loadError.value = false
  try {
    const response = await getAdminAccounts(query)
    list.value = response.list || []
    total.value = response.total || 0
  } catch {
    loadError.value = true
  } finally {
    loading.value = false
  }
}

function onSearch() { query.page = 1; loadData() }
function onReset() { query.keyword = ''; query.status = ''; query.roleId = undefined; onSearch() }
function readRouteFilters() {
  query.keyword = typeof route.query.keyword === 'string' ? route.query.keyword : ''
  query.templeId = typeof route.query.templeId === 'string' ? route.query.templeId : ''
  query.masterId = typeof route.query.masterId === 'string' ? route.query.masterId : ''
  query.page = 1
}
function clearSubjectFilter() { router.replace({ path: '/settings/account' }) }
watch(() => route.query, () => { readRouteFilters(); loadData() })
function roleName(id: number) { return roles.value.find((role) => role.id === id)?.name || `角色 ${id}` }
function templeName(id?: string) { return temples.value.find((temple) => temple.id === id)?.name || id || '' }
function masterName(id?: string) { return masters.value.find((master) => master.id === id)?.dharmaName || id || '' }
function bindingText(row: AdminAccount) {
  if (row.masterId) return `${masterName(row.masterId)}（${row.masterId}）`
  if (row.templeId) return `${templeName(row.templeId)}（${row.templeId}）`
  if (row.shopId) return `商铺 ${row.shopId}`
  return roles.value.find(role => role.id === row.roleId)?.editable ? '按角色分配的平台权限' : '全平台'
}
function clearBindings() { dialog.form.templeId = ''; dialog.form.masterId = ''; dialog.form.shopId = 0 }
function openCreate() { dialog.isEdit = false; dialog.editId = 0; Object.assign(dialog.form, emptyForm()); dialog.visible = true }
function openEdit(row: AdminAccount) {
  dialog.isEdit = true
  dialog.editId = row.id
  Object.assign(dialog.form, { account: row.account, password: '', name: row.name, roleId: row.roleId, templeId: row.templeId || '', masterId: row.masterId || '', shopId: row.shopId || 0 })
  dialog.visible = true
}

function validForm() {
  if (!dialog.form.name || !dialog.form.roleId || (!dialog.isEdit && (!dialog.form.account || !dialog.form.password))) return false
  if (selectedRoleCode.value === 'temple_admin' && !dialog.form.templeId) return false
  if (selectedRoleCode.value === 'master' && !dialog.form.masterId) return false
  if (selectedRoleCode.value === 'shop_admin' && !dialog.form.shopId) return false
  return true
}

const saveError = ref('')
async function submit() {
  if (dialog.loading) return
  saveError.value = ''
  if (!validForm()) { saveError.value = '请填写当前角色所需的完整信息'; return }
  dialog.loading = true
  try {
    const payload = { name: dialog.form.name, roleId: dialog.form.roleId, templeId: dialog.form.templeId, masterId: dialog.form.masterId, shopId: dialog.form.shopId }
    if (dialog.isEdit) await updateAdminAccount(dialog.editId, payload)
    else await createAdminAccount({ account: dialog.form.account, password: dialog.form.password, ...payload })
    ElMessage.success((dialog.isEdit ? uiText('账号已更新') : uiText('账号已创建')))
    dialog.visible = false
    loadData()
  } catch (error) {
    saveError.value = error instanceof Error ? error.message : '保存失败'
  } finally { dialog.loading = false }
}

async function toggleStatus(row: AdminAccount) {
  const status = row.platformDisabled ? 'enabled' : 'disabled'
  await ElMessageBox.confirm((uiText("确认") + String((status === 'enabled' ? uiText('解除平台停用') : uiText('平台停用'))) + uiText("账号「") + String(row.account) + uiText("」？")), uiText('账号状态'), { type: 'warning' })
  await updateAdminAccountStatus(row.id, status)
  ElMessage.success(uiText('账号状态已更新'))
  loadData()
}

async function loadAllBindings<T extends {id:string}>(fetchPage:(page:number)=>Promise<{list:T[];total:number}>):Promise<T[]> {
 const items:T[]=[];const seen=new Set<string>()
 for(let page=1;;page++){const result=await fetchPage(page);const rows=result.list||[];for(const row of rows){if(seen.has(row.id))throw new Error('主体目录分页重复，请重试');seen.add(row.id);items.push(row)}if(items.length>=result.total)return items;if(!rows.length)throw new Error('主体目录分页不完整，请重试')}
}
async function loadDependencies() {
  dependencyError.value = false
  const [roleResult, templeResult, masterResult] = await Promise.allSettled([
    getRoles(),
    loadAllBindings((page) => getTempleList({page,size:100})),
    loadAllBindings((page) => getMasterList({page,size:100}))
  ])
  if (roleResult.status === 'fulfilled') roles.value = roleResult.value
  if (templeResult.status === 'fulfilled') temples.value = templeResult.value
  if (masterResult.status === 'fulfilled') masters.value = masterResult.value
  dependencyError.value = [roleResult, templeResult, masterResult].some((result) => result.status === 'rejected')
}

async function loadPage() {
  await Promise.all([loadDependencies(), loadData()])
}

onMounted(async () => {
  readRouteFilters()
  await loadDependencies()
  await loadData()
})
</script>

<style scoped>
.filter-bar { display: flex; gap: 12px; align-items: center; padding: 16px; margin-bottom: 16px; flex-wrap: wrap; }
.table-wrap { padding: 16px; }
.mobile-actions { display: flex; flex-wrap: wrap; justify-content: flex-end; gap: 8px; }
.mobile-actions :deep(.el-button + .el-button) { margin-left: 0; }
.scope-note{color:var(--color-text-secondary);margin-bottom:16px}
</style>

<style scoped>
.account-save-error { text-align:start; margin:0 0 12px; font:var(--wx-note); color:var(--wx-alert); }
</style>
