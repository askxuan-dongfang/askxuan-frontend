<script setup lang="ts">
import { TopRight } from '@element-plus/icons-vue'
import { ElMessage } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'
import CatalogTranslationButton from '../../../../../packages/admin-ui/components/CatalogTranslationButton.vue'
import { catalogTranslations } from '@/api/catalogTranslations'

// 商品编辑 / 新建
import { ref, reactive, onMounted, computed, watch } from "vue";
import { useRoute, useRouter } from "vue-router";
import { type FormInstance, type FormRules } from 'element-plus';
import PageHeader from "@/components/PageHeader.vue";
import ImageUploader from "@/components/ImageUploader.vue";
import { productApi, type ProductSaveParams } from "@/commerce/api/product";
import { categoryApi } from "@/commerce/api/category";
import type { ProductCategory } from "@/commerce/types";

const route = useRoute();
const router = useRouter();

const formRef = ref<FormInstance>();
const loading = ref(false);
const saving = ref(false);
const loadError = ref("");
const detailReady = ref(false);
let generation = 0;
const categories = ref<ProductCategory[]>([]);

const isEdit = computed(() => !!route.params.id);
const productId = computed(() => Number(route.params.id) || 0);

const form = reactive<ProductSaveParams>({
  name: "",
  categoryId: 0,
  description: "",
  mainImage: "",
  price: 0,
  marketPrice: 0,
  stock: 0,
  tags: "",
  freightTemplateId: 0,
  isExperience: false,
  sourceName: "",
  sourceUrl: "",
  sourceNote: "",
});

const rules: FormRules = {
  name: [{ required: true, message: "请输入商品名称", trigger: "blur" }],
  categoryId: [
    {
      validator: (_rule, value, done) =>
        value > 0 ? done() : done(new Error("请选择分类")),
      trigger: "change",
    },
  ],
  mainImage: [{ required: true, message: "请上传主图", trigger: "change" }],
  price: [{ required: true, message: "请输入售价", trigger: "blur" }],
  stock: [{ required: true, message: "请输入库存", trigger: "blur" }],
};

async function loadCategories() {
  try {
    const res = await categoryApi.list({ page: 1, size: 100 });
    categories.value = res.list || [];
  } catch {
    categories.value = [];
  }
}

async function loadDetail() {
  const current = ++generation;
  loadError.value = "";
  detailReady.value = false;
  if (!isEdit.value) {
    Object.assign(form, {
      name: "",
      categoryId: 0,
      description: "",
      mainImage: "",
      price: 0,
      marketPrice: 0,
      stock: 0,
      tags: "",
      freightTemplateId: 0,
      isExperience: false,
      sourceName: "",
      sourceUrl: "",
      sourceNote: "",
    });
    loading.value = false;
    detailReady.value = true;
    return;
  }
  loading.value = true;
  try {
    const detail = await productApi.detail(productId.value);
    if (current !== generation) return;
    // A partial response cannot safely populate an editable product.
    if (typeof detail?.name !== "string" || (detail.tags != null && typeof detail.tags !== "string")) {
      throw new Error("商品资料不完整");
    }
    Object.assign(form, {
      name: detail.name,
      categoryId: detail.categoryId,
      description: detail.description,
      mainImage: detail.mainImage,
      price: detail.price,
      marketPrice: detail.marketPrice,
      stock: detail.stock,
      tags: detail.tags,
      freightTemplateId: detail.freightTemplateId,
      isExperience: !!detail.isExperience,
      sourceName: detail.sourceName || "",
      sourceUrl: detail.sourceUrl || "",
      sourceNote: detail.sourceNote || "",
    });
    detailReady.value = true;
  } catch {
    if (current === generation)
      loadError.value = "商品加载失败，请重试后再编辑，避免覆盖已有数据。";
  } finally {
    if (current === generation) loading.value = false;
  }
}
const tagList = computed({
  get: () =>
    (form.tags || "")
      .split(/[,，]/)
      .map((t) => t.trim())
      .filter(Boolean),
  set: (tags: string[]) => {
    form.tags = tags.join(",");
  },
});
const categoryName = computed(() => categories.value.find((item) => item.id === form.categoryId)?.name);
const imageValid = computed(() =>
  /^(https?:\/\/|\/(?!\/))/.test(form.mainImage || ""),
);
const missingDetails = computed(() => [
  { label: "商品名称", ok: !!form.name.trim() },
  { label: "所属分类", ok: form.categoryId > 0 },
  { label: "主图地址", ok: imageValid.value },
  { label: "商品介绍", ok: !!form.description?.trim() },
  { label: "有可售库存", ok: form.stock > 0 },
].filter(item => !item.ok).map(item => item.label));

