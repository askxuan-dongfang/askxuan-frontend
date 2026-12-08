<script setup lang="ts">
import { ElMessageBox } from '@/i18n'
import { t as uiText, translate } from '../../../../packages/localization/language'

import { adminWorkspaces, activeWorkspacePath, workspaceForPath, workspaceItemForPath } from '../../../../packages/admin-ui/workspaces'
import BrandLogo from '../../../../packages/admin-ui/components/BrandLogo.vue'
import AppearanceSelector from '../../../../packages/admin-ui/components/AppearanceSelector.vue'
import { computed, ref, watch } from 'vue'
import { useAdminNavigation } from '../../../../packages/admin-ui/navigation'
import { useRoute, useRouter } from 'vue-router'

import { canAccessRoute, defaultRoute } from '@/router/access'
import { useAuthStore } from '@/stores/auth'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const { collapsed, mobile, drawerOpen, sidebarRef, toggleRef, toggleNavigation, closeNavigation } = useAdminNavigation(() => route.fullPath)

const menuGroups = computed(() => adminWorkspaces.map(group => ({ ...group, children: group.children.filter(item => canAccessRoute(router.resolve(item.path), auth.roles, auth.access)) })).filter(group => group.children.length))
const menuSearch = ref('')
const searchTerm = computed(() => mobile.value ? menuSearch.value.trim().toLowerCase() : '')
const matchingPages = computed(() => menuGroups.value.flatMap(group => group.children.filter(item =>
  !item.pending && [group.title, item.title].some(title =>
    title.toLowerCase().includes(searchTerm.value) || translate(title, 'zh-Hant').toLowerCase().includes(searchTerm.value)
  )
)))
watch(drawerOpen, open => { if (!open) menuSearch.value = '' })
const homePath = computed(() => defaultRoute(auth.roles, auth.access))
const activeMenu = computed(() => activeWorkspacePath(route.path))
const pageWorkspace = computed(() => workspaceForPath(route.path))
const pageList = computed(() => workspaceItemForPath(route.path))
const avatarText = computed(() => (auth.userInfo?.nickname || '管').slice(0, 1))
const pageParent = computed(() => pageWorkspace.value?.title || '平台管理台')
const listLink = computed(() => {
  const item = pageList.value
  return item && item.path !== route.path && item.title !== pageParent.value ? item : undefined
})
const navigationLabel = computed(() => {
  if (mobile.value) return drawerOpen.value ? '关闭主导航' : '打开主导航'
  return collapsed.value ? '展开主导航' : '收起主导航'
})

async function onCommand(cmd: string) {
  if (cmd === 'logout') {
    try {
      await ElMessageBox.confirm(uiText('确定要退出登录吗？'), uiText('退出登录'), {
        confirmButtonText: uiText('退出'),
        cancelButtonText: uiText('取消'),
        type: 'warning'
      })
      auth.logout()
      await router.push('/login')
    } catch {
      // 用户取消。
    }
  } else if (cmd === 'dashboard') {
    await router.push(homePath.value)
  }
}


</script>

