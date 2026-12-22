<script setup lang="ts">
import { ElMessage } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'

import AccountLogin from '../../../../packages/admin-ui/components/AccountLogin.vue'
import LoginLayout from '../../../../packages/admin-ui/components/LoginLayout.vue'
import {onMounted} from 'vue'

import {useRouter,useRoute} from 'vue-router'
import {useAuthStore} from '@/stores/auth'

const router=useRouter();const route=useRoute();const auth=useAuthStore()
onMounted(()=>{if(route.query.denied==='1')ElMessage.warning(uiText('该账号没有本管理台权限，请使用对应角色账号登录'))})
async function login(account:string,password:string,proof:{captchaId:string;captchaCode:string}){await auth.login(account,password,proof)}
function complete(){if(auth.roles.includes('temple_applicant')){router.replace('/onboarding');return;}const next=typeof route.query.redirect==='string'?route.query.redirect:'';router.replace(next.startsWith('/')&&!next.startsWith('//')&&!next.includes(String.fromCharCode(92))&&!next.startsWith('/login')?next:'/dashboard')}
</script>
<template>
  <LoginLayout identity="temple">
    <AccountLogin register-kind="temple" :login="login" @success="complete" />
  </LoginLayout>
</template>