async function handleSubmit() {
  if (!formRef.value || saving.value || loading.value || !detailReady.value)
    return;
  if (
    form.isExperience &&
    (!form.sourceName?.trim() || !/^https:\/\//.test(form.sourceUrl || ""))
  ) {
    ElMessage.warning(uiText("请填写案例来源和 HTTPS 原商品链接"));
    return;
  }
  await formRef.value.validate(async (valid) => {
    if (!valid) return;
    saving.value = true;
    try {
      const saved = isEdit.value
        ? await productApi.update(productId.value, form)
        : await productApi.create(form);
      ElMessage.success(uiText(isEdit.value ? "更新成功" : "创建成功"));
      catalogTranslations.queueAfterSave('shop-product', saved.id);
      router.push("/commerce/products");
    } finally {
      saving.value = false;
    }
  });
}

function handleCancel() {
  router.push("/commerce/products");
}

onMounted(loadCategories);
watch(() => route.params.id, loadDetail, { immediate: true });
</script>

<template>
  <div class="page-wrap product-editor" v-loading="loading">
    <PageHeader :title="$t(isEdit ? '编辑商品' : '新建商品')">
      <template #extra>
        <CatalogTranslationButton v-if="productId && detailReady && !saving" :key="productId" :api="catalogTranslations" kind="shop-product" :record-id="productId" />
        <a v-if="detailReady" class="editor-preview-jump" href="#shop-product-preview">{{ $t('实时预览') }}</a>
        <el-button class="ax-desktop-only" @click="handleCancel">{{ $t("返回商品列表") }}</el-button>
      </template>
    </PageHeader>
    <el-alert
      v-if="loadError"
      :title="$t(loadError)"
      type="error"
      :closable="false"
      show-icon
    /><el-button v-if="loadError" @click="loadDetail">{{ $t("重新加载") }}</el-button>
    <div v-if="!loadError" class="store-editor-layout">
      <el-form
        ref="formRef"
        :model="form"
        :rules="rules"
        label-position="top"
        class="store-editor-form"
        :disabled="!detailReady || saving"
      >
        <section class="store-editor-section">
          <h2 id="shop-product-fields" class="editor-section-title" tabindex="-1">{{ $t("基础信息") }}</h2>
          <el-form-item :label='$t("商品类型")'
            ><el-switch
              v-model="form.isExperience"
              :disabled="isEdit"
              :active-text="$t('体验商品')"
              :inactive-text="$t('普通商品')"
            /><span class="editor-help"
              >{{ $t("类型创建后固定；体验商品仅模拟支付、库存与物流，不产生消费积分或商城销售收入。") }}</span
            ></el-form-item
          >
          <template v-if="form.isExperience">
            <el-form-item :label='$t("案例来源")'
              ><el-input
                v-model="form.sourceName"
                maxlength="100"
                :placeholder='$t("原商家或公开案例名称")'
            /></el-form-item>
            <el-form-item :label='$t("原商品链接")'
              ><el-input
                v-model="form.sourceUrl"
                maxlength="1000"
                placeholder="https://"
            /></el-form-item>
            <el-form-item :label='$t("来源说明")'
              ><el-input
                v-model="form.sourceNote"
                type="textarea"
                :rows="3"
                maxlength="500"
                show-word-limit
                :placeholder='$t("资料核对日期、参考范围与体验说明")'
            /></el-form-item>
          </template>
          <el-form-item :label='$t("商品名称")' prop="name"
            ><el-input
              v-model="form.name"
              maxlength="100"
              show-word-limit
          /></el-form-item>
          <el-form-item :label='$t("所属分类")' prop="categoryId"
            ><el-select
              v-model="form.categoryId"
              :empty-values="[0, null, undefined, '']"
              :placeholder='$t("请选择分类")'
              filterable
              style="width: 100%"
              ><el-option
                v-for="c in categories"
                :key="c.id"
                :label="$t(c.name)"
                :value="c.id" /></el-select
            ></el-form-item
          >
          <el-form-item :label='$t("展示标签")'
            ><el-select
              v-model="tagList"
              multiple
              filterable
              allow-create
              default-first-option
              :reserve-keyword="false"
              :placeholder='$t("输入标签后按回车")'
              style="width: 100%"
            >
              <el-option :label='$t("送礼")' value="送礼" />
              <el-option :label='$t("日常佩戴")' value="日常佩戴" />
            </el-select><span class="editor-help"
              >{{ $t("送礼和日常佩戴标签决定商品在哪个主题展示。") }}</span
            ></el-form-item
          >
        </section>
        <section class="store-editor-section">
          <h2 class="editor-section-title">{{ $t("图文") }}</h2>
          <el-form-item :label='$t("商品主图")' prop="mainImage"
            ><ImageUploader
              v-model="form.mainImage"
              :multiple="false"
              :placeholder='$t("上传图片或粘贴图片链接")'
            /><span class="editor-help"
              >{{ $t("建议使用清晰的正方形图片，主体居中；支持 HTTPS 图片或站内图片路径。") }}</span
            ></el-form-item
          >
          <el-form-item :label='$t("商品介绍")'
            ><el-input
              v-model="form.description"
              type="textarea"
              :rows="6"
              :placeholder="$t('材质、尺寸、工艺及养护方式')"
              maxlength="2000"
              show-word-limit
          /></el-form-item>
        </section>
        <section class="store-editor-section">
          <h2 class="editor-section-title">{{ $t("价格与履约") }}</h2>
          <div class="editor-price-grid">
            <el-form-item :label='$t("售价（元）")' prop="price"
              ><el-input-number
                v-model="form.price"
                :min="0"
                :precision="2"
                :step="1"
                controls-position="right"
            /></el-form-item>
            <el-form-item :label='$t("参考价（元，选填）")'
              ><el-input-number
                v-model="form.marketPrice"
                :min="0"
                :precision="2"
                :step="1"
                controls-position="right"
            /></el-form-item>
            <el-form-item :label='$t("库存（件）")' prop="stock"
              ><el-input-number
                v-model="form.stock"
                :min="0"
                :precision="0"
                :step="1"
                controls-position="right"
            /></el-form-item>
            <el-form-item :label='$t("运费模板 ID")'
              ><el-input-number
                v-model="form.freightTemplateId"
                :min="0"
                :precision="0"
                controls-position="right"
            /></el-form-item>
          </div>
          <p class="editor-help">{{ $t("库存为零时，商城展示售罄并停止购买。") }}</p>
        </section>
        <div class="store-editor-actions">
          <el-button @click="handleCancel" data-quiet-action="cancel">{{ $t("取消") }}</el-button>
          <el-button type="primary" :loading="saving" :disabled="!detailReady" @click="handleSubmit">
            {{ $t(isEdit ? "保存修改" : "保存为草稿") }}
          </el-button>
        </div>
      </el-form>
      <aside class="store-preview-column" aria-labelledby="shop-product-preview">
        <div class="store-preview-heading">
          <h2 id="shop-product-preview" tabindex="-1">{{ $t("实时预览") }}</h2>
          <a class="editor-preview-jump" href="#shop-product-fields">{{ $t('返回编辑器') }}</a>
        </div>
        <article class="store-preview-product">
          <div class="store-preview-media">
            <el-image v-if="imageValid" :src="form.mainImage" fit="cover" :alt="$t(form.name)">
              <template #error><span class="store-preview-fallback">{{ $t("暂无图片") }}</span></template>
            </el-image>
            <span v-else class="store-preview-fallback">{{ $t("暂无图片") }}</span>
            <small v-if="form.stock <= 0">{{ $t("暂时售罄") }}</small>
            <small v-else-if="form.isExperience">{{ $t("体验商品") }}</small>
            <small v-else-if="tagList[0]">{{ $t(tagList[0]) }}</small>
          </div>
          <div class="store-preview-copy">
            <h3>{{ $t(form.name || "商品名称") }}</h3>
            <div>
              <strong>¥{{ $t(Number(form.price || 0).toFixed(2)) }}</strong>
              <del v-if="(form.marketPrice || 0) > form.price">¥{{ $t(Number(form.marketPrice).toFixed(2)) }}</del>
            </div>
          </div>
        </article>
        <p v-if="categoryName && detailReady" class="preview-details">
          <strong>{{ $t("所属分类") }}</strong> {{ $t(categoryName) }}
        </p>
        <p v-if="missingDetails.length && detailReady" class="preview-details">
          <strong>{{ $t("待完善资料") }}</strong> {{ missingDetails.map(label => $t(label)).join('、') }}
        </p>
        <a v-if="isEdit" :href="`/c/shop/${productId}`" target="_blank" rel="noopener" class="editor-live-link">
          {{ $t("打开顾客端商品详情") }}<el-icon class="wx-direction" aria-hidden="true"><TopRight /></el-icon>
        </a>
      </aside>
    </div>
  </div>
</template>
<style scoped>
.store-editor-layout {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 310px;
  gap: 26px;
  align-items: start;
}
.store-editor-form {
  min-width: 0;
  display: grid;
  gap: 24px;
}
.store-editor-section {
  padding-top: 16px;
  border-top: 1px solid var(--admin-border);
}
.editor-section-title,
.store-preview-heading h2 {
  margin: 0 0 16px;
  color: var(--admin-text);
  font: var(--type-weight-semibold) var(--type-size-card)/1.5 var(--font-serif);
  scroll-margin-top: 84px;
}
.editor-help {
  font-size: 12px;
  color: var(--text-light);
  line-height: 1.8;
  margin: 0;
}
.editor-help {
  display: block;
  margin-top: 8px;
}
.editor-price-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0 18px;
}
.editor-price-grid :deep(.el-input-number) {
  width: 100%;
}
.store-editor-actions {
  position: sticky;
  bottom: 0;
  z-index: 2;
  display: flex;
  justify-content: flex-end;
  align-items: center;
  gap: 12px;
  padding: 12px 0;
  border-top: 1px solid var(--admin-border-strong);
  background: var(--admin-bg);
}
.store-preview-column {
  position: sticky;
  top: 24px;
  min-width: 0;
  border-inline-start: 1px solid var(--admin-border);
  padding-inline-start: clamp(16px, 2.2vw, 32px);
}
.store-preview-heading { display: flex; justify-content: space-between; align-items: baseline; gap: 8px; }
.editor-preview-jump { display: none; }
.store-preview-product { margin: 0 0 16px; }
.store-preview-media {
  aspect-ratio: 1;
  position: relative;
  overflow: hidden;
  border-radius: var(--radius-sm);
  background: var(--admin-surface-muted);
}
.store-preview-media > .el-image { display: block; width: 100%; height: 100%; }
.store-preview-fallback {
  height: 100%;
  display: grid;
  place-items: center;
  font-size: var(--type-size-label);
  color: var(--admin-text-secondary);
}
.store-preview-media > small {
  position: absolute;
  top: 7px;
  left: 7px;
  max-width: calc(100% - 14px);
  padding: 3px 6px;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
  border-radius: var(--radius-sm);
  background: var(--admin-surface);
  color: var(--admin-text);
  font-size: var(--type-size-caption);
}
.store-preview-copy { padding: 10px 1px 12px; }
.store-preview-copy h3 {
  margin: 0 0 5px;
  overflow-wrap: anywhere;
  font: var(--type-weight-semibold) var(--type-size-card)/1.5 var(--font-serif);
}
.store-preview-copy > div { display: flex; gap: 8px; align-items: baseline; flex-wrap: wrap; }
.store-preview-copy strong {
  font-size: var(--type-size-body);
  color: var(--admin-text);
  font-variant-numeric: tabular-nums;
}
.store-preview-copy del { color: var(--admin-text-secondary); font-size: var(--type-size-caption); }
.preview-details {
  margin: 0;
  padding-block: 8px;
  border-top: 1px solid var(--admin-border);
  font-size: var(--type-size-label);
  line-height: 1.65;
  color: var(--admin-text-secondary);
  overflow-wrap: anywhere;
}
.preview-details strong { margin-inline-end: 6px; color: var(--admin-text); font-weight: var(--type-weight-medium); }
.editor-live-link, .editor-preview-jump { color: var(--admin-primary); font-size: var(--type-size-label); }
.editor-live-link { display: inline-flex; align-items: center; min-height: 44px; }
@media (max-width: 1100px) {
  .store-editor-layout {
    grid-template-columns: minmax(0, 1fr) 270px;
    gap: 18px;
  }
}
@media (max-width: 850px) {
  .store-editor-layout { grid-template-columns: minmax(0, 1fr); }
  .editor-preview-jump { display: inline-flex; align-items: center; min-height: 44px; }
  .store-preview-column {
    position: static;
    width: 100%;
    max-width: 400px;
    padding: 16px 0 0;
    border-inline-start: 0;
    border-top: 1px solid var(--admin-border-strong);
  }
}
@media (max-width: 420px) {
  .editor-price-grid { grid-template-columns: minmax(0, 1fr); }
}
</style>