<template>
  <div
    class="ax-admin-shell"
    :class="{ 'is-collapsed': collapsed && !mobile, 'is-drawer-open': drawerOpen }"
  >
    <button class="ax-admin-overlay" type="button" :aria-label='$t("关闭导航")' tabindex="-1" :aria-hidden="!drawerOpen" @click="closeNavigation"></button>

    <aside id="admin-navigation" ref="sidebarRef" class="ax-admin-sidebar" tabindex="-1" :role="mobile && drawerOpen ? 'dialog' : undefined" :aria-modal="mobile && drawerOpen ? true : undefined" :aria-hidden="mobile && !drawerOpen ? true : undefined" :inert="mobile && !drawerOpen" :aria-label='$t("平台管理台主导航")'>
      <div class="ax-admin-logo">
        <BrandLogo class="ax-admin-logo__image" identity="platform" :label='$t("问玄东方统一运营管理台")' />
        <div class="ax-admin-logo__copy">
          <div class="ax-admin-logo__title">{{ $t(mobile ? '平台管理台' : '问玄东方') }}</div>
          <div v-if="!mobile" class="ax-admin-logo__subtitle">{{ $t("统一运营管理台") }}</div>
        </div>
        <button v-if="mobile" class="ax-admin-sidebar__close" type="button" :aria-label='$t("关闭主导航")' @click="closeNavigation">
          <el-icon :size="20" aria-hidden="true"><Close /></el-icon>
        </button>
      </div>

      <div v-if="mobile" class="platform-nav-search">
        <el-input v-model="menuSearch" clearable :placeholder='$t("关键词")' :aria-label='$t("关键词")'>
          <template #prefix><el-icon aria-hidden="true"><Search /></el-icon></template>
        </el-input>
      </div>

      <el-menu
        :default-active="activeMenu"
        :collapse="collapsed && !mobile"
        :collapse-transition="false"
        background-color="transparent"
        :text-color="mobile ? 'var(--admin-text-secondary)' : '#C5B097'"
        :active-text-color="mobile ? 'var(--admin-text)' : '#F5E0D6'"
        router
        unique-opened
        class="ax-admin-menu"
        @select="(path: string) => path === route.fullPath && closeNavigation()"
      >
        <template v-if="searchTerm">
          <el-menu-item v-for="item in matchingPages" :key="item.path" :index="item.path"
            :aria-current="activeMenu === item.path ? 'page' : undefined">{{ $t(item.title) }}</el-menu-item>
          <li v-if="!matchingPages.length" role="presentation" class="platform-nav-empty">
            <span role="status">{{ $t("当前筛选无结果") }}</span>
          </li>
        </template>
        <template v-else>
          <template v-for="group in menuGroups" :key="group.title">
            <el-menu-item v-if="group.direct" :index="group.children[0].path" :aria-current="activeMenu === group.children[0].path ? 'page' : undefined">
              <el-icon><component :is="group.icon" /></el-icon>
              <template #title>{{ $t(group.title) }}</template>
            </el-menu-item>
            <el-sub-menu v-else :index="group.title">
              <template #title>
                <el-icon><component :is="group.icon" /></el-icon>
                <span>{{ $t(group.title) }}</span>
              </template>
              <el-menu-item v-for="item in group.children" :key="item.path" :index="item.pending ? `pending:${group.title}` : item.path"
                :disabled="item.pending" :aria-current="activeMenu === item.path ? 'page' : undefined">
                {{ $t(item.title) }}
              </el-menu-item>
            </el-sub-menu>
          </template>
        </template>
      </el-menu>

      <AppearanceSelector v-if="mobile" class="platform-drawer-preferences" />
      <div v-else class="ax-admin-version">{{ $t("统一运营管理台") }}</div>
    </aside>

    <section class="ax-admin-content" :inert="mobile && drawerOpen">
      <header class="ax-admin-header">
        <div class="ax-admin-header__left">
          <button
            ref="toggleRef"
            class="ax-admin-nav-toggle"
            aria-controls="admin-navigation"
            type="button"
            :aria-label="$t(navigationLabel)"
            :aria-expanded="mobile ? drawerOpen : !collapsed"
            @click="toggleNavigation"
          >
            <span v-if="mobile" class="platform-menu-icon" aria-hidden="true"></span>
            <el-icon v-else :size="20" aria-hidden="true">
              <Expand v-if="collapsed" />
              <Fold v-else />
            </el-icon>
          </button>
          <div>
            <nav class="ax-admin-header__eyebrow" :aria-label="$t('面包屑')">
              <router-link v-if="mobile && listLink" :to="listLink.path" class="platform-header-back">
                <el-icon aria-hidden="true"><ArrowLeft /></el-icon>
                <span>{{ $t(listLink.title) }}</span>
              </router-link>
              <template v-else>
                <span>{{ $t(pageParent) }}</span>
                <template v-if="listLink"> / <router-link :to="listLink.path">{{ $t(listLink.title) }}</router-link></template>
              </template>
            </nav>
          </div>
        </div>

        <div class="ax-admin-header__right">
          <AppearanceSelector v-if="!mobile" />
          <el-dropdown :trigger="mobile ? 'click' : 'hover'" @command="onCommand">
            <button class="ax-admin-user" type="button" :aria-label="auth.userInfo?.nickname || $t('管理员')">
              <el-avatar :size="32" :src="auth.userInfo?.avatar">{{ $t(avatarText) }}</el-avatar>
              <span class="layout__user-name">{{ auth.userInfo?.nickname || $t('管理员') }}</span>
              <el-icon><ArrowDown /></el-icon>
            </button>
            <template #dropdown>
              <el-dropdown-menu>
                <el-dropdown-item command="dashboard">{{ $t("返回总览") }}</el-dropdown-item>
                <el-dropdown-item divided command="logout">{{ $t("退出登录") }}</el-dropdown-item>
              </el-dropdown-menu>
            </template>
          </el-dropdown>
        </div>
      </header>

      <main class="ax-admin-main">
        <router-view v-slot="{ Component }">
          <transition name="page" mode="out-in">
            <component :is="Component" />
          </transition>
        </router-view>
      </main>
    </section>
  </div>
