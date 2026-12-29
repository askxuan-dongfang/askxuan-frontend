<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'

import { adminWorkspaces, shopWorkspaces, activeWorkspacePath } from '../../../../packages/admin-ui/workspaces'
import AdminMenu from '../../../../packages/admin-ui/components/AdminMenu.vue'
import BrandLogo from '../../../../packages/admin-ui/components/BrandLogo.vue'
import AppearanceSelector from '../../../../packages/admin-ui/components/AppearanceSelector.vue'
import { computed, provide, ref } from 'vue'
import MyWorkAccount from '../../../../packages/admin-ui/components/MyWorkAccount.vue'
import { useAdminNavigation } from '../../../../packages/admin-ui/navigation'
import { useRoute, useRouter } from 'vue-router'

import { platformGroups, platformItem, type PlatformItem } from '@/router/platformMenu'
import WorkspaceTabs from '@/components/WorkspaceTabs.vue'
import { canAccessRoute, defaultRoute } from '@/router/access'
import { useAuthStore } from '@/stores/auth'

provide('adminPageBar', true)
const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const accountOpen = ref(false)
function finishRecovery() {
  accountOpen.value = false
  ElMessage.success(uiText('密码已更新，请重新登录'))
  auth.logout()
  void router.replace('/login')
}
const { collapsed, mobile, drawerOpen, sidebarRef, toggleRef, toggleNavigation, closeNavigation } = useAdminNavigation(() => route.fullPath)

const homePath = computed(() => defaultRoute(auth.roles, auth.access))
const shopWorkspace = computed(() => homePath.value === '/commerce/dashboard')
const identity = computed(() => shopWorkspace.value ? '商城运营中心'
  : auth.roles.includes('platform_super') ? '平台管理台'
  : auth.roles.includes('platform_service') ? '平台客服' : '统一运营管理台')
const platform = computed(() => auth.roles.includes('platform_super'))
const permitted = ({ path }: { path: string }) => canAccessRoute(router.resolve(path), auth.roles, auth.access)
const menuGroups = computed(() => {
  const groups = platform.value ? platformGroups : shopWorkspace.value ? shopWorkspaces : adminWorkspaces
  return groups.map(group => ({
    ...group,
    children: group.children.filter(permitted).map((item: PlatformItem) =>
      ({ ...item, pages: item.pages?.filter(permitted), shortcuts: item.shortcuts?.filter(permitted) }))
  })).filter(group => group.children.length)
})
const current = computed(() => platform.value ? platformItem(route.path) : undefined)
const activeMenu = computed(() => {
  const list = activeWorkspacePath(route.path)
  return current.value?.path ?? (platform.value ? platformItem(list)?.path : undefined) ?? list
})
const pageWorkspace = computed(() => menuGroups.value.find(g => g.children.some(item => item.path === activeMenu.value)))
const pageList = computed(() => pageWorkspace.value?.children.find(item => item.path === activeMenu.value))
const avatarText = computed(() => (auth.userInfo?.nickname || '管').slice(0, 1))
const pageParent = computed(() => pageWorkspace.value?.title || (route.path === '/marketing/growth' ? '运营中心' : identity.value))
const listLink = computed(() => {
  const item = pageList.value
  if (!item || current.value || item.path === route.path || item.title === pageParent.value || pageParent.value === 'AI 开发中心') return
  const previous = router.options.history.state.back
  if (typeof previous === 'string' && previous.startsWith(item.path + '?')) return { ...item, path: previous }
  return item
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
        <BrandLogo class="ax-admin-logo__image" :identity="shopWorkspace ? 'shop' : 'platform'" :label='$t("问玄东方统一运营管理台")' />
        <div class="ax-admin-logo__copy">
          <div class="ax-admin-logo__title">{{ $t(mobile ? identity : '问玄东方') }}</div>
          <div v-if="!mobile" class="ax-admin-logo__subtitle">{{ $t(identity) }}</div>
        </div>
        <button v-if="mobile" class="ax-admin-sidebar__close" type="button" :aria-label='$t("关闭主导航")' @click="closeNavigation">
          <el-icon :size="20" aria-hidden="true"><Close /></el-icon>
        </button>
      </div>

      <AdminMenu :groups="menuGroups" :active="activeMenu" :mobile="mobile" :open="drawerOpen" :collapsed="collapsed"
        @select="path => path === route.fullPath && closeNavigation()" />

      <AppearanceSelector v-if="mobile" class="ax-admin-drawer-preferences" />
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
            <span v-if="mobile" class="ax-admin-menu-icon" aria-hidden="true"></span>
            <el-icon v-else :size="20" aria-hidden="true">
              <Expand v-if="collapsed" />
              <Fold v-else />
            </el-icon>
          </button>
          <span v-if="!mobile && pageWorkspace && pageWorkspace.title !== pageList?.title" class="ax-context-group">
            {{ $t(pageWorkspace.title) }}
          </span>
          <router-link v-if="listLink" :to="listLink.path" class="ax-admin-header-back"
            :title="$t(listLink.title)" :aria-label="$t('返回') + ' ' + $t(listLink.title)">
            <el-icon aria-hidden="true"><ArrowLeft /></el-icon>
            <span v-if="!mobile">{{ $t(listLink.title) }}</span>
          </router-link>
          <div class="ax-admin-page-name">
            <div id="admin-page-heading" />
            <span class="ax-page-fallback">{{ $t(pageList?.title || pageParent) }}</span>
          </div>
          <WorkspaceTabs v-if="current && pageList?.pages?.length && pageParent !== 'AI 开发中心'" :items="pageList.pages" :label="pageList.title" />
        </div>

        <div class="ax-admin-header__right">
          <AppearanceSelector v-if="!mobile" />
          <el-dropdown trigger="click" @command="onCommand">
            <button class="ax-admin-user" type="button" :aria-label="auth.userInfo?.nickname || $t('管理员')">
              <el-avatar :size="32" :src="auth.userInfo?.avatar">{{ $t(avatarText) }}</el-avatar>
              <span class="layout__user-name">{{ auth.userInfo?.nickname || $t('管理员') }}</span>
              <el-icon><ArrowDown /></el-icon>
            </button>
            <template #dropdown>
              <el-dropdown-menu>
                <el-dropdown-item @click="accountOpen = true">{{ $t('我的账号') }}</el-dropdown-item>
                <el-dropdown-item v-if="menuGroups.length" command="dashboard">{{ $t("返回工作台") }}</el-dropdown-item>
                <el-dropdown-item divided command="logout">{{ $t("退出登录") }}</el-dropdown-item>
              </el-dropdown-menu>
            </template>
          </el-dropdown>
        </div>
        <MyWorkAccount v-model="accountOpen" :workspace="shopWorkspace ? '商城管理台' : '平台管理台'"
          :nickname="auth.userInfo?.nickname" :avatar="auth.userInfo?.avatar" :account="auth.userInfo?.mobile"
          @recovered="finishRecovery" />
      </header>

      <main class="ax-admin-main">
        <WorkspaceTabs v-if="current && pageList?.pages?.length && pageParent === 'AI 开发中心'"
          inline :items="pageList.pages" :label="pageList.title" />
        <router-view :key="route.name === 'PlatformPointsOrders' || route.name === 'PlatformSummary' ? route.name : undefined" />
      </main>
    </section>
  </div>
</template>
