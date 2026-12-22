<script setup lang="ts">
import { useAuthStore } from '@/stores/auth'
import { hasPlatformPermission } from '@/router/access'
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'

// 分类管理 - 列表 + 新建/编辑弹窗
import { ref, reactive, onMounted, computed } from "vue";
import { type FormInstance, type FormRules,  } from 'element-plus';
import PageHeader from "@/components/PageHeader.vue";
import { categoryApi, type CategorySaveParams } from "@/commerce/api/category";
import type { ProductCategory } from "@/commerce/types";

const auth = useAuthStore()
const canWrite = computed(() => hasPlatformPermission(auth.roles, auth.access, 'platform.products.write', ['platform_super', 'shop_admin']))
const loading = ref(false);
const list = ref<ProductCategory[]>([]);
const total = ref(0);
const navPreview = computed(() => {
  const flatten = (rows: ProductCategory[], prefix = ""): ProductCategory[] =>
    [...rows]
      .sort((a, b) => (a.sort || 0) - (b.sort || 0) || a.id - b.id)
      .flatMap((c) => [
        { ...c, name: prefix + c.name },
        ...flatten(c.children || [], prefix + c.name + " / "),
      ]);
  return flatten(list.value);
});

const dialogVisible = ref(false);
const dialogTitle = ref("");
const formRef = ref<FormInstance>();
const saving = ref(false);

const form = reactive<CategorySaveParams & { id?: number }>({
  id: undefined,
  parentId: 0,
  name: "",
  level: 1,
  sort: 0,
});

const rules: FormRules = {
  name: [{ required: true, message: "请输入分类名称", trigger: "blur" }],
  level: [{ required: true, message: "请输入层级", trigger: "blur" }],
};

async function loadList() {
  loading.value = true;
  try {
    const res = await categoryApi.list({ page: 1, size: 100 });
    list.value = res.list || [];
    total.value = res.total || 0;
  } finally {
    loading.value = false;
  }
}

function openCreate(parent?: any) {
  dialogTitle.value = "新建分类";
  Object.assign(form, {
    id: undefined,
    parentId: parent ? parent.id : 0,
    name: "",
    level: parent ? parent.level + 1 : 1,
    sort: 0,
  });
  dialogVisible.value = true;
}

function openEdit(row: any) {
  dialogTitle.value = "编辑分类";
  Object.assign(form, {
    id: row.id,
    parentId: row.parentId,
    name: row.name,
    level: row.level,
    sort: row.sort,
  });
  dialogVisible.value = true;
}

async function handleSubmit() {
  if (!formRef.value) return;
  await formRef.value.validate(async (valid) => {
    if (!valid) return;
    saving.value = true;
    try {
      const { id, ...payload } = form;
      if (id) {
        await categoryApi.update(id, payload);
        ElMessage.success(uiText("更新成功"));
      } else {
        await categoryApi.create(payload);
        ElMessage.success(uiText("创建成功"));
      }
      dialogVisible.value = false;
      loadList();
    } finally {
      saving.value = false;
    }
  });
}

async function handleDelete(row: any) {
  try {
    await ElMessageBox.confirm((uiText("确认删除分类「") + String(row.name) + uiText("」吗？")), uiText("提示"), {
      confirmButtonText: uiText("删除"),
      cancelButtonText: uiText("取消"),
      type: "warning",
    });
    await categoryApi.remove(row.id);
    ElMessage.success(uiText("删除成功"));
    loadList();
  } catch {
    // 取消
  }
}

onMounted(() => {
  loadList();
});
</script>