</template>

<style scoped>
.ax-admin-header__eyebrow a{color:inherit;text-underline-offset:3px}.ax-admin-menu .el-menu-item.is-disabled{height:auto;min-height:44px;line-height:1.5;white-space:normal;padding-top:12px;padding-bottom:12px;opacity:.7}


.ax-admin-user {
  padding: 4px 6px;
  background: transparent;
  border: 0;
  border-radius: 8px;
}

.ax-admin-user:hover {
  background: var(--admin-surface-hover);
}

@media (max-width: 991px) {
  .ax-admin-header {
    display: flex;
    height: 56px;
    min-height: 56px;
    padding: 0 12px;
    gap: 8px;
    align-items: center;
    background: var(--admin-surface);
    backdrop-filter: none;
  }
  .ax-admin-header__left, .ax-admin-header__right { width: auto; gap: 8px; }
  .ax-admin-header__right :deep(.ax-preferences) { display: none; }
  .ax-admin-header__eyebrow {
    overflow: hidden;
    color: var(--admin-text);
    font-size: var(--type-size-body);
    font-weight: var(--type-weight-semibold);
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .ax-admin-nav-toggle { width: 44px; height: 44px; flex-basis: 44px; color: var(--admin-text); }
  .platform-menu-icon { width: 18px; height: 2px; background: currentColor; box-shadow: 0 -5px currentColor, 0 5px currentColor; }
  .ax-admin-user { min-width: 44px; min-height: 44px; justify-content: center; }
  .ax-admin-user :deep(.el-avatar) { background: var(--admin-surface-muted); color: var(--admin-text); }
  .ax-admin-user > .el-icon, .layout__user-name { display: none; }
  .platform-header-back { display: flex; align-items: center; gap: 6px; min-height: 44px; text-decoration: none; }
  .platform-header-back span { overflow: hidden; text-overflow: ellipsis; }
  .platform-header-back .el-icon { flex: none; }
  .ax-admin-overlay { background: rgb(16 24 20 / 52%); backdrop-filter: none; }
  .ax-admin-sidebar {
    --admin-sidebar-text: var(--admin-text-secondary);
    --admin-sidebar-title: var(--admin-text);
    --admin-sidebar-active: var(--el-color-primary-light-9);
    width: min(340px, calc(100vw - 28px)) !important;
    max-width: none;
    background: var(--admin-surface);
    border-right: 1px solid var(--admin-border);
  }
  .ax-admin-logo {
    height: auto;
    min-height: 60px;
    padding: max(8px, env(safe-area-inset-top)) 12px 8px 16px;
    border-bottom-color: var(--admin-border);
  }
  .ax-admin-logo__image { width: 28px; height: 28px; flex-basis: 28px; }
  .ax-admin-logo__title { font: 650 17px/1.3 var(--font-sans); }
  .ax-admin-sidebar__close {
    width: 44px;
    height: 44px;
    flex: none;
    margin: 0 0 0 auto;
    padding: 0;
    display: grid;
    place-items: center;
    color: var(--admin-text-secondary);
  }
  .platform-nav-search { margin: 12px 16px 4px; }
  .platform-nav-search :deep(.el-input__inner) { font-size: 16px; }
  .platform-nav-empty { padding: 16px; color: var(--admin-text-secondary); font-size: 14px; }
  .ax-admin-menu { overscroll-behavior-y: contain; padding: 4px 12px; }
  .ax-admin-menu :deep(:is(.el-menu-item, .el-sub-menu__title)) {
    min-height: 46px;
    border-radius: 6px;
    font-size: 15px;
  }
  .platform-drawer-preferences {
    flex: none;
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    padding: 10px 12px max(12px, env(safe-area-inset-bottom));
    border-top: 1px solid var(--admin-border);
  }
  .platform-drawer-preferences :deep(.ax-appearance) {
    display: grid;
    grid-template-columns: auto minmax(0, 1fr);
    min-width: 0;
    column-gap: 6px;
    padding: 6px 8px 0;
  }
  .platform-drawer-preferences :deep(.ax-appearance > span) { display: inline; }
  .platform-drawer-preferences :deep(.ax-appearance select) {
    grid-column: 1 / -1;
    width: 100%;
    min-width: 0;
    max-width: none;
    min-height: 44px;
    font-size: 16px;
  }
}
</style>
