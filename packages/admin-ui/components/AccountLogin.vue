<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, useId } from 'vue'

export type LoginAction = (account: string, password: string, proof: { captchaId: string; captchaCode: string }) => Promise<unknown>
const props = defineProps<{ login?: LoginAction; registerKind?: 'temple'; recoveryOnly?: boolean }>()
const emit = defineEmits<{ success: []; recovered: []; cancel: []; pending: [busy: boolean] }>()
type Mode = 'login' | 'reset' | 'register'
const id = useId()
const mode = ref<Mode>(props.recoveryOnly ? 'reset' : 'login')
const account = ref(''), password = ref(''), email = ref(''), username = ref('')
const code = ref(''), human = ref(''), agreed = ref(false), visible = ref(false)
const error = ref(''), notice = ref(''), captchaError = ref('')
const operation = ref<'send' | 'submit'>()
const busy = computed(() => !!operation.value)
const action = computed(() => mode.value === 'login' ? '登录' : mode.value === 'register' ? '注册寺院入驻账号' : '重置密码')
const captcha = ref<{ id: string; image: string }>()
const emailInput = ref<HTMLInputElement>(), pictureInput = ref<HTMLInputElement>()
const options = ref<{ emailEnabled: boolean; agreementVersion: string }>()
const optionsError = ref(false)
const remaining = ref(0)
let generation = 0, interval: ReturnType<typeof setInterval> | undefined

