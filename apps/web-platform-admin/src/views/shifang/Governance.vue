<script setup lang="ts">
import { computed, ref, onMounted } from 'vue'
import { type Home, type Row, request, reason, confirmAction, useWork, date, scopeLabel, jobName } from './api'
import { getAdminAccounts } from '@/api/auth'
const props = defineProps<{ page: string; home: Home }>()
const emit = defineEmits<{ changed: [] }>()
const { error, busy, run } = useWork()
const data = ref<Row>(),
  users = ref<Row[]>([]),
  keyword = ref(''),
  account = ref(''),
  site = ref(props.home.rooms[0].site),
  job = ref('review'),
  query = ref('')
const load = async () => {
  if (props.page === '修行记录') data.value = await request('opsMetrics')
  if (['运营授权', '操作日志'].includes(props.page)) data.value = await request('opsGovern')
}
function search() {
  run(async () => {
    users.value = (await getAdminAccounts({ keyword: keyword.value.trim(), page: 1, size: 20 })).list.filter(
      (a) =>
        a.status === 'enabled' &&
        !a.platformDisabled &&
        !a.templeId &&
        !a.masterId &&
        !a.shopId &&
        !['shop_admin', 'platform_super', 'temple_admin', 'master', 'customer'].includes(a.roleCode || ''),
    )
    account.value = ''
  })
}
function grant(r?: Row) {
  run(async () => {
    const uid = r ? r.account.split(':')[1] : account.value
    await confirmAction(
      (r ? '撤销' : '授予') + '账号 ' + uid + ' 的十方岗位？每个账号限一个分区，重新授权将替换原分工。',
    )
    await request('opsGrant', { account: uid, site: r?.site || site.value, job: r ? 'remove' : job.value })
    await load()
  })
}
function kick(s: number, id: number) {
  run(async () => {
    const note = await reason('移出此同游连接')
    await request('opsSession', { site: s, id, note })
    emit('changed')
  })
}
const audit = computed(() =>
  data.value?.audit.filter((r: Row) => [r.actor, r.action, r.subject, r.note].join(' ').includes(query.value)),
)
function refresh() {
  run(load)
  emit('changed')
}
onMounted(() => run(load))
</script>
<template>
  <section>
    <div class="sf-row">
      <h2>{{ page }}</h2>
      <button @click="refresh" :disabled="busy">
        刷新
      </button>
    </div>
    <p v-if="error" role="alert">{{ error }}</p>
    <template v-if="page === '在线房间'">
      <p class="sf-note">仅显示当前连接和同游昵称。移出会结束这次连接，不封禁账号。</p>
      <details v-for="r in home.online" :key="r.site + '-' + r.branch" open>
        <summary>{{ scopeLabel(r.site, home.rooms) }} · 第 {{ r.branch }} 房 · {{ r.count }} 人</summary>
        <div class="sf-line" v-for="g in r.connections" :key="g.id">
          <div>
            {{ g.alias }} <small>{{ g.guest ? '访客' : '登录用户' }} · {{ g.id }}</small>
          </div>
          <button :disabled="busy" @click="kick(r.site, g.id)">移出</button>
        </div>
      </details>
      <p v-if="!home.online.length" class="sf-empty">暂无在线同游</p>
    </template>
    <div v-else-if="page === '共建记录'" class="sf-scroll">
      <table>
        <thead>
          <tr>
            <th>分区</th>
            <th>共建瓦片</th>
            <th>留茶</th>
            <th>在场明灯</th>
            <th>心愿记录</th>
            <th>已还愿</th>
            <th>追思记录</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="r in home.rooms" :key="r.site">
            <td>{{ r.title }}</td>
            <td>{{ r.tiles }}</td>
            <td>{{ r.tea }}</td>
            <td>{{ r.lights }}</td>
            <td>{{ r.wishes }}</td>
            <td>{{ r.finished }}</td>
            <td>{{ r.memorials }}</td>
          </tr>
        </tbody>
      </table>
    </div>
    <template v-else-if="data">
      <div v-if="page === '修行记录'" class="sf-scroll">
        <p class="sf-note">最近 365 组日期与动作统计，不展示个人修行详情。</p>
        <table>
          <thead>
            <tr>
              <th>日期</th>
              <th>动作</th>
              <th>人数</th>
              <th>次数</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="x in data.practice" :key="x.day + x.kind">
              <td>{{ x.day }}</td>
              <td>{{ x.title }}</td>
              <td>{{ x.people }}</td>
              <td>{{ x.n }}</td>
            </tr>
          </tbody>
        </table>
        <p v-if="!data.practice.length" class="sf-empty">暂无修行记录</p>
      </div>
      <template v-else-if="page === '运营授权'">
        <p class="sf-note">
          仅限平台客服或具有运营读取权限的自定义平台岗位。分区运营可处理活动与审核，不能修改目录、款项、语音和其他人员权限。
        </p>
        <div class="sf-tools">
          <input
            v-model="keyword"
            type="search"
            placeholder="账号或姓名"
            aria-label="搜索运营人员"
            @keyup.enter="search"
          /><button :disabled="busy" @click="search">搜索账号</button>
        </div>
        <div class="sf-tools">
          <select v-model="account" aria-label="运营人员">
            <option value="">选择平台账号</option>
            <option v-for="u in users" :key="u.id" :value="String(u.id)">
              {{ u.name || u.account }} · {{ u.roleName }} #{{ u.id }}
            </option>
          </select>
          <select aria-label="授权分区" v-model.number="site">
            <option v-for="r in home.rooms" :value="r.site" :key="r.site">{{ r.title }}</option>
          </select>
          <select aria-label="运营岗位" v-model="job">
            <option value="events">活动管理</option>
            <option value="review">内容审核</option>
            <option value="operations">分区运营</option>
          </select>
          <button :disabled="busy || !account" class="sf-primary" @click="grant()">确认授权</button>
        </div>
        <div v-for="r in data.staff" :key="r.account" class="sf-line">
          <div>
            账号 #{{ r.account.split(':')[1]
            }}<small>{{ scopeLabel(r.site, home.rooms) }} · {{ jobName[r.job] }}</small>
          </div>
          <button :disabled="busy" @click="grant(r)">撤销</button>
        </div>
        <p class="sf-empty" v-if="!data.staff.length">暂无分区授权</p>
      </template>
      <template v-else>
        <div class="sf-tools">
          <input type="search" v-model.trim="query" placeholder="筛选最近 200 条操作" aria-label="筛选操作" />
        </div>
        <div v-for="r in audit" :key="r.id" class="sf-line">
          <div>
            <strong>{{ r.action }}</strong> {{ r.note
            }}<small
              >{{ date(r.at) }} · {{ r.actor }} · {{ scopeLabel(r.site, home.rooms) }} · {{ r.subject }}</small
            >
          </div>
        </div>
        <p class="sf-empty" v-if="!audit.length">暂无操作记录</p>
      </template>
    </template>
  </section>
</template>
