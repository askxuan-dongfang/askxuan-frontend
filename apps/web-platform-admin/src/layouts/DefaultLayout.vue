<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'

import { adminWorkspaces, activeWorkspacePath, workspaceForPath, workspaceItemForPath } from '../../../../packages/admin-ui/workspaces'
import AdminMenu from '../../../../packages/admin-ui/components/AdminMenu.vue'
import BrandLogo from '../../../../packages/admin-ui/components/BrandLogo.vue'
import AppearanceSelector from '../../../../packages/admin-ui/components/AppearanceSelector.vue'
import { computed, ref } from 'vue'
import MyWorkAccount from '../../../../packages/admin-ui/components/MyWorkAccount.vue'
import { useAdminNavigation } from '../../../../packages/admin-ui/navigation'
import { useRoute, useRouter } from 'vue-router'

import { canAccessRoute, defaultRoute } from '@/router/access'
import { useAuthStore } from '@/stores/auth'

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

const menuGroups = computed(() => adminWorkspaces.map(group => ({ ...group, children: group.children.filter(item => canAccessRoute(router.resolve(item.path), auth.roles, auth.access)) })).filter(group => group.children.length))
const homePath = computed(() => defaultRoute(auth.roles, auth.access))
const shopWorkspace = computed(() => homePath.value === '/commerce/dashboard')
const activeMenu = computed(() => activeWorkspacePath(route.path))
const pageWorkspace = computed(() => workspaceForPath(route.path))
const pageList = computed(() => workspaceItemForPath(route.path))
const avatarText = computed(() => (auth.userInfo?.nickname || '管').slice(0, 1))
const pageParent = computed(() => pageWorkspace.value?.title || '平台管理台')
const listLink = computed(() => {
  const item = pageList.value
  if (!item || item.path === route.path || item.title === pageParent.value || pageParent.value === 'AI 开发中心') return
  const previous = router.options.history.state.back
  if (mobile.value && typeof previous === 'string' && previous.startsWith(item.path + '?')) return { ...item, path: previous }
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
          <div class="ax-admin-logo__title">{{ $t(mobile ? (shopWorkspace ? '商城运营中心' : '平台管理台') : '问玄东方') }}</div>
          <div v-if="!mobile" class="ax-admin-logo__subtitle">{{ $t("统一运营管理台") }}</div>
        </div>
        <button v-if="mobile" class="ax-admin-sidebar__close" type="button" :aria-label='$t("关闭主导航")' @click="closeNavigation">
          <el-icon :size="20" aria-hidden="true"><Close /></el-icon>
        </button>
      </div>

      <AdminMenu :groups="menuGroups" :active="activeMenu" :mobile="mobile" :open="drawerOpen" :collapsed="collapsed"
        @select="path => path === route.fullPath && closeNavigation()" />

      <AppearanceSelector v-if="mobile" class="ax-admin-drawer-preferences" />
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
            <span v-if="mobile" class="ax-admin-menu-icon" aria-hidden="true"></span>
            <el-icon v-else :size="20" aria-hidden="true">
              <Expand v-if="collapsed" />
              <Fold v-else />
            </el-icon>
          </button>
          <div>
            <nav class="ax-admin-header__eyebrow" :aria-label="$t('面包屑')">
              <router-link v-if="mobile && listLink" :to="listLink.path" class="ax-admin-header-back">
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
                <el-dropdown-item @click="accountOpen = true">{{ $t('我的账号') }}</el-dropdown-item>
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
        <router-view v-slot="{ Component }">
          <transition name="page" :mode="mobile ? undefined : 'out-in'" :css="!mobile">
            <component :is="Component" />
          </transition>
        </router-view>
      </main>
    </section>
  </div>
</template>

<style scoped>
.ax-admin-header__eyebrow a { color: inherit; text-underline-offset: 3px; }


.ax-admin-user {
  padding: 4px 6px;
  background: transparent;
  border: 0;
  border-radius: 8px;
}

.ax-admin-user:hover {
  background: var(--admin-surface-hover);
}
</style>
