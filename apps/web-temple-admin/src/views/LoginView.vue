<script setup lang="ts">
import { ElMessage } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'

import WorkLoginPage from '../../../../packages/admin-ui/components/WorkLoginPage.vue'
import {onMounted} from 'vue'

import {useRouter,useRoute} from 'vue-router'
import {useAuthStore} from '@/stores/auth'

const router=useRouter();const route=useRoute();const auth=useAuthStore()
onMounted(()=>{if(route.query.denied==='1')ElMessage.warning(uiText('该账号没有本管理台权限，请使用对应角色账号登录'))})
async function login(account:string,password:string,proof:{captchaId:string;captchaCode:string}){await auth.login(account,password,proof)}
function complete(){if(auth.roles.includes('temple_applicant')){router.replace('/onboarding');return;}const next=typeof route.query.redirect==='string'?route.query.redirect:'';router.replace(next.startsWith('/')&&!next.startsWith('//')&&!next.includes(String.fromCharCode(92))&&!next.startsWith('/login')?next:'/dashboard')}
</script>
<template>
  <WorkLoginPage temple :login="login" @success="complete">
    <h1>{{ $t('问玄东方') }}</h1>
    <p>{{ $t('寺院管理台') }}</p>
  </WorkLoginPage>
</template>