<template>
  <div class="page-wrap">
    <PageHeader
      :title="$t($route.meta.platformTitle || '分类管理')"
      :subtitle='$t("分类名称与排列顺序会同步到 H5 与 iOS 商城")'
    >
      <template v-if="canWrite" #extra>
        <el-button type="primary" @click="openCreate()">
          <el-icon><Plus /></el-icon>{{ $t(" 新建分类 ") }}</el-button>
      </template>
    </PageHeader>

    <section class="df-card category-navigation-preview">
      <div>
        <h2>{{ $t("商城导航预览") }}</h2>
        <p>{{ $t("按排序值从小到大排列；顾客可通过分类缩小商品范围。") }}</p>
      </div>
      <nav :aria-label='$t("商城分类预览")'>
        <span class="all">{{ $t("全部好物") }}</span
        ><span v-for="c in navPreview" :key="c.id">{{ $t(c.name) }}</span>
      </nav>
    </section>
    <div class="df-card">
      <el-table
        v-loading="loading"
        :data="list"
        row-key="id"
        :tree-props="{ children: 'children' }"
        style="width: 100%"
        :empty-text='$t("暂无分类")'
      >
        <el-table-column :label='$t("分类名称")' prop="name" min-width="220" />
        <el-table-column :label='$t("层级")' prop="level" width="100" />
        <el-table-column :label='$t("父级 ID")' prop="parentId" width="120" />
        <el-table-column :label='$t("排序")' prop="sort" width="100" />
        <el-table-column label="ID" prop="id" width="100" />
        <el-table-column v-if="canWrite" :label='$t("操作")' width="220" fixed="right">
          <template #default="{ row }">
            <el-button text type="primary" size="small" @click="openCreate(row)"
              >{{ $t("新增子分类") }}</el-button
            >
            <el-button text type="primary" size="small" @click="openEdit(row)"
              >{{ $t("编辑") }}</el-button
            >
            <el-button
              text
              type="danger"
              size="small"
              @click="handleDelete(row)"
              >{{ $t("删除") }}</el-button
            >
          </template>
        </el-table-column>
      </el-table>
      <div class="total-bar">{{ $t("共 ") }}{{ $t(total) }}{{ $t(" 个分类") }}</div>
    </div>

    <!-- 新建 / 编辑弹窗 -->
    <el-dialog v-if="canWrite" v-model="dialogVisible" :title="$t(dialogTitle)" width="480px" append-to-body>
      <el-form ref="formRef" :model="form" :rules="rules" label-width="80px">
        <el-form-item :label='$t("名称")' prop="name">
          <el-input v-model="form.name" :placeholder='$t("请输入分类名称")' />
        </el-form-item>
        <el-form-item :label='$t("父级 ID")'>
          <el-input-number
            v-model="form.parentId"
            :min="0"
            controls-position="right"
          />
          <span class="form-tip">{{ $t("0 表示顶级分类") }}</span>
        </el-form-item>
        <el-form-item :label='$t("层级")' prop="level">
          <el-input-number
            v-model="form.level"
            :min="1"
            :max="5"
            controls-position="right"
          />
        </el-form-item>
        <el-form-item :label='$t("排序")'>
          <el-input-number
            v-model="form.sort"
            :min="0"
            controls-position="right"
          />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false" data-quiet-action="cancel">{{ $t("取消") }}</el-button>
        <el-button type="primary" :loading="saving" @click="handleSubmit"
          >{{ $t("保存") }}</el-button
        >
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.category-navigation-preview {
  margin-bottom: 22px;
}
.category-navigation-preview h2 {
  font: 600 20px var(--font-serif);
  margin: 0 0 9px;
}
.category-navigation-preview p {
  font-size: 12px;
  color: var(--text-light);
}
.category-navigation-preview nav {
  display: flex;
  gap: 18px;
  overflow-x: auto;
  border-bottom: 1px solid var(--admin-border);
  margin-top: 18px;
}
.category-navigation-preview nav span {
  flex-shrink: 0;
  border-bottom: 2px solid transparent;
  padding: 8px 0;
  font-size: 13px;
}
.category-navigation-preview nav .all {
  border-bottom-color: var(--admin-primary);
  color: var(--admin-primary);
  font-weight: var(--type-weight-semibold);
}

.total-bar {
  padding: 12px 24px;
  color: var(--text-light);
  font-size: var(--type-size-label);
  border-top: 1px solid var(--border);
}
.form-tip {
  margin-left: 8px;
  font-size: var(--type-size-caption);
  color: var(--text-light);
}
</style>