async function call<T>(path: string, body?: unknown): Promise<T> {
  const response = await fetch('/api/v1/auth/' + path, {
    method: body ? 'POST' : 'GET', headers: { 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined, cache: 'no-store'
  })
  const result = await response.json()
  if (!response.ok || result.code !== 0) throw new Error(result.message || '认证服务暂不可用')
  return result.data
}
async function loadOptions() {
  optionsError.value = false
  try { options.value = await call('options') }
  catch { optionsError.value = true }
}
async function reload() {
  const request = ++generation
  human.value = ''
  captcha.value = undefined
  captchaError.value = ''
  try {
    const result = await call<{ id: string; image: string }>('captcha')
    if (request === generation) captcha.value = result
  } catch {
    if (request === generation) captchaError.value = '验证码加载失败'
  }
}
function switchMode(next: Mode) {
  if (busy.value || next === mode.value) return
  if (mode.value === 'login' && account.value.includes('@')) email.value = account.value
  mode.value = next
  code.value = password.value = error.value = notice.value = ''
  agreed.value = visible.value = false
  void reload()
}
function proof() {
  if (!captcha.value || human.value.length !== 5) throw new Error('请输入图片验证码')
  return { captchaId: captcha.value.id, captchaCode: human.value }
}
async function process(kind: 'send' | 'submit') {
  if (busy.value) return
  if (kind === 'send' && (!emailInput.value?.reportValidity() || !pictureInput.value?.reportValidity())) return
  operation.value = kind
  emit('pending', true)
  error.value = notice.value = ''
  let leaving = false
  try {
    if (kind === 'send') {
      const result = await call<{ retryAfter: number; message: string }>('email/code', {
        domain: 'admin', purpose: mode.value === 'register' ? 'temple_register' : 'reset', email: email.value, ...proof()
      })
      notice.value = result.message
      const until = Date.now() + result.retryAfter * 1000
      remaining.value = result.retryAfter
      clearInterval(interval)
      interval = setInterval(() => {
        remaining.value = Math.max(0, Math.ceil((until - Date.now()) / 1000))
        if (!remaining.value) clearInterval(interval)
      }, 1000)
      return
    }
    if (mode.value === 'login') {
      if (!props.login) return
      await props.login(account.value.trim(), password.value, proof())
      leaving = true
      emit('success')
      return
    }
    if (mode.value === 'register') {
      if (!agreed.value || !props.registerKind) throw new Error('请阅读并同意账号协议')
      const registered = await call<{ accessToken: string }>('work/register', {
        kind: 'temple', email: email.value, username: username.value, password: password.value,
        code: code.value, agreementVersion: options.value?.agreementVersion, ...proof()
      })
      await call('logout', { accessToken: registered.accessToken })
      notice.value = '账号已创建，请登录后填写寺院入驻资料'
    } else {
      await call('password/reset', { domain: 'admin', email: email.value, password: password.value, code: code.value, ...proof() })
      if (props.recoveryOnly) {
        leaving = true
        emit('recovered')
        return
      }
      notice.value = '密码已更新，请重新登录'
    }
    account.value = email.value
    mode.value = 'login'
    password.value = code.value = ''
    visible.value = agreed.value = false
  } catch (e) {
    error.value = e instanceof Error ? e.message : '操作失败'
  } finally {
    operation.value = undefined
    emit('pending', false)
    if (!leaving) {
      void reload()
      if (kind === 'send') await nextTick(() => pictureInput.value?.focus())
    }
  }
}
onMounted(() => { void loadOptions(); void reload() })
onBeforeUnmount(() => { generation++; clearInterval(interval) })
</script>
<template>
  <div class="work-login">
    <nav v-if="registerKind && !recoveryOnly && mode !== 'reset'" :aria-label="$t('认证方式')">
      <button type="button" :aria-pressed="mode==='login'" :disabled="busy" @click="switchMode('login')">{{ $t('账号登录') }}</button>
      <button type="button" :aria-pressed="mode==='register'" :disabled="busy" @click="switchMode('register')">{{ $t('注册账号 · 申请寺院入驻') }}</button>
    </nav>
    <h2 v-else-if="!recoveryOnly">{{ $t(mode === 'reset' ? '找回密码' : '账号登录') }}</h2>
    <form :key="mode" class="identity-form" :aria-busy="busy" @submit.prevent="process('submit')">
      <label v-if="mode==='login'">{{ $t('邮箱／用户名') }}
        <input v-model="account" autocomplete="username" autocapitalize="none" :spellcheck="false" :disabled="busy" required maxlength="254" />
      </label>
      <label v-else>{{ $t(mode === 'register' ? '本人邮箱' : '已验证邮箱') }}
        <input ref="emailInput" v-model="email" type="email" autocomplete="email" autocapitalize="none" :disabled="busy" required maxlength="254" @input="code=''; notice=''" />
      </label>
      <label v-if="mode==='register'">{{ $t('用户名') }}
        <input v-model="username" :aria-label="$t('用户名')" pattern="[a-z][a-z0-9_]{3,31}" maxlength="32" autocomplete="username" autocapitalize="none" :disabled="busy" required />
        <small>{{ $t('4–32 位小写字母、数字或下划线，以字母开头') }}</small>
      </label>
      <div class="work-entry">
        <div class="work-caption">
          <label :for="id + '-pass'">{{ $t(mode==='reset' ? '新密码' : '密码') }}</label>
          <button v-if="mode==='login'" type="button" :disabled="busy" @click="switchMode('reset')">{{ $t('忘记密码') }}</button>
        </div>
        <div class="work-password">
          <input :id="id + '-pass'" v-model="password" :type="visible?'text':'password'" :autocomplete="mode==='login'?'current-password':'new-password'"
            :minlength="mode==='login'?1:12" maxlength="128" :spellcheck="false" autocapitalize="none" :disabled="busy" required />
          <button type="button" :aria-controls="id+'-pass'" :aria-label="$t(visible ? '隐藏密码' : '显示密码')" :disabled="busy" @pointerdown.prevent @click="visible = !visible">
            <svg width="20" height="20" viewBox="0 0 24 24" stroke="currentColor" fill="none" stroke-width="1.7" stroke-linecap="round" aria-hidden="true">
              <path d="M2 12Q12-3 22 12Q12 27 2 12Z"/><circle cx="12" cy="12" r="3"/><path v-if="visible" d="M4 4L20 20"/>
            </svg>
          </button>
        </div>
        <small v-if="mode!=='login'">{{ $t('12–128 个字符，可使用密码管理器生成') }}</small>
      </div>
      <div class="work-entry">
        <label :for="id+'-human'">{{ $t('图片验证码') }}</label>
        <div class="identity-code">
          <input :id="id+'-human'" ref="pictureInput" v-model="human" inputmode="numeric" pattern="[0-9]{5}" :placeholder="$t('5 位数字')" autocomplete="off" maxlength="5" :disabled="busy" required />
          <button type="button" :aria-label="$t('更换图片验证码')" :title="$t('更换图片验证码')" :disabled="busy" @click="reload">
            <img v-if="captcha" :src="captcha.image" :alt="$t('五位数字验证码，点击更换')" />
            <span v-else>{{ $t(captchaError ? '重试' : '正在加载…') }}</span>
          </button>
        </div>
        <p v-if="captchaError" role="alert">{{ $t(captchaError) }}</p>
      </div>
      <div v-if="mode!=='login'" class="work-entry">
        <label :for="id+'-mail'">{{ $t('邮箱验证码') }}</label>
        <div class="identity-code">
          <input :id="id+'-mail'" v-model="code" inputmode="numeric" autocomplete="one-time-code" :placeholder="$t('6 位数字')" pattern="[0-9]{6}" maxlength="6" required :disabled="busy" />
          <button type="button" :disabled="busy||remaining>0||!options?.emailEnabled||!captcha" @click="process('send')">
            {{ operation==='send' ? $t('发送中…') : remaining ? remaining + $t(' 秒后重发') : $t('发送验证码') }}
          </button>
        </div>
        <small v-if="remaining">{{ $t('发送后图片验证码会更新；提交前请输入新图片中的数字') }}</small>
      </div>
      <div v-if="mode==='register'" class="work-agreement">
        <label><input v-model="agreed" type="checkbox" :disabled="busy" required />{{ $t('我已阅读并同意') }}</label>
        <details><summary>{{ $t('账号协议与隐私说明') }}</summary><p>{{ $t('请使用本人邮箱注册，经办人应获得寺院授权。申请资料仅用于入驻审核，审核通过前不开放寺院业务权限；密码以哈希保存。') }}</p></details>
      </div>
      <p v-if="error" role="alert">{{ $t(error) }}</p>
      <p v-if="notice" role="status">{{ $t(notice) }}</p>
      <p v-if="optionsError && mode!=='login'" role="alert">{{ $t('认证服务暂不可用') }} <button type="button" @click="loadOptions">{{ $t('重试') }}</button></p>
      <p v-if="mode!=='login' && options && !options.emailEnabled" role="status">{{ $t('邮件找回暂未开放，请联系管理员。') }}</p>
      <button class="identity-primary" type="submit" :disabled="busy||!captcha||(mode!=='login'&&!options?.emailEnabled)">
        {{ $t(operation==='submit' ? '正在处理…' : action) }}
      </button>
      <button v-if="mode!=='login'" type="button" :disabled="busy" @click="recoveryOnly ? emit('cancel') : switchMode('login')">
        {{ $t(recoveryOnly ? '返回' : '返回登录') }}
      </button>
      <small v-else-if="!registerKind">{{ $t('平台工作账户由管理员开通。') }}</small>
    </form>
  </div>
</template>
<style scoped>
.work-login { color:var(--wx-ink); min-width:0; }
h2 { font:var(--wx-heading); margin:0 0 22px; }
nav,.work-caption,.work-agreement { display:flex; align-items:center; gap:0 12px; }
nav { margin-bottom:18px; border-bottom:1px solid var(--wx-rule); gap:18px; }
button,summary { min-height:44px; padding:0; border:0; color:var(--wx-jade); background:none; font:var(--wx-body); cursor:pointer; }
nav button { color:var(--wx-secondary); border-bottom:2px solid transparent; }
nav button[aria-pressed=true] { border-color:var(--wx-gold); font:var(--wx-control); color:var(--wx-ink); }
.identity-form,.work-entry,.identity-form label { display:grid; grid-template-columns:minmax(0,1fr); min-width:0; gap:6px; font:var(--wx-body); }
.identity-form { gap:16px; }
.identity-form input:not([type=checkbox]) { box-sizing:border-box; width:100%; min-width:0; padding:10px 12px; min-height:48px; font:var(--wx-body); border:1px solid var(--wx-rule); border-radius:var(--wx-corner); color:var(--wx-ink); background:var(--wx-field); }
.work-caption { justify-content:space-between; }
.work-caption button { font:var(--wx-label); margin-block:-10px; }
.work-password { position:relative; }
.work-password input:not([type=checkbox]) { padding-right:50px; }
.work-password button { display:grid; place-items:center; position:absolute; top:0; right:0; width:48px; height:100%; color:var(--wx-secondary); }
.identity-code { display:grid; grid-template-columns:minmax(0,1fr) min(45%,148px); gap:10px; }
.identity-code button { border:1px solid var(--wx-rule); border-radius:var(--wx-corner); background:var(--wx-active-bg); overflow:hidden; }
.identity-code img { display:block; height:46px; width:100%; object-fit:contain; }
.work-agreement { flex-wrap:wrap; }
.work-agreement label { display:flex; align-items:center; min-height:44px; font:var(--wx-note); }
.work-agreement input[type=checkbox] { min-height:0; width:18px; height:18px; margin:0; accent-color:var(--wx-jade); }
summary { font:var(--wx-note); padding-block:12px; }
p,small { margin:0; color:var(--wx-secondary); font:var(--wx-note); overflow-wrap:anywhere; }
[role=alert] { color:var(--wx-alert); }
[role=status] { color:var(--wx-jade); }
.identity-primary { background:var(--wx-action); color:var(--wx-on-action); font:var(--wx-control); border-radius:var(--wx-corner); min-height:48px; }
:disabled { opacity:.55; cursor:default; }
:focus-visible { outline:var(--wx-focus); outline-offset:2px; }
@media(prefers-reduced-motion:no-preference) {
 .identity-form { animation:work-enter var(--wx-step) var(--wx-curve); }
 button { transition:transform var(--wx-fast),border-color var(--wx-fast); }
 button:active:not(:disabled) { transform:scale(.98); }
 @keyframes work-enter { from { opacity:0; transform:translateY(6px); } }
}
</style>
